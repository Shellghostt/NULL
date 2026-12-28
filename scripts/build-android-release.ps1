# Run interactively in your own terminal, never through chat/tool capture.
param(
    [string]$KeyStorePath = 'D:\Developer\NULL\private\NULL-release.p12',
    [string]$KeyAlias = 'null-release'
)
$ErrorActionPreference = 'Stop'
if (!(Test-Path -LiteralPath $KeyStorePath -PathType Leaf)) {
    throw 'Create the production keystore in a private local terminal first; see docs/release.md.'
}
. "$PSScriptRoot\dev-env.ps1"
$projectRoot = Split-Path $PSScriptRoot -Parent
$signingNames = @('NULL_SIGNING_STORE_FILE', 'NULL_SIGNING_STORE_PASSWORD', 'NULL_SIGNING_KEY_ALIAS', 'NULL_SIGNING_KEY_PASSWORD')
$previousSigning = @{}
foreach ($signingName in $signingNames) {
    $previousSigning[$signingName] = [Environment]::GetEnvironmentVariable($signingName, 'Process')
}
$secret = Read-Host 'Keystore password (local masked input only; PKCS12 key password must match)' -AsSecureString
$secretPointer = [IntPtr]::Zero
Push-Location (Join-Path $projectRoot 'app')
try {
    $secretPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    $env:NULL_SIGNING_STORE_FILE = (Resolve-Path -LiteralPath $KeyStorePath).ProviderPath
    $env:NULL_SIGNING_STORE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($secretPointer)
    $env:NULL_SIGNING_KEY_ALIAS = $KeyAlias
    $env:NULL_SIGNING_KEY_PASSWORD = $env:NULL_SIGNING_STORE_PASSWORD
    # Never use verbose environment dumps, Gradle debug output or build scans.
    flutter build apk --release --target-platform android-arm64 --no-android-gradle-daemon
    if ($LASTEXITCODE -ne 0) { throw 'Android release build failed.' }
    $apk = 'build/app/outputs/flutter-apk/app-release.apk'
    $aapt = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\aapt.exe'
    $metadata = & $aapt dump badging $apk
    if ($LASTEXITCODE -ne 0 -or !($metadata -match "^package: name='dev\.shellghost\.null_vault\.release' ")) {
        throw 'Unexpected production APK identity; do not distribute it.'
    }
    $apksigner = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\apksigner.bat'
    & $apksigner verify --verbose --print-certs $apk
    if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
    $artifactDirectory = Join-Path $projectRoot '.local\m8-android-release'
    New-Item -ItemType Directory -Force -Path $artifactDirectory | Out-Null
    $artifact = Join-Path $artifactDirectory 'NULL-android-arm64-preview-release.apk'
    Copy-Item -LiteralPath $apk -Destination $artifact -Force
    $digest = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    "$digest  NULL-android-arm64-preview-release.apk" | Set-Content (Join-Path $artifactDirectory 'SHA256SUMS')
    Write-Output 'Signed preview APK verified and saved locally. Release acceptance/publication remains pending.'
} finally {
    foreach ($signingName in $signingNames) {
        [Environment]::SetEnvironmentVariable($signingName, $previousSigning[$signingName], 'Process')
    }
    if ($secretPointer -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($secretPointer) }
    $secret.Dispose()
    Pop-Location
}
