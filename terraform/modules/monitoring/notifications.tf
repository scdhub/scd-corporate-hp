# ------------------------------------------------------------
# 通知（SNS）
# アラームと通知先の SNS は同じリージョンでなければならない。
# CloudFront のアラームは us-east-1 に作るため、トピックを東京と us-east-1 に1つずつ作る。
#
# 暗号化はしない。CloudWatch のアラームから暗号化したトピックに送るには専用の KMS キー（有料）が必要になるため。
# 通知の内容はアラームの名前と状態だけで、個人情報は含まない。
# ------------------------------------------------------------
locals {
  alert_topic_name = "${var.name_prefix}-alerts"

  # 通知先のアドレスを for_each のキーにすると plan の表示にアドレスが出るため、件数（count）で作る
  alert_email_count = nonsensitive(length(var.alert_emails))
}

resource "aws_sns_topic" "alerts" {
  name = local.alert_topic_name
}

resource "aws_sns_topic_subscription" "alerts_email" {
  count     = local.alert_email_count
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_emails[count.index]
}

resource "aws_sns_topic" "alerts_us_east_1" {
  provider = aws.us_east_1
  name     = local.alert_topic_name
}

resource "aws_sns_topic_subscription" "alerts_us_east_1_email" {
  provider  = aws.us_east_1
  count     = local.alert_email_count
  topic_arn = aws_sns_topic.alerts_us_east_1.arn
  protocol  = "email"
  endpoint  = var.alert_emails[count.index]
}
