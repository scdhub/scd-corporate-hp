data "aws_caller_identity" "current" {}

locals {
  name_prefix = "${var.resource_prefix}-${var.environment}"
  account_id  = data.aws_caller_identity.current.account_id

  # 例: scd-hp-web-123456789012（IAM 権限はこの名前で許可されている）
  site_bucket_name = "${var.resource_prefix}-web-${local.account_id}"

  # 独自ドメイン用の証明書（CloudFront で使うため us-east-1）。
  # ARN にはアカウント ID が入り、公開リポジトリには書けないため、tfvars には証明書の ID だけを書いてここで組み立てる
  site_acm_certificate_arn = var.site_acm_certificate_id == null ? null : "arn:aws:acm:us-east-1:${local.account_id}:certificate/${var.site_acm_certificate_id}"

  contact_form = var.contact_form_enabled ? module.contact_form[0] : null
}

module "static_site" {
  source = "../../modules/static-site"

  name_prefix         = local.name_prefix
  bucket_name         = local.site_bucket_name
  aliases             = var.site_aliases
  acm_certificate_arn = local.site_acm_certificate_arn

  # /api/* をお問い合わせフォームの API に転送する
  api_origin = var.contact_form_enabled ? {
    domain_name  = local.contact_form.api_domain_name
    path_pattern = "/api/*"
  } : null
  api_origin_verify_value = var.contact_form_enabled ? local.contact_form.origin_verify_value : null
}

module "contact_form" {
  source = "../../modules/contact-form"
  count  = var.contact_form_enabled ? 1 : 0

  name_prefix              = local.name_prefix
  lambda_source_dir        = "${path.root}/../../../lambda/contact-form"
  permissions_boundary_arn = "arn:aws:iam::${local.account_id}:policy/${var.workload_permissions_boundary_name}"

  route_path                     = "/api/contact"
  mail_from                      = var.contact_mail_from
  mail_to                        = var.contact_mail_to
  ses_domain                     = var.contact_ses_domain
  ses_verify_recipient_addresses = var.contact_ses_verify_recipient_addresses
  auto_reply_enabled             = var.contact_auto_reply_enabled
  site_name                      = var.contact_site_name
}

module "monitoring" {
  source = "../../modules/monitoring"
  count  = var.monitoring_enabled ? 1 : 0

  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }

  name_prefix        = local.name_prefix
  alert_emails       = var.alert_emails
  monthly_budget_usd = var.monthly_budget_usd

  cloudfront_distribution_id    = module.static_site.distribution_id
  cloudfront_distribution_arn   = module.static_site.distribution_arn
  log_bucket_name               = "${var.resource_prefix}-logs-${local.account_id}"
  cloudfront_log_retention_days = var.cloudfront_log_retention_days

  contact_form = var.contact_form_enabled ? {
    function_name  = local.contact_form.function_name
    log_group_name = local.contact_form.log_group_name
    api_id         = local.contact_form.api_id
    api_stage      = local.contact_form.api_stage
  } : null
  contact_requests_per_hour_threshold = var.contact_requests_per_hour_threshold
}
