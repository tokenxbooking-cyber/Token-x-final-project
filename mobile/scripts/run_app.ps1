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
    flutter run --dart-define-from-file=$envFile @args
} finally {
    Pop-Location
}
