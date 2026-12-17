// お問い合わせフォームの入力チェック。
// HP 側（site/index.html の RULES）と同じ規則にそろえている。片方を変えたら、もう片方も変えること。
// ここで見つかった誤りは HP 側の該当項目に表示される。

/** 新卒の応募の種類。この種類のときだけ、学校の欄を使い、会社名と内容の欄を使わない（設計書 8 章） */
export const GRADUATE_KIND = '新卒・第二新卒者採用';

/**
 * お問い合わせの種類と、送り先を振り分けるためのキー。
 * 送り先は Lambda が種類から決める（ブラウザから送り先を送らせない）。
 */
export const KIND_ROUTE_KEYS = {
  '開発・お見積りのご相談': 'dev',
  '製品・サービスについて': 'product',
  [GRADUATE_KIND]: 'graduate',
  '求人・採用': 'recruit',
  'パートナー募集': 'partner',
  'その他': 'other',
};

export const KINDS = Object.keys(KIND_ROUTE_KEYS);

const KANA = /^[ァ-ヶー・ 　]+$/;
const ASCII = /^[\x21-\x7e]+$/;
const TEL_CHARS = /^[0-9-]+$/;
const MAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
/**
 * 卒業年月を 2027-03 の形にそろえる。読めなければ null。
 * HP 側の欄は <input type="month">（値は 2027-03）だが、Firefox などこの部品がないブラウザでは
 * ただの文字入力欄になり、2027年3月・2027/3・202703 のように打ち込まれるため、それらも受け付ける。
 */
export function parseYearMonth(v) {
  const s = v.replace(/[０-９]/g, (c) => String.fromCharCode(c.charCodeAt(0) - 0xfee0)).replace(/\s/g, '');
  // 区切りがある書き方（2027-03、2027/3、2027年3月）と、区切りがない書き方（202703）。
  // 区切りがない場合は、月を2桁で書いたものだけを受け付ける（20273 などは読み方が決まらないため）
  const m = /^((?:19|20)\d{2})[-/.年](\d{1,2})月?$/.exec(s) ?? /^((?:19|20)\d{2})(\d{2})$/.exec(s);
  if (!m) return null;
  const month = Number(m[2]);
  if (month < 1 || month > 12) return null;
  return `${m[1]}-${String(month).padStart(2, '0')}`;
}

/** どの種類でも使う欄 */
const COMMON_FIELDS = ['kind', 'who', 'kana', 'tel', 'email', 'email2'];
/** 新卒以外の種類でだけ使う欄 */
const GENERAL_FIELDS = ['org', 'message'];
/** 新卒の種類でだけ使う欄 */
const GRADUATE_FIELDS = ['school', 'faculty', 'department', 'graduation'];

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
  school: [need('学校名'), maxLen(100)],
  faculty: [need('学部'), maxLen(100)],
  department: [need('学科'), maxLen(100)],
  graduation: [
    need('卒業年月・卒業見込み年月'),
    (v) => (v && !parseYearMonth(v) ? '卒業年月・卒業見込み年月は「2027年3月」のように入力してください' : ''),
  ],
};

/**
 * 種類に応じて、確認する欄の一覧を返す。
 * 種類が空や正しくないときは、HP で最初に出ている欄（新卒以外の欄）を確認する
 */
function fieldsFor(kind) {
  return kind === GRADUATE_KIND ? [...COMMON_FIELDS, ...GRADUATE_FIELDS] : [...COMMON_FIELDS, ...GENERAL_FIELDS];
}

/** 文字列の値を整える。文字列以外は undefined を返す */
function normalize(name, raw) {
  if (raw === undefined || raw === null) return '';
  if (typeof raw !== 'string') return undefined;
  // 改行を CRLF・CR から LF にそろえる（内容欄以外に改行は要らないので、内容欄以外は前後の空白とあわせて取り除く）
  const normalized = raw.replace(/\r\n?/g, '\n');
  return name === 'message' ? normalized.trim() : normalized.replace(/\n/g, ' ').trim();
}

/**
 * 送られてきた値を確認し、整えた値を返す。
 * 種類に合わない欄（新卒のときの会社名・内容、新卒以外のときの学校の欄）は、送られてきても使わない。
 * @param {unknown} input JSON として読んだリクエスト本文
 * @returns {{ ok: true, value: object } | { ok: false, errors: Record<string, string> }}
 */
export function validate(input) {
  const errors = {};
  const all = {};

  const kind = normalize('kind', input?.kind);
  const fields = fieldsFor(kind);

  for (const name of fields) {
    const v = normalize(name, input?.[name]);
    if (v === undefined) {
      all[name] = '';
      errors[name] = '入力の形式が正しくありません';
    } else {
      all[name] = v;
    }
  }

  for (const name of fields) {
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
  if ('graduation' in value) value.graduation = parseYearMonth(value.graduation);
  return { ok: true, value };
}
