# AWS 構成図

最終更新: 2026-12-17

状況: HP の配信（S3・CloudFront）は構築済み。お問い合わせフォームと監視はコードがあり、未 apply。apply の後に確定版にします。

## 1. 全体図

```mermaid
flowchart LR
  user["閲覧者のブラウザ"]

  subgraph aws["AWS（HP リニューアル専用アカウント）"]
    subgraph global["グローバル / us-east-1"]
      cf["CloudFront<br/>HTTPS のみ・セキュリティヘッダー"]
      cff["CloudFront Function<br/>URL の補正"]
      cfalarm["CloudWatch アラーム<br/>5xx エラー率"]
      snsus["SNS<br/>scd-hp-prod-alerts"]
      logdel["ログ配信の設定<br/>（標準ログ v2）"]
      budget["AWS Budgets<br/>月 $10"]
    end

    subgraph tokyo["東京（ap-northeast-1）"]
      s3web[("S3 scd-hp-web-&lt;ID&gt;<br/>HP のファイル（非公開）")]
      apigw["API Gateway（HTTP API）<br/>POST /api/contact<br/>回数制限 1 件/秒"]
      lambda["Lambda<br/>入力チェック・メール作成"]
      ses["SES<br/>scd.co.jp（DKIM）"]
      cwlogs["CloudWatch Logs<br/>Lambda・API のログ（90 日）"]
      alarms["CloudWatch アラーム<br/>送信失敗・エラー・5xx・大量送信"]
      sns["SNS<br/>scd-hp-prod-alerts"]
      s3logs[("S3 scd-hp-logs-&lt;ID&gt;<br/>アクセスログ（1 年）")]
      s3state[("S3 scd-hp-tfstate-&lt;ID&gt;<br/>Terraform の状態")]
    end
  end

  mail["会社の受付アドレス<br/>（営業・採用・新卒）"]
  ops["通知先<br/>（担当者2名・暫定）"]

  user -- "HTTPS" --> cf
  cf --- cff
  cf -- "/api/* 以外（OAC）" --> s3web
  cf -- "/api/*（秘密のヘッダー付き）" --> apigw
  apigw --> lambda
  lambda --> ses
  ses --> mail
  lambda --> cwlogs
  apigw --> cwlogs
  cwlogs --> alarms
  alarms --> sns
  cf -.-> cfalarm
  cfalarm --> snsus
  cf -.-> logdel
  logdel --> s3logs
  sns --> ops
  snsus --> ops
  budget --> ops
```

