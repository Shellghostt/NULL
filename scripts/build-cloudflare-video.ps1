# Offline narration and explanatory graphics. Uses existing Windows/VLC tools.
param([string]$Vlc = 'C:\Program Files\VideoLAN\VLC\vlc.exe')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Speech
Add-Type -Path (Join-Path $PSScriptRoot 'video-avi.cs')
$root = Split-Path $PSScriptRoot -Parent
$work = Join-Path $root ('.local\video-' + [Guid]::NewGuid().ToString('N'))
$media = Join-Path $root 'docs\media'
New-Item -ItemType Directory -Path $work -Force | Out-Null
$scenes = Get-Content (Join-Path $media 'cloudflare-scenes.json') -Raw | ConvertFrom-Json
$posters = @(); $waves = @(); $seconds = @(); $elapsed = 0
$vtt = New-Object Text.StringBuilder
[void]$vtt.AppendLine("WEBVTT`n")
$transcript = New-Object Text.StringBuilder
[void]$transcript.AppendLine("# NULL Cloudflare walkthrough`n`nNarrated explanatory graphics; not a live dashboard recording. No real credentials or music. Follow [the complete guide](../cloudflare.md) for prerequisites and exact commands.`n")
function Stamp([double]$time) { ([TimeSpan]::FromSeconds($time)).ToString('hh\:mm\:ss\.fff') }
function Brush([string]$hex) { New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml($hex)) }
function Text($g, [string]$text, [int]$x, [int]$y, [int]$width, [int]$height, [float]$size, [string]$color, [bool]$bold=$false, [string]$family='Segoe UI') {
    $style = if ($bold) { [Drawing.FontStyle]::Bold } else { [Drawing.FontStyle]::Regular }
    $font = New-Object Drawing.Font($family, $size, $style, [Drawing.GraphicsUnit]::Pixel)
    $brush = Brush $color
    try { $g.DrawString($text, $font, $brush, [Drawing.RectangleF]::new($x,$y,$width,$height)) }
    finally { $font.Dispose(); $brush.Dispose() }
}
for ($i=0; $i -lt $scenes.Count; $i++) {
    $scene=$scenes[$i]
    $wav=Join-Path $work "scene-$i.wav"
    $speaker=New-Object Speech.Synthesis.SpeechSynthesizer
    try {
        $speaker.SelectVoice('Microsoft Zira Desktop')
        $speaker.Rate=1
        $format=New-Object Speech.AudioFormat.SpeechAudioFormatInfo(22050,[Speech.AudioFormat.AudioBitsPerSample]::Sixteen,[Speech.AudioFormat.AudioChannel]::Mono)
        $speaker.SetOutputToWaveFile($wav,$format)
        $speaker.Speak([string]$scene.narration)
    } finally { $speaker.Dispose() }
    $pcm=[NullWalkthroughAvi]::WaveData($wav)
    $duration=[int][Math]::Ceiling($pcm.Length/44100.0)+2
    $waves += $wav; $seconds += $duration
    $bitmap=New-Object Drawing.Bitmap(1280,720)
    $g=[Drawing.Graphics]::FromImage($bitmap)
    try {
        $g.SmoothingMode='AntiAlias'; $g.TextRenderingHint='AntiAliasGridFit'
        $g.Clear([Drawing.ColorTranslator]::FromHtml('#090B0D'))
        $accent=Brush '#A5B8D0'; $panel=Brush '#171C23'
        try { $g.FillRectangle($accent,56,78,5,40); $g.FillRectangle($panel,56,398,1168,158) }
        finally { $accent.Dispose(); $panel.Dispose() }
        Text $g $scene.eyebrow 80 84 1120 35 22 '#A5B8D0' $true
        Text $g $scene.title 56 142 1168 70 43 '#F1F3F5' $true
        for ($line=0; $line -lt $scene.lines.Count; $line++) {
            Text $g ('0'+($line+1)) 56 (238+$line*48) 46 40 21 '#A5B8D0' $true
            Text $g $scene.lines[$line] 112 (234+$line*48) 1100 42 27 '#D5DAE0'
        }
        Text $g $scene.command 78 420 1120 126 21 '#E2EAF4' $false 'Consolas'
        Text $g 'FREE-TIER GUIDE / SYNTHETIC DATA PREVIEW' 56 602 1000 34 18 '#A5B8D0'
        Text $g ("$($i+1) / $($scenes.Count)") 1120 602 105 34 18 '#A5B8D0'
        $logo=[Drawing.Image]::FromFile((Join-Path $root 'design\branding\null-app-icon.png'))
        try { $g.DrawImage($logo,1168,44,56,56) } finally { $logo.Dispose() }
        $progress=Brush '#A5B8D0'; try { $g.FillRectangle($progress,56,660,[int](1168*($i+1)/$scenes.Count),4) } finally { $progress.Dispose() }
        $poster=Join-Path $work "scene-$i.jpg"
        $bitmap.Save($poster,[Drawing.Imaging.ImageFormat]::Jpeg)
        if ($i -eq 0) { $bitmap.Save((Join-Path $media 'cloudflare-poster.png'),[Drawing.Imaging.ImageFormat]::Png) }
        $posters += $poster
    } finally { $g.Dispose(); $bitmap.Dispose() }
    # Short caption cues keep the narration readable without covering the frame.
    $sentences = @([regex]::Split([string]$scene.narration, '(?<=[.!?])\s+') | Where-Object { $_ })
    $speechDuration=$pcm.Length/44100.0; $cursor=[double]$elapsed
    foreach ($sentence in $sentences) {
        $cueDuration=$speechDuration*$sentence.Length/(([string]$scene.narration).Length-($sentences.Count-1))
        [void]$vtt.AppendLine("$(Stamp $cursor) --> $(Stamp ($cursor+$cueDuration))`n$sentence`n")
        $cursor += $cueDuration
    }
    [void]$transcript.AppendLine("## $($scene.title)`n`n$($scene.narration)`n")
    $elapsed += $duration
}
[IO.File]::WriteAllText((Join-Path $media 'null-cloudflare-quickstart.vtt'),$vtt.ToString(),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $media 'cloudflare-walkthrough.md'),$transcript.ToString(),[Text.UTF8Encoding]::new($false))
$avi=Join-Path $work 'walkthrough.avi'
[NullWalkthroughAvi]::Write($avi,[string[]]$posters,[string[]]$waves,[int[]]$seconds)
$output=Join-Path $work 'null-cloudflare-quickstart.mp4'
$destination=$output.Replace('\','/')
$sout="#transcode{vcodec=h264,venc=x264{preset=veryfast},vb=900,acodec=mp4a,ab=64,channels=1,samplerate=22050}:std{access=file,mux=mp4,dst='$destination'}"
$vlcArguments=@('--intf=dummy','--no-one-instance','--no-video-title-show','--no-repeat','--no-loop','--no-media-library',('"'+$avi+'"'),('--sout="'+$sout+'"'),'vlc://quit')
$process=Start-Process -FilePath $Vlc -ArgumentList $vlcArguments -WindowStyle Hidden -PassThru -Wait
if ($process.ExitCode -ne 0 -or !(Test-Path -LiteralPath $output) -or (Get-Item -LiteralPath $output).Length -lt 10000) { throw 'Video export failed; review retained local source AVI.' }
Copy-Item -LiteralPath $output -Destination (Join-Path $media 'null-cloudflare-quickstart.mp4') -Force
Write-Output "Narrated walkthrough exported: $elapsed seconds; $($scenes.Count) scenes. Intermediate media retained locally."
