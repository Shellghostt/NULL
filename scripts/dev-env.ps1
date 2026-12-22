# Dot-source this script: . .\scripts\dev-env.ps1
# Changes only this PowerShell process; does not rewrite the user's global PATH.
$nullToolRoot = 'D:\Developer\NULL'
$env:ANDROID_HOME = 'D:\Android\Sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:ANDROID_USER_HOME = 'D:\Android\user-home'
$env:ANDROID_AVD_HOME = 'D:\Android\avd'
$env:JAVA_HOME = 'D:\Java\jdk-17.0.21+9'
$env:GRADLE_USER_HOME = 'D:\Android\gradle-home'
$env:PUB_CACHE = "$nullToolRoot\cache\pub"
$env:CARGO_HOME = "$nullToolRoot\cargo"
$env:RUSTUP_HOME = "$nullToolRoot\rustup"
$env:npm_config_cache = "$nullToolRoot\cache\npm"
$env:WRANGLER_SEND_METRICS = 'false'
$env:TEMP = "$nullToolRoot\temp"
$env:TMP = $env:TEMP

$nullToolPaths = @(
    "$nullToolRoot\flutter\bin"
    "$nullToolRoot\cargo\bin"
    "$nullToolRoot\make\bin"
    "$nullToolRoot\worker-tools\node_modules\.bin"
    'D:\Android\gradle\gradle-9.5.0\bin'
    "$nullToolRoot\vs-buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\CMake\bin"
    "$nullToolRoot\vs-buildtools\Common7\IDE\CommonExtensions\Microsoft\CMake\Ninja"
    "$env:JAVA_HOME\bin"
    "$env:ANDROID_HOME\platform-tools"
    "$env:ANDROID_HOME\cmdline-tools\latest\bin"
    'C:\Program Files\Git\bin'
)
$nullExistingPaths = @($env:PATH -split ';' | Where-Object { $_ })
$env:PATH = (($nullToolPaths + $nullExistingPaths) | Select-Object -Unique) -join ';'
Write-Host 'NULL development environment loaded for this terminal. New downloads and caches use D:.'
