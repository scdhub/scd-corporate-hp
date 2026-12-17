output "site_bucket_name" {
  description = "HP コンテンツのアップロード先 S3 バケット"
  value       = module.static_site.bucket_name
}

output "site_distribution_id" {
  description = "CloudFront ディストリビューション ID（更新後のキャッシュ削除に使う）"
  value       = module.static_site.distribution_id
}

output "site_url" {
  description = "HP の URL"
  value       = "https://${module.static_site.distribution_domain_name}/"
}

output "contact_function_name" {
  description = "お問い合わせフォームの Lambda 関数名"
  value       = var.contact_form_enabled ? module.contact_form[0].function_name : null
}

output "contact_log_group_name" {
  description = "お問い合わせフォームの Lambda のロググループ"
  value       = var.contact_form_enabled ? module.contact_form[0].log_group_name : null
}

output "log_bucket_name" {
  description = "CloudFront のアクセスログを保存する S3 バケット"
  value       = var.monitoring_enabled ? module.monitoring[0].log_bucket_name : null
}

output "alarm_names" {
  description = "作ったアラームの名前（動作確認で aws cloudwatch set-alarm-state に使う）"
  value       = var.monitoring_enabled ? module.monitoring[0].alarm_names : []
}

output "contact_ses_dkim_records" {
  description = "DNS に追加する DKIM 用の CNAME レコード（SES の送信元ドメインの認証用）"
  value       = var.contact_form_enabled ? module.contact_form[0].ses_dkim_records : []
}
