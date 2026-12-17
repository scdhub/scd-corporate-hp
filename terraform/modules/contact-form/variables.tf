variable "name_prefix" {
  description = "リソース名の接頭辞（例: scd-hp-prod）。IAM 権限はこの接頭辞で絞られている"
  type        = string
}

variable "lambda_source_dir" {
  description = "Lambda のコード（*.mjs）があるディレクトリ。直下の *.mjs だけを zip に入れる（テストは入れない）"
  type        = string
}

variable "permissions_boundary_arn" {
  description = "Lambda 実行用ロールに付ける権限の境界ポリシーの ARN"
  type        = string
}

variable "route_path" {
  description = "受け付けるパス。CloudFront から転送されたパスがそのまま届くので、CloudFront 側のパス（/api/*）に含まれる形にする"
  type        = string
  default     = "/api/contact"

  validation {
    condition     = can(regex("^/[a-z0-9/_-]+$", var.route_path))
    error_message = "route_path は / で始まる英小文字・数字・記号（/ _ -）のパスにしてください。"
  }
}

variable "mail_from" {
  description = "送信元アドレス。ses_domain のドメインのアドレスにする"
  type        = string
}

variable "mail_to" {
  description = "お問い合わせの受付アドレス（複数可）。公開リポジトリに書かないこと（環境変数 TF_VAR_contact_mail_to などで渡す）"
  type        = list(string)
  sensitive   = true

  validation {
    condition     = length(var.mail_to) > 0
    error_message = "受付アドレスを1つ以上指定してください。"
  }
}

variable "ses_domain" {
  description = "SES に登録する送信元のドメイン。DKIM 用の CNAME を DNS に追加して認証する"
  type        = string
}

variable "ses_verify_recipient_addresses" {
  description = <<-EOT
    受付アドレスを SES に個別に登録するか。
    SES のサンドボックス中は、登録済みのアドレスにしか送れない。ses_domain の認証が済んでいれば、そのドメインのアドレスは登録済みとして扱われるので不要。
    true にすると、登録した各アドレスに AWS から確認メールが届き、リンクを開くと登録が完了する。
  EOT
  type        = bool
  default     = false
}

variable "auto_reply_enabled" {
  description = "問い合わせた人に受付確認メールを送るか。送る場合は SES の本番利用の申請が必要"
  type        = bool
  default     = false
}

variable "site_name" {
  description = "受付確認メールの件名・署名に使う名前"
  type        = string
}

variable "throttle_rate_limit" {
  description = "API の回数制限（1秒あたりの件数）"
  type        = number
  default     = 1
}

variable "throttle_burst_limit" {
  description = "API の回数制限（瞬間的に受け付ける件数）"
  type        = number
  default     = 5
}

variable "lambda_timeout_seconds" {
  description = "Lambda のタイムアウト（秒）。送信の打ち切りはここ1か所で決める（API Gateway の待ち時間はこれより長くしてある）"
  type        = number
  default     = 10

  validation {
    condition     = var.lambda_timeout_seconds >= 3 && var.lambda_timeout_seconds <= 25
    error_message = "lambda_timeout_seconds は 3〜25 秒にしてください（API Gateway の待ち時間の上限 30 秒より短くするため）。"
  }
}

variable "log_retention_days" {
  description = "Lambda のログの保存期間（日）"
  type        = number
  default     = 90
}
