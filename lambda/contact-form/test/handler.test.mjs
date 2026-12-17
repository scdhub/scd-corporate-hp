import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createHandler, loadConfig, parseMailRoutes, MAX_BODY_BYTES, HONEYPOT_FIELD } from '../handler.mjs';
import { validInput, validGraduateInput } from './fixtures.mjs';

const SECRET = 'test-origin-secret';
const ROUTES = JSON.stringify({
  default: ['info@example.jp', 'sales@example.jp'],
  recruit: ['jobs@example.jp'],
  graduate: ['newgrad@example.jp'],
});

function setup({ sendEmail, env = {} } = {}) {
  const sent = [];
  const logs = [];
  const config = loadConfig({
    ORIGIN_VERIFY_VALUE: SECRET,
    MAIL_FROM: 'noreply@example.jp',
    MAIL_ROUTES: ROUTES,
    ...env,
  });
  const handler = createHandler({
    config,
    sendEmail: sendEmail ?? (async (mail) => { sent.push(mail); }),
    log: (e) => logs.push(e),
    now: () => new Date('2026-12-17T01:02:03Z'),
  });
  return { handler, sent, logs };
}

function event(body, { secret = SECRET, base64 = false } = {}) {
  const raw = typeof body === 'string' ? body : JSON.stringify(body);
  return {
    requestContext: { requestId: 'req-1' },
    headers: secret === null ? {} : { 'x-origin-verify': secret },
    body: base64 ? Buffer.from(raw).toString('base64') : raw,
    isBase64Encoded: base64,
  };
}

test('正しい入力なら会社にメールを送り、200 を返す', async () => {
  const { handler, sent, logs } = setup();
  const res = await handler(event(validInput()));
  assert.equal(res.statusCode, 200);
  assert.deepEqual(JSON.parse(res.body), { ok: true, requestId: 'req-1' });
  assert.equal(sent.length, 1);
  assert.deepEqual(sent[0].to, ['info@example.jp', 'sales@example.jp']);
  assert.equal(sent[0].from, 'noreply@example.jp');
  assert.equal(sent[0].replyTo, 'taro@example.com');
  assert.match(sent[0].subject, /開発・お見積りのご相談/);
  assert.match(sent[0].text, /受付番号: req-1/);
  assert.match(sent[0].text, /受付日時: 2026\/12\/17 10:02:03/);
  assert.match(sent[0].text, /山田 太郎/);
  assert.equal(res.headers['cache-control'], 'no-store');
  assert.deepEqual(logs, [{ requestId: 'req-1', result: 'sent', kind: '開発・お見積りのご相談', route: 'default', autoReply: 'disabled' }]);
});

test('種類によって送り先を変える。一覧にない種類は default に送る', async () => {
  const { handler, sent, logs } = setup();
  await handler(event({ ...validInput(), kind: '求人・採用' }));
  await handler(event({ ...validInput(), kind: 'パートナー募集' }));
  assert.deepEqual(sent[0].to, ['jobs@example.jp']);
  assert.deepEqual(sent[1].to, ['info@example.jp', 'sales@example.jp']);
  assert.equal(logs[0].route, 'recruit');
  assert.equal(logs[1].route, 'default');
});

test('新卒の応募は新卒の受付に送り、学校の欄を本文に入れる', async () => {
  const { handler, sent, logs } = setup();
  const res = await handler(event(validGraduateInput()));
  assert.equal(res.statusCode, 200);
  assert.deepEqual(sent[0].to, ['newgrad@example.jp']);
  assert.equal(sent[0].replyTo, 'hanako@example.com');
  assert.equal(sent[0].subject, '【ホームページ】お問い合わせ（新卒・第二新卒者採用）');
  assert.match(sent[0].text, /■ 学校名\n〇〇大学/);
  assert.match(sent[0].text, /■ 学部\n工学部/);
  assert.match(sent[0].text, /■ 学科\n情報工学科/);
  assert.match(sent[0].text, /■ 卒業年月・卒業見込み年月\n2027年3月/);
  assert.equal(sent[0].text.includes('会社名・団体名'), false);
  assert.equal(sent[0].text.includes('お問い合わせ内容'), false);
  assert.equal(logs[0].route, 'graduate');
});

