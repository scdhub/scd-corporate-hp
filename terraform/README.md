# Terraform

HP リニューアル専用 AWS アカウント（東京リージョン）の環境を構築するコードです。

## 構成

```
terraform/
  bootstrap/          tfstate 保管用 S3 バケット（最初に 1 回だけ実行）
  modules/
    static-site/      S3 + CloudFront + OAC（HP の配信）
  envs/
    prod/             本番環境（modules を呼び出す）
```

- 環境ごとの値は各ディレクトリの `terraform.tfvars` に書く。認証情報とアカウント ID は書かない。
- アカウント ID は環境変数 `TF_VAR_aws_account_id` で渡す。そのアカウント以外の認証情報では、Terraform が実行を拒否する（既存環境への誤適用防止）。
- tfstate は S3 に保存し、`use_lockfile` で同時実行を防ぐ（DynamoDB は不要）。

## 前提

- Terraform 1.10 以上、AWS CLI v2
- HP リニューアル専用アカウントの AWS CLI プロファイル（以下 `scd-corporate-hp` とする）
  - IAM Identity Center（SSO）で作成する: `aws configure sso`
  - 最後の Profile name の質問は既定値が既存プロファイル名になっていることがあるため、必ず `scd-corporate-hp` と入力する（既定値のまま Enter すると既存プロファイルが上書きされる）
  - セッションが切れたら `aws sso login --profile scd-corporate-hp`
- 環境変数 `TF_VAR_aws_account_id`（専用アカウントの 12 桁の ID。数字のみ、ハイフンや括弧は付けない）

```powershell
# ユーザー環境変数として登録（初回のみ。登録後は VSCode をすべて閉じてから起動し直す）
# 下の 123456789012 は例。実際のアカウント ID に置き換える
[Environment]::SetEnvironmentVariable("TF_VAR_aws_account_id", "123456789012", "User")

$env:AWS_PROFILE = "scd-corporate-hp"

aws sts get-caller-identity   # 表示される Account が TF_VAR_aws_account_id と一致することを確認
```

## 1. bootstrap（初回のみ）

```powershell
terraform -chdir=terraform/bootstrap init
terraform -chdir=terraform/bootstrap plan -out=tfplan
terraform -chdir=terraform/bootstrap apply tfplan
```

出力の `state_bucket_name` を控える。

bootstrap 自身の tfstate は `terraform/bootstrap/terraform.tfstate` にローカル保存される（Git 管理外）。
作成したバケットへ移す場合は、`versions.tf` に `backend "s3" {}` を追加し、
`key = "bootstrap/terraform.tfstate"` の backend.hcl を用意して
`terraform init -migrate-state -backend-config=backend.hcl` を実行する。

## 2. 環境（prod）

1. `envs/prod/backend.hcl.example` を `backend.hcl` にコピーし、`bucket` を bootstrap の出力に合わせる（`backend.hcl` は Git 管理外）。
2. 実行する。

```powershell
terraform -chdir=terraform/envs/prod init -backend-config=backend.hcl
terraform -chdir=terraform/envs/prod plan -out=tfplan
# plan の内容をレビューしてから
terraform -chdir=terraform/envs/prod apply tfplan
```

## 3. 動作確認用ページの配置

```powershell
$bucket = terraform -chdir=terraform/envs/prod output -raw site_bucket_name
$distId = terraform -chdir=terraform/envs/prod output -raw site_distribution_id
aws s3 sync site/ "s3://$bucket/"
aws cloudfront create-invalidation --distribution-id $distId --paths "/*"
terraform -chdir=terraform/envs/prod output -raw site_url
```

`--delete` は付けない。`--delete` を付けると、`site/` に無いファイルを S3 から削除しようとするが、
現在の権限には HP 用バケットの `s3:DeleteObject` が含まれていないため `AccessDenied` になる場合がある。
不要になったファイルの削除方法は、サイト更新手順の作成時に権限とあわせて決める。
