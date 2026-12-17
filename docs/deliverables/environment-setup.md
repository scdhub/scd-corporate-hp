# 環境構築手順書

最終更新: 2026-12-17

HP リニューアル専用の AWS アカウントに、HP の配信・お問い合わせフォーム・監視の環境を Terraform で構築する手順です。
同じ環境を作り直す場合や、別の環境（検証環境など）を作る場合にも使います。

> 状況: 1〜5 章は実施済み（HP の配信）。6 章以降のお問い合わせフォームと監視の部分は、apply を実施して確かめてから確定します。

## 1. 全体の流れ

| # | 作業 | 回数 | 誰が |
|---|---|---|---|
| 1 | 作業用の権限を用意する | 初回のみ | 管理者 |
| 2 | PC を準備する（ツール、SSO、環境変数） | PC ごとに初回のみ | 作業者 |
| 3 | 状態ファイル用のバケットを作る（bootstrap） | アカウントごとに初回のみ | 作業者 |
| 4 | 環境を作る（plan → レビュー → apply） | 変更のたび | 作業者・レビュー担当 |
| 5 | HP のファイルを配置する | 更新のたび | 作業者 |
| 6 | apply の後の作業（DNS、確認メール） | 初回のみ | 作業者・DNS の管理者・受信者 |
| 7 | 動作を確認する | 変更のたび | 作業者 |

## 2. 作業用の権限（管理者）

作業者は、IAM Identity Center（SSO）の許可セット `SCD-HP-TerraformDeveloper` で作業します。この許可セットは、名前が `scd-hp-` で始まるリソースだけを操作できるように絞っています。

| 内容 | ポリシー（依頼した案） |
|---|---|
| 状態ファイル用バケット | [01-tfstate-policy.json](../iam/01-tfstate-policy.json) |
| HP の配信（S3・CloudFront） | [01b](../iam/01b-web-hosting-additional-policy.json)、[01c](../iam/01c-web-hosting-missing-policy.json) |
| お問い合わせフォーム | [02a-contact-form-policy.json](../iam/02a-contact-form-policy.json) |
| 監視 | [02b-monitoring-policy.json](../iam/02b-monitoring-policy.json) |
| Lambda 用ロールの権限の境界（IAM ポリシー `scd-hp-workload-boundary`） | [02-workload-permissions-boundary.json](../iam/02-workload-permissions-boundary.json)。許可セットの権限では作れないため、管理者が一度だけ作る |

- 実際には、管理者がこの案から対象を絞って付与しています。違いは [docs/iam/README.md](../iam/README.md) の「実際に付与された内容」を参照してください。
- 次の権限は、まだ付与されていません（2026-12-17 時点）。監視の apply と、HP の古い版の取り出しの前に依頼します。
  - `logs:PutMetricFilter`、`logs:DeleteMetricFilter`、`logs:DescribeMetricFilters`
  - ログ配信の設定へのタグ付け（`logs:TagResource` など）
  - `cloudwatch:SetAlarmState`（動作確認で使う）
  - `s3:ListBucketVersions`、`s3:GetObjectVersion`（HP の古い版の取り出し）
- アカウント全体の S3 パブリックアクセスのブロックを有効にしておきます（2026-12-17 に管理者が有効化済み）。

## 3. PC の準備（作業者・初回のみ）

### 3.1 ツール

| ツール | 版 | 確認 |
|---|---|---|
| Terraform | 1.10 以上（構築時は 1.15） | `terraform version` |
| AWS CLI | v2 | `aws --version` |
| Node.js | 22 以上（Lambda のテストを手元で流す場合） | `node --version` |
| Git | — | `git --version` |

### 3.2 SSO のプロファイル

```powershell
aws configure sso
```

- 聞かれた内容に、IAM Identity Center の開始 URL、リージョン、HP 専用アカウント、許可セット `SCD-HP-TerraformDeveloper` を答えます。
- 最後の Profile name は、必ず `scd-corporate-hp` と入力します（既定値が既存のプロファイル名になっていることがあり、そのまま Enter を押すと既存のプロファイルが上書きされます）。
- セッションが切れたら、ログインし直します。ブラウザを自動で開かせたくない場合は `--no-browser` を付け、表示された URL を使いたいブラウザで開きます。

```powershell
aws sso login --profile scd-corporate-hp
```

### 3.3 環境変数

公開リポジトリに書かない値は、ユーザー環境変数で渡します。登録したら VSCode やターミナルをすべて閉じて起動し直します。

| 環境変数 | 内容 | 例（実際の値に置き換える） |
|---|---|---|
| `TF_VAR_aws_account_id` | HP 専用アカウントの ID（12 桁の数字） | `123456789012` |
| `TF_VAR_contact_mail_to` | お問い合わせの種類ごとの受付アドレス（JSON）。`default` は必須。キーは `dev`・`product`・`graduate`・`recruit`・`partner`・`other` | `{"default":["sales@example.co.jp"],"recruit":["jobs@example.co.jp"],"graduate":["newgrad@example.co.jp"]}` |
| `TF_VAR_alert_emails` | アラームと料金アラートの通知先（JSON の配列）。今は暫定で担当者2名 | `["ops@example.co.jp"]` |

```powershell
[Environment]::SetEnvironmentVariable("TF_VAR_aws_account_id", "123456789012", "User")
[Environment]::SetEnvironmentVariable("TF_VAR_contact_mail_to", '{"default":["sales@example.co.jp"]}', "User")
[Environment]::SetEnvironmentVariable("TF_VAR_alert_emails", '["ops@example.co.jp"]', "User")
```

