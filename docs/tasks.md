# やることリスト

凡例: [x] 完了 / [ ] 未着手・作業中 / ⏳ 他の人の対応待ち

最終更新: 2026-12-17

## 0. 準備

- [x] Terraform の土台を作る（bootstrap / modules/static-site / envs/prod）
- [x] アカウント ID を環境変数 `TF_VAR_aws_account_id` で渡す形にする
- [x] HP 専用アカウントの SSO プロファイル `scd-corporate-hp` を作る
- [x] ここまでの作業をコミットする
- [x] リモートのリポジトリ（scdhub/scd-corporate-hp）は PUBLIC。Private にできる数に上限があるため、公開のまま進めることになった（2026-12-16）。アカウント ID・認証情報・社内資料（仕様書 docx）はコミットしない
- [ ] 上書きで消えた AWS CLI プロファイル `omnilogex-non-prod` を作り直す（他案件用）
- [x] システム全体の仕様書を作る（[docs/system-spec.md](system-spec.md)。成果物には含めない）（2026-12-17）
  - [x] 送り先の振り分け、OmniLogeX の削除、ログ・監視・料金アラートの実装を反映する（2026-12-17）
  - [ ] 内容を確認していただく

## 1. tfstate 用バケット

- [x] 上長に tfstate 用バケットの権限を依頼する（依頼1）
- [x] bootstrap を apply して `scd-hp-tfstate-<ID>` を作る
- [x] 上長にロックファイルの key を返信する
- [x] 上長がロックファイル（`*.tflock`）の削除権限を付与する（prod / bootstrap / stg の3つ）
- [ ] bootstrap の状態ファイルの置き場所を決める（PC のまま / S3 に移す）

## 2. HP 配信基盤（S3 + CloudFront + OAC）

- [x] `envs/prod/backend.hcl` を作り、`terraform init` する
- [x] ロックファイルの作成から削除までエラーなく完了することを確認する（上長に報告済みか要確認）
- [x] キャッシュポリシーを名前で探すのをやめ、ID を直接指定する（`cloudfront:ListCachePolicies` 権限が不要になる）
- [x] `terraform plan` を実行し、内容をレビューしていただく（11件作成）
- [x] `terraform apply` で HP 用バケット `scd-hp-web-<ID>` と CloudFront を作る（2026-12-16 完了）
  - [x] 1回目: 11件中6件を作成（バケット、パブリックアクセスのブロック、所有者の強制、暗号化、バージョニング、OAC）
  - [x] 上長が不足権限を追加する（[01b-web-hosting-additional-policy.json](iam/01b-web-hosting-additional-policy.json)。ライフサイクル、CloudFront Functions、レスポンスヘッダーポリシーで拒否された）
  - [x] 2回目の plan: 5件作成・変更0・削除0
  - [x] 上長がコード（PR #1）と plan の詳細を確認する（[確認資料](review/2026-12-16-prod-static-site-apply.md)）。確認点の2つは問題なし。指摘3件あり
  - [x] 指摘1: CloudFront Function のリダイレクトをサイト内のパスに限定する（オープンリダイレクト対策）。plan を取り直し、5件作成・変更0・削除0
  - [x] 指摘2: 仮の HP の問い合わせフォームの「送信する」を無効にし、受け付けていない旨を表示する
  - [x] 指摘3: 配置手順の `aws s3 sync` から `--delete` を外す（HP 用バケットの `s3:DeleteObject` 権限はない）
  - [x] 上長が指摘への対応を確認し、apply を承認する
  - [x] 2回目の apply: 5件中2件（ライフサイクル、レスポンスヘッダーポリシー）を作成。CloudFront Function は作成されたが、直後のタグ取得が `cloudfront:ListTagsForResource` の権限不足で失敗し、Terraform 上で作り直し扱い（tainted）になった
  - [x] 上長が `cloudfront:ListTagsForResource` 等の権限を追加する
  - [x] 3回目の apply: Function の作り直しが `cloudfront:DeleteFunction` の権限不足で拒否（AWS 側の変更なし）。AWS 上の Function が修正後のコードと一致していることを確認し、上長の了解を得て `terraform untaint` した
  - [x] 4回目の apply: ディストリビューションとバケットポリシーの2件を作成。全件作成済み
  - [x] バケットポリシーの SourceArn が作成したディストリビューションの ARN と一致することを確認した
  - [ ] 上長に apply 完了と SourceArn の確認結果を報告する
