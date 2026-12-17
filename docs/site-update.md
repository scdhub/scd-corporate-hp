# HP 更新手順書

HP（`site/` のファイル）を更新して公開する手順です。

## 1. 全体の流れ

```
site/ のファイルを直す → 手元で表示を確かめる → Git にコミットし、レビューを受ける
  → AWS にログイン → スクリプトで「確認だけ」 → スクリプトで「実行」 → ブラウザで確かめる
```

- HP のファイルは S3 のバケット `scd-hp-web-<アカウントID>` に置き、CloudFront から配信しています。S3 には CloudFront 経由でしかアクセスできません。
- アップロードとキャッシュの削除は、スクリプト `scripts/deploy-site.ps1` で行います。AWS の画面（コンソール）からの手作業でのアップロードはしません（ファイルの種類やキャッシュの設定が付かないため）。
- 公開するのは、レビューが済んで Git の `main` ブランチに入った内容です。

## 2. 準備（初回のみ）

| 必要なもの | 内容 |
|---|---|
| AWS CLI v2 | `aws --version` で確認 |
| Terraform | アップロード先を `terraform output` から読むために使う（[terraform/README.md](../terraform/README.md) の手順で `terraform init` 済みであること） |
| AWS CLI のプロファイル | HP リニューアル専用アカウントの SSO のプロファイル `scd-corporate-hp`（作り方は terraform/README.md の「前提」） |
| 環境変数 `TF_VAR_aws_account_id` | HP 専用アカウントの ID。スクリプトは、ログイン中のアカウントがこれと一致しないと実行を拒否します（既存の環境を誤って変えないため） |
| 権限 | 許可セット `SCD-HP-TerraformDeveloper` の HP 用バケットの読み書きと、CloudFront のキャッシュの削除（付与済み） |

Terraform を使わない人が更新する場合は、アップロード先をスクリプトの引数で渡せます（6章）。

## 3. 手順

### 3.1 ファイルを直す

- `site/` の中のファイルを直します。
- 手元で `site/index.html` をブラウザで開き、表示とページの切り替え（`#/recruit` など）を確かめます。
  - お問い合わせフォームの送信は、手元では動きません（送り先の `/api/contact` が CloudFront の上にしかないため）。
- 使えるファイルの種類（拡張子）は次のとおりです。これ以外のファイルがあると、スクリプトは止まります。
  - `html` `css` `js` `json` `xml` `txt` `svg` `png` `jpg` `jpeg` `gif` `webp` `avif` `ico` `pdf` `woff` `woff2`
  - 増やす場合は、スクリプトの `$Types` に拡張子とファイルの種類を足します。
- 次のファイルは、`site/` にあってもアップロードしません: `.` で始まるファイル、`Thumbs.db`、`desktop.ini`、`.DS_Store`、`*.bak`、`*.tmp`、`~` で終わるもの、Office の一時ファイル（`~$` を含むもの）。

### 3.2 レビューを受ける

- ブランチを切ってコミットし、プルリクエストを作ってレビューを受けます。
- `main` に入ったら、`main` を最新にしてから次へ進みます。

```powershell
git switch main
git pull
```

### 3.3 AWS にログインする

```powershell
aws sso login --profile scd-corporate-hp
```

### 3.4 確認だけ（何も変えない）

リポジトリの一番上のフォルダで実行します。

```powershell
.\scripts\deploy-site.ps1
```

アップロードされるファイル（`(dryrun) upload: ...`）を表示します。

更新していないファイルがアップロードの一覧に出ることがあります。Git でファイルを取り出し直すとファイルの日時が新しくなるためで、中身が同じなら問題ありません。

### 3.5 更新を反映する

```powershell
.\scripts\deploy-site.ps1 -Apply
```

スクリプトは次の順に行います。途中で失敗したら、その場で止まり、理由を表示します。

1. ログイン中のアカウントが HP 専用アカウントかを確かめる
2. ファイルの種類ごとに、種類（Content-Type）とキャッシュの期間（Cache-Control）を付けてアップロードする
3. CloudFront のキャッシュを削除し、完了を待つ（通常は数分）
4. HP の URL を開けるか確かめる

### 3.6 ブラウザで確かめる

- スクリプトの最後に表示される URL をブラウザで開き、変更が反映されていることを確かめます。
- 古い表示のままのときは、ブラウザの再読み込み（Ctrl + F5）をします。ブラウザは HTML を最長 5 分、それ以外のファイルを最長 1 時間覚えています。

### 3.7 S3 から不要なファイルを削除する場合

通常の更新では、S3 上の既存ファイルは削除されません。削除が必要なときは、公開するファイル一式が `site/` にそろっていることを確認します。