（GitHub では図として表示されます。表示されない環境では [mermaid.live](https://mermaid.live/) に貼り付けると見られます。）

## 2. 通信の流れ

### 2.1 HP の表示

1. 閲覧者のブラウザが CloudFront に HTTPS でアクセスする（HTTP は HTTPS に転送する）。
2. CloudFront Function が URL を補正する（`/about` → `/about/` など。サイトの外への転送はしない）。
3. CloudFront が S3 からファイルを取り出して返す。S3 は OAC（Origin Access Control）で、この CloudFront からの読み取りだけを許可している。S3 のパブリックアクセスはすべてブロックしている。
4. 応答にはセキュリティヘッダー（HSTS、`X-Content-Type-Options`、`X-Frame-Options`、`Referrer-Policy`）を付ける。

### 2.2 お問い合わせの送信

1. ブラウザが `POST /api/contact` を送る（HP と同じドメインのため、CORS の設定は要らない）。
2. CloudFront が API Gateway に転送する。このとき、Terraform が生成した秘密の値をヘッダー `X-Origin-Verify` に付ける。
3. API Gateway が回数制限（1 秒に 1 件、瞬間的に 5 件まで）をかけて Lambda を呼ぶ。
4. Lambda が秘密のヘッダーを確かめ（CloudFront を通らない直接のアクセスは 403）、入力をチェックし、SES でメールを送る。送り先はお問い合わせの種類で決まる（ブラウザから送り先は受け取らない）。
5. 送れなかった場合は 502 を返す。自動ではやり直さない（届いていた場合に2通になるため）。

### 2.3 監視と通知

- 東京のアラーム（送信失敗、Lambda のエラー、API の 5xx、大量の送信）は東京の SNS から、CloudFront のアラーム（5xx エラー率）は us-east-1 の SNS から、通知先にメールで送る。
- 料金アラート（AWS Budgets）は、SNS を通さず通知先に直接メールで送る。
- CloudFront のアクセスログは、ログ配信の設定（us-east-1）から東京のログ用バケットに保存する。

## 3. リソース一覧

| 区分 | リソース | 名前 | リージョン | 状況 |
|---|---|---|---|---|
| 状態管理 | S3 バケット | `scd-hp-tfstate-<ID>` | 東京 | 構築済み |
| 配信 | S3 バケット | `scd-hp-web-<ID>` | 東京 | 構築済み |
| 配信 | CloudFront ディストリビューション | `scd-hp-prod-site`（Name タグ） | グローバル | 構築済み |
| 配信 | OAC | `scd-hp-prod-site-oac` | グローバル | 構築済み |
| 配信 | CloudFront Function | `scd-hp-prod-viewer-request` | グローバル | 構築済み |
| 配信 | レスポンスヘッダーポリシー | `scd-hp-prod-security-headers` | グローバル | 構築済み |
| お問い合わせ | API Gateway（HTTP API） | `scd-hp-prod-contact-form` | 東京 | 未 apply |
| お問い合わせ | Lambda 関数 | `scd-hp-prod-contact-form`（Node.js 22、arm64、128MB） | 東京 | 未 apply |
| お問い合わせ | IAM ロール | `scd-hp-prod-contact-form`（権限の境界 `scd-hp-workload-boundary`） | — | 未 apply |
| お問い合わせ | SES の送信元ドメイン | `scd.co.jp`（DKIM） | 東京 | 未 apply |
| お問い合わせ | SES の受付アドレスの登録 | 3 件 | 東京 | 未 apply |
| 監視 | CloudWatch Logs | Lambda のログ、API のアクセスログ（各 90 日） | 東京 | 未 apply |
| 監視 | S3 バケット | `scd-hp-logs-<ID>`（アクセスログ、1 年） | 東京 | 未 apply |
| 監視 | CloudWatch アラーム | 5 つ（`scd-hp-prod-...`） | 東京・us-east-1 | 未 apply |
| 監視 | SNS トピック | `scd-hp-prod-alerts`（2 つ） | 東京・us-east-1 | 未 apply |
| 監視 | AWS Budgets | `scd-hp-prod-monthly`（月 $10） | — | 未 apply |
| 証明書 | ACM 証明書 | `www.scd.co.jp` | us-east-1 | 未着手（ドメインの切り替え時） |

`<ID>` はアカウント ID です（公開リポジトリのため伏せています）。

## 4. 要件への対応

| 要件 | 対応 |
|---|---|
| S3 はパブリックアクセスをすべてブロックし、OAC を使って CloudFront 経由でのみ公開する | バケットのパブリックアクセスのブロック（4 項目すべて）、アカウント全体のブロック、OAC、バケットポリシーで CloudFront のこのディストリビューションだけに読み取りを許可 |
| HP へのアクセスは HTTPS に統一する | CloudFront で HTTP を HTTPS に転送。CloudFront から S3・API Gateway への通信も HTTPS。HSTS を付ける |
| IAM の権限は必要最小限にする | 作業用の権限は `scd-hp-` で始まるリソースに限定。Lambda のロールはログの書き込みと決めた送信元からの送信だけで、権限の境界も付ける |
| 認証情報や機密情報をソースコードに書かない | SSO で一時的な認証情報を使う。アカウント ID・受付アドレス・通知先は環境変数、backend の設定は Git 管理外のファイル、CloudFront の秘密のヘッダーは Terraform が生成 |
| 既存の AWS リソースや会社のメール環境に影響を与えない | HP 専用アカウントを使い、Terraform は指定したアカウント以外では実行を拒否する。SES は DKIM の CNAME の追加だけで、MX と SPF は変えない |
| セキュリティに配慮しつつランニングコストを抑える | サーバーを持たない構成。WAF・ダッシュボードなど費用に見合わない機能は使わない（[月額料金の概算](cost-estimate.md)） |
