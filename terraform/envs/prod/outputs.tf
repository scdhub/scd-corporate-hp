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
