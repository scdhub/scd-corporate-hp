output "bucket_name" {
  description = "HP コンテンツを置く S3 バケット名"
  value       = aws_s3_bucket.site.bucket
}

output "bucket_arn" {
  description = "HP コンテンツを置く S3 バケットの ARN"
  value       = aws_s3_bucket.site.arn
}

output "distribution_id" {
  description = "CloudFront ディストリビューション ID（キャッシュ削除に使う）"
  value       = aws_cloudfront_distribution.site.id
}

output "distribution_arn" {
  description = "CloudFront ディストリビューションの ARN"
  value       = aws_cloudfront_distribution.site.arn
}

output "distribution_domain_name" {
  description = "CloudFront のドメイン名（xxxx.cloudfront.net）。独自ドメインの CNAME 先"
  value       = aws_cloudfront_distribution.site.domain_name
}
