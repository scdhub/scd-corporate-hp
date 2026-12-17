# 成果物一覧

SCD コーポレートサイト リニューアル（AWS 環境構築）の成果物です。

最終更新: 2026-12-17

| # | 成果物 | 場所 | 状況 |
|---|---|---|---|
| 1 | Terraform のソースコード一式 | [terraform/](../../terraform/) | お問い合わせフォームと監視は未 apply |
| 2 | お問い合わせメール送信プログラム一式 | [lambda/contact-form/](../../lambda/contact-form/) | 手元のテスト 40 件成功。未 apply |
| 3 | AWS 構成図 | [architecture.md](architecture.md) | 構築予定の全体を記載。apply 後に確定版にする |
| 4 | 環境構築手順書 | [environment-setup.md](environment-setup.md) | お問い合わせフォームと監視の apply 後の手順は、実施して確かめてから確定する |
| 5 | HP 更新手順書 | [docs/site-update.md](../site-update.md) | スクリプトの「確認だけ」のモードは本番で確認済み。`-Apply` での実行は未実施 |
| 6 | 動作確認結果 | [test-results.md](test-results.md) | HP の配信は確認済み。お問い合わせフォームと監視は apply 後に確認する |
| 7 | AWS 月額料金の概算 | [cost-estimate.md](cost-estimate.md) | 2026-12 時点の公開料金表で計算 |

## 関連資料（成果物には含めない）

| 資料 | 内容 |
|---|---|
| [docs/system-spec.md](../system-spec.md) | システム全体の仕様書 |
| [docs/design/contact-form.md](../design/contact-form.md) | お問い合わせフォームの設計 |
| [docs/design/monitoring.md](../design/monitoring.md) | ログ・監視・料金アラートの設計 |
| [docs/iam/README.md](../iam/README.md) | 作業用の権限の依頼と、実際に付与された内容 |
| [docs/tasks.md](../tasks.md) | やることリストと未決事項 |

## 公開リポジトリでの扱い

このリポジトリは公開されています。成果物には、アカウント ID、認証情報、お問い合わせの受付アドレス、通知先のアドレス、社内資料の中身を書いていません。これらは `<アカウントID>` のように書き、実際の値は環境変数や社内の別の場所で管理します。
