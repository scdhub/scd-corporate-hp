# 本番環境 HP 配信基盤 apply 前の確認資料

- 対象: `terraform/envs/prod`（モジュール `terraform/modules/static-site`）
- plan の結果: **作成 5 件 / 変更 0 件 / 削除 0 件**（削除・置き換えなし）
- 作成済みで変更しないもの: S3 バケット `scd-hp-web-<アカウントID>`、パブリックアクセスのブロック、所有者の強制、暗号化、バージョニング、OAC
- 資料中のアカウント ID は `<アカウントID>` に置き換えています

## 確認点1: S3 の読み取り許可が今回の CloudFront ディストリビューションに限定されていること

### コード（terraform/modules/static-site/main.tf）

```hcl
data "aws_iam_policy_document" "site_bucket" {
  # この CloudFront ディストリビューションからの読み取りだけを許可する
  statement {
    sid       = "AllowCloudFrontOACRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.site.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.site.arn]
    }
  }

  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    resources = [
      aws_s3_bucket.site.arn,
      "${aws_s3_bucket.site.arn}/*",
    ]

    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

resource "aws_s3_bucket_policy" "site" {
  bucket = aws_s3_bucket.site.id
  policy = data.aws_iam_policy_document.site_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.site]
}
```

### 説明

- 許可は `AllowCloudFrontOACRead` の1文だけです。操作は `s3:GetObject`（ファイルの読み取り）のみで、一覧の取得・書き込み・削除は含みません。
- 許可する相手は CloudFront サービス（`cloudfront.amazonaws.com`）で、さらに条件 `AWS:SourceArn` が **このコードで作成するディストリビューション `aws_cloudfront_distribution.site` の ARN と完全一致（StringEquals）** する場合に限ります。値は1つだけで、ワイルドカードは使っていません。
- そのため、同じアカウント・他のアカウントにある別の CloudFront ディストリビューションからは読み取れません。利用者が S3 に直接アクセスした場合も、許可の文に当てはまらないため拒否されます（あわせてパブリックアクセスのブロックが有効です）。
- 2つ目の文は、HTTPS 以外の接続をすべて拒否するものです。

### plan での見え方と、apply 後の確認

plan では条件の値が `(known after apply)` と表示されます。ディストリビューションの ARN は作成後に決まるため、plan の時点では具体的な値を表示できません（下記 plan 全文の「AllowCloudFrontOACRead」の箇所）。

このため、apply 後に次の2つを取得し、条件の ARN が作成されたディストリビューションの ARN と一致することを確認して報告します。

```powershell
aws s3api get-bucket-policy --bucket scd-hp-web-<アカウントID> --profile scd-corporate-hp
aws cloudfront get-distribution --id <ディストリビューションID> --query "Distribution.ARN" --profile scd-corporate-hp
```

## 確認点2: 30日で削除されるのは HP ファイルの旧バージョンだけであること

### コード（terraform/modules/static-site/main.tf）

```hcl
resource "aws_s3_bucket_lifecycle_configuration" "site" {
  bucket = aws_s3_bucket.site.id

  rule {
    id     = "expire-noncurrent-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.site]
}
```

### 説明

- 対象のバケットは HP コンテンツ専用の `scd-hp-web-<アカウントID>` だけです。
- `filter {}` はバケット内の全オブジェクトを対象にする指定ですが、実行する操作は次の2つに限られます。
  - `noncurrent_version_expiration`（30日）: **最新ではなくなったバージョン（旧バージョン）だけ** を、旧バージョンになってから30日後に削除します。現在公開しているファイル（最新バージョン）は削除の対象になりません。
  - `abort_incomplete_multipart_upload`（7日）: 途中で中断した分割アップロードの断片を7日後に片付けます。完成したファイルには影響しません。
- 最新バージョンを期限切れにする `expiration`、別のストレージクラスへ移す `transition` は設定していません。
- 補足: HP からファイルを削除した場合、S3 上ではそのファイルが「旧バージョン」になるため、30日後に完全に削除されます（削除後30日以内であれば復元できます）。

## 前回のコミットからのコード変更