- [x] 仮ページをアップロードして動作確認する（URL は `terraform output site_url`）
  - [x] トップページが表示される（200、`text/html`）
  - [x] HTTP でアクセスすると HTTPS に転送される（301）
  - [x] 存在しないページで 404 ページが出る（404）
  - [x] S3 に直接アクセスすると拒否される（403）
  - [x] セキュリティヘッダー（HSTS、nosniff、SAMEORIGIN、Referrer-Policy）が付いている
  - [x] `/about?x=1` が `/about/?x=1` に転送され、`//evil.example`・`/\evil.example`・`/%5Cevil.example` は転送されない（404）
  - [x] 配信中のページで「送信する」が `disabled` になっていて、案内が表示される
  - [ ] ブラウザで見た目とページ切り替え（`#/recruit` 等）を確認する
- [ ] CloudFront の権限が足りなければ、上長に追加を依頼する
- [ ] ⏳ 上長が既存の CloudFront 権限の範囲を確認する
- [x] 上長がアカウント全体の S3 パブリックアクセスのブロックを有効にする（2026-12-17。有効化後も仮 URL で HP が表示されることを上長が確認済み）

## 3. お問い合わせフォーム（API Gateway + Lambda + SES）

- [x] 設計する（[docs/design/contact-form.md](design/contact-form.md)）。未決事項 1〜4 は変数にして、決まっていなくても作れるようにした
  - 入力項目は仮の HP のフォームに合わせる: 種類（6択。2026-12-17 に「新卒・第二新卒者採用」を追加し、OmniLogeX を削除）／会社名・団体名（任意、100文字）／お名前（50文字）／フリガナ（50文字）／電話（10〜11桁、ハイフン込み13文字）／メール（確認用あり、254文字）／内容（2,000文字）／同意。FAX は無し
- [ ] 仕様を決める（下の「未決事項」の 1〜4）
- [x] HP の「送信する」を API につなぐ（`site/index.html`）。API の応答を確認してから完了画面を出す。仮サイト用の案内は削除
  - [ ] **API の動作確認が済むまで、この版の HP は S3 にアップロードしない**（先に上げると送信が必ず失敗するため）
- [ ] HP 用バケットから不要なファイルを削除する方法を決める（`s3:DeleteObject` を依頼するか、手順で対応するか）。サイト更新手順とあわせて決める
- [x] Lambda のメール送信プログラムを作る（`lambda/contact-form`。入力チェック、CloudFront 経由の確認、ボット除け、メール本文）
- [x] 手元でテストする（`node --test`、40件すべて成功。2026-12-17 に文字数の上限、種類ごとの送り先の振り分け、OmniLogeX を受け付けないこと、新卒・第二新卒の応募のテストを追加）
- [x] Terraform モジュール `contact-form` を作り、static-site モジュールに `/api/*` の転送を追加する
- [x] 受付アドレスが決まる（未決事項 1。2026-12-17 回答あり。公開リポジトリのため、アドレスはここに書かない）
  - 種類によって送り先が変わる（既存サイトと同じ）。求人・採用 → 採用の受付、それ以外（開発・お見積り／製品・サービス／パートナー募集／その他）→ 営業の受付（2026-12-17 決定）
  - お問い合わせの種類から OmniLogeX を削除（2026-12-17 決定）。サーバー側（Lambda・Terraform）は対応済み。HP 側は担当者が直す（下の⏳）
  - 既存サイトの「採用 → 新卒」（新卒の受付宛て）に当たる入り口が、リニューアル版にはない（新卒の応募フォームが削除されている）。担当者に作成を依頼する（未決事項 15）
