# ------------------------------------------------------------
# アラーム（設計書 docs/design/monitoring.md の 4章）
# - アクセスがない時間はデータがないため「正常」として扱う（treat_missing_data = notBreaching）
# - 鳴ったときと、元に戻ったときの両方を通知する
# ------------------------------------------------------------
locals {
  contact_enabled = var.contact_form != null

  # 送信失敗の件数を数える独自のメトリクス
  contact_metric_namespace = "SCD-HP/ContactForm"
  send_failed_metric_name  = "SendFailed"
}

# ---------- お問い合わせフォーム（東京） ----------

# 1. 送信失敗: Lambda のログのうち、結果が send_failed のものを数える。
#    Lambda のログは受付番号・結果・種類だけを書く決まり（lambda/contact-form/handler.mjs）で、
#    send_failed という語は送信失敗のときにしか出ない。
#    ログの1行には Lambda が付ける日時などの前置きが付くため、JSON としてではなく語で探す。
resource "aws_cloudwatch_log_metric_filter" "contact_send_failed" {
  count          = local.contact_enabled ? 1 : 0
  name           = "${var.name_prefix}-contact-send-failed"
  log_group_name = var.contact_form.log_group_name
  pattern        = "\"send_failed\""

  metric_transformation {
    name          = local.send_failed_metric_name
    namespace     = local.contact_metric_namespace
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "contact_send_failed" {
  count             = local.contact_enabled ? 1 : 0
  alarm_name        = "${var.name_prefix}-contact-send-failed"
  alarm_description = "お問い合わせのメールを SES で送れなかった（問い合わせた人には「送信できませんでした」と表示されている）。Lambda のログ ${var.contact_form.log_group_name} で send_failed を探す"

  namespace           = local.contact_metric_namespace
  metric_name         = local.send_failed_metric_name
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]

  depends_on = [aws_cloudwatch_log_metric_filter.contact_send_failed]
}

# 2. Lambda のエラー: プログラムの想定外のエラーやタイムアウト
resource "aws_cloudwatch_metric_alarm" "contact_lambda_errors" {
  count             = local.contact_enabled ? 1 : 0
  alarm_name        = "${var.name_prefix}-contact-lambda-errors"
  alarm_description = "お問い合わせの Lambda で想定外のエラーかタイムアウトが起きた"

  namespace           = "AWS/Lambda"
  metric_name         = "Errors"
  dimensions          = { FunctionName = var.contact_form.function_name }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

# 3. API Gateway の 5xx: Lambda を呼べない（権限や設定の誤り）など、Lambda の外で起きた失敗
#    Lambda が自分で返した 502（送信失敗）も数えるかは AWS の資料で確かめられなかった。数える場合は 1 と同時に鳴る
resource "aws_cloudwatch_metric_alarm" "contact_api_5xx" {
  count             = local.contact_enabled ? 1 : 0
  alarm_name        = "${var.name_prefix}-contact-api-5xx"
  alarm_description = "お問い合わせの API が 5xx を返した"

  namespace   = "AWS/ApiGateway"
  metric_name = "5xx"
  dimensions = {
    ApiId = var.contact_form.api_id
    Stage = var.contact_form.api_stage
  }
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = 1
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

# 4. 大量の送信: API へのリクエスト数（入力の誤りやボット除けで弾いたものも含む）
resource "aws_cloudwatch_metric_alarm" "contact_too_many" {
  count             = local.contact_enabled ? 1 : 0
  alarm_name        = "${var.name_prefix}-contact-too-many"
  alarm_description = "お問い合わせの API へのリクエストが1時間に ${var.contact_requests_per_hour_threshold} 件以上あった（いたずらやボットの可能性）"

  namespace   = "AWS/ApiGateway"
  metric_name = "Count"
  dimensions = {
    ApiId = var.contact_form.api_id
    Stage = var.contact_form.api_stage
  }
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = var.contact_requests_per_hour_threshold
  treat_missing_data  = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]
  ok_actions    = [aws_sns_topic.alerts.arn]
}

# ---------- CloudFront（us-east-1） ----------

# 5. CloudFront の 5xx エラー率。リクエストが少ない時間は判定しない（0 として扱う）
resource "aws_cloudwatch_metric_alarm" "cloudfront_5xx" {
  provider          = aws.us_east_1
  alarm_name        = "${var.name_prefix}-cloudfront-5xx"
  alarm_description = "HP（CloudFront）の 5xx エラー率が 15 分続けて ${var.cloudfront_5xx_rate_threshold}% を超えた（5分あたり ${var.cloudfront_min_requests} リクエスト以上のときだけ判定）"

  comparison_operator = "GreaterThanThreshold"
  threshold           = var.cloudfront_5xx_rate_threshold
  evaluation_periods  = 3
  datapoints_to_alarm = 3
  treat_missing_data  = "notBreaching"

  metric_query {
    id          = "judged"
    label       = "5xx エラー率（リクエストが少ない時間は 0）"
    expression  = "IF(requests >= ${var.cloudfront_min_requests}, rate, 0)"
    return_data = true
  }

  metric_query {
    id = "rate"
    metric {
      namespace   = "AWS/CloudFront"
      metric_name = "5xxErrorRate"
      dimensions = {
        DistributionId = var.cloudfront_distribution_id
        Region         = "Global"
      }
      stat   = "Average"
      period = 300
    }
  }

  metric_query {
    id = "requests"
    metric {
      namespace   = "AWS/CloudFront"
      metric_name = "Requests"
      dimensions = {
        DistributionId = var.cloudfront_distribution_id
        Region         = "Global"
      }
      stat   = "Sum"
      period = 300
    }
  }

  alarm_actions = [aws_sns_topic.alerts_us_east_1.arn]
  ok_actions    = [aws_sns_topic.alerts_us_east_1.arn]
}
