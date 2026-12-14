$ErrorActionPreference = 'Stop'
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileDir = Split-Path -Parent $scriptDir
$repoRoot = Split-Path -Parent $mobileDir
$envFile = Join-Path $repoRoot '.env.local'

if (-not (Test-Path $envFile)) {
    throw "Missing $envFile. Copy .env.example to .env.local and fill in your keys first."
}

Push-Location $mobileDir
try {
    flutter build apk --split-per-abi --dart-define-from-file=$envFile
    if ($LASTEXITCODE -ne 0) {
        throw "flutter build apk failed with exit code $LASTEXITCODE"
    }
    $apk = Join-Path $mobileDir 'build\app\outputs\flutter-apk\app-arm64-v8a-release.apk'
    $dest = Join-Path $repoRoot 'Token X.apk'
    Copy-Item $apk $dest -Force
    Write-Host "Updated $dest"
} finally {
    Pop-Location
}
