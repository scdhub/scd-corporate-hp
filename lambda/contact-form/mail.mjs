// メールの件名と本文を組み立てる。

import { GRADUATE_KIND } from './validate.mjs';

const GENERAL_LABELS = [
  ['kind', 'お問い合わせの種類'],
  ['org', '会社名・団体名'],
  ['who', 'お名前'],
  ['kana', 'フリガナ'],
  ['tel', '電話番号'],
  ['email', 'メールアドレス'],
  ['message', 'お問い合わせ内容'],
];

// 新卒の応募。会社名と内容の欄はない（HP 側でも出していない）
const GRADUATE_LABELS = [
  ['kind', 'お問い合わせの種類'],
  ['who', 'お名前'],
  ['kana', 'フリガナ'],
  ['tel', '電話番号'],
  ['email', 'メールアドレス'],
  ['school', '学校名'],
  ['faculty', '学部'],
  ['department', '学科'],
  ['graduation', '卒業年月・卒業見込み年月'],
];

export function formatJst(date) {
  return new Intl.DateTimeFormat('ja-JP', {
    timeZone: 'Asia/Tokyo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    second: '2-digit',
  }).format(date);
}

/** 2027-03 → 2027年3月（HP の確認画面と同じ書き方） */
export function formatYearMonth(v) {
  const m = /^(\d{4})-(\d{2})$/.exec(v ?? '');
  return m ? `${m[1]}年${Number(m[2])}月` : v;
}

/** 会社の受付アドレスに送る通知メール */
export function buildNotification(value, { requestId, receivedAt }) {
  const graduate = value.kind === GRADUATE_KIND;
  const labels = graduate ? GRADUATE_LABELS : GENERAL_LABELS;
  const lines = [
    'ホームページのお問い合わせフォームから、次の内容が送信されました。',
    '',
    `受付番号: ${requestId}`,
    `受付日時: ${formatJst(receivedAt)}`,
    '',
  ];
  for (const [name, label] of labels) {
    const v = name === 'graduation' ? formatYearMonth(value[name]) : value[name];
    lines.push(`■ ${label}`, v || '（未入力）', '');
  }
  lines.push(
    '----',
    `このメールに返信すると、お問い合わせいただいた方（${value.email}）宛てになります。`,
  );

  return {
    // 種類は決まった選択肢の中の値なので、件名に入れても問題ない
    subject: `【ホームページ】お問い合わせ（${value.kind}）`,
    text: lines.join('\n'),
  };
}

/**
 * 問い合わせた人に送る受付確認メール。
 * 入力された内容（名前や本文）は入れない。第三者のアドレスを入力され、
 * 好きな文面を当社名義で送りつける踏み台に使われるのを防ぐため。
 */
export function buildAutoReply({ requestId, receivedAt, siteName }) {
  return {
    subject: `【${siteName}】お問い合わせを受け付けました`,
    text: [
      'このメールは、ホームページのお問い合わせフォームから送信された方に、自動でお送りしています。',
      '',
      'お問い合わせを受け付けました。内容を確認のうえ、担当者よりご連絡いたします。',
      '',
      `受付番号: ${requestId}`,
      `受付日時: ${formatJst(receivedAt)}`,
      '',
      'お心当たりのない場合は、恐れ入りますがこのメールを破棄してください。',
      'このメールアドレスは送信専用のため、ご返信いただいてもお答えできません。',
      '',
      `${siteName}`,
    ].join('\n'),
  };
}
