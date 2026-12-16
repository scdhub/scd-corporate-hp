variable "project" {
  description = "プロジェクト識別子。Project タグに使う（英小文字・数字・ハイフン）"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,30}$", var.project))
    error_message = "project は英小文字・数字・ハイフンの 3〜30 文字で指定してください。"
  }
}

variable "resource_prefix" {
  description = "AWS リソース名の接頭辞。IAM 権限で許可された接頭辞と一致させる（例: scd-hp）"
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{2,20}$", var.resource_prefix))
    error_message = "resource_prefix は英小文字・数字・ハイフンの 2〜20 文字で指定してください。"
  }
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
  description = "tfstate バケットを置くリージョン"
  type        = string
  default     = "ap-northeast-1"
}

variable "noncurrent_version_retention_days" {
  description = "tfstate の旧バージョンを保持する日数"
  type        = number
  default     = 90
}