- [x] 種類ごとに送り先を変えられるようにする（設計書 2.6、Lambda・テスト、Terraform、仕様書。2026-12-17。未 apply）
- [x] 受付アドレスを環境変数 `TF_VAR_contact_mail_to` に設定する（2026-12-17。営業 = default、採用 = recruit、新卒 = graduate の3つ）
- [x] 受付アドレスを SES に登録する設定にする（`contact_ses_verify_recipient_addresses = true`）。本物のアドレスで plan: 14件作成・2件変更・0件削除。権限エラーなし。アドレスは plan の表示に出ない
- [ ] apply 後、3つの受付アドレスに届く AWS の確認メールのリンクを、それぞれの受信者に押してもらう
- [x] 担当者が HP のお問い合わせフォームに種類「新卒・第二新卒者採用」を加え、選んだときだけ学校名・学部・学科・卒業年月の欄を出す（PR #4。OmniLogeX の削除も含む。2026-12-17）
- [x] 担当者が HP のお問い合わせの種類から OmniLogeX を外す（PR #4。OmniLogeX は製品サイトに直接リンクする形に変更）。**サーバー側はもう OmniLogeX を受け付けないので、HP とサーバーは同時に公開する**
- [x] 新卒・第二新卒の種類を API に足す（入力チェック、メールの本文、送り先のキー `graduate`。2026-12-17。テスト 40件成功。設計書 8 章）
  - 卒業年月は、年月の部品がないブラウザ（Firefox など）向けに `2027年3月` などの手入力も受け付ける
- [ ] ⏳ HP の担当者に伝える: 学校名・学部・学科の 100 文字の上限を HP の入力チェックにも足す。API の apply 後に、新卒を選んだときの送信の止めを外す（設計書 8.2）
- [ ] ⏳ 上長がコード（PR #3）を確認する（2026-12-17 作成。plan・apply 前）
- [x] AWS に SSO で再ログインして plan する（2026-12-17。11件作成・2件変更・0件削除。権限エラーなし）
  - 変更の1件目: CloudFront に `/api/*` の転送先と転送のルールを追加
  - 変更の2件目: HP 用バケットのポリシー。ディストリビューションに変更があるため、ポリシーの文面が「apply 時に決まる」表示になるだけで、中身は変わらない（ディストリビューションの ARN は変わらない）
  - 注意: シェルの `AWS_PROFILE` が別案件の消えたプロファイル（omnilogex-non-prod）を指していた。`$env:AWS_PROFILE = "scd-corporate-hp"` にしてから実行した
- [x] A〜D の付与後に plan を取り直す（2026-12-17。境界 `scd-hp-workload-boundary` を実行ロールに指定。11件作成・2件変更・0件削除。権限エラーなし。テスト 30件成功。受付アドレスは仮の値）
  - 境界の中身を確認: ログは `/aws/lambda/scd-hp-*`、SES の送信は東京リージョン。ロール側の送信元アドレスの条件と合わせて足りている
  - 上長がアカウント全体の S3 パブリックアクセスブロックを有効にした（HP の表示は確認済みとのこと）
