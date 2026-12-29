# Assemble explicit preview assets only; never upload keys, vaults or local logs.
param()
$ErrorActionPreference = 'Stop'
$root=Split-Path $PSScriptRoot -Parent
$manifest=Get-Content (Join-Path $root 'packaging\preview.json') -Raw | ConvertFrom-Json
$pubspec=[IO.File]::ReadAllText((Join-Path $root 'app\pubspec.yaml'))
if ($pubspec -notmatch ('(?m)^version: '+[regex]::Escape($manifest.appVersion+'+'+$manifest.buildNumber)+'\s*$')) { throw 'Package manifest and app version differ.' }
$output=Join-Path $root ('.local\downloads\'+$manifest.version)
New-Item -ItemType Directory -Path $output -Force | Out-Null
$sources=@{
    android=Join-Path $root '.local\android-release\NULL-android-arm64-preview-release.apk'
    windows=Join-Path $root ('.local\public-preview-windows\NULL-'+$manifest.appVersion+'-windows-x64-preview-setup.exe')
    linux=Join-Path $root ('.local\appimage\NULL-'+$manifest.appVersion+'-linux-x86_64-preview.AppImage')
}
$checksums=@()
foreach ($platform in @('android','windows','linux')) {
    $filename=$manifest.packages.$platform
    if ([IO.Path]::GetFileName($filename) -cne $filename -or $filename -notlike ('NULL-'+$manifest.version+'-*')) { throw 'Unsafe or unversioned output name.' }
    $source=$sources[$platform]
    if (!(Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing compiled $platform package." }
    $destination=Join-Path $output $filename
    Copy-Item -LiteralPath $source -Destination $destination -Force
    $hash=(Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
    $checksums+="$hash  $filename"
}
Copy-Item -LiteralPath (Join-Path $root 'LICENSE') -Destination (Join-Path $output 'LICENSE.txt') -Force
Copy-Item -LiteralPath (Join-Path $root 'app\assets\legal\DEPENDENCY-NOTICES.txt') -Destination (Join-Path $output 'DEPENDENCY-NOTICES.txt') -Force
Copy-Item -LiteralPath (Join-Path $root '.local\android-release\SIGNING-CERTIFICATE.txt') -Destination (Join-Path $output 'ANDROID-SIGNING-CERTIFICATE.txt') -Force
foreach ($filename in @('LICENSE.txt','DEPENDENCY-NOTICES.txt','ANDROID-SIGNING-CERTIFICATE.txt')) {
    $hash=(Get-FileHash -LiteralPath (Join-Path $output $filename) -Algorithm SHA256).Hash.ToLowerInvariant()
    $checksums+="$hash  $filename"
}
$sourceArchive='NULL-'+$manifest.version+'-appimage-runtime-sources.zip'
Copy-Item -LiteralPath (Join-Path $root ('.local\redistribution-sources\'+$sourceArchive)) -Destination (Join-Path $output $sourceArchive) -Force
$sourceHash=(Get-FileHash -LiteralPath (Join-Path $output $sourceArchive) -Algorithm SHA256).Hash.ToLowerInvariant()
$checksums+="$sourceHash  $sourceArchive"
[IO.File]::WriteAllLines((Join-Path $output 'SHA256SUMS'),$checksums,[Text.UTF8Encoding]::new($false))
Write-Output "Versioned preview packages and checksums prepared: $output"
