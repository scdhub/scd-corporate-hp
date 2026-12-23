project     = "scd-corporate-hp"
environment = "prod"

# AWS リソース名の接頭辞（IAM 権限はこの接頭辞で絞られている）
resource_prefix = "scd-hp"

# aws_account_id はここに書かず、環境変数 TF_VAR_aws_account_id で渡す

aws_region = "ap-northeast-1"

# 独自ドメイン（2026-12-23 に切り替え）。ドメイン直下（scd.co.jp、scd.jp）は DNS の管理会社が対応していないため使わない
site_aliases = ["www.scd.co.jp", "www.scd.jp"]
# 証明書（us-east-1。scd.jp、www.scd.jp、scd.co.jp、www.scd.co.jp を含む）の ID。ARN は main.tf で組み立てる
site_acm_certificate_id = "9aa7c730-668c-4745-bd30-113443105c41"

# お問い合わせフォーム
# 受付アドレス（contact_mail_to）はここに書かず、環境変数 TF_VAR_contact_mail_to で渡す
contact_ses_domain = "scd.co.jp"
contact_mail_from  = "noreply@scd.co.jp" # 仮（未決事項 4）
contact_site_name  = "株式会社システム創造開発"
# SES のサンドボックス中も会社宛ての通知を送れるよう、受付アドレスを SES に登録する（apply 後に各アドレスへ確認メールが届く）
contact_ses_verify_recipient_addresses = true
# contact_auto_reply_enabled = false     # 未決事項 2。true にする場合は SES の本番利用の申請が必要

# ログ・監視・料金アラート（docs/design/monitoring.md）
# 通知先（alert_emails）はここに書かず、環境変数 TF_VAR_alert_emails で渡す
# 【暫定】通知先は担当者2名の個人アドレス（2026-12-17）。メーリングリストができたら、
#         環境変数をメーリングリストのアドレスに置き換えて apply する（docs/tasks.md の 4章）
monthly_budget_usd                  = 10  # 2026-12-17 決定
cloudfront_log_retention_days       = 365 # 1年。2026-12-17 決定
contact_requests_per_hour_threshold = 20  # 仮（普段の件数がわかったら見直す）