- [ ] ⏳ 上長が plan の結果を確認する（2026-12-17 に PR #2 にコメントし、Teams でも連絡。本物の受付アドレスで 14件作成・2件変更・0件削除）
- [x] 上長に残りの権限をまとめて依頼する（[docs/iam/README.md](iam/README.md) の A〜D: 01b の未付与分、問い合わせフォーム、監視、権限の境界 `scd-hp-workload-boundary` の作成）
  - [x] A（01b の未付与分）、C（監視）、D（権限の境界）は対応済み（2026-12-17）
  - [x] 上長の質問に回答する（2026-12-17）。Lambda 実行ロールは `scd-hp-prod-contact-form`。自分の権限から SES で直接送る予定はないため、02a から `ses:SendEmail` を外した
  - [x] B（問い合わせフォーム）: Lambda 関数と実行ロールを `scd-hp-prod-contact-form` に限定し、SES の直接送信を外して付与済み（2026-12-17）。A は HP 用バケットのオブジェクトと Function `scd-hp-prod-viewer-request` の削除に限定、C の CloudFront のログ配信は HP 用ディストリビューションに限定
- [ ] `scd.co.jp` の DNS の管理者を確認する（未決事項 12。6.5 の「確認すること」）
- [ ] apply 後、DKIM 用の CNAME の追加を DNS の管理者に依頼する（6.5 の依頼1。MX と既存の SPF は変更しない）
- [ ] SES のサンドボックス（送信先が認証済みアドレスに限られる初期状態）のまま送れるか確認する。自動返信をする場合は本番利用を申請する
- [ ] plan → レビュー → apply
- [ ] フォームから送信して、メールが届くことを確認する

## 4. ログ・監視・料金アラート

- [x] 設計する（[docs/design/monitoring.md](design/monitoring.md)。ブランチ `feature/monitoring`。2026-12-17）。CloudTrail は要件にないため作らない（イベント履歴で直近 90 日は見られる）
- [x] 通知先とアラートのしきい値を決める（2026-12-17）。通知先は暫定で担当者2名（いずれメーリングリストに差し替える）。予算は月 $10、アクセスログの保存は1年。大量の送信の件数（1時間 20 件）は仮
- [x] Terraform モジュール `monitoring` を作る。contact-form モジュールに API のアクセスログを足す（2026-12-17。plan: 監視の分 20件作成。通知先は仮のアドレス）
- [ ] 不足している権限を上長に依頼する（設計書 11章: メトリクスフィルター、ログ配信のタグ、`cloudwatch:SetAlarmState`）
- [x] 通知先のアドレスを環境変数 `TF_VAR_alert_emails` に設定する（2026-12-17。**暫定**で担当者2名）
- [ ] **【暫定対策の解消】** 通知先をメーリングリストに差し替える（メーリングリストができたら、`TF_VAR_alert_emails` を置き換えて apply し、確認メールのリンクを押す）
- [ ] apply は、お問い合わせフォーム（PR #3）の apply の後、権限の追加を待ってから行う
- [ ] plan → レビュー → apply（apply 後、SNS の確認メールのリンクを通知先に押してもらう）
- [ ] アラームと通知を試しに発生させて、届くことを確認する

## 5. リニューアル版 HP の配置

- [x] 仮の HP（1ファイル版 index.html）と仕様書（SCD-HP-renewal-plan.docx）を受け取る（2026-12-16）
  - 全ページが1ファイル。ページの切り替えは `#/recruit` などのハッシュ。今の CloudFront Function のままで動く
  - 仕様書は、公開時にページごとのファイルに分けた版（index.html / recruit.html / contact.html / images/）をすすめている
  - 外部から読み込んでいるのは Google Fonts だけ
