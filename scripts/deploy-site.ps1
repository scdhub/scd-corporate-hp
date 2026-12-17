<#
.SYNOPSIS
  site/ の HP のファイルを S3 にアップロードし、CloudFront のキャッシュを削除する。

.DESCRIPTION
  既定はアップロード対象の確認だけを行う。
  -Apply でアップロードとキャッシュの削除を行う。S3 上のファイルを削除するには -Apply -DeleteMissing を指定する。
  -DeleteMissing だけを付けると、削除対象も表示する。

  手順の説明は docs/site-update.md を参照。

.EXAMPLE
  # 確認だけ（何も変えない）
  .\scripts\deploy-site.ps1

.EXAMPLE
  # ファイルを更新する
  .\scripts\deploy-site.ps1 -Apply

.EXAMPLE
  # 不要なファイルの削除対象を確認する
  .\scripts\deploy-site.ps1 -DeleteMissing
#>
[CmdletBinding()]
param(
  # 実際にアップロードと CloudFront のキャッシュの削除を行う。付けなければ確認だけ
  [switch]$Apply,

  # AWS CLI のプロファイル（SSO でログインしたもの）
  [string]$AwsProfile = 'scd-corporate-hp',

  # アップロードするフォルダ
  [string]$SiteDir = (Join-Path $PSScriptRoot '..\site'),

  # アップロード先のバケットと CloudFront のディストリビューション ID。
  # 省略すると terraform output から読む（terraform init 済みであること）
  [string]$BucketName,
  [string]$DistributionId,

  # 動作確認に使う HP の URL。省略すると terraform output から読む
  [string]$SiteUrl,

  # ローカルにない S3 オブジェクトを削除する。-Apply がなければ対象の表示だけ。
  [switch]$DeleteMissing
)

$ErrorActionPreference = 'Stop'

function Write-Step($text) { Write-Host "`n== $text" -ForegroundColor Cyan }
function Stop-Deploy($text) { Write-Host "`n中止: $text" -ForegroundColor Red; exit 1 }

# 拡張子ごとのファイルの種類（Content-Type）とキャッシュの期間。
# Windows の AWS CLI は PC の設定（レジストリ）から種類を推測するため、誤った種類になることがある。そのため明示する。
# HTML は更新をすぐ反映させたいので短くし、それ以外は1時間にする（ファイル名を変えずに差し替えた画像なども、最長1時間で反映される）
$Types = [ordered]@{
  'html'  = @{ ContentType = 'text/html; charset=utf-8';        CacheControl = 'max-age=300' }
  'css'   = @{ ContentType = 'text/css; charset=utf-8';         CacheControl = 'max-age=3600' }
  'js'    = @{ ContentType = 'text/javascript; charset=utf-8';  CacheControl = 'max-age=3600' }
  'json'  = @{ ContentType = 'application/json; charset=utf-8'; CacheControl = 'max-age=3600' }
  'xml'   = @{ ContentType = 'application/xml; charset=utf-8';  CacheControl = 'max-age=3600' }
  'txt'   = @{ ContentType = 'text/plain; charset=utf-8';       CacheControl = 'max-age=3600' }
  'svg'   = @{ ContentType = 'image/svg+xml';                   CacheControl = 'max-age=3600' }
  'png'   = @{ ContentType = 'image/png';                       CacheControl = 'max-age=3600' }
  'jpg'   = @{ ContentType = 'image/jpeg';                      CacheControl = 'max-age=3600' }
  'jpeg'  = @{ ContentType = 'image/jpeg';                      CacheControl = 'max-age=3600' }
  'gif'   = @{ ContentType = 'image/gif';                       CacheControl = 'max-age=3600' }
  'webp'  = @{ ContentType = 'image/webp';                      CacheControl = 'max-age=3600' }
  'avif'  = @{ ContentType = 'image/avif';                      CacheControl = 'max-age=3600' }
  'ico'   = @{ ContentType = 'image/x-icon';                    CacheControl = 'max-age=3600' }
  'pdf'   = @{ ContentType = 'application/pdf';                 CacheControl = 'max-age=3600' }
  'woff'  = @{ ContentType = 'font/woff';                       CacheControl = 'max-age=3600' }
  'woff2' = @{ ContentType = 'font/woff2';                      CacheControl = 'max-age=3600' }
}

