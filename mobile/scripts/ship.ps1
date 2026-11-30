param(
    [string]$Message = '',
    [ValidateSet('patch', 'minor', 'major', 'build')]
    [string]$Bump = 'patch',
    [switch]$SkipTests,
    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileDir = Split-Path -Parent $scriptDir
$repoRoot = Split-Path -Parent $mobileDir
$pubspecPath = Join-Path $mobileDir 'pubspec.yaml'
$envFile = Join-Path $repoRoot '.env.local'

if (-not (Test-Path $envFile)) {
    throw "Missing $envFile. Configure .env.local before shipping."
}

Push-Location $repoRoot
try {
    $currentBranch = (git rev-parse --abbrev-ref HEAD).Trim()
    if ($currentBranch -ne 'main') {
        throw "Switch to 'main' before running ship.ps1 (current branch: '$currentBranch'). Example: git checkout main && git merge dev"
    }

    if (-not $SkipTests) {
        Write-Host "`n[1/5] Running static analysis & test suite..."
        Push-Location $mobileDir
        try {
            flutter analyze --no-fatal-infos
            if ($LASTEXITCODE -ne 0) { throw 'flutter analyze failed.' }
            flutter test -r expanded --dart-define-from-file=$envFile `
                test/crash_shield_test.dart `
                test/location_guard_test.dart `
                test/provider_map_discovery_test.dart `
                test/provider_profile_setup_test.dart `
                test/nearby_providers_test.dart
            if ($LASTEXITCODE -ne 0) { throw 'flutter test failed.' }
        } finally {
            Pop-Location
        }
    }

    Write-Host "`n[2/5] Bumping pubspec.yaml version ($Bump)..."
    $pubRaw = Get-Content $pubspecPath -Raw
    if ($pubRaw -notmatch '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)\s*$') {
        throw 'Could not parse version: X.Y.Z+N in mobile/pubspec.yaml'
    }
    $maj = [int]$matches[1]
    $min = [int]$matches[2]
    $pat = [int]$matches[3]
    $bld = [int]$matches[4]

    switch ($Bump) {
        'major' { $maj++; $min = 0; $pat = 0; $bld++ }
        'minor' { $min++; $pat = 0; $bld++ }
        'patch' { $pat++; $bld++ }
        'build' { $bld++ }
    }
    $newVersion = "$maj.$min.$pat+$bld"
    $newPub = [regex]::Replace($pubRaw, '(?m)^version:\s*\d+\.\d+\.\d+\+\d+', "version: $newVersion", 1)
    [IO.File]::WriteAllText($pubspecPath, $newPub.Replace("`r`n", "`n"))
    Write-Host "Version bumped -> $newVersion"

    Write-Host "`n[3/5] Verifying zero secrets before staging..."
    $prevErrPref = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $secretHits = git grep -n -E '(eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9\.|AIzaSy[A-Za-z0-9_-]{20,}|pk\.eyJ1[A-Za-z0-9._-]{20,}|[a-f0-9]{64})' -- mobile/lib mobile/android mobile/ios mobile/web
    $grepExit = $LASTEXITCODE
    $ErrorActionPreference = $prevErrPref
    if ($grepExit -eq 0 -and $secretHits) {
        throw "Blocked: potential hardcoded secret detected:`n$secretHits"
    }

    Write-Host "`n[4/5] Committing & tagging v$newVersion..."
    git add -A
    $pending = git status --porcelain
    if (-not $pending) {
        throw 'Nothing changed to commit.'
    }
    $commitMsg = if ([string]::IsNullOrWhiteSpace($Message)) {
        "chore(release): bump version to v$newVersion"
    } else {
        "$Message (v$newVersion)"
    }
    git commit -m $commitMsg

    $tagName = "v$newVersion"
    git tag -a $tagName -m "Play Store & GitHub release $tagName"
    git branch -f dev main

    if (-not $NoPush) {
        Write-Host "`n[5/5] Pushing main, dev, and tag $tagName to GitHub..."
        git push origin main dev $tagName
        Write-Host "`nDone! GitHub Actions is now building & publishing $tagName to GitHub Releases & Play Console."
    } else {
        Write-Host "`nPrepared locally (-NoPush set). Run: git push origin main dev $tagName"
    }
} finally {
    Pop-Location
}