test('新卒の受付が一覧になければ default に送る', async () => {
  const { handler, sent, logs } = setup({ env: { MAIL_ROUTES: JSON.stringify({ default: ['info@example.jp'] }) } });
  await handler(event(validGraduateInput()));
  assert.deepEqual(sent[0].to, ['info@example.jp']);
  assert.equal(logs[0].route, 'default');
});

test('新卒以外の本文に学校の欄は入れない', async () => {
  const { handler, sent } = setup();
  await handler(event({ ...validInput(), school: '〇〇大学' }));
  assert.equal(sent[0].text.includes('学校名'), false);
  assert.equal(sent[0].text.includes('〇〇大学'), false);
});

test('ログに送り先のアドレスを出さない', async () => {
  const { handler, logs } = setup();
  await handler(event({ ...validInput(), kind: '求人・採用' }));
  await handler(event(validInput()));
  const text = JSON.stringify(logs);
  for (const addr of ['info@example.jp', 'sales@example.jp', 'jobs@example.jp']) {
    assert.equal(text.includes(addr), false, `${addr} がログに出ている`);
  }
});

test('ブラウザから送り先を送られても使わない', async () => {
  const { handler, sent } = setup();
  await handler(event({ ...validInput(), to: 'evil@example.com', mailTo: ['evil@example.com'] }));
  assert.deepEqual(sent[0].to, ['info@example.jp', 'sales@example.jp']);
});

test('送り先の一覧の誤りは起動時にエラー（アドレスはメッセージに出さない）', () => {
  assert.throws(() => parseMailRoutes('not json'), /JSON として読めません/);
  assert.throws(() => parseMailRoutes('["a@example.jp"]'), /オブジェクト/);
  assert.throws(() => parseMailRoutes('{"recruit":["a@example.jp"]}'), /default がありません/);
  assert.throws(() => parseMailRoutes('{"default":["a@example.jp"],"recruite":["b@example.jp"]}'), /知らないキー.*recruite/);
  assert.throws(() => parseMailRoutes('{"default":[]}'), /default は、アドレスを1つ以上/);
  assert.throws(() => parseMailRoutes('{"default":"a@example.jp"}'), /default は、アドレスを1つ以上/);
  try {
    parseMailRoutes('{"default":["secret@example.jp"],"partner":["x"]}');
    assert.fail('例外が出ていない');
  } catch (e) {
    assert.equal(e.message.includes('secret@example.jp'), false);
  }
  assert.deepEqual(parseMailRoutes('{"default":["a@example.jp"],"graduate":["b@example.jp"]}').graduate, ['b@example.jp']);
});

test('ログに個人情報を出さない', async () => {
  const { handler, logs } = setup();
  await handler(event(validInput()));
  await handler(event({ ...validInput(), tel: 'x' }));
  const text = JSON.stringify(logs);
  for (const secret of ['山田', 'ヤマダ', 'taro@example.com', '03-1234-5678', 'お見積りをお願いします', '株式会社テスト']) {
    assert.equal(text.includes(secret), false, `${secret} がログに出ている`);
  }
});

test('CloudFront 経由の目印がなければ 403 で、メールは送らない', async () => {
  const { handler, sent } = setup();
  assert.equal((await handler(event(validInput(), { secret: null }))).statusCode, 403);
  assert.equal((await handler(event(validInput(), { secret: 'wrong' }))).statusCode, 403);
  assert.equal(sent.length, 0);
});

test('base64 で届いた本文も読める', async () => {
  const { handler, sent } = setup();
  const res = await handler(event(validInput(), { base64: true }));
  assert.equal(res.statusCode, 200);
  assert.equal(sent.length, 1);
});