# アップロードしないファイル（OS やエディターが作るもの、Office の一時ファイルなど）
$Excludes = @('*.DS_Store', '*Thumbs.db', '*desktop.ini', '*~', '*.bak', '*.tmp', '*~$*', '*/.*', '.*')

$env:AWS_PROFILE = $AwsProfile
# if の式で配列を返すと、要素1つの配列は文字列に変わってしまうため、代入で配列にする
$dryRunArgs = @()
if (-not $Apply) { $dryRunArgs = @('--dryrun') }
$terraformDir = Join-Path $PSScriptRoot '..\terraform\envs\prod'

# ------------------------------------------------------------
Write-Step 'アップロードするファイルを確認する'
if (-not (Test-Path $SiteDir -PathType Container)) { Stop-Deploy "フォルダ $SiteDir がありません" }
$SiteDir = (Resolve-Path $SiteDir).Path

$files = @(Get-ChildItem -Path $SiteDir -Recurse -File | Where-Object {
  $name = $_.Name
  -not ($Excludes | Where-Object { $name -like ($_ -replace '^\*/', '') })
})
if ($files.Count -eq 0) { Stop-Deploy "$SiteDir にファイルがありません" }

$unknown = $files | Where-Object { -not $Types.Contains($_.Extension.TrimStart('.').ToLower()) }
if ($unknown) {
  $list = ($unknown | ForEach-Object { '  ' + $_.FullName.Substring($SiteDir.Length + 1) }) -join "`n"
  Stop-Deploy "ファイルの種類がわからないファイルがあります。HP に要らないファイルなら消し、要るならこのスクリプトの `$Types に拡張子を足してください。`n$list"
}
Write-Host "$($files.Count) 個のファイル（$SiteDir）"

# ------------------------------------------------------------
Write-Step 'AWS のアカウントを確認する'
$expected = $env:TF_VAR_aws_account_id
if (-not $expected) { $expected = [Environment]::GetEnvironmentVariable('TF_VAR_aws_account_id', 'User') }
if (-not $expected) { Stop-Deploy '環境変数 TF_VAR_aws_account_id（HP 専用アカウントの ID）が設定されていません' }

$actual = aws sts get-caller-identity --query Account --output text
if ($LASTEXITCODE -ne 0) { Stop-Deploy "AWS にログインしていません。aws sso login --profile $AwsProfile を実行してください" }
if ($actual -ne $expected) { Stop-Deploy 'ログイン中のアカウントが HP 専用アカウントではありません（既存の環境を誤って変えないため中止します）' }
Write-Host 'HP 専用アカウントでログインしています'

# ------------------------------------------------------------
Write-Step 'アップロード先を確認する'
function Get-TerraformOutput($name) {
  # Windows PowerShell 5.1 では、外部コマンドのエラー出力を捨てるとエラー扱いになるため、ここだけ止まらないようにする
  $ErrorActionPreference = 'Continue'
  $value = terraform "-chdir=$terraformDir" output -raw $name 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $value) {
    Stop-Deploy "terraform output $name を読めませんでした。terraform init を済ませるか、-BucketName / -DistributionId / -SiteUrl を指定してください"
  }
  return $value
}
if (-not $BucketName) { $BucketName = Get-TerraformOutput 'site_bucket_name' }
if (-not $DistributionId) { $DistributionId = Get-TerraformOutput 'site_distribution_id' }
if (-not $SiteUrl) { $SiteUrl = Get-TerraformOutput 'site_url' }
if ($BucketName -notlike 'scd-hp-web-*') { Stop-Deploy "バケット名 $BucketName が HP 用バケット（scd-hp-web-...）ではありません" }
Write-Host "バケット: $BucketName"
Write-Host "CloudFront: $DistributionId"
Write-Host "URL: $SiteUrl"

# ------------------------------------------------------------
$mode = if ($Apply) { 'アップロードする' } else { 'アップロードされるファイルを表示する（確認だけ。何も変えない）' }
Write-Step $mode

$excludeArgs = @(); foreach ($e in $Excludes) { $excludeArgs += @('--exclude', $e) }

