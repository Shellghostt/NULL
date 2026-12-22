# Run in an Administrator PowerShell after the offline layout download completes.
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$nullToolRoot = 'D:\Developer\NULL'
$nullIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
$nullPrincipal = [Security.Principal.WindowsPrincipal]::new($nullIdentity)
if (!$nullPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Open PowerShell as Administrator, then run this script again. Microsoft C++ Build Tools requires elevation.'
}

$nullBootstrapper = "$nullToolRoot\vs-layout\vs_BuildTools.exe"
if (!(Test-Path -LiteralPath $nullBootstrapper)) {
    throw "Offline layout not found: $nullBootstrapper"
}
$nullSignature = Get-AuthenticodeSignature -LiteralPath $nullBootstrapper
if ($nullSignature.Status -ne 'Valid' -or $nullSignature.SignerCertificate.Subject -notmatch 'Microsoft Corporation') {
    throw 'Microsoft installer signature verification failed.'
}

$env:TEMP = "$nullToolRoot\temp"
$env:TMP = $env:TEMP
$nullInstallArgs = @(
    '--noWeb', '--quiet', '--wait', '--norestart'
    '--installPath', "$nullToolRoot\vs-buildtools"
    '--path', "cache=$nullToolRoot\vs-cache"
    '--path', "shared=$nullToolRoot\vs-shared"
    '--add', 'Microsoft.VisualStudio.Workload.VCTools'
    '--includeRecommended'
)
$nullInstallProcess = Start-Process -FilePath $nullBootstrapper -ArgumentList $nullInstallArgs -WindowStyle Hidden -PassThru
$nullInstallProcess.WaitForExit()
if ($nullInstallProcess.ExitCode -eq 3010) {
    Write-Host 'Microsoft C++ Build Tools installed. Restart Windows before building.'
} elseif ($nullInstallProcess.ExitCode -ne 0) {
    throw "Microsoft C++ Build Tools installer failed with exit code $($nullInstallProcess.ExitCode). Logs: $env:TEMP"
} else {
    Write-Host 'Microsoft C++ Build Tools installed on D:. Some Windows-managed components may use the system drive.'
}
