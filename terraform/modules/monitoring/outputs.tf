output "log_bucket_name" {
  description = "CloudFront のアクセスログを保存する S3 バケット"
  value       = aws_s3_bucket.logs.bucket
}

output "alert_topic_arns" {
  description = "通知用の SNS トピック（東京と us-east-1）"
  value = {
    ap_northeast_1 = aws_sns_topic.alerts.arn
    us_east_1      = aws_sns_topic.alerts_us_east_1.arn
  }
}

output "alarm_names" {
  description = "作ったアラームの名前（動作確認で set-alarm-state に使う）"
  value = compact([
    one(aws_cloudwatch_metric_alarm.contact_send_failed[*].alarm_name),
    one(aws_cloudwatch_metric_alarm.contact_lambda_errors[*].alarm_name),
    one(aws_cloudwatch_metric_alarm.contact_api_5xx[*].alarm_name),
    one(aws_cloudwatch_metric_alarm.contact_too_many[*].alarm_name),
    aws_cloudwatch_metric_alarm.cloudfront_5xx.alarm_name,
  ])
}