# 種類ごとに、Content-Type と Cache-Control を付けてアップロードする
foreach ($ext in $Types.Keys) {
  $hasFiles = $files | Where-Object { $_.Extension.TrimStart('.').ToLower() -eq $ext }
  if (-not $hasFiles) { continue }
  $t = $Types[$ext]
  aws s3 sync $SiteDir "s3://$BucketName/" @dryRunArgs --no-progress `
    --exclude '*' --include "*.$ext" @excludeArgs `
    --content-type $t.ContentType --cache-control $t.CacheControl
  if ($LASTEXITCODE -ne 0) { Stop-Deploy "*.$ext のアップロードに失敗しました（終了コード $LASTEXITCODE）。上のメッセージを確認してください" }
}

# ------------------------------------------------------------
if ($DeleteMissing) {
  $mode = if ($Apply) { 'site/ にないファイルを S3 から削除する' } else { 'S3 から削除されるファイルを表示する（確認だけ）' }
  Write-Step $mode
  Write-Host '削除したファイルは、バケットのバージョニングにより 30 日間は復元できます'
  # -Apply のときは上ですべてのファイルをアップロード済みのため、ここではアップロードは起きず、削除だけが行われる。
  # 確認だけのときは上で実際にはアップロードしていないため、ここでもアップロードの行が出る。紛らわしいので削除の行だけを表示する
  $deleteOutput = @(aws s3 sync $SiteDir "s3://$BucketName/" @dryRunArgs --no-progress --delete @excludeArgs)
  $syncExit = $LASTEXITCODE
  $deleteLines = @($deleteOutput | Where-Object { $_ -match 'delete: ' })
  $deleteLines | ForEach-Object { Write-Host $_ }
  if ($syncExit -ne 0) { Stop-Deploy "削除に失敗しました（終了コード $syncExit）。上のメッセージを確認してください" }
  if ($deleteLines.Count -eq 0) { Write-Host '削除するファイルはありません' }
}

if (-not $Apply) {
  $applyOptions = if ($DeleteMissing) { '-Apply -DeleteMissing' } else { '-Apply' }
  Write-Host "`n確認だけで終わりました（何も変えていません）。上の内容でよければ $applyOptions を付けて実行してください。" -ForegroundColor Yellow
  exit 0
}

# ------------------------------------------------------------
Write-Step 'CloudFront のキャッシュを削除する'
$invalidationId = aws cloudfront create-invalidation --distribution-id $DistributionId --paths '/*' --query 'Invalidation.Id' --output text
if ($LASTEXITCODE -ne 0) { Stop-Deploy 'キャッシュの削除を依頼できませんでした。上のメッセージを確認してください（アップロードは済んでいます）' }
Write-Host "依頼しました（ID: $invalidationId）。完了を待ちます（通常は数分）"

# 完了の知らせを待つ。待つ回数の上限は AWS CLI に任せ、そこで諦めたら確認方法を示す
aws cloudfront wait invalidation-completed --distribution-id $DistributionId --id $invalidationId
if ($LASTEXITCODE -ne 0) {
  Write-Host "`nキャッシュの削除の完了を確認できませんでした。アップロードは済んでいます。" -ForegroundColor Yellow
  Write-Host "しばらくしてから、次のコマンドで状態（Completed になっているか）を確認してください:"
  Write-Host "  aws cloudfront get-invalidation --distribution-id $DistributionId --id $invalidationId --query Invalidation.Status --output text --profile $AwsProfile"
  exit 1
}
Write-Host 'キャッシュの削除が完了しました'

# ------------------------------------------------------------
Write-Step '表示を確認する'
try {
  $res = Invoke-WebRequest -Uri $SiteUrl -Method Head -UseBasicParsing
  Write-Host "$SiteUrl → $($res.StatusCode) $($res.Headers['Content-Type'])"
} catch {
  Write-Host "$SiteUrl を開けませんでした: $($_.Exception.Message)" -ForegroundColor Yellow
  exit 1
}

Write-Host "`n完了しました。ブラウザで $SiteUrl を開き、変更が反映されていることを確認してください。" -ForegroundColor Green
