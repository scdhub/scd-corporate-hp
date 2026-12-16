variable "name_prefix" {
  description = "CloudFront 関連リソース名の接頭辞（例: scd-hp-prod）"
  type        = string
}

variable "bucket_name" {
  description = "HP コンテンツを置く S3 バケット名（グローバルで一意。例: scd-hp-web-123456789012）"
  type        = string
}

variable "aliases" {
  description = "CloudFront に割り当てる独自ドメイン（例: [\"www.example.co.jp\"]）。空の場合は *.cloudfront.net で配信する"
  type        = list(string)
  default     = []
}

variable "acm_certificate_arn" {
  description = "独自ドメイン用 ACM 証明書の ARN（us-east-1 で発行したもの）。aliases を指定する場合は必須"
  type        = string
  default     = null
}

variable "price_class" {
  description = "CloudFront の価格クラス。日本のエッジを使うには PriceClass_200 以上が必要"
  type        = string
  default     = "PriceClass_200"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.price_class)
    error_message = "price_class は PriceClass_100 / PriceClass_200 / PriceClass_All のいずれかです。"
  }
}

variable "cache_policy_id" {
  description = <<-EOT
    既定のキャッシュ動作に使うキャッシュポリシーの ID。
    既定値は AWS マネージドポリシー「CachingOptimized」の ID（全アカウント共通の固定値）。
    名前で検索すると cloudfront:ListCachePolicies 権限が必要になるため、ID を直接指定している。
    https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-managed-cache-policies.html
  EOT
  type        = string
  default     = "658327ea-f89d-4fab-a63d-7e88639e58f6"
}

variable "default_root_object" {
  description = "ルート（/）へのアクセス時に返すオブジェクト"
  type        = string
  default     = "index.html"
}

variable "error_page_path" {
  description = "存在しないページへのアクセス時に返すページ（バケット内のパス）"
  type        = string
  default     = "/404.html"
}

variable "hsts_max_age_seconds" {
  description = "Strict-Transport-Security の max-age（秒）"
  type        = number
  default     = 31536000
}

variable "force_destroy_bucket" {
  description = "terraform destroy 時に中身が残っていてもバケットを削除するか（検証環境向け。本番は false）"
  type        = bool
  default     = false
}