作業のたびに、プロファイルを指定してアカウントを確かめます。

```powershell
$env:AWS_PROFILE = "scd-corporate-hp"
aws sts get-caller-identity   # Account が TF_VAR_aws_account_id と一致すること
```

Terraform は、`TF_VAR_aws_account_id` 以外のアカウントの認証情報では実行を拒否します（既存の環境を誤って変えないため）。

## 4. 状態ファイル用のバケット（bootstrap・アカウントごとに初回のみ）

Terraform の状態ファイル（tfstate）を置く S3 バケット `scd-hp-tfstate-<ID>` を作ります。暗号化・バージョニング・HTTPS 限定・削除防止を設定します。

```powershell
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap plan -out=tfplan
terraform -chdir=terraform/bootstrap apply tfplan
terraform -chdir=terraform/bootstrap output -raw state_bucket_name   # 控えておく
```

bootstrap 自身の状態ファイルは、PC の `terraform/bootstrap/terraform.tfstate` に置かれます（Git 管理外。S3 に移すかは未決事項 9）。

## 5. 環境の構築（変更のたび）

### 5.1 初回のみ: backend の設定

```powershell
Copy-Item terraform/envs/prod/backend.hcl.example terraform/envs/prod/backend.hcl
# backend.hcl の bucket を、4 章で控えた state_bucket_name に書き換える（backend.hcl は Git 管理外）
terraform -chdir=terraform/envs/prod init "-backend-config=backend.hcl"
```

### 5.2 plan → レビュー → apply

```powershell
terraform -chdir=terraform/envs/prod plan -out=tfplan
```

- plan の結果（作成・変更・削除の件数と内容）を、レビュー担当（上長）に共有し、確認を受けます。
  - plan の全文にはアカウント ID が含まれます。公開の場所に貼るときは伏せます。
  - 受付アドレスと通知先は `(sensitive value)` と表示され、plan には出ません。
  - **削除（destroy）や作り直し（must be replaced）が含まれていたら、理由がわかるまで apply しません。**
- 確認を受けたら apply します。

```powershell
terraform -chdir=terraform/envs/prod apply tfplan
```

- 途中で権限エラー（`AccessDenied`）が出たら、そこで止まります。作られた分は状態ファイルに記録されているので、エラーの内容（操作と対象）を添えて管理者に権限の追加を依頼し、付与されたら plan からやり直します。

### 5.3 初回の apply の順番

| 順番 | 内容 | 前提 |
|---|---|---|
| 1 | HP の配信（S3・CloudFront） | 01・01b の権限 |
| 2 | お問い合わせフォーム | 02a の権限、権限の境界、`TF_VAR_contact_mail_to` |
| 3 | 監視 | 02b の権限と追加の権限、`TF_VAR_alert_emails` |

一度に apply することもできますが、権限が足りないと途中で止まるため、権限がそろったものから順に apply します。お問い合わせフォームだけ・監視だけを作らない場合は、`terraform.tfvars` で `contact_form_enabled = false`、`monitoring_enabled = false` にします。

## 6. HP のファイルの配置

[HP 更新手順書](../site-update.md) のとおり、スクリプトで配置します。

```powershell
.\scripts\deploy-site.ps1          # 確認だけ
.\scripts\deploy-site.ps1 -Apply   # 実行
```

お問い合わせフォームを API につないだ版の `index.html` は、7 章のお問い合わせの確認が済んでから配置します。

## 7. apply の後の作業（初回のみ）

### 7.1 DKIM の CNAME の登録（DNS の管理者）

SES が `scd.co.jp` からメールを送れるように、DKIM 用の CNAME を3つ、DNS に追加してもらいます。**これが済むまで、お問い合わせのメールは送れません。**

```powershell
terraform -chdir=terraform/envs/prod output contact_ses_dkim_records
```

- 出力された名前・種類（CNAME）・値を、DNS の管理者に渡します。
- MX とドメイン直下の SPF は変更しません（会社のメール環境に影響を与えないため）。
- 登録後、SES の画面で `scd.co.jp` の状態が「検証済み」になることを確かめます（反映まで数時間かかることがあります）。

### 7.2 確認メールのリンク

| 届く人 | 件名 | 押さないとどうなるか |
|---|---|---|
| 受付アドレスの受信者（営業・採用・新卒） | Amazon Web Services – Email Address Verification Request | SES のサンドボックス中は、そのアドレスにお問い合わせのメールが届かない |
| 通知先（東京と us-east-1 から1通ずつ） | AWS Notification - Subscription Confirmation | そのリージョンのアラームの通知が届かない |

料金アラート（AWS Budgets）は、確認なしで届きます。

### 7.3 SES の料金プランの確認

2026 年 7 月以降に SES を使い始めたアカウントは「Essentials」プランになります。apply の後、SES の画面か請求の画面で、プランと料金（月額の固定料金がないこと）を確かめます（[月額料金の概算](cost-estimate.md) の 4 章）。

## 8. 動作の確認

[動作確認結果](test-results.md) の項目を確認し、結果を記録します。

## 9. 環境を削除する場合

- `terraform -chdir=terraform/envs/prod destroy` で削除できますが、許可セットには削除の権限を一部しか付けていません。削除が必要になったら、管理者に相談します。
- S3 バケットは、中のファイルを消してからでないと削除できません。状態ファイル用のバケットは、誤って消さないように削除防止を付けています。
