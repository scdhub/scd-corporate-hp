terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # CloudFront 経由であることを示す秘密の値を作る
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    # Lambda のコードを zip にまとめる
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.7"
    }
  }
}
