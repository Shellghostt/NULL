# Private local operator UI: never prints or saves the raw one-time grant.
param()
$ErrorActionPreference = 'Stop'
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    throw 'Run with powershell.exe -STA -File scripts/new-owner-setup.ps1.'
}
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$projectRoot = Split-Path $PSScriptRoot -Parent
$outputDirectory = Join-Path $projectRoot '.local\cloudflare'
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
$raw = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $rng.GetBytes($raw)
    $grant = [Convert]::ToBase64String($raw).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    $digest = ([BitConverter]::ToString($sha.ComputeHash($raw))).Replace('-', '').ToLowerInvariant()
    $expires = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 900
    $sqlPath = Join-Path $outputDirectory ('owner-setup-' + [Guid]::NewGuid().ToString('N') + '.sql')
    $sql = "UPDATE sync_state SET setup_hash='$digest', setup_expires=$expires WHERE id=1 AND NOT EXISTS (SELECT 1 FROM sync_accounts) AND (setup_hash IS NULL OR setup_expires <= unixepoch());"
    [IO.File]::WriteAllText($sqlPath, $sql, [Text.UTF8Encoding]::new($false))
    Write-Output "Public digest/expiry SQL only: $sqlPath"
    Write-Output 'Apply this file to the intended empty D1 database in a second terminal. Grant expires in 15 minutes. Raw grant remains only in the private dialog.'
    $form = New-Object Windows.Forms.Form
    $form.Text = 'NULL — private owner setup grant'
    $form.ClientSize = New-Object Drawing.Size(620, 245)
    $form.StartPosition = 'CenterScreen'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $label = New-Object Windows.Forms.Label
    $label.SetBounds(20, 16, 580, 76)
    $label.Text = "Apply the generated SQL to your empty D1 database, then paste this grant only into NULL's Owner setup grant field. It expires after 15 minutes. Do not record or screenshot this window. Clipboard history may retain copied values."
    $field = New-Object Windows.Forms.TextBox
    $field.SetBounds(20, 102, 580, 28)
    $field.ReadOnly = $true
    $field.UseSystemPasswordChar = $true
    $field.Text = $grant
    $reveal = New-Object Windows.Forms.CheckBox
    $reveal.SetBounds(20, 143, 250, 24)
    $reveal.Text = 'Reveal for manual entry (private screen)'
    $reveal.Add_CheckedChanged({ $field.UseSystemPasswordChar = !$reveal.Checked })
    $copy = New-Object Windows.Forms.Button
    $copy.SetBounds(20, 183, 230, 36)
    $copy.Text = 'Copy grant for 30 seconds'
    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 30000
    $clearClipboard = {
        try {
            if ([Windows.Forms.Clipboard]::ContainsText() -and [Windows.Forms.Clipboard]::GetText() -ceq $field.Text) {
                [Windows.Forms.Clipboard]::Clear()
            }
        } catch { }
        $timer.Stop()
    }
    $timer.Add_Tick($clearClipboard)
    $copy.Add_Click({
        try { [Windows.Forms.Clipboard]::SetText($field.Text); $timer.Stop(); $timer.Start() }
        catch { [Windows.Forms.MessageBox]::Show('Clipboard unavailable. Use manual entry on a private screen.') | Out-Null }
    })
    $form.Controls.AddRange(@($label, $field, $reveal, $copy))
    $form.Add_FormClosing($clearClipboard)
    [void]$form.ShowDialog()
} finally {
    if ($timer) { $timer.Dispose() }
    if ($field) { $field.Clear() }
    if ($form) { $form.Dispose() }
    [Array]::Clear($raw, 0, $raw.Length)
    $grant = $null
    $sha.Dispose()
    $rng.Dispose()
}
