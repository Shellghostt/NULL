# Copies the existing pinned identity to a USB disk; never prints its password.
param([Parameter(Mandatory=$true)][string]$UsbDrive,[string]$ResumeDirectory)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\dev-env.ps1"
Add-Type -AssemblyName System.Security.Cryptography.ProtectedData
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$letter=$UsbDrive.TrimEnd(':','\')
$partition=Get-Partition -DriveLetter $letter
$disk=Get-Disk -Number $partition.DiskNumber
if ($disk.BusType -ne 'USB') { throw 'An actual USB disk is required.' }
$root=Split-Path $PSScriptRoot -Parent
$identity=Get-Content (Join-Path $root 'packaging\android-release.json') -Raw | ConvertFrom-Json
$private='D:\Developer\NULL\private\android-release'
$target=if ($ResumeDirectory) { [IO.Path]::GetFullPath($ResumeDirectory) } else { Join-Path ($letter+':\') ('NULL-signing-recovery-'+[DateTime]::UtcNow.ToString('yyyyMMdd-HHmmss')) }
if (!$target.StartsWith($letter+':\NULL-signing-recovery-',[StringComparison]::OrdinalIgnoreCase)) { throw 'Unsafe recovery destination.' }
if ((Test-Path -LiteralPath $target) -and !$ResumeDirectory) { throw 'Recovery destination already exists.' }
New-Item -ItemType Directory -Path $target -Force | Out-Null
$backup=Join-Path $target 'NULL-android-signing.p12'
Copy-Item -LiteralPath (Join-Path $private 'NULL-release.p12') -Destination $backup
if ((Get-FileHash -LiteralPath $backup).Hash -ne (Get-FileHash -LiteralPath (Join-Path $private 'NULL-release.p12')).Hash) { throw 'USB copy mismatch.' }
$restored=Join-Path $private ('recovery-check-'+[Guid]::NewGuid().ToString('N')+'.p12')
Copy-Item -LiteralPath $backup -Destination $restored
$priorPassword=$env:NULL_RECOVERY_PASSWORD
$priorWslenv=$env:WSLENV
$bytes=$null
try {
    $bytes=[Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes((Join-Path $private 'signing-password.dpapi')),[Text.Encoding]::UTF8.GetBytes('NULL.release.signing.v1'),[Security.Cryptography.DataProtectionScope]::CurrentUser)
    $env:NULL_RECOVERY_PASSWORD=[Text.Encoding]::UTF8.GetString($bytes)
    $env:WSLENV=(@($priorWslenv,'NULL_RECOVERY_PASSWORD') | Where-Object { $_ }) -join ':'
    $linuxPath='/mnt/d/Developer/NULL/private/android-release/'+[IO.Path]::GetFileName($restored)
    & wsl -d Ubuntu -- bash /mnt/d/PROJECTS/Null/scripts/verify-recovered-signing.sh $linuxPath $identity.certificateSha256
    if ($LASTEXITCODE -ne 0) { throw 'Portable key recovery verification failed.' }
    Copy-Item -LiteralPath (Join-Path $root 'packaging\android-release.json') -Destination (Join-Path $target 'PUBLIC-IDENTITY.json')
    [IO.File]::WriteAllText((Join-Path $target 'RECOVERY.txt'),"NULL Android signing recovery kit. Keep this encrypted PKCS12 file and the separately recorded password. Alias: null-release. Do not upload either private material or its password. The password is not Windows-account-bound. The exact USB copy passed public-certificate and private-key signing checks under Linux. Store the USB safely and retain the password offline.")
    $form=New-Object Windows.Forms.Form
    $form.Text='NULL signing recovery — private password'
    $form.ClientSize=New-Object Drawing.Size(720,245)
    $form.StartPosition='CenterScreen'
    $label=New-Object Windows.Forms.Label
    $label.SetBounds(20,15,680,65)
    $label.Text="The encrypted signing key is verified on your USB drive. Save this password separately, on paper or another offline secure store. Do not send it in chat or screenshot this window. The USB alone is not sufficient."
    $field=New-Object Windows.Forms.TextBox
    $field.SetBounds(20,92,680,30)
    $field.ReadOnly=$true
    $field.UseSystemPasswordChar=$true
    $field.Text=$env:NULL_RECOVERY_PASSWORD
    $reveal=New-Object Windows.Forms.CheckBox
    $reveal.SetBounds(20,137,330,25)
    $reveal.Text='Reveal password on this private screen'
    $reveal.Add_CheckedChanged({$field.UseSystemPasswordChar=!$reveal.Checked})
    $saved=New-Object Windows.Forms.CheckBox
    $saved.SetBounds(20,180,470,28)
    $saved.Text='I have saved the password separately from the USB'
    $form.Controls.AddRange(@($label,$field,$reveal,$saved))
    [void]$form.ShowDialog()
    $ack=$saved.Checked
    $field.Clear();$form.Dispose()
    Write-Output "Verified encrypted signing backup saved to $target"
    if (!$ack) { throw 'USB recovery verified; offline password preservation still needs owner confirmation.' }
    Write-Output 'Owner confirmed separate offline password preservation.'
} finally {
    $env:NULL_RECOVERY_PASSWORD=$priorPassword
    $env:WSLENV=$priorWslenv
    if ($bytes) { [Array]::Clear($bytes,0,$bytes.Length) }
}
