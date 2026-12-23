param(
    [string]$OutputPath = "",
    [string]$BuildRoot = (Join-Path $env:TEMP "themeshift-client-build"),
    [string]$ProxyUrl = "",
    [string]$Aapt2Path = ""
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$source = Join-Path $root "client"
if (-not (Test-Path -LiteralPath (Join-Path $source "pubspec.yaml"))) {
    throw "找不到 Flutter 工程：$source"
}
if ($BuildRoot -match "[^\x00-\x7F]") {
    throw "BuildRoot 必须是纯 ASCII 路径（当前：$BuildRoot）。Android AOT 构建无法稳定处理非 ASCII 路径。"
}
$buildDir = Join-Path $BuildRoot "client"
if (Test-Path -LiteralPath $buildDir) {
    Remove-Item -LiteralPath $buildDir -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $BuildRoot | Out-Null

# Copy the project into an ASCII-only path. Never copy previous build caches.
robocopy $source $buildDir /E /XD build .dart_tool .gradle .idea /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) {
    throw "复制 Flutter 工程失败（robocopy exit $LASTEXITCODE）。"
}

if ($ProxyUrl) {
    $env:HTTP_PROXY = $ProxyUrl
    $env:HTTPS_PROXY = $ProxyUrl
    $env:NO_PROXY = "127.0.0.1,localhost"
}

if ($ProxyUrl -or $Aapt2Path) {
    $gradleHome = Join-Path $BuildRoot "gradle-home"
    New-Item -ItemType Directory -Force -Path $gradleHome | Out-Null
    $properties = @("org.gradle.daemon=false")
    if ($ProxyUrl) {
        $uri = [Uri]$ProxyUrl
        if (-not $uri.Host -or $uri.Port -le 0) { throw "ProxyUrl 无效：$ProxyUrl" }
        $properties += @(
            "systemProp.http.proxyHost=$($uri.Host)",
            "systemProp.http.proxyPort=$($uri.Port)",
            "systemProp.https.proxyHost=$($uri.Host)",
            "systemProp.https.proxyPort=$($uri.Port)",
            "systemProp.http.nonProxyHosts=localhost|127.0.0.1",
            "systemProp.https.nonProxyHosts=localhost|127.0.0.1",
            "systemProp.org.gradle.internal.http.connectionTimeout=120000",
            "systemProp.org.gradle.internal.http.socketTimeout=120000",
            "systemProp.org.gradle.internal.repository.max.retries=8"
        )
    }
    if ($Aapt2Path) {
        if (-not (Test-Path -LiteralPath $Aapt2Path)) { throw "找不到 AAPT2：$Aapt2Path" }
        $properties += "android.aapt2FromMavenOverride=$($Aapt2Path -replace '\\','/')"
    }
    Set-Content -Path (Join-Path $gradleHome "gradle.properties") -Value $properties -Encoding ascii
    $env:GRADLE_USER_HOME = $gradleHome
}

Push-Location $buildDir
try {
    Write-Host "==> flutter pub get"
    & flutter pub get
    if ($LASTEXITCODE -ne 0) { throw "flutter pub get 失败。" }

    Write-Host "==> flutter build apk --release"
    & flutter build apk --release --no-pub
    if ($LASTEXITCODE -ne 0) { throw "flutter build apk 失败。" }
} finally {
    Pop-Location
}

$apk = Join-Path $buildDir "build\app\outputs\flutter-apk\app-release.apk"
if (-not (Test-Path -LiteralPath $apk)) {
    throw "构建完成但找不到 APK：$apk"
}
if (-not $OutputPath) {
    $pubspec = Get-Content -LiteralPath (Join-Path $root "client\pubspec.yaml") -Raw
    if ($pubspec -notmatch '(?m)^version:\s*([0-9]+\.[0-9]+\.[0-9]+)') {
        throw "无法从 client/pubspec.yaml 读取版本号。"
    }
    $OutputPath = Join-Path $root "dist\ThemeShift-Android-$($Matches[1]).apk"
}
$outDir = Split-Path -Parent $OutputPath
if ($outDir) { New-Item -ItemType Directory -Force -Path $outDir | Out-Null }
Copy-Item -LiteralPath $apk -Destination $OutputPath -Force
Write-Host "APK: $OutputPath"
Write-Host "SHA256: $((Get-FileHash -LiteralPath $OutputPath -Algorithm SHA256).Hash)"
