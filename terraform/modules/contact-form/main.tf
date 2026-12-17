locals {
  function_name = "${var.name_prefix}-contact-form"

  # 送り先のアドレスを重複なく並べたもの（SES に個別に登録する場合に使う）
  recipient_addresses = distinct(flatten(values(var.mail_to)))
}

# ------------------------------------------------------------
# CloudFront 経由であることを示す秘密の値
# CloudFront が転送時にヘッダー X-Origin-Verify として付け、Lambda が確認する
# ------------------------------------------------------------
resource "random_password" "origin_verify" {
  length  = 48
  special = false
}

# ------------------------------------------------------------
# Lambda
# ------------------------------------------------------------
data "archive_file" "lambda" {
  type        = "zip"
  output_path = "${path.root}/.build/${local.function_name}.zip"

  # 直下の *.mjs だけを入れる（test/ や package.json は入れない）
  dynamic "source" {
    for_each = fileset(var.lambda_source_dir, "*.mjs")
    content {
      content  = file("${var.lambda_source_dir}/${source.value}")
      filename = source.value
    }
  }
}

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.function_name}"
  retention_in_days = var.log_retention_days
}

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name                 = local.function_name
  assume_role_policy   = data.aws_iam_policy_document.lambda_assume.json
  permissions_boundary = var.permissions_boundary_arn
}

data "aws_iam_policy_document" "lambda" {
  statement {
    sid       = "WriteOwnLogs"
    actions   = ["logs:CreateLogStream", "logs:PutLogEvents"]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  # 決めた送信元アドレスからだけ送れる
  statement {
    sid       = "SendMailFromConfiguredAddress"
    actions   = ["ses:SendEmail", "ses:SendRawEmail"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "ses:FromAddress"
      values   = [var.mail_from]
    }
  }
}

resource "aws_iam_role_policy" "lambda" {
  name   = "contact-form"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda.json
}

resource "aws_lambda_function" "this" {
  function_name    = local.function_name
  description      = "HP のお問い合わせフォームの内容をメールで送る"
  role             = aws_iam_role.lambda.arn
  runtime          = "nodejs22.x"
  architectures    = ["arm64"]
  handler          = "index.handler"
  memory_size      = 128
  timeout          = var.lambda_timeout_seconds
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256

  environment {
    variables = {
      ORIGIN_VERIFY_VALUE = random_password.origin_verify.result
      MAIL_FROM           = var.mail_from
      MAIL_ROUTES         = jsonencode(var.mail_to)
      AUTO_REPLY_ENABLED  = tostring(var.auto_reply_enabled)
      SITE_NAME           = var.site_name
    }
  }

  # ロググループ（保存期間つき）を先に作る。Lambda が先に動くと、保存期間なしのロググループが自動で作られるため
  depends_on = [aws_cloudwatch_log_group.lambda]

  lifecycle {
    precondition {
      condition     = endswith(lower(var.mail_from), "@${lower(var.ses_domain)}")
      error_message = "mail_from は ses_domain のドメインのアドレスにしてください。"
    }
  }
}

# ------------------------------------------------------------
# API Gateway（HTTP API）
# ------------------------------------------------------------
resource "aws_apigatewayv2_api" "this" {
  name          = local.function_name
  description   = "HP のお問い合わせフォームの受付（CloudFront の /api/* から転送される）"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.this.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.this.invoke_arn
  payload_format_version = "2.0"
  # Lambda のタイムアウトより長くし、打ち切りは Lambda 側の1か所で決める
  timeout_milliseconds = (var.lambda_timeout_seconds + 5) * 1000
}

resource "aws_apigatewayv2_route" "contact" {
  api_id    = aws_apigatewayv2_api.this.id
  route_key = "POST ${var.route_path}"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

# API のアクセスログ。どの段階で止まったか（API Gateway の応答と Lambda の応答）を後から調べるために使う。
# API の前に CloudFront があり、API Gateway から見える IP アドレスは CloudFront のものになるため、IP アドレスは記録しない。
# 名前は /aws/vendedlogs/ で始める（ログ配信のリソースポリシーの文字数の上限にかからないようにするための AWS の推奨）
resource "aws_cloudwatch_log_group" "api_access" {
  name              = "/aws/vendedlogs/${local.function_name}-api"
  retention_in_days = var.log_retention_days
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_rate_limit  = var.throttle_rate_limit
    throttling_burst_limit = var.throttle_burst_limit
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_access.arn
    format = jsonencode({
      requestId          = "$context.requestId"
      time               = "$context.requestTime"
      routeKey           = "$context.routeKey"
      status             = "$context.status"
      integrationStatus  = "$context.integrationStatus"
      integrationError   = "$context.integrationErrorMessage"
      responseLatency    = "$context.responseLatency"
      integrationLatency = "$context.integrationLatency"
    })
  }
}

resource "aws_lambda_permission" "apigateway" {
  statement_id  = "AllowInvokeFromApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.this.execution_arn}/*/POST${var.route_path}"
}

# ------------------------------------------------------------
# SES
# 送信元ドメインを登録する。DKIM 用の CNAME（出力 ses_dkim_records）を DNS に追加すると認証が完了する。
# MX やドメイン直下の SPF は変更しない（会社のメール環境に影響を与えないため）。
# ------------------------------------------------------------
resource "aws_sesv2_email_identity" "domain" {
  email_identity = var.ses_domain
}

# サンドボックス中に、受付アドレスを個別に登録する場合だけ作る。
# アドレスを for_each のキーにすると plan の表示にアドレスが出るため、件数（count）で作る
resource "aws_sesv2_email_identity" "recipient" {
  count          = var.ses_verify_recipient_addresses ? nonsensitive(length(local.recipient_addresses)) : 0
  email_identity = local.recipient_addresses[count.index]
}
