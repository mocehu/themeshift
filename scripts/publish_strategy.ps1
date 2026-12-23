param(
    [string]$Version = "",
    [string]$SourcePath = "",
    [string]$Notes = "",
    [string]$MinAppVersion = "1.3.0",
    [switch]$AlsoUpdateBundled
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
if (-not $SourcePath) {
    $SourcePath = Join-Path $root "client\assets\mappings\xiaomi_to_honor.json"
}
if (-not (Test-Path -LiteralPath $SourcePath)) {
    throw "找不到策略源文件：$SourcePath"
}
if (-not $Version) {
    $Version = (Get-Date).ToString("yyyy.MM.dd.HHmmss")
}
if ($Version -notmatch '^[0-9A-Za-z][0-9A-Za-z._+-]{0,63}$') {
    throw "策略版本号无效：$Version（只允许字母、数字、点、下划线、加号和连字符）。"
}

$utf8 = [System.Text.UTF8Encoding]::new($false)
$source = [System.IO.File]::ReadAllText($SourcePath, $utf8) | ConvertFrom-Json
if ($source.source -ne "xiaomi" -or $source.target -ne "honor") {
    throw "策略源文件必须是 xiaomi → honor 方向。"
}
if (-not $source.PSObject.Properties["schema"]) {
    $source | Add-Member -NotePropertyName "schema" -NotePropertyValue 1
}
if (-not $source.PSObject.Properties["strategy_id"]) {
    $source | Add-Member -NotePropertyName "strategy_id" -NotePropertyValue "xiaomi_to_honor"
}
$source.schema = 1
$source.strategy_id = "xiaomi_to_honor"
$source.version = $Version

$strategyJson = ($source | ConvertTo-Json -Depth 20 -Compress) + "`n"
$strategyBytes = $utf8.GetBytes($strategyJson)
$sha = [System.Security.Cryptography.SHA256]::HashData($strategyBytes)
$shaHex = ([System.BitConverter]::ToString($sha)).Replace("-", "").ToLowerInvariant()

$strategyDir = Join-Path $root "strategy"
New-Item -ItemType Directory -Force -Path $strategyDir | Out-Null
$strategyFile = Join-Path $strategyDir "xiaomi_to_honor.json"
[System.IO.File]::WriteAllText($strategyFile, $strategyJson, $utf8)

if (-not $Notes) {
    $Notes = "更新小米到荣耀的图标包名匹配策略。"
}
$manifest = [ordered]@{
    schema        = 1
    updated_at    = (Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ")
    strategies    = @(
        [ordered]@{
            id              = "xiaomi_to_honor"
            version         = $Version
            url             = "xiaomi_to_honor.json"
            sha256          = $shaHex
            size            = $strategyBytes.Length
            min_app_version = $MinAppVersion
            notes           = $Notes
        }
    )
}
$manifestJson = ($manifest | ConvertTo-Json -Depth 10) + "`n"
$manifestFile = Join-Path $strategyDir "manifest.json"
[System.IO.File]::WriteAllText($manifestFile, $manifestJson, $utf8)

if ($AlsoUpdateBundled) {
    $bundled = Join-Path $root "client\assets\mappings\xiaomi_to_honor.json"
    [System.IO.File]::WriteAllText($bundled, $strategyJson, $utf8)
    Write-Host "已同步内置策略：$bundled"
}

Write-Host "策略版本: $Version"
Write-Host "策略文件: $strategyFile ($($strategyBytes.Length) bytes)"
Write-Host "SHA256: $shaHex"
Write-Host "清单文件: $manifestFile"
