# Scoped per-user packaging rehearsal. Never starts NULL or touches its vault.
param([string]$Compiler = 'C:\Program Files\Inno Setup 7\ISCC.exe')
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path $PSScriptRoot -Parent
$scriptFile = Join-Path $projectRoot 'packaging\windows\null.iss'
$definition = [IO.File]::ReadAllText($scriptFile)
if ($definition -match '(?im)^\[(Run|UninstallRun|UninstallDelete)\]' -or $definition -notmatch '(?m)^PrivilegesRequired=lowest\r?$') {
    throw 'Installer definition is outside the safe rehearsal contract.'
}
$installerId = '{619C876E-6EA7-4DBD-9170-7F2BEFB68CA0}_is1'
$registrationPaths = @(
    "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$installerId",
    "HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$installerId",
    "HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\$installerId"
)
foreach ($registration in $registrationPaths) {
    if (Test-Path -LiteralPath $registration) { throw 'NULL is already registered; use a separate test account.' }
}
if (((& $Compiler --version) -join ' ') -notmatch '\b7\.1\.1\b') { throw 'Approved compiler version required.' }
$testId = [Guid]::NewGuid().ToString('N')
$localRoot = [IO.Path]::GetFullPath((Join-Path $projectRoot '.local'))
$ownedRoot = [IO.Path]::GetFullPath((Join-Path $localRoot "installer-acceptance-$testId"))
if (!$ownedRoot.StartsWith($localRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or (Test-Path -LiteralPath $ownedRoot)) {
    throw 'Unsafe rehearsal directory.'
}
New-Item -ItemType Directory -Path $ownedRoot | Out-Null
$payload = Join-Path $ownedRoot 'payload'
Copy-Item -LiteralPath (Join-Path $projectRoot 'app\build\windows\x64\runner\Release') -Destination $payload -Recurse
$target = Join-Path $ownedRoot 'app'
$vaultFolder=Join-Path $ownedRoot 'user-data'
New-Item -ItemType Directory -Path $vaultFolder | Out-Null
$vaultFile=Join-Path $vaultFolder 'vault.sqlite'
Push-Location (Join-Path $projectRoot 'packages\core')
try {
    dart run tool/installer_vault_fixture.dart create $vaultFile
    if ($LASTEXITCODE -ne 0) { throw 'Synthetic encrypted fixture creation failed.' }
} finally { Pop-Location }
$vaultHash=(Get-FileHash -LiteralPath $vaultFile -Algorithm SHA256).Hash
for ($iteration = 0; $iteration -lt 2; $iteration++) {
    $version = if ($iteration -eq 0) { '0.7.0' } else { '1.0.0' }
    $marker = "NULL public installer payload v$iteration"
    [IO.File]::WriteAllText((Join-Path $payload 'installer-payload-probe.txt'), $marker)
    & $Compiler '--no-ide-signtools' "--define=BundleDir=$payload" "--define=OutputDir=$ownedRoot" "--define=AppVersion=$version" $scriptFile *> (Join-Path $ownedRoot "compile-$iteration.log")
    if ($LASTEXITCODE -ne 0) { throw 'Fixture installer compilation failed.' }
    $setup = Join-Path $ownedRoot "NULL-$version-windows-x64-setup.exe"
    $setupArguments = @('/SP-','/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART','/NOCLOSEAPPLICATIONS','/NORESTARTAPPLICATIONS','/NOICONS',
        ('/DIR="{0}"' -f $target), ('/GROUP=NULL-installer-test-' + $testId), ('/LOG="{0}"' -f (Join-Path $ownedRoot "install-$iteration.log")))
    $process = Start-Process -FilePath $setup -ArgumentList $setupArguments -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -ne 0) {
        Write-Output ('Installer exit code: '+$process.ExitCode+'; OS build: '+[Environment]::OSVersion.Version.Build)
        Get-Content -LiteralPath (Join-Path $ownedRoot "install-$iteration.log") -Tail 8
        throw 'Scoped fixture installation failed.'
    }
    if ([IO.File]::ReadAllText((Join-Path $target 'installer-payload-probe.txt')) -ne $marker) { throw 'Installed/updated payload mismatch.' }
    $retained = Join-Path $target 'user-created-retention-probe.txt'
    if ($iteration -eq 0) { [IO.File]::WriteAllText($retained, 'NULL public user-file retention probe') }
    elseif ([IO.File]::ReadAllText($retained) -ne 'NULL public user-file retention probe') { throw 'Upgrade removed the user-created file.' }
    if ((Get-FileHash -LiteralPath $vaultFile -Algorithm SHA256).Hash -ne $vaultHash) { throw 'Installer changed the encrypted user vault.' }
}
$uninstaller = [IO.Path]::GetFullPath((Join-Path $target 'unins000.exe'))
if (!$uninstaller.StartsWith($ownedRoot + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase) -or
    ((Get-Item -LiteralPath $target).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Refusing uninstallation outside the owned test folder.'
}
$process = Start-Process -FilePath $uninstaller -ArgumentList @('/VERYSILENT','/SUPPRESSMSGBOXES','/NORESTART',('/LOG="{0}"' -f (Join-Path $ownedRoot 'uninstall.log'))) -WindowStyle Hidden -Wait -PassThru
if ($process.ExitCode -ne 0) { throw 'Fixture uninstallation failed.' }
if (Test-Path -LiteralPath (Join-Path $target 'null_vault.exe')) { throw 'Uninstall retained an installed executable.' }
if ([IO.File]::ReadAllText($retained) -ne 'NULL public user-file retention probe') { throw 'Uninstall removed the user-created file.' }
if ((Get-FileHash -LiteralPath $vaultFile -Algorithm SHA256).Hash -ne $vaultHash) { throw 'Uninstall changed the encrypted user vault.' }
Push-Location (Join-Path $projectRoot 'packages\core')
try {
    dart run tool/installer_vault_fixture.dart verify $vaultFile
    if ($LASTEXITCODE -ne 0) { throw 'Retained encrypted vault could not reopen.' }
} finally { Pop-Location }
foreach ($registration in $registrationPaths) {
    if (Test-Path -LiteralPath $registration) { throw 'Rehearsal registration was not removed.' }
}
Write-Output 'Scoped install, fixture version upgrade, uninstall and public user-file retention checks passed. No vault was opened.'
