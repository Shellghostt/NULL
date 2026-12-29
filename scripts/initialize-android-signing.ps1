# Creates an owner-only local signing identity. Never emits private material.
param([string]$PrivateDirectory = 'D:\Developer\NULL\private\android-release')
$ErrorActionPreference = 'Stop'
if (Test-Path -LiteralPath (Join-Path (Split-Path $PSScriptRoot -Parent) 'packaging\android-release.json')) {
    throw 'Production identity is already pinned. Restore its private files; do not generate a replacement key.'
}
. "$PSScriptRoot\dev-env.ps1"
Add-Type -AssemblyName System.Security.Cryptography.ProtectedData
$keyFile = Join-Path $PrivateDirectory 'NULL-release.p12'
$passwordFile = Join-Path $PrivateDirectory 'signing-password.dpapi'
if (Test-Path -LiteralPath $PrivateDirectory) {
    if (Get-ChildItem -LiteralPath $PrivateDirectory -Force | Select-Object -First 1) {
        throw 'Signing directory is not empty; existing signing material will not be overwritten.'
    }
} else { New-Item -ItemType Directory -Path $PrivateDirectory -Force | Out-Null }
$owner = [Security.Principal.WindowsIdentity]::GetCurrent().User
$acl = [Security.AccessControl.DirectorySecurity]::new()
$acl.SetAccessRuleProtection($true, $false)
foreach ($identity in @($owner, [Security.Principal.SecurityIdentifier]::new('S-1-5-18'))) {
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
        $identity, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow'))
}
Set-Acl -LiteralPath $PrivateDirectory -AclObject $acl
$random = [byte[]]::new(48)
[Security.Cryptography.RandomNumberGenerator]::Fill($random)
$passwordBytes = $null
$priorPassword = [Environment]::GetEnvironmentVariable('NULL_KEYTOOL_PASSWORD', 'Process')
try {
    $env:NULL_KEYTOOL_PASSWORD = [Convert]::ToBase64String($random)
    $passwordBytes = [Text.Encoding]::UTF8.GetBytes($env:NULL_KEYTOOL_PASSWORD)
    $entropy = [Text.Encoding]::UTF8.GetBytes('NULL.release.signing.v1')
    $protected = [Security.Cryptography.ProtectedData]::Protect($passwordBytes, $entropy,
        [Security.Cryptography.DataProtectionScope]::CurrentUser)
    [IO.File]::WriteAllBytes($passwordFile, $protected)
    & keytool -genkeypair -storetype PKCS12 -keystore $keyFile -alias null-release -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=NULL Android Release' -storepass:env NULL_KEYTOOL_PASSWORD -keypass:env NULL_KEYTOOL_PASSWORD *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Signing identity creation failed; retain the private directory for inspection.' }
    & keytool -list -keystore $keyFile -alias null-release -storepass:env NULL_KEYTOOL_PASSWORD *> $null
    if ($LASTEXITCODE -ne 0) { throw 'Signing identity verification failed.' }
    Write-Output 'Local signing identity created and verified. Password protected by Windows DPAPI; no private values emitted.'
} finally {
    [Environment]::SetEnvironmentVariable('NULL_KEYTOOL_PASSWORD', $priorPassword, 'Process')
    [Array]::Clear($random)
    if ($passwordBytes) { [Array]::Clear($passwordBytes) }
}
