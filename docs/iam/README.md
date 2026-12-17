# 許可セット SCD-HP-TerraformDeveloper への権限追加のお願い

対象アカウント: scd-corporate-hp（HP リニューアル専用）

## 命名ルール

指定いただいた `scd-hp-web-<アカウントID>` に合わせ、Terraform で作るリソースの名前はすべて `scd-hp-` で始めます。
各ポリシーは、この接頭辞のリソースだけを操作できるように絞っています。

| 用途 | 名前 |
|---|---|
| HP コンテンツ用 S3 バケット | `scd-hp-web-<アカウントID>`（ご指定どおり） |
| tfstate 用 S3 バケット | `scd-hp-tfstate-<アカウントID>` |
| アクセスログ用 S3 バケット | `scd-hp-logs-<アカウントID>` |
| Lambda 関数・IAM ロール・SNS トピック・アラーム・予算 | `scd-hp-...` |
| ロググループ | `/aws/lambda/scd-hp-...` など |
| SSM パラメータ | `/scd-hp/...` |

## これまでの依頼（付与済み）

| ファイル | 内容 | 状況 |
|---|---|---|
| [01-tfstate-policy.json](01-tfstate-policy.json) | tfstate 用バケット | 付与済み |
| [01b-web-hosting-additional-policy.json](01b-web-hosting-additional-policy.json) | HP 配信（ライフサイクル、CloudFront Functions、レスポンスヘッダーポリシー、ディストリビューション、アップロード） | 一部を除き付与済み（下の A） |

## 実際に付与された内容（2026-12-17）

下の「今回まとめてお願いしたいこと」（A〜D）は、依頼した時点の案です。管理者の方は、次のように絞り込んで付与してくださいました（管理者の方からの連絡による）。
このディレクトリの JSON は依頼した時点の案のままで、実際の付与内容とは一致しません。

| | 実際の付与内容 | 案との違い |
|---|---|---|
| A | HP 用バケット内のオブジェクトと、CloudFront Function `scd-hp-prod-viewer-request` の削除 | 案は `scd-hp-web-*/*` と `scd-hp-*` の Function 全般 |
| B | フォーム用ポリシー。Lambda 関数と実行ロールは本番の `scd-hp-prod-contact-form` に限定。SES の直接送信（`ses:SendEmail`）なし | 案は `scd-hp-*` の関数・ロール全般。`ses:SendEmail` は管理者の方の質問を受けて案からも外した |
| C | 監視用ポリシー。CloudFront のログ配信は HP 用ディストリビューションに限定 | 案はログ配信の対象を `*` にしていた |
| D | 権限の境界 `scd-hp-workload-boundary` を作成 | 案のとおり（中身はログの書き込み、東京リージョンでの SES 送信、`/scd-hp/*` のパラメータの読み取り） |
| C の追加（2026-12-17、監視の実装後に依頼） | 許可セット `scd-hp-terraform-monitoring` に追加。① メトリクスフィルターの作成・削除（`logs:PutMetricFilter`、`logs:DeleteMetricFilter`）と ② 読み取り（`logs:DescribeMetricFilters`）は、本番の `/aws/lambda/scd-hp-prod-contact-form` に限定。③ ログ配信の設定へのタグ付け、④ `cloudwatch:SetAlarmState` | 依頼は `/aws/lambda/scd-hp-*` のロググループ全般。② は「対象を絞れない操作」として `*` で依頼したが、実際はロググループで絞れた（依頼の誤り） |

あわせて、アカウント全体の S3 パブリックアクセスのブロックが有効になりました（下の「確認させてください」の 1）。

**今後の注意:** B は名前が `scd-hp-prod-contact-form` の関数とロールに限られます。別の名前の Lambda やロール（stg 環境、監視用の Lambda など）を作る場合や、CloudFront Function を別の名前で作り直す場合は、事前に権限の追加を依頼する必要があります。メトリクスフィルターも同じく、本番のお問い合わせフォームのロググループ以外に作る場合は、事前に依頼が必要です。

## 今回まとめてお願いしたいこと

| | ファイル | 内容 | 作業 |
|---|---|---|---|
| A | [01c-web-hosting-missing-policy.json](01c-web-hosting-missing-policy.json) | 01b のうち、まだ付与されていない2つ | 許可セットに追加 |
| B | [02a-contact-form-policy.json](02a-contact-form-policy.json) | お問い合わせフォーム（API Gateway + Lambda + SES）、SSL 証明書 | 許可セットに追加 |
| C | [02b-monitoring-policy.json](02b-monitoring-policy.json) | ログ・監視・料金アラート | 許可セットに追加 |
| D | [02-workload-permissions-boundary.json](02-workload-permissions-boundary.json) | Lambda 用ロールに付ける権限の境界 | IAM ポリシーとして一度だけ作成 |

