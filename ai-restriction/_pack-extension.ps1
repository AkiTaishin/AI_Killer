$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$extDir = Join-Path $root 'google-serp-cleanup'
$metaPath = Join-Path $extDir 'extension-key-meta.json'
$publishDir = Join-Path $root 'extension-publish'

function Get-ExtensionIdFromPublicKeyBase64 {
    param([string]$PublicKeyBase64)

    $keyBytes = [Convert]::FromBase64String($PublicKeyBase64)
    $sha = [Security.Cryptography.SHA256]::Create()
    $hash = $sha.ComputeHash($keyBytes)
    return -join ($hash[0..15] | ForEach-Object {
        '{0}{1}' -f [char]([int][char]'a' + ($_ -shr 4)), [char]([int][char]'a' + ($_ -band 0x0f))
    })
}

if (-not (Test-Path -LiteralPath $metaPath)) {
    throw "Missing $metaPath"
}

$meta = Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8 | ConvertFrom-Json
$publicKeyBase64 = [string]$meta.PublicKeyBase64
$extensionId = [string]$meta.ExtensionId
$expectedId = Get-ExtensionIdFromPublicKeyBase64 -PublicKeyBase64 $publicKeyBase64

if ($extensionId -ne $expectedId) {
    throw "extension-key-meta.json ExtensionId ($extensionId) does not match PublicKeyBase64 ($expectedId)."
}

$manifestPath = Join-Path $extDir 'manifest.json'
$manifest = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$manifest | Add-Member -NotePropertyName 'key' -NotePropertyValue $publicKeyBase64 -Force
$manifest | ConvertTo-Json -Depth 5 | Set-Content -Path $manifestPath -Encoding UTF8
$version = [string]$manifest.version
if (-not $version) { $version = '1.0.0' }

$edgeCandidates = @(
    "${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe",
    "${env:ProgramFiles}\Microsoft\Edge\Application\msedge.exe",
    "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe",
    "${env:ProgramFiles}\Google\Chrome\Application\chrome.exe"
)
$browser = $edgeCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
if (-not $browser) {
    throw 'Microsoft Edge or Google Chrome is required to pack the extension.'
}

$pemRoot = Join-Path $root 'google-serp-cleanup.pem'

# Pack from manifest.key so the extension ID stays aligned with extension-key-meta.json.
# An existing PEM would conflict with manifest.key during --pack-extension.
Get-ChildItem -LiteralPath $root -Filter 'google-serp-cleanup.crx' -ErrorAction SilentlyContinue | Remove-Item -Force
if (Test-Path -LiteralPath $pemRoot) {
    Remove-Item -LiteralPath $pemRoot -Force
}

& $browser --pack-extension="$extDir" | Out-Null
Start-Sleep -Seconds 3

$packedCrx = Get-ChildItem -LiteralPath $root -Filter 'google-serp-cleanup.crx' | Select-Object -First 1
if (-not $packedCrx) {
    throw 'Packing failed. google-serp-cleanup.crx was not created.'
}

if (Test-Path -LiteralPath $publishDir) {
    Remove-Item -LiteralPath $publishDir -Recurse -Force
}
New-Item -ItemType Directory -Path $publishDir -Force | Out-Null

Copy-Item -LiteralPath $packedCrx.FullName -Destination (Join-Path $publishDir 'google-serp-cleanup.crx') -Force
Copy-Item -LiteralPath $pemRoot -Destination (Join-Path $publishDir 'google-serp-cleanup.pem') -Force

$crxUrl = 'http://127.0.0.1:17890/google-serp-cleanup.crx'
$updatesXml = @"
<?xml version='1.0' encoding='UTF-8'?>
<gupdate xmlns='http://www.google.com/update2/response' protocol='2.0'>
  <app appid='$extensionId'>
    <updatecheck codebase='$crxUrl' version='$version' />
  </app>
</gupdate>
"@
Set-Content -LiteralPath (Join-Path $publishDir 'updates.xml') -Value $updatesXml -Encoding UTF8

Write-Output "ExtensionId=$extensionId"
Write-Output "Published to $publishDir"
