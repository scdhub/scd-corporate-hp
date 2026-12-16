output "state_bucket_name" {
  description = "各環境の backend.hcl の bucket に指定する値"
  value       = aws_s3_bucket.tfstate.bucket
}

output "aws_region" {
  description = "各環境の backend.hcl の region に指定する値"
  value       = var.aws_region
}
