# Uses an owner-protected local password file, or a private interactive prompt.
param(
    [string]$KeyStorePath = 'D:\Developer\NULL\private\android-release\NULL-release.p12',
    [string]$KeyAlias = 'null-release',
    [string]$ProtectedPasswordFile,
    [switch]$VerifyExistingApk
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
if (!$ProtectedPasswordFile) {
    $candidate = Join-Path (Split-Path $KeyStorePath -Parent) 'signing-password.dpapi'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) { $ProtectedPasswordFile = $candidate }
}
if ($ProtectedPasswordFile) {
    Add-Type -AssemblyName System.Security.Cryptography.ProtectedData
    $plainBytes = [Security.Cryptography.ProtectedData]::Unprotect(
        [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $ProtectedPasswordFile).ProviderPath),
        [Text.Encoding]::UTF8.GetBytes('NULL.release.signing.v1'),
        [Security.Cryptography.DataProtectionScope]::CurrentUser)
    try { $secret = ConvertTo-SecureString ([Text.Encoding]::UTF8.GetString($plainBytes)) -AsPlainText -Force }
    finally { [Array]::Clear($plainBytes) }
} else {
    $secret = Read-Host 'Keystore password (local masked input only; PKCS12 key password must match)' -AsSecureString
}
$secretPointer = [IntPtr]::Zero
Push-Location (Join-Path $projectRoot 'app')
try {
    $secretPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
    $env:NULL_SIGNING_STORE_FILE = (Resolve-Path -LiteralPath $KeyStorePath).ProviderPath
    $env:NULL_SIGNING_STORE_PASSWORD = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($secretPointer)
    $env:NULL_SIGNING_KEY_ALIAS = $KeyAlias
    $env:NULL_SIGNING_KEY_PASSWORD = $env:NULL_SIGNING_STORE_PASSWORD
    # Never use verbose environment dumps, Gradle debug output or build scans.
    if (!$VerifyExistingApk) {
        flutter build apk --release --target-platform android-arm64 --no-android-gradle-daemon
        if ($LASTEXITCODE -ne 0) { throw 'Android release build failed.' }
    }
    $apk = 'build/app/outputs/flutter-apk/app-release.apk'
    $aapt = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\aapt.exe'
    $metadata = & $aapt dump badging $apk
    if ($LASTEXITCODE -ne 0 -or !($metadata -match "^package: name='dev\.shellghost\.null_vault\.release' ")) {
        throw 'Unexpected production APK identity; do not distribute it.'
    }
    $apksigner = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\apksigner.bat'
    $signatureDetails = & $apksigner verify --verbose --print-certs $apk
    if ($LASTEXITCODE -ne 0) { throw 'APK signature verification failed.' }
    $artifactDirectory = Join-Path $projectRoot '.local\android-release'
    New-Item -ItemType Directory -Force -Path $artifactDirectory | Out-Null
    $publicCertificate = Join-Path $artifactDirectory ("signing-certificate-$([Guid]::NewGuid().ToString('N')).cer")
    & keytool -exportcert -storetype PKCS12 -keystore $env:NULL_SIGNING_STORE_FILE -alias $KeyAlias -storepass:env NULL_SIGNING_STORE_PASSWORD -file $publicCertificate *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Public signing certificate export failed.' }
    $expectedSigner = (Get-FileHash -LiteralPath $publicCertificate -Algorithm SHA256).Hash.ToLowerInvariant()
    $releaseIdentity = Get-Content -LiteralPath (Join-Path $projectRoot 'packaging\android-release.json') -Raw | ConvertFrom-Json
    if ($expectedSigner -ne $releaseIdentity.certificateSha256 -or $KeyAlias -ne $releaseIdentity.keyAlias) {
        throw 'Local signing identity differs from the reviewed public certificate pin.'
    }
    if (!($signatureDetails -match "^Signer #1 certificate SHA-256 digest:\s*$expectedSigner\s*$")) {
        throw 'APK signer does not match the intended local signing identity.'
    }
    "SHA256 $expectedSigner" | Set-Content (Join-Path $artifactDirectory 'SIGNING-CERTIFICATE.txt')
    $pubspec=[IO.File]::ReadAllText((Join-Path $projectRoot 'app\pubspec.yaml'))
    $version=[regex]::Match($pubspec,'(?m)^version: ([0-9]+\.[0-9]+\.[0-9]+)\+').Groups[1].Value
    if (!$version) { throw 'Missing application version.' }
    $artifactName="NULL-$version-android-arm64.apk"
    $artifact = Join-Path $artifactDirectory $artifactName
    Copy-Item -LiteralPath $apk -Destination $artifact -Force
    $digest = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    "$digest  $artifactName" | Set-Content (Join-Path $artifactDirectory 'SHA256SUMS')
    Write-Output 'Signed APK verified against the public identity pin and saved locally.'
} finally {
    foreach ($signingName in $signingNames) {
        [Environment]::SetEnvironmentVariable($signingName, $previousSigning[$signingName], 'Process')
    }
    if ($secretPointer -ne [IntPtr]::Zero) { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($secretPointer) }
    $secret.Dispose()
    Pop-Location
}
