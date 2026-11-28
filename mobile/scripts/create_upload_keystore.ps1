param(
    [string]$Alias = 'upload',
    [string]$Organization = 'TokenX',
    [int]$ValidityDays = 10000
)

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$mobileDir = Split-Path -Parent $scriptDir
$androidDir = Join-Path $mobileDir 'android'
$keystorePath = Join-Path $androidDir 'upload-keystore.jks'
$keyPropsPath = Join-Path $androidDir 'key.properties'

$keytool = $null
$keytoolCmd = Get-Command keytool -ErrorAction SilentlyContinue
if ($keytoolCmd) {
    $keytool = $keytoolCmd.Source
}
if (-not $keytool) {
    $studioKeytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
    if (Test-Path $studioKeytool) {
        $keytool = $studioKeytool
    }
}
if (-not $keytool) {
    throw 'Could not locate keytool.exe. Install JDK or Android Studio first.'
}

if (Test-Path $keystorePath) {
    throw "Keystore already exists at $keystorePath. Back it up before replacing."
}

$secStorePass = Read-Host -Prompt 'Enter a strong keystore password (remember this for GitHub Secrets)' -AsSecureString
$bstr = [System.Runtime.InteropServices.Marshal]::SecureStringToBSTR($secStorePass)
$plainPass = [System.Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr)
[System.Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)

if ([string]::IsNullOrWhiteSpace($plainPass) -or $plainPass.Length -lt 6) {
    throw 'Password must be at least 6 characters.'
}

& $keytool -genkey -v `
    -keystore $keystorePath `
    -storetype JKS `
    -keyalg RSA `
    -keysize 2048 `
    -validity $ValidityDays `
    -alias $Alias `
    -storepass $plainPass `
    -keypass $plainPass `
    -dname "CN=TokenX Release, OU=Mobile, O=$Organization, L=Raipur, ST=Chhattisgarh, C=IN"

@(
    "storePassword=$plainPass"
    "keyPassword=$plainPass"
    "keyAlias=$Alias"
    "storeFile=upload-keystore.jks"
) | Set-Content -Path $keyPropsPath -Encoding ASCII

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($keystorePath))
$b64Out = Join-Path $androidDir 'upload-keystore.base64.txt'
Set-Content -Path $b64Out -Value $b64 -NoNewline -Encoding ASCII

Write-Host "`nGenerated gitignored keystore & key.properties:"
Write-Host "  - $keystorePath"
Write-Host "  - $keyPropsPath"
Write-Host "  - Base64 (copy into GitHub Secret ANDROID_KEYSTORE_BASE64, then delete file): $b64Out"
Write-Host "`nSHA-1 / SHA-256 fingerprints (add these to Firebase & Google Cloud Console):"
& $keytool -list -v -keystore $keystorePath -alias $Alias -storepass $plainPass | Select-String -Pattern '(SHA1:|SHA256:)'
