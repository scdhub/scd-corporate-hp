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

## 依頼1（今すぐ必要）: tfstate 用バケット

ファイル: [01-tfstate-policy.json](01-tfstate-policy.json)

Terraform の状態ファイル（tfstate）を保管するバケットを、Terraform で作成するための権限です。
現在の権限では `s3:CreateBucket` が拒否され、構築に着手できない状態です。

- 対象は `scd-hp-tfstate-*` のバケットとその中のファイルだけです
- バケットの削除権限（`s3:DeleteBucket`）は含めていません
- 作成時に、パブリックアクセスのブロック、暗号化、バージョニング、HTTPS 以外のアクセス拒否を設定します

既存の S3 権限に統合していただく形でも構いません。

## 依頼2（お問い合わせフォーム・監視の構築時）

ファイル:
- [02-contact-form-and-monitoring-policy.json](02-contact-form-and-monitoring-policy.json): 許可セットに追加するポリシー
- [02-workload-permissions-boundary.json](02-workload-permissions-boundary.json): アカウント内に作成していただく IAM ポリシー（権限の境界）

| サービス | 用途 | 範囲 |
|---|---|---|
| ACM | 独自ドメイン用の SSL 証明書（CloudFront 用のため us-east-1） | us-east-1 のみ |
| API Gateway（HTTP API） | お問い合わせフォームの受付 | 東京リージョンのみ |
| Lambda | メール送信処理 | `scd-hp-*` の関数のみ |
| IAM | Lambda 実行用ロールの作成 | `scd-hp-*` のロールのみ、権限の境界の付与を必須にしている |
| SES | ドメイン認証、メール送信 | 東京リージョンのみ |
| SSM パラメータストア | スパム対策キーなどの機密値の保管 | `/scd-hp/*` のみ |
| S3 | CloudFront のアクセスログ保管 | `scd-hp-logs-*` のみ |
| CloudWatch / Logs | アラーム、ログの保管と閲覧 | `scd-hp-*` のみ |
| SNS | アラームと料金アラートの通知 | `scd-hp-*` のみ |
| Budgets | 料金アラート | `scd-hp-*` のみ |

### 権限の境界について

Lambda を動かすには IAM ロールを作る権限が必要ですが、そのままだと「強い権限のロールを作って Lambda に渡す」ことで、許可セットの権限を超えた操作ができてしまいます。
これを防ぐため、ロールを作るときは権限の境界 `scd-hp-workload-boundary` を付けることを必須にしています。
この境界により、作ったロールでできることは、ログの書き込み、SES でのメール送信、`/scd-hp/*` のパラメータの読み取りの3つに限られます。

境界のポリシーは、許可セットの権限では作成・変更できないようにしてあります。お手数ですが、管理者の方で一度だけ作成をお願いします。

1. scd-corporate-hp アカウントの IAM で「ポリシーの作成」を選び、[02-workload-permissions-boundary.json](02-workload-permissions-boundary.json) の内容を貼り付ける
2. ポリシー名を `scd-hp-workload-boundary` にして作成する

### リージョンの制限

誤操作に備えて、東京（ap-northeast-1）と us-east-1 以外のリージョンでの操作を拒否する文を入れています（IAM・CloudFront などのグローバルサービスは対象外）。

### 文字数について

依頼2のポリシーは空白を除いて約 6,900 文字です。カスタマー管理ポリシーとして作成する場合は上限（6,144 文字）を超えるため、2つに分けて作成をお願いします。分け方の案はこちらで用意します。

## 確認させてください

1. 付与済みの CloudFront 権限に、次の操作は含まれていますか。HP の配信設定で使います。
   - CloudFront Functions（`/about/` を `/about/index.html` に補完する処理）の作成・公開
   - レスポンスヘッダーポリシー（HSTS などのセキュリティヘッダー）の作成
   - キャッシュの削除（`CreateInvalidation`）。HP 更新のたびに使います
2. アカウント全体の「S3 パブリックアクセスのブロック」を有効にしていただけますか。どのバケットも誤って公開されないための保険です。HP は CloudFront（OAC）経由で配信するため、有効にしても影響はありません。
