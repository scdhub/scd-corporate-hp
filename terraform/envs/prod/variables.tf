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

variable "site_acm_certificate_id" {
  description = "独自ドメイン用 ACM 証明書（us-east-1）の ID。ARN の末尾の certificate/ の後ろの部分。site_aliases を指定する場合に必要。ARN は main.tf でアカウント ID と組み合わせて作る"
  type        = string
  default     = null

  validation {
    condition     = var.site_acm_certificate_id == null || can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.site_acm_certificate_id))
    error_message = "site_acm_certificate_id には ARN ではなく、末尾の証明書 ID（例: 01234567-89ab-cdef-0123-456789abcdef）を指定してください。"
  }
}

# ------------------------------------------------------------
# お問い合わせフォーム
# ------------------------------------------------------------
variable "contact_form_enabled" {
  description = "お問い合わせフォーム（API Gateway + Lambda + SES）を作るか"
  type        = bool
  default     = true
}

variable "contact_mail_from" {
  description = "お問い合わせメールの送信元アドレス（contact_ses_domain のドメインのアドレス）"
  type        = string
}

variable "contact_mail_to" {
  description = <<-EOT
    お問い合わせの種類ごとの受付アドレスの一覧（キーは modules/contact-form の mail_to を参照）。公開リポジトリに書かないため、環境変数で渡す。
    例（PowerShell）: [Environment]::SetEnvironmentVariable("TF_VAR_contact_mail_to", '{"default":["sales@example.co.jp"],"recruit":["jobs@example.co.jp"]}', "User")
  EOT
  type        = map(list(string))
  sensitive   = true
}

variable "contact_ses_domain" {
  description = "SES に登録する送信元のドメイン"
  type        = string
}

variable "contact_ses_verify_recipient_addresses" {
  description = "受付アドレスを SES に個別に登録するか（サンドボックス中で、送信元ドメインの認証が済んでいない場合に使う）"
  type        = bool
  default     = false
}

variable "contact_auto_reply_enabled" {
  description = "問い合わせた人に受付確認メールを送るか（SES の本番利用の申請が必要）"
  type        = bool
  default     = false
}

variable "contact_site_name" {
  description = "受付確認メールの件名・署名に使う名前"
  type        = string
}

# ------------------------------------------------------------
# ログ・監視・料金アラート
# ------------------------------------------------------------
variable "monitoring_enabled" {
  description = "ログ・監視・料金アラートを作るか"
  type        = bool
  default     = true
}

variable "alert_emails" {
  description = <<-EOT
    アラームと料金アラートの通知先のメールアドレス。公開リポジトリに書かないため、環境変数で渡す。
    【暫定】今は担当者2名の個人アドレス。メーリングリストができたら差し替える（docs/design/monitoring.md の 5章）。
    例（PowerShell）: [Environment]::SetEnvironmentVariable("TF_VAR_alert_emails", '["ops@example.co.jp"]', "User")
  EOT
  type        = list(string)
  sensitive   = true
  default     = []
}

variable "monthly_budget_usd" {
  description = "料金アラートの月額の予算（米ドル）"
  type        = number
}

variable "cloudfront_log_retention_days" {
  description = "CloudFront のアクセスログの保存期間（日）"
  type        = number
}

variable "contact_requests_per_hour_threshold" {
  description = "お問い合わせの API へのリクエストが、1時間にこの件数以上になったら通知する"
  type        = number
}

variable "workload_permissions_boundary_name" {
  description = "Lambda 実行用ロールに付ける権限の境界ポリシーの名前（管理者が作成したもの）"
  type        = string
  default     = "scd-hp-workload-boundary"
}
