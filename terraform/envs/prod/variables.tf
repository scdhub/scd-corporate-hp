variable "project" {
  description = "プロジェクト識別子。Project タグに使う（英小文字・数字・ハイフン）"
  type        = string
}

variable "resource_prefix" {
  description = "AWS リソース名の接頭辞。IAM 権限で許可された接頭辞と一致させる（例: scd-hp）"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{2,20}$", var.resource_prefix))
    error_message = "resource_prefix は英小文字・数字・ハイフンの 2〜20 文字で指定してください。"
  }
}

variable "environment" {
  description = "環境名（prod / stg など）"
  type        = string
}

variable "aws_account_id" {
  description = "適用先の AWS アカウント ID（12 桁）。これ以外のアカウントでは実行を拒否する。環境変数 TF_VAR_aws_account_id で渡す"
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "環境変数 TF_VAR_aws_account_id に適用先の 12 桁のアカウント ID を設定してください。"
  }
}

variable "aws_region" {
  description = "主リージョン"
  type        = string
  default     = "ap-northeast-1"
}

variable "site_aliases" {
  description = "HP の独自ドメイン。空なら *.cloudfront.net で配信する"
  type        = list(string)
  default     = []
}

variable "site_acm_certificate_arn" {
  description = "独自ドメイン用 ACM 証明書の ARN（us-east-1）。site_aliases を指定する場合に必要"
  type        = string
  default     = null
}
