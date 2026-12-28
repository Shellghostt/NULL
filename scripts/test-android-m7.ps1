param([Parameter(Mandatory = $true)][string]$Device)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\dev-env.ps1"
$projectRoot = Split-Path $PSScriptRoot -Parent
$aapt = Join-Path $env:ANDROID_HOME 'build-tools\36.0.0\aapt.exe'
if (!(Test-Path -LiteralPath $aapt)) { throw 'Pinned Android build-tools 36.0.0 are required.' }
$priorOutput = $env:NULL_BENCHMARK_OUTPUT
$env:NULL_BENCHMARK_OUTPUT = Join-Path $projectRoot '.local\m7-phone-performance.json'
Push-Location (Join-Path $projectRoot 'app')
try {
    flutter build apk --profile --target-platform android-arm64 --target integration_test/hardening_check.dart --dart-define=NULL_M7_FIXTURE=true
    if ($LASTEXITCODE -ne 0) { throw 'Benchmark APK build failed.' }
    $apk = 'build/app/outputs/flutter-apk/app-profile.apk'
    $metadata = & $aapt dump badging $apk
    if ($LASTEXITCODE -ne 0 -or !($metadata -match "^package: name='dev\.shellghost\.null_vault\.m7test' ")) {
        throw 'Refusing to run: APK is not the isolated benchmark.'
    }
    flutter drive --profile --use-application-binary $apk --driver=test_driver/hardening_driver.dart --target=integration_test/hardening_check.dart --dart-define=NULL_M7_FIXTURE=true --keep-app-running -d $Device 2>&1 |
        ForEach-Object { "$_" -replace '(https?|wss?)://(127\.0\.0\.1|localhost|\[::1\])[^\s]*', '[local debug endpoint]' }
    if ($LASTEXITCODE -ne 0) { throw 'Benchmark failed; inspect local aggregate metrics.' }
} finally {
    Pop-Location
    $env:NULL_BENCHMARK_OUTPUT = $priorOutput
}