B と C は、カスタマー管理ポリシーの上限（6,144 文字）に収まるように分けています（空白を除いて B が約 4,000 文字、C が約 3,000 文字）。

**お願い:** 案と違う形で付与される場合（操作を外す、対象を絞る など）は、その差分を教えてください。
今回の HP 配信の apply では、01b の一部が付与されておらず、apply の途中で権限エラーになって何度かやり直しになりました。差分がわかっていれば、コード側で事前に合わせられます。

### A. 01b のうち、まだ付与されていない権限

| 操作 | 対象 | 使う場面 |
|---|---|---|
| `s3:DeleteObject` | `scd-hp-web-*/*` | HP の更新で、不要になったページや画像を S3 から消す（`aws s3 sync --delete`）。バージョニングにより、削除したファイルは30日間は復元できます |
| `cloudfront:DeleteFunction` | `scd-hp-*` の CloudFront Function | Function の作り直し・名前の変更・撤去。今回 Terraform が作り直そうとして拒否されました（Function 自体に問題はなかったため、作り直しをやめて対応済み） |

付与しない方針の場合は、その旨を教えてください。HP の更新手順と Terraform の運用をそれに合わせます。

### B. お問い合わせフォーム・SSL 証明書（02a）

| サービス | 用途 | 範囲 |
|---|---|---|
| ACM | 独自ドメイン用の SSL 証明書（CloudFront 用のため us-east-1） | us-east-1 のみ |
| API Gateway（HTTP API） | お問い合わせフォームの受付 | 東京リージョンのみ |
| Lambda | メール送信処理 | `scd-hp-*` の関数のみ |
| IAM | Lambda 実行用ロールの作成 | `scd-hp-*` のロールのみ、権限の境界の付与を必須にしている |
| SES | ドメイン認証、メール送信 | 東京リージョンのみ |
| SSM パラメータストア | スパム対策キーなどの機密値の保管 | `/scd-hp/*` のみ |

### C. ログ・監視・料金アラート（02b）

| サービス | 用途 | 範囲 |
|---|---|---|
| S3 | CloudFront のアクセスログ保管 | `scd-hp-logs-*` のみ |
| CloudWatch / Logs | アラーム、ログの保管と閲覧、CloudFront・API Gateway のログ配信 | `scd-hp-*` のみ（ログ配信の設定は対象を絞れない操作のため `*`） |
| SNS | アラームと料金アラートの通知 | `scd-hp-*` のみ |
| Budgets | 料金アラート | `scd-hp-*` のみ |

### D. 権限の境界（02-workload-permissions-boundary.json）

Lambda を動かすには IAM ロールを作る権限が必要ですが、そのままだと「強い権限のロールを作って Lambda に渡す」ことで、許可セットの権限を超えた操作ができてしまいます。
これを防ぐため、ロールを作るときは権限の境界 `scd-hp-workload-boundary` を付けることを必須にしています（B の `IamCreateRoleOnlyWithBoundary`）。
この境界により、作ったロールでできることは、ログの書き込み、SES でのメール送信、`/scd-hp/*` のパラメータの読み取りの3つに限られます。

境界のポリシーは、許可セットの権限では作成・変更できないようにしてあります（B の `DenyBoundaryTampering`）。お手数ですが、管理者の方で一度だけ作成をお願いします。

1. scd-corporate-hp アカウントの IAM で「ポリシーの作成」を選び、[02-workload-permissions-boundary.json](02-workload-permissions-boundary.json) の内容を貼り付ける
2. ポリシー名を `scd-hp-workload-boundary` にして作成する

### リージョンの制限

誤操作に備えて、東京（ap-northeast-1）と us-east-1 以外のリージョンでの操作を拒否する文を B に入れています（IAM・CloudFront などのグローバルサービスは対象外）。
許可セット全体に効くため、C には入れていません。

### 補足

- まだ実際に構築していない部分の権限です。構築の途中で、Terraform が読み取りに使う操作などが足りないことがわかった場合は、エラーの内容を添えて追加をお願いします。
- 問い合わせた人への自動返信メールを送る場合は、SES の本番利用の申請が必要です（社内で要否を確認中）。申請はこちらで手順を用意します。

## 確認させてください

1. （2026-12-17 に有効化済み）アカウント全体の「S3 パブリックアクセスのブロック」を有効にしていただけますか。どのバケットも誤って公開されないための保険です。HP は CloudFront（OAC）経由で配信するため、有効にしても影響はありません。
