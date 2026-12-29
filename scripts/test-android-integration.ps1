param([Parameter(Mandatory = $true)][string]$Device,[switch]$EnrollmentChange)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\dev-env.ps1"
$projectRoot = Split-Path $PSScriptRoot -Parent
$aapt = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\aapt.exe'
if (!(Test-Path -LiteralPath $aapt)) { throw 'Pinned Android build-tools 36.0.0 are required.' }
Push-Location (Join-Path $projectRoot 'app')
try {
    $fixtureArgs=@('--dart-define=NULL_M6_FIXTURE=true')
    if ($EnrollmentChange) { $fixtureArgs+='--dart-define=NULL_ENROLLMENT_CHANGE_TEST=true' }
    flutter build apk --debug --target-platform android-arm64 --target integration_test/android_integration_check.dart @fixtureArgs
    if ($LASTEXITCODE -ne 0) { throw 'Synthetic APK build failed.' }
    $apk = 'build/app/outputs/flutter-apk/app-debug.apk'
    $metadata = & $aapt dump badging $apk
    if ($LASTEXITCODE -ne 0 -or !($metadata -match "^package: name='dev\.shellghost\.null_vault\.m6test' ")) {
        throw 'Refusing to run: APK application ID is not the isolated fixture.'
    }
    # Flutter drive otherwise uninstalls its target during cleanup.
    flutter drive --use-application-binary $apk --driver=test_driver/android_integration_driver.dart --target=integration_test/android_integration_check.dart @fixtureArgs --keep-app-running -d $Device 2>&1 |
        ForEach-Object { "$_" -replace '(https?|wss?)://(127\.0\.0\.1|localhost|\[::1\])[^\s]*', '[local debug endpoint]' }
    if ($LASTEXITCODE -ne 0) { throw 'Synthetic Android integration failed.' }
} finally { Pop-Location }
