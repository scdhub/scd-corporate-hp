output "api_domain_name" {
  description = "API Gateway のドメイン名（CloudFront の転送先に使う）"
  value       = replace(aws_apigatewayv2_api.this.api_endpoint, "https://", "")
}

output "route_path" {
  description = "受け付けるパス"
  value       = var.route_path
}

output "origin_verify_value" {
  description = "CloudFront が転送時に付けるヘッダー X-Origin-Verify の値"
  value       = random_password.origin_verify.result
  sensitive   = true
}

output "function_name" {
  description = "Lambda 関数の名前"
  value       = aws_lambda_function.this.function_name
}

output "log_group_name" {
  description = "Lambda のロググループ"
  value       = aws_cloudwatch_log_group.lambda.name
}

output "ses_dkim_records" {
  description = "DNS に追加する DKIM 用の CNAME レコード"
  value = [
    for token in aws_sesv2_email_identity.domain.dkim_signing_attributes[0].tokens : {
      name  = "${token}._domainkey.${var.ses_domain}"
      type  = "CNAME"
      value = "${token}.dkim.amazonses.com"
    }
  ]
}
