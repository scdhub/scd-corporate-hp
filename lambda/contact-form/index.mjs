// Lambda の入口。SES の SDK（Lambda の実行環境に入っているもの）とつなぐ。

import { SESv2Client, SendEmailCommand } from '@aws-sdk/client-sesv2';
import { createHandler, loadConfig } from './handler.mjs';

// SDK による自動のやり直しはしない（maxAttempts: 1）。
// 送れていたのに応答だけ失われた場合、やり直すと同じメールが2通届くため。
// 失敗は利用者に知らせ、もう一度送るかどうかは利用者が決める。
const ses = new SESv2Client({ maxAttempts: 1 });

async function sendEmail({ from, to, replyTo, subject, text }) {
  await ses.send(
    new SendEmailCommand({
      FromEmailAddress: from,
      Destination: { ToAddresses: to },
      ReplyToAddresses: replyTo ? [replyTo] : undefined,
      Content: {
        Simple: {
          Subject: { Data: subject, Charset: 'UTF-8' },
          Body: { Text: { Data: text, Charset: 'UTF-8' } },
        },
      },
    }),
  );
}

export const handler = createHandler({ config: loadConfig(process.env), sendEmail });