```powershell
.\scripts\deploy-site.ps1 -DeleteMissing
```

アップロード対象と、`site/` にないため S3 から削除されるファイル（`(dryrun) delete: ...`）を表示します。**削除一覧を確認し、意図したファイルだけが出ている場合**に実行します。

```powershell
.\scripts\deploy-site.ps1 -Apply -DeleteMissing
```

アップロード後に不要なファイルを削除し、CloudFront のキャッシュを削除します。S3 オブジェクトの削除には `s3:DeleteObject` 権限が必要です。

## 4. キャッシュの扱い

| ファイル | ブラウザが覚えている期間 | 理由 |
|---|---|---|
| HTML | 5 分（`max-age=300`） | 更新をすぐ反映させるため |
| それ以外（画像・CSS・JavaScript など） | 1 時間（`max-age=3600`） | ファイル名を変えずに差し替えたときも、最長 1 時間で反映されるようにするため |

- CloudFront のキャッシュは、更新のたびにスクリプトがすべて削除します（`/*`）。キャッシュの削除は月 1,000 件まで無料で、`/*` は 1 件と数えます。

## 5. 元に戻す

### 5.1 前の版に戻す（おすすめ）

Git で前の版の `site/` を取り出して、もう一度スクリプトを実行します。

```powershell
git log --oneline -- site/          # 戻したい版のコミットを探す
git switch -c revert-site main
git restore --source <コミット> -- site/
.\scripts\deploy-site.ps1           # 確認だけ
.\scripts\deploy-site.ps1 -Apply
```

戻す版にないファイルも S3 から取り除く場合は、3.7 の手順で削除対象を確認します。

戻した内容も、あとでコミットしてレビューを受け、`main` に入れます（`main` と公開中の内容をそろえておくため）。

### 5.2 消してしまったファイルを S3 から取り戻す

HP 用バケットはバージョニングを有効にしていて、上書き前・削除前のファイルを **30 日間**残しています。Git に残っていないファイルを取り戻すときに使います。

> **権限の追加が必要です（2026-12-17 時点）。** 古い版の一覧と取り出しに使う `s3:ListBucketVersions`（バケット）と `s3:GetObjectVersion`（`scd-hp-web-*/*`）は、今の許可セットにありません（試したところ `AccessDenied`）。追加されるまでは 5.1 の方法で戻してください。Git にある版なら 5.1 で戻せます。

```powershell
$bucket = terraform -chdir=terraform/envs/prod output -raw site_bucket_name
aws s3api list-object-versions --bucket $bucket --prefix "<ファイルのパス>"   # 戻したい版の VersionId を探す
aws s3api get-object --bucket $bucket --key "<ファイルのパス>" --version-id "<VersionId>" "<保存先>"
```

取り出したファイルを `site/` に戻し、3 章の手順で公開します。

## 6. Terraform を使わずに実行する

アップロード先などを引数で渡せば、`terraform init` をしていない PC でも実行できます。値は Terraform を使える人に `terraform output` で教えてもらいます。

```powershell
.\scripts\deploy-site.ps1 -BucketName <site_bucket_name> -DistributionId <site_distribution_id> -SiteUrl <site_url>
.\scripts\deploy-site.ps1 -BucketName <site_bucket_name> -DistributionId <site_distribution_id> -SiteUrl <site_url> -Apply
```

## 7. うまくいかないとき

| 表示 | 原因と対処 |
|---|---|
| `AWS にログインしていません` | `aws sso login --profile scd-corporate-hp` でログインし直す |
| `ログイン中のアカウントが HP 専用アカウントではありません` | プロファイルか、環境変数 `TF_VAR_aws_account_id` が違う。`aws sts get-caller-identity --profile scd-corporate-hp` で確かめる |
| `ファイルの種類がわからないファイルがあります` | 表示されたファイルが HP に要らなければ消す。要るならスクリプトの `$Types` に拡張子を足す |
| `terraform output ... を読めませんでした` | `terraform init` をする（terraform/README.md）か、6 章のように引数で渡す |
| `AccessDenied` | 権限が足りない。表示された操作と対象を添えて、許可セットの管理者に相談する |
| `キャッシュの削除の完了を確認できませんでした` | アップロードは済んでいる。表示されたコマンドで、しばらくしてから状態が `Completed` になったかを確かめる |

## 8. 注意

- お問い合わせフォームを API につないだ版の `index.html` は、お問い合わせの API の動作確認が済むまで公開しません（先に公開すると、送信が必ず失敗するため）。
- このリポジトリは公開されています。`site/` に社内資料や、公開してはいけない情報を置かないでください。