test('大きすぎる本文は 413', async () => {
  const { handler, sent } = setup();
  const res = await handler(event({ ...validInput(), message: 'a'.repeat(MAX_BODY_BYTES) }));
  assert.equal(res.statusCode, 413);
  assert.equal(sent.length, 0);
});

test('JSON でない本文や、オブジェクトでない JSON は 400', async () => {
  const { handler } = setup();
  assert.equal((await handler(event('not json'))).statusCode, 400);
  assert.equal((await handler(event('[1,2]'))).statusCode, 400);
  assert.equal((await handler(event('null'))).statusCode, 400);
});

test('入力に誤りがあれば 400 と項目ごとのメッセージを返し、メールは送らない', async () => {
  const { handler, sent } = setup();
  const res = await handler(event({ ...validInput(), tel: '12', email2: 'x@example.com' }));
  assert.equal(res.statusCode, 400);
  const body = JSON.parse(res.body);
  assert.equal(body.message, 'invalid');
  assert.deepEqual(Object.keys(body.errors).sort(), ['email2', 'tel']);
  assert.equal(sent.length, 0);
});

test('隠し項目に値があれば、成功に見せてメールは送らない', async () => {
  const { handler, sent, logs } = setup();
  const res = await handler(event({ ...validInput(), [HONEYPOT_FIELD]: 'http://spam.example' }));
  assert.equal(res.statusCode, 200);
  assert.equal(sent.length, 0);
  assert.equal(logs[0].result, 'honeypot');
});

test('会社への送信に失敗したら 502 を返し、やり直さない', async () => {
  let calls = 0;
  const { handler, logs } = setup({
    sendEmail: async () => {
      calls++;
      const e = new Error('boom');
      e.name = 'TooManyRequestsException';
      throw e;
    },
  });
  const res = await handler(event(validInput()));
  assert.equal(res.statusCode, 502);
  assert.equal(calls, 1);
  assert.equal(logs[0].result, 'send_failed');
  assert.equal(logs[0].error, 'TooManyRequestsException');
});

test('自動返信が有効なら、問い合わせた人に入力内容を含まない受付確認を送る', async () => {
  const { handler, sent, logs } = setup({ env: { AUTO_REPLY_ENABLED: 'true', SITE_NAME: '株式会社テスト社' } });
  const res = await handler(event(validInput()));
  assert.equal(res.statusCode, 200);
  assert.equal(sent.length, 2);
  assert.deepEqual(sent[1].to, ['taro@example.com']);
  assert.equal(sent[1].replyTo, undefined);
  assert.match(sent[1].subject, /株式会社テスト社/);
  for (const userText of ['山田', 'お見積りをお願いします', '株式会社テスト\n']) {
    assert.equal(sent[1].text.includes(userText), false, `${userText} が自動返信に入っている`);
  }
  assert.equal(logs[0].autoReply, 'sent');
});

test('自動返信だけ失敗した場合は、会社には届いているので 200 を返し、ログに残す', async () => {
  let calls = 0;
  const { handler, logs } = setup({
    env: { AUTO_REPLY_ENABLED: 'true' },
    sendEmail: async () => {
      calls++;
      if (calls === 2) {
        const e = new Error('x');
        e.name = 'MessageRejected';
        throw e;
      }
    },
  });
  const res = await handler(event(validInput()));
  assert.equal(res.statusCode, 200);
  assert.equal(logs[0].autoReply, 'failed:MessageRejected');
});

test('必要な環境変数がなければ起動時にエラー', () => {
  assert.throws(() => loadConfig({ MAIL_FROM: 'a@example.jp' }), /ORIGIN_VERIFY_VALUE/);
  assert.throws(() => loadConfig({ ORIGIN_VERIFY_VALUE: 'x', MAIL_FROM: 'a@example.jp' }), /MAIL_ROUTES/);
});
