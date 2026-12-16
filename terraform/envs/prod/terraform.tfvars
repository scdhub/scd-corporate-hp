project     = "scd-corporate-hp"
environment = "prod"

# AWS リソース名の接頭辞（IAM 権限はこの接頭辞で絞られている）
resource_prefix = "scd-hp"

# aws_account_id はここに書かず、環境変数 TF_VAR_aws_account_id で渡す

aws_region = "ap-northeast-1"

# 独自ドメインへの切り替え時に設定する（それまでは *.cloudfront.net で配信）
# site_aliases             = ["www.scd.co.jp"]
# site_acm_certificate_arn = "arn:aws:acm:us-east-1:<account-id>:certificate/<id>"