前回の apply で `cloudfront:ListCachePolicies` が拒否されたため、キャッシュポリシーを名前で検索するのをやめ、AWS マネージドポリシー「CachingOptimized」の固定 ID を直接指定しました。必要な権限が減る変更です。

```diff
--- a/terraform/modules/static-site/main.tf
+++ b/terraform/modules/static-site/main.tf
-data "aws_cloudfront_cache_policy" "caching_optimized" {
-  name = "Managed-CachingOptimized"
-}
-
@@ resource "aws_cloudfront_distribution" "site" {
-    cache_policy_id            = data.aws_cloudfront_cache_policy.caching_optimized.id
+    cache_policy_id            = var.cache_policy_id

--- a/terraform/modules/static-site/variables.tf
+++ b/terraform/modules/static-site/variables.tf
+variable "cache_policy_id" {
+  description = <<-EOT
+    既定のキャッシュ動作に使うキャッシュポリシーの ID。
+    既定値は AWS マネージドポリシー「CachingOptimized」の ID（全アカウント共通の固定値）。
+    名前で検索すると cloudfront:ListCachePolicies 権限が必要になるため、ID を直接指定している。
+    https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-managed-cache-policies.html
+  EOT
+  type        = string
+  default     = "658327ea-f89d-4fab-a63d-7e88639e58f6"
+}
```

## PR #1 のレビュー指摘への対応

| 指摘 | 対応 |
|---|---|
| 1. CloudFront の転送先をサイト内に限定する | `functions/viewer-request.js` で、リダイレクトする URI を「`/` で始まる空でないセグメントの並びで、各セグメントが英数字・`. _ ~ -`・`%XX` だけ」のときに限定。`//evil.example` や `/\evil.example` などは転送せず S3 にそのまま渡す（存在しないため 404 ページ）。`Location` はこれまでどおりホスト名を含まない `/about/` の形。 |
| 2. 仮ページ公開前に問い合わせフォームの送信を無効にする | `site/index.html` で「送信する」ボタンを `disabled` にし、送信完了画面へ進む処理を削除。入力画面の先頭と確認画面に「この仮サイトではお問い合わせを受け付けていません」の案内を表示。 |
| 3. 初回の配置手順から `--delete` を外す | `terraform/README.md` の `aws s3 sync` から `--delete` を削除し、理由（HP 用バケットの `s3:DeleteObject` 権限がない）を追記。 |

指摘1の変更で CloudFront Function のコードが変わったため、plan を取り直しました。結果は前回と同じく **作成 5 件 / 変更 0 件 / 削除 0 件** で、差分は CloudFront Function の `code` だけです。

リダイレクト判定は、手元の Node.js で次の入力を確認済みです（apply 後に CloudFront 上でも確認します）。

| リクエストの URI | 結果 |
|---|---|
| `/about` | 301 → `/about/` |
| `/company/outline` | 301 → `/company/outline/` |
| `/about/` | `/about/index.html` を取得 |
| `/style.css` | そのまま取得 |
| `//evil.example`、`//evil`、`/\evil`、`/a//evil`、`/https:` | 転送しない（そのまま S3 へ → 404） |

## plan 全文（terraform show tfplan）

