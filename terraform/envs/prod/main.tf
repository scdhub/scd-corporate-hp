data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.resource_prefix}-${var.environment}"

  # 例: scd-hp-web-123456789012（IAM 権限はこの名前で許可されている）
  site_bucket_name = "${var.resource_prefix}-web-${data.aws_caller_identity.current.account_id}"
}

module "static_site" {
  source = "../../modules/static-site"

  name_prefix         = local.name_prefix
  bucket_name         = local.site_bucket_name
  aliases             = var.site_aliases
  acm_certificate_arn = var.site_acm_certificate_arn
}
