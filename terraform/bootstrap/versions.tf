terraform {
  # use_lockfile（S3 ネイティブのステートロック）に 1.10 以上が必要
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # bootstrap 自身のステートはローカルに置く。
  # 作成後に S3 へ移す手順は README.md を参照。
}

provider "aws" {
  region = var.aws_region

  # 指定したアカウント以外の認証情報では実行できないようにする（既存環境への誤適用防止）
  allowed_account_ids = [var.aws_account_id]

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "Terraform"
      Component = "bootstrap"
    }
  }
}
