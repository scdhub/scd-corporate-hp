// お問い合わせフォームの入力チェック。
// HP 側（site/index.html の RULES）と同じ規則にそろえている。片方を変えたら、もう片方も変えること。
// ここで見つかった誤りは HP 側の該当項目に表示される。

/**
 * お問い合わせの種類と、送り先を振り分けるためのキー。
 * 送り先は Lambda が種類から決める（ブラウザから送り先を送らせない）。
 */
export const KIND_ROUTE_KEYS = {
  '開発・お見積りのご相談': 'dev',
  '製品・サービスについて': 'product',
  '求人・採用': 'recruit',
  'パートナー募集': 'partner',
  'その他': 'other',
};

export const KINDS = Object.keys(KIND_ROUTE_KEYS);

const KANA = /^[ァ-ヶー・ 　]+$/;
const ASCII = /^[\x21-\x7e]+$/;
const TEL_CHARS = /^[0-9-]+$/;
const MAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

const TEXT_FIELDS = ['kind', 'org', 'who', 'kana', 'tel', 'email', 'email2', 'message'];

const need = (label) => (v) => (v ? '' : `${label}を入力してください`);
const maxLen = (n) => (v) => (v.length > n ? `${n.toLocaleString('ja-JP')}文字以内で入力してください` : '');

const RULES = {
  kind: [(v) => (KINDS.includes(v) ? '' : 'お問い合わせの種類を選んでください')],
  org: [maxLen(100)],
  who: [need('お名前'), maxLen(50)],
  kana: [need('フリガナ'), (v) => (v && !KANA.test(v) ? 'フリガナはカタカナで入力してください' : ''), maxLen(50)],
  tel: [
    need('電話番号'),
    (v) => {
      if (!v) return '';
      if (!TEL_CHARS.test(v)) return '電話番号は半角数字で入力してください（ハイフンはあってもなくても構いません）';
      const digits = v.replace(/-/g, '').length;
      return digits < 10 || digits > 11 ? '電話番号の桁数が正しくありません（例：03-1234-5678、09012345678）' : '';
    },
    // ハイフンの数に上限がないと、桁数が正しいまま非常に長い値を送れてしまうため（例: 090-1234-5678 の 13 文字まで）
    maxLen(13),
  ],
  email: [
    need('メールアドレス'),
    (v) => {
      if (!v) return '';
      if (!ASCII.test(v)) return 'メールアドレスは半角英数字で入力してください';
      if (v.length > 254) return 'メールアドレスが長すぎます';
      return MAIL.test(v) ? '' : 'メールアドレスの形式が正しくありません';
    },
  ],
  email2: [
    (v) => (v ? '' : '確認用のメールアドレスを入力してください'),
    (v, all) => (v && v !== all.email ? 'メールアドレスが一致しません' : ''),
  ],
  message: [need('お問い合わせ内容'), maxLen(2000)],
};

/**
 * 送られてきた値を確認し、整えた値を返す。
 * @param {unknown} input JSON として読んだリクエスト本文
 * @returns {{ ok: true, value: object } | { ok: false, errors: Record<string, string> }}
 */
export function validate(input) {
  const errors = {};
  const all = {};

  for (const name of TEXT_FIELDS) {
    const raw = input?.[name];
    if (raw === undefined || raw === null) {
      all[name] = '';
    } else if (typeof raw === 'string') {
      // 改行を CRLF・CR から LF にそろえる（内容欄以外に改行は要らないので、内容欄以外は前後の空白とあわせて取り除く）
      const normalized = raw.replace(/\r\n?/g, '\n');
      all[name] = name === 'message' ? normalized.trim() : normalized.replace(/\n/g, ' ').trim();
    } else {
      all[name] = '';
      errors[name] = '入力の形式が正しくありません';
    }
  }

  for (const name of TEXT_FIELDS) {
    if (errors[name]) continue;
    for (const check of RULES[name]) {
      const msg = check(all[name], all);
      if (msg) {
        errors[name] = msg;
        break;
      }
    }
  }

  if (input?.agree !== true) {
    errors.agree = '個人情報の取扱いに同意してください';
  }

  if (Object.keys(errors).length > 0) {
    return { ok: false, errors };
  }

  const { email2: _confirm, ...value } = all;
  return { ok: true, value };
}