```text
Terraform used the selected providers to generate the following execution
plan. Resource actions are indicated with the following symbols:
  + create
 <= read (data resources)

Terraform will perform the following actions:

  # module.static_site.data.aws_iam_policy_document.site_bucket will be read during apply
  # (config refers to values not yet known)
 <= data "aws_iam_policy_document" "site_bucket" {
      + id            = (known after apply)
      + json          = (known after apply)
      + minified_json = (known after apply)

      + statement {
          + actions   = [
              + "s3:GetObject",
            ]
          + effect    = "Allow"
          + resources = [
              + "arn:aws:s3:::scd-hp-web-<アカウントID>/*",
            ]
          + sid       = "AllowCloudFrontOACRead"

          + condition {
              + test     = "StringEquals"
              + values   = [
                  + (known after apply),
                ]
              + variable = "AWS:SourceArn"
            }

          + principals {
              + identifiers = [
                  + "cloudfront.amazonaws.com",
                ]
              + type        = "Service"
            }
        }
      + statement {
          + actions   = [
              + "s3:*",
            ]
          + effect    = "Deny"
          + resources = [
              + "arn:aws:s3:::scd-hp-web-<アカウントID>",
              + "arn:aws:s3:::scd-hp-web-<アカウントID>/*",
            ]
          + sid       = "DenyInsecureTransport"

          + condition {
              + test     = "Bool"
              + values   = [
                  + "false",
                ]
              + variable = "aws:SecureTransport"
            }

          + principals {
              + identifiers = [
                  + "*",
                ]
              + type        = "*"
            }
        }
    }

  # module.static_site.aws_cloudfront_distribution.site will be created
  + resource "aws_cloudfront_distribution" "site" {
      + arn                             = (known after apply)
      + caller_reference                = (known after apply)
      + comment                         = "scd-hp-prod corporate site"
      + continuous_deployment_policy_id = (known after apply)
      + default_root_object             = "index.html"
      + domain_name                     = (known after apply)
      + enabled                         = true
      + etag                            = (known after apply)
      + hosted_zone_id                  = (known after apply)
      + http_version                    = "http2and3"
      + id                              = (known after apply)
      + in_progress_validation_batches  = (known after apply)
      + is_ipv6_enabled                 = true
      + last_modified_time              = (known after apply)
      + logging_v1_enabled              = (known after apply)
      + price_class                     = "PriceClass_200"
      + retain_on_delete                = false
      + staging                         = false
      + status                          = (known after apply)
      + tags_all                        = {
          + "Environment" = "prod"
          + "ManagedBy"   = "Terraform"
          + "Project"     = "scd-corporate-hp"
        }
      + trusted_key_groups              = (known after apply)
      + trusted_signers                 = (known after apply)
      + wait_for_deployment             = true

      + custom_error_response {
          + error_caching_min_ttl = 60
          + error_code            = 403
          + response_code         = 404
          + response_page_path    = "/404.html"
        }
      + custom_error_response {
          + error_caching_min_ttl = 60
          + error_code            = 404
          + response_code         = 404
          + response_page_path    = "/404.html"
        }

      + default_cache_behavior {
          + allowed_methods            = [
              + "GET",
              + "HEAD",
            ]
          + cache_policy_id            = "658327ea-f89d-4fab-a63d-7e88639e58f6"
          + cached_methods             = [
              + "GET",
              + "HEAD",
            ]
          + compress                   = true
          + default_ttl                = (known after apply)
          + max_ttl                    = (known after apply)
          + min_ttl                    = 0
          + response_headers_policy_id = (known after apply)
          + target_origin_id           = "s3-site"
          + trusted_key_groups         = (known after apply)
          + trusted_signers            = (known after apply)
          + viewer_protocol_policy     = "redirect-to-https"

          + function_association {
              + event_type   = "viewer-request"
              + function_arn = (known after apply)
            }

          + grpc_config (known after apply)
        }

      + origin {
          + connection_attempts         = 3
          + connection_timeout          = 10
          + domain_name                 = "scd-hp-web-<アカウントID>.s3.ap-northeast-1.amazonaws.com"
          + origin_access_control_id    = "EBMKPP489TMG0"
          + origin_id                   = "s3-site"
          + response_completion_timeout = (known after apply)
            # (1 unchanged attribute hidden)
        }

      + restrictions {
          + geo_restriction {
              + locations        = (known after apply)
              + restriction_type = "none"
            }
        }

      + viewer_certificate {
          + cloudfront_default_certificate = true
          + minimum_protocol_version       = "TLSv1"
        }
    }

  # module.static_site.aws_cloudfront_function.viewer_request will be created
  + resource "aws_cloudfront_function" "viewer_request" {
      + arn             = (known after apply)
      + code            = <<-EOT
            // CloudFront Functions (cloudfront-js-2.0) / viewer-request
            // - /about/      → /about/index.html を S3 から取得する
            // - /about       → /about/ へ 301 リダイレクト（相対パスのリンクが壊れないようにする）
            // - /style.css 等の拡張子付きのパスはそのまま
            //
            // リダイレクトはサイト内のパスとして安全な形のときだけ行う。
            // 「//evil.example」や「/\evil.example」のような URI をそのまま Location に入れると、
            // ブラウザが外部ホストへの転送と解釈するおそれがあるため（オープンリダイレクト対策）。
            // 条件に合わない URI は転送せずにそのまま S3 へ渡す（存在しなければ 404 ページになる）。
            
            // 1 つ以上のセグメントからなり、各セグメントが空でなく、
            // URL の非予約文字（英数字 . _ ~ -）か %XX だけでできているパス。
            var SAFE_REDIRECT_PATH = /^(\/([A-Za-z0-9._~-]|%[0-9A-Fa-f]{2})+)+$/;
            
            function handler(event) {
              var request = event.request;
              var uri = request.uri;
            
              if (uri.endsWith('/')) {
                request.uri = uri + 'index.html';
                return request;
              }
            
              var lastSegment = uri.substring(uri.lastIndexOf('/') + 1);
              if (lastSegment.indexOf('.') === -1 && SAFE_REDIRECT_PATH.test(uri)) {
                return {
                  statusCode: 301,
                  statusDescription: 'Moved Permanently',
                  headers: {
                    location: { value: uri + '/' + buildQueryString(request.querystring) }
                  }
                };
              }
            
              return request;
            }
            
            function buildQueryString(querystring) {
              var parts = [];
              for (var key in querystring) {
                var entry = querystring[key];
                if (entry.multiValue) {
                  for (var i = 0; i < entry.multiValue.length; i++) {
                    parts.push(key + '=' + entry.multiValue[i].value);
                  }
                } else {
                  parts.push(entry.value === '' ? key : key + '=' + entry.value);
                }
              }
              return parts.length > 0 ? '?' + parts.join('&') : '';
            }
        EOT
      + comment         = "Directory index rewrite"
      + etag            = (known after apply)
      + id              = (known after apply)
      + live_stage_etag = (known after apply)
      + name            = "scd-hp-prod-viewer-request"
      + publish         = true
      + runtime         = "cloudfront-js-2.0"
      + status          = (known after apply)
      + tags_all        = {
          + "Environment" = "prod"
          + "ManagedBy"   = "Terraform"
          + "Project"     = "scd-corporate-hp"
        }
    }

  # module.static_site.aws_cloudfront_response_headers_policy.security will be created
  + resource "aws_cloudfront_response_headers_policy" "security" {
      + arn     = (known after apply)
      + comment = "Security headers for scd-hp-prod"
      + etag    = (known after apply)
      + id      = (known after apply)
      + name    = "scd-hp-prod-security-headers"

      + security_headers_config {
          + content_type_options {
              + override = true
            }
          + frame_options {
              + frame_option = "SAMEORIGIN"
              + override     = true
            }
          + referrer_policy {
              + override        = true
              + referrer_policy = "strict-origin-when-cross-origin"
            }
          + strict_transport_security {
              + access_control_max_age_sec = 31536000
              + include_subdomains         = false
              + override                   = true
              + preload                    = false
            }
        }
    }

  # module.static_site.aws_s3_bucket_lifecycle_configuration.site will be created
  + resource "aws_s3_bucket_lifecycle_configuration" "site" {
      + bucket                                 = "scd-hp-web-<アカウントID>"
      + expected_bucket_owner                  = (known after apply)
      + id                                     = (known after apply)
      + region                                 = "ap-northeast-1"
      + transition_default_minimum_object_size = "all_storage_classes_128K"

      + rule {
          + id     = "expire-noncurrent-versions"
          + status = "Enabled"
            # (1 unchanged attribute hidden)

          + abort_incomplete_multipart_upload {
              + days_after_initiation = 7
            }

          + filter {
                # (1 unchanged attribute hidden)
            }

          + noncurrent_version_expiration {
              + noncurrent_days = 30
            }
        }
    }

  # module.static_site.aws_s3_bucket_policy.site will be created
  + resource "aws_s3_bucket_policy" "site" {
      + bucket = "scd-hp-web-<アカウントID>"
      + id     = (known after apply)
      + policy = (known after apply)
      + region = "ap-northeast-1"
    }

Plan: 5 to add, 0 to change, 0 to destroy.

Changes to Outputs:
  + site_distribution_id = (known after apply)
  + site_url             = (known after apply)
```
