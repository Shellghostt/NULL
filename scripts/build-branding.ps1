# Deterministic native/vector implementation of the owner's approved logo concept.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$projectRoot = Split-Path $PSScriptRoot -Parent
$brandRoot = Join-Path $projectRoot 'design\branding'
New-Item -ItemType Directory -Force -Path $brandRoot | Out-Null
$ink = '#090B0D'
$blue = '#A5B8D0'
function Point-Text([double]$Radius, [double]$Angle) {
    $radians = $Angle * [Math]::PI / 180
    $x = (256 + $Radius * [Math]::Cos($radians)).ToString('0.###', [Globalization.CultureInfo]::InvariantCulture)
    $y = (256 + $Radius * [Math]::Sin($radians)).ToString('0.###', [Globalization.CultureInfo]::InvariantCulture)
    return "$x $y"
}
$arcs = foreach ($startAngle in @(-31,149)) {
    $endAngle = $startAngle + 152
    "M$(Point-Text 172 $startAngle) A172 172 0 0 1 $(Point-Text 172 $endAngle) L$(Point-Text 116 $endAngle) A116 116 0 0 0 $(Point-Text 116 $startAngle) Z"
}
$slash = 'M94 378 L378 94 L418 134 L134 418 Z'
$paths = @($arcs) + @($slash)
$glyphSvg = ($paths | ForEach-Object { "<path d=`"$_`"/>" }) -join ''
$svgOpen = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512">'
[IO.File]::WriteAllText((Join-Path $brandRoot 'null-mark.svg'), "$svgOpen<g fill=`"$ink`">$glyphSvg</g></svg>")
[IO.File]::WriteAllText((Join-Path $brandRoot 'null-app-icon.svg'), "$svgOpen<rect width=`"512`" height=`"512`" rx=`"112`" fill=`"$blue`"/><g fill=`"$ink`">$glyphSvg</g></svg>")
# Original outlined lettering, with no external font dependency.
$letters = 'M0 96V0H18L68 65V0H86V96H68L18 31V96Z M110 0H128V58C128 74 136 82 151 82S174 74 174 58V0H192V59C192 85 177 98 151 98S110 85 110 59Z M220 0H238V78H292V96H220Z M318 0H336V78H390V96H318Z'
foreach ($variant in @(@{Name='dark';Color=$ink},@{Name='light';Color='#F1F3F5'})) {
    $wordmark = "<svg xmlns=`"http://www.w3.org/2000/svg`" viewBox=`"0 0 540 128`"><g fill=`"$($variant.Color)`"><g transform=`"translate(4 4) scale(.23)`">$glyphSvg</g><path transform=`"translate(154 18) scale(.95)`" d=`"$letters`"/></g></svg>"
    [IO.File]::WriteAllText((Join-Path $brandRoot "null-lockup-$($variant.Name).svg"), $wordmark)
}
$glyph = [Drawing.Drawing2D.GraphicsPath]::new()
foreach ($angle in @(-31,149)) {
    $glyph.StartFigure()
    $glyph.AddArc(84,84,344,344,[single]$angle,[single]152)
    $glyph.AddArc(140,140,232,232,[single]($angle+152),[single]-152)
    $glyph.CloseFigure()
}
$glyph.AddPolygon([Drawing.PointF[]]@([Drawing.PointF]::new(94,378),[Drawing.PointF]::new(378,94),[Drawing.PointF]::new(418,134),[Drawing.PointF]::new(134,418)))
function Render-Icon([int]$Size) {
    $bitmap = [Drawing.Bitmap]::new($Size,$Size,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $graphics = [Drawing.Graphics]::FromImage($bitmap)
    $tile = [Drawing.Drawing2D.GraphicsPath]::new()
    $backgroundBrush = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($blue))
    $markBrush = [Drawing.SolidBrush]::new([Drawing.ColorTranslator]::FromHtml($ink))
    try {
        $graphics.Clear([Drawing.Color]::Transparent)
        $graphics.SmoothingMode = [Drawing.Drawing2D.SmoothingMode]::AntiAlias
        $graphics.PixelOffsetMode = [Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $graphics.ScaleTransform([single]($Size/512.0),[single]($Size/512.0))
        $tile.AddArc(0,0,224,224,180,90)
        $tile.AddArc(288,0,224,224,270,90)
        $tile.AddArc(288,288,224,224,0,90)
        $tile.AddArc(0,288,224,224,90,90)
        $tile.CloseFigure()
        $graphics.FillPath($backgroundBrush,$tile)
        $graphics.FillPath($markBrush,$glyph)
        return ,$bitmap
    } finally { $graphics.Dispose();$tile.Dispose();$backgroundBrush.Dispose();$markBrush.Dispose() }
}
try {
    $icon = Render-Icon 512
    try { $icon.Save((Join-Path $brandRoot 'null-app-icon.png'),[Drawing.Imaging.ImageFormat]::Png) } finally { $icon.Dispose() }
    $appBrand = Join-Path $projectRoot 'app\assets\branding'
    New-Item -ItemType Directory -Force -Path $appBrand | Out-Null
    Copy-Item -LiteralPath (Join-Path $brandRoot 'null-app-icon.png') -Destination (Join-Path $appBrand 'null-app-icon.png') -Force
    $resRoot = Join-Path $projectRoot 'app\android\app\src\main\res'
    foreach ($density in @{mdpi=48;hdpi=72;xhdpi=96;xxhdpi=144;xxxhdpi=192}.GetEnumerator()) {
        $icon = Render-Icon $density.Value
        try { $icon.Save((Join-Path $resRoot "mipmap-$($density.Key)\ic_launcher.png"),[Drawing.Imaging.ImageFormat]::Png) } finally { $icon.Dispose() }
    }
    $androidPaths = ($paths | ForEach-Object { "<path android:fillColor=`"$ink`" android:pathData=`"$_`"/>" }) -join ''
    $vector = "<vector xmlns:android=`"http://schemas.android.com/apk/res/android`" android:width=`"108dp`" android:height=`"108dp`" android:viewportWidth=`"512`" android:viewportHeight=`"512`"><group android:scaleX=`"0.72`" android:scaleY=`"0.72`" android:pivotX=`"256`" android:pivotY=`"256`">$androidPaths</group></vector>"
    [IO.File]::WriteAllText((Join-Path $resRoot 'drawable\null_icon_foreground.xml'),$vector)
    [IO.File]::WriteAllText((Join-Path $resRoot 'values\null_brand_colors.xml'),"<resources><color name=`"null_icon_background`">$blue</color></resources>")
    foreach ($api in @(26,33)) {
        $directory = Join-Path $resRoot "mipmap-anydpi-v$api"
        New-Item -ItemType Directory -Force -Path $directory | Out-Null
        $monochrome = if ($api -eq 33) { '<monochrome android:drawable="@drawable/null_icon_foreground"/>' } else { '' }
        [IO.File]::WriteAllText((Join-Path $directory 'ic_launcher.xml'),"<adaptive-icon xmlns:android=`"http://schemas.android.com/apk/res/android`"><background android:drawable=`"@color/null_icon_background`"/><foreground android:drawable=`"@drawable/null_icon_foreground`"/>$monochrome</adaptive-icon>")
    }
    $frames = foreach ($size in @(16,24,32,48,64,128,256)) {
        $icon = Render-Icon $size
        $stream = [IO.MemoryStream]::new()
        try { $icon.Save($stream,[Drawing.Imaging.ImageFormat]::Png); [pscustomobject]@{Size=$size;Bytes=$stream.ToArray()} }
        finally { $stream.Dispose();$icon.Dispose() }
    }
    $iconFile = Join-Path $projectRoot 'app\windows\runner\resources\app_icon.ico'
    $writer = [IO.BinaryWriter]::new([IO.File]::Create($iconFile))
    try {
        $writer.Write([uint16]0);$writer.Write([uint16]1);$writer.Write([uint16]$frames.Count)
        $offset = 6 + 16*$frames.Count
        foreach ($frame in $frames) {
            $dimension = if ($frame.Size -eq 256) { 0 } else { $frame.Size }
            $writer.Write([byte]$dimension);$writer.Write([byte]$dimension);$writer.Write([byte]0);$writer.Write([byte]0)
            $writer.Write([uint16]1);$writer.Write([uint16]32);$writer.Write([uint32]$frame.Bytes.Length);$writer.Write([uint32]$offset)
            $offset += $frame.Bytes.Length
        }
        foreach ($frame in $frames) { $writer.Write([byte[]]$frame.Bytes) }
    } finally { $writer.Dispose() }
} finally { $glyph.Dispose() }
Write-Output 'Brand master vectors, Android icons and Windows multi-resolution icon generated.'
