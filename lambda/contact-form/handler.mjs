// お問い合わせを受け付けてメールを送る処理の本体。
// AWS の SDK には依存させず、メール送信の関数を外から受け取る（テストで偽物に差し替えるため）。

import { timingSafeEqual } from 'node:crypto';
import { validate, KIND_ROUTE_KEYS } from './validate.mjs';
import { buildNotification, buildAutoReply } from './mail.mjs';

export const MAX_BODY_BYTES = 16 * 1024;

/** ボット除けの隠し項目の名前。人には見えないので、値が入っていればボットとみなす */
export const HONEYPOT_FIELD = 'website';

/**
 * 送り先の一覧で使えるキー。
 * default: 一覧にないキーの種類の送り先（必須）。それ以外は種類ごとのキー（validate.mjs の KIND_ROUTE_KEYS）。
 */
export const ROUTE_KEYS = ['default', ...new Set(Object.values(KIND_ROUTE_KEYS))];

/**
 * 送り先の一覧（JSON）を読む。誤りがあれば例外を投げる（起動時に気づけるように）。
 * 例外のメッセージにアドレスは入れない。
 * @param {string} json 例: {"default":["a@example.jp"],"recruit":["b@example.jp"]}
 * @returns {Record<string, string[]>}
 */
export function parseMailRoutes(json) {
  let routes;
  try {
    routes = JSON.parse(json);
  } catch {
    throw new Error('MAIL_ROUTES が JSON として読めません');
  }
  if (routes === null || typeof routes !== 'object' || Array.isArray(routes)) {
    throw new Error('MAIL_ROUTES はキーごとのアドレスの一覧（オブジェクト）にしてください');
  }
  const unknown = Object.keys(routes).filter((k) => !ROUTE_KEYS.includes(k));
  if (unknown.length > 0) {
    throw new Error(`MAIL_ROUTES に知らないキーがあります: ${unknown.join(', ')}`);
  }
  if (!('default' in routes)) {
    throw new Error('MAIL_ROUTES に default がありません');
  }
  for (const [key, list] of Object.entries(routes)) {
    if (!Array.isArray(list) || list.length === 0 || !list.every((a) => typeof a === 'string' && a.includes('@'))) {
      throw new Error(`MAIL_ROUTES の ${key} は、アドレスを1つ以上並べた一覧にしてください`);
    }
  }
  return routes;
}

/**
 * 種類から送り先を決める。一覧にないキーの種類は default に送る。
 * @returns {{ route: string, to: string[] }}
 */
export function resolveRecipients(routes, kind) {
  const key = KIND_ROUTE_KEYS[kind];
  return key && routes[key] ? { route: key, to: routes[key] } : { route: 'default', to: routes.default };
}

/**
 * 環境変数から設定を読む。
 * @param {Record<string, string | undefined>} env
 */
export function loadConfig(env) {
  const required = ['ORIGIN_VERIFY_VALUE', 'MAIL_FROM', 'MAIL_ROUTES'];
  const missing = required.filter((k) => !env[k]);
  if (missing.length > 0) {
    throw new Error(`環境変数が設定されていません: ${missing.join(', ')}`);
  }
  return {
    originVerifyValue: env.ORIGIN_VERIFY_VALUE,
    mailFrom: env.MAIL_FROM,
    mailRoutes: parseMailRoutes(env.MAIL_ROUTES),
    autoReplyEnabled: env.AUTO_REPLY_ENABLED === 'true',
    siteName: env.SITE_NAME || 'ホームページ',
  };
}

function json(statusCode, body) {
  return {
    statusCode,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
    body: JSON.stringify(body),
  };
}

function safeEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const ba = Buffer.from(a);
  const bb = Buffer.from(b);
  return ba.length === bb.length && timingSafeEqual(ba, bb);
}

/**
 * @param {object} deps
 * @param {ReturnType<typeof loadConfig>} deps.config
 * @param {(mail: {from: string, to: string[], replyTo?: string, subject: string, text: string}) => Promise<void>} deps.sendEmail
 * @param {(entry: object) => void} [deps.log] 個人情報を渡さないこと
 * @param {() => Date} [deps.now]
 */
export function createHandler({ config, sendEmail, log = (e) => console.log(JSON.stringify(e)), now = () => new Date() }) {
  return async function handler(event) {
    const requestId = event?.requestContext?.requestId ?? 'unknown';
    const headers = event?.headers ?? {};

    // CloudFront 経由でないもの（API Gateway の URL に直接送られたもの）は拒否する
    if (!safeEqual(headers['x-origin-verify'], config.originVerifyValue)) {
      log({ requestId, result: 'forbidden' });
      return json(403, { message: 'forbidden' });
    }

    let raw = event?.body ?? '';
    if (event?.isBase64Encoded) raw = Buffer.from(raw, 'base64').toString('utf8');
    if (Buffer.byteLength(raw, 'utf8') > MAX_BODY_BYTES) {
      log({ requestId, result: 'too_large' });
      return json(413, { message: 'too_large' });
    }

    let input;
    try {
      input = JSON.parse(raw);
    } catch {
      log({ requestId, result: 'bad_json' });
      return json(400, { message: 'bad_request' });
    }
    if (input === null || typeof input !== 'object' || Array.isArray(input)) {
      log({ requestId, result: 'bad_json' });
      return json(400, { message: 'bad_request' });
    }

    // ボットには、送信できたように見せて何もしない
    if (typeof input[HONEYPOT_FIELD] === 'string' && input[HONEYPOT_FIELD] !== '') {
      log({ requestId, result: 'honeypot' });
      return json(200, { ok: true, requestId });
    }

    const checked = validate(input);
    if (!checked.ok) {
      log({ requestId, result: 'invalid', fields: Object.keys(checked.errors) });
      return json(400, { message: 'invalid', errors: checked.errors });
    }
    const value = checked.value;
    const receivedAt = now();

    // 会社への通知。失敗したら 502 を返し、やり直すかどうかは利用者に任せる。
    // ここで自動でやり直すと、実は届いていた場合に同じメールが2通届くため。
    const notification = buildNotification(value, { requestId, receivedAt });
    const { route, to } = resolveRecipients(config.mailRoutes, value.kind);
    try {
      await sendEmail({
        from: config.mailFrom,
        to,
        replyTo: value.email,
        subject: notification.subject,
        text: notification.text,
      });
    } catch (err) {
      log({ requestId, result: 'send_failed', kind: value.kind, route, error: err?.name ?? 'Error' });
      return json(502, { message: 'send_failed' });
    }

    // 受付確認メール。会社への通知は済んでいるので、ここで失敗しても利用者には成功を返す
    // （失敗を返すと、利用者がもう一度送って会社に2通届くため）。失敗はログに残す。
    let autoReply = 'disabled';
    if (config.autoReplyEnabled) {
      const reply = buildAutoReply({ requestId, receivedAt, siteName: config.siteName });
      try {
        await sendEmail({ from: config.mailFrom, to: [value.email], subject: reply.subject, text: reply.text });
        autoReply = 'sent';
      } catch (err) {
        autoReply = `failed:${err?.name ?? 'Error'}`;
      }
    }

    log({ requestId, result: 'sent', kind: value.kind, route, autoReply });
    return json(200, { ok: true, requestId });
  };
}