- [x] 受け取ったファイルを配置する（index.html → site/index.html、仕様書 → docs/SCD-HP-renewal-plan.docx。仕様書は公開リポジトリのためコミットしない）
- [x] 作成中の HP を cloudfront.net で公開してよいか決める → 仮の HP なので公開してよい（2026-12-16）
- [ ] 公開版を1ファイル版にするか、分割版にするか確認する
- [ ] 旧 URL から新 URL への転送の一覧を作る（案: /company/* → /#company、/service/* → /#services、/recruit/* → /#/recruit、/partner/* → /#join、/contact/* → /#/contact、/privacy/ → /#/privacy、/security/ → /#/security、/topics/* は未決事項 10 しだい）
- [ ] 転送を CloudFront Functions（または KeyValueStore）に組み込む
- [ ] HP を S3 にアップロードしてキャッシュを削除する手順を整える（手動のスクリプトか、CI での自動化か）
- [ ] 本番相当の内容で動作確認する

## 6. 既存ドメイン（www.scd.co.jp）への切り替え準備

- [x] DNS の切り替えの方針を確認する → 会社のドメイン（www.scd.co.jp）の向き先を、既存の HP から新しい HP（CloudFront）に切り替える（2026-12-17 確認）
- [ ] 切り替えの時期を確認する（以前は「今は考慮不要。時期が来たら確認する」とのことだった。ただし DNS の管理者は、DKIM の登録のために 3 章で先に確認する）
- [ ] ドメイン直下（scd.co.jp）の扱いを決める（未決事項 7）
- [ ] ACM 証明書（us-east-1）を申請し、検証用の CNAME の追加を DNS の管理者に依頼する（6.5 の依頼2）
- [ ] `site_aliases` と証明書の ARN を設定して apply する
- [ ] DNS の TTL を前もって短くしておく、など切り替え手順書を作る
- [ ] 切り戻しの手順を作る

## 6.5 DNS の管理者への確認と依頼

`scd.co.jp` の DNS は、別の管理者が管理している前提で進める（自分では変更できない）。
DNS の管理者に頼むことと、待たずに自分でできることを分ける。

### 確認すること（できるだけ早く。お問い合わせフォームの apply より前に）

- [ ] DNS の管理者は誰か、依頼の窓口、依頼してから反映されるまでの日数（未決事項 12）
- [ ] DNS をどこで管理しているか（Route 53 に移す予定はあるか）
- [ ] `www.scd.co.jp` の今のレコードの種類（A / CNAME）と TTL
- [ ] CAA レコード（証明書を発行してよい認証局の指定）があるか。ある場合は、Amazon の証明書の発行を許可するレコードの追加が必要
- [ ] ドメイン直下（`scd.co.jp`）を CloudFront に向けられるか（ALIAS / ANAME に対応しているか。未決事項 7 に関係）
- [ ] DMARC（`_dmarc.scd.co.jp`）が設定されているか（SES から送るメールが届くかに関係）

### 依頼する作業（時期の順）

| # | 作業 | 時期 | 値の出どころ |
|---|---|---|---|
| 1 | DKIM 用の CNAME を3つ追加する | お問い合わせフォームの apply の後 | `terraform output contact_ses_dkim_records` |
| 2 | 証明書の検証用の CNAME を追加する | ACM で証明書を申請した後 | ACM の画面か Terraform の出力 |
| 3 | `www.scd.co.jp` の TTL を短くする | 切り替えの数日前 | — |
| 4 | `www.scd.co.jp` の向き先を CloudFront に変える | 切り替え当日 | `terraform output`（ディストリビューションのドメイン名） |
| 5 | 問題があれば元に戻す（切り戻し） | 切り替え当日 | 切り替え前の値を控えておく |
| 6 | TTL を元に戻す | 切り替えが落ち着いた後 | — |

- MX と既存の SPF は、どの作業でも変更しない。

### 管理者を待たずにできること

- お問い合わせフォームの plan・apply（B の権限と PR #3 の確認が済めばできる。DNS は要らない）。ただし、メールを送れるのは DKIM の登録（依頼1）が済んでから
- ACM での証明書の申請（検証待ちの状態まで）
- 旧 URL からの転送、HP の更新手順、ログ・監視・料金アラート（4章・5章）
- 切り替え手順書と切り戻し手順書の作成
- 新しい HP の動作確認（`*.cloudfront.net` で行う）

## 7. ドキュメント（成果物）

成果物の一覧と置き場所は [docs/deliverables/README.md](deliverables/README.md)。

- [ ] Terraform のソースコード一式（このリポジトリ）
- [ ] お問い合わせメール送信プログラム一式（このリポジトリ）
- [ ] AWS 構成図（構築後の確定版）
  - [x] 下書きを作る（[deliverables/architecture.md](deliverables/architecture.md)）（2026-12-17）
  - [ ] お問い合わせフォームと監視の apply の後、実際の構成と見比べて確定する
- [ ] 環境構築手順書（Terraform の実行手順を含む）
  - [x] 下書きを作る（[deliverables/environment-setup.md](deliverables/environment-setup.md)）（2026-12-17）
  - [ ] お問い合わせフォームと監視の apply で手順どおりに進むか確かめる
- [ ] HP 更新手順書
  - [x] 手順書と更新用のスクリプトを作る（ブランチ feature/site-update-procedure の docs/site-update.md）（2026-12-17）
  - [ ] スクリプトで実際に更新して確かめる
- [ ] 動作確認結果
  - [x] 記録表を作り、静的サイトの確認結果を書く（[deliverables/test-results.md](deliverables/test-results.md)）（2026-12-17）
  - [ ] お問い合わせフォーム・監視・ドメインの確認結果を書く
- [x] AWS 月額料金の概算（[deliverables/cost-estimate.md](deliverables/cost-estimate.md)）（2026-12-17）
  - [ ] SES の Essentials プランに月額の固定料金がないことを確かめる

## 未決事項

| # | 内容 | 必要になる作業 |
|---|---|---|
| 1 | ~~お問い合わせの宛先アドレス~~ → 決定（2026-12-17。アドレスはリポジトリに書かない） | 3 |
| 2 | 問い合わせた人への自動返信メールは要るか（要る場合は SES の本番利用申請が必要） | 3 |
| 3 | スパム対策に Cloudflare Turnstile（無料）を使ってよいか | 3 |
| 4 | 送信元アドレス（例: `noreply@scd.co.jp`） | 3 |
| 5 | ~~アラームと料金アラートの通知先、料金アラートのしきい値~~ → 決定（2026-12-17。通知先は暫定で担当者2名、予算は月 $10。アドレスはリポジトリに書かない） | 4 |
| 6 | リニューアル版 HP の中身を誰が作るか、News & Topics を誰がどう更新するか。ページ構成と作り方（静的な複数ページ / 1ページ / SPA）。旧 URL からの転送と、CloudFront Function の処理内容がこれで決まる | 5, 7 |
| 7 | ドメイン直下（scd.co.jp）へのアクセスを www に転送するか | 6 |
| 8 | 検証環境（stg）を作るか、本番環境だけにするか | 2〜4 |
| 9 | bootstrap の状態ファイルを PC に置いたままにするか、S3 に移すか | 1 |
| 10 | お知らせの扱い。新 HP の NEWS は旧サイトの記事 URL（www.scd.co.jp/topics/...）を指しているため、www.scd.co.jp を新サイトに切り替えると 404 になる。お知らせを新サイトに載せるか、旧サイトを別のホスト名で残すか | 5, 6 |
| 11 | お問い合わせページの電話の受付時間（仮の HP では「要確認」） | 5 |
| 12 | `scd.co.jp` の DNS の管理者（DKIM 用 CNAME の追加と、www の切り替えを依頼する先）と、www.scd.co.jp を切り替える時期。管理者は、お問い合わせフォームの apply より前に確認する | 3, 6 |
| 13 | HP の更新を手動のスクリプトで行うか、CI で自動にするか | 5 |
| 14 | HP 用バケットから不要なファイルを削除する方法（`s3:DeleteObject` を依頼するか、手順で対応するか） | 3, 5 |
| 15 | ~~新卒の応募~~ → お問い合わせの種類「新卒・第二新卒者採用」で受け付ける（2026-12-17。HP は PR #4、API は PR #3。設計書 8 章） | 3, 5 |
