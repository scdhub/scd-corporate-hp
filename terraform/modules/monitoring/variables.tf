variable "name_prefix" {
  description = "リソース名の接頭辞（例: scd-hp-prod）"
  type        = string
}

variable "alert_emails" {
  description = "アラームと料金アラートの通知先のメールアドレス。公開リポジトリに書かないこと（環境変数 TF_VAR_alert_emails などで渡す）"
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.alert_emails) > 0 && alltrue([for a in var.alert_emails : can(regex("^[^@\\s]+@[^@\\s]+$", a))])
    error_message = "通知先のメールアドレスを1つ以上指定してください。"
  }
}

# ------------------------------------------------------------
# 料金アラート
# ------------------------------------------------------------
variable "monthly_budget_usd" {
  description = "料金アラートの月額の予算（米ドル）。アカウント全体の料金が対象"
  type        = number

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd は 0 より大きい値にしてください。"
  }
}

# ------------------------------------------------------------
# CloudFront（アクセスログとアラーム）
# ------------------------------------------------------------
variable "cloudfront_distribution_id" {
  description = "監視する CloudFront ディストリビューションの ID"
  type        = string
}

variable "cloudfront_distribution_arn" {
  description = "アクセスログを取る CloudFront ディストリビューションの ARN"
  type        = string
}

variable "log_bucket_name" {
  description = "CloudFront のアクセスログを保存する S3 バケットの名前"
  type        = string
}

variable "cloudfront_log_retention_days" {
  description = "CloudFront のアクセスログの保存期間（日）"
  type        = number
  default     = 365
}

variable "cloudfront_5xx_rate_threshold" {
  description = "CloudFront の 5xx エラー率のしきい値（%）"
  type        = number
  default     = 5
}

variable "cloudfront_min_requests" {
  description = "CloudFront のエラー率を判定する最低のリクエスト数（5分あたり）。アクセスが少ないと1件の失敗で率が大きく振れるため"
  type        = number
  default     = 20
}

# ------------------------------------------------------------
# お問い合わせフォーム（作っていない場合は null）
# ------------------------------------------------------------
variable "contact_form" {
  description = "お問い合わせフォームの監視対象。作っていない環境では null"
  type = object({
    function_name  = string
    log_group_name = string
    api_id         = string
    api_stage      = string
  })
  default = null
}

variable "contact_requests_per_hour_threshold" {
  description = "お問い合わせの API へのリクエストが、1時間にこの件数以上になったら通知する（大量の送信への備え）"
  type        = number
  default     = 20
}
