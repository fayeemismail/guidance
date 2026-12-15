# Redraws Tamam's launcher icons: a gold crescent holding a check mark.
# Run from the project folder:
#   powershell -ExecutionPolicy Bypass -File tool/generate_icons.ps1
# The Android vector icons in res/drawable use the same 108-unit geometry.
Add-Type -AssemblyName System.Drawing
$root = Split-Path -Parent $PSScriptRoot

# Visible: units of the 108-unit canvas that fill the icon (smaller = larger mark).
function New-Master([double]$Visible) {
    $size = 2048
    $bitmap = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($bitmap)
    $g.SmoothingMode = 'AntiAlias'
    $forest = [System.Drawing.ColorTranslator]::FromHtml('#163D32')
    $gold = [System.Drawing.ColorTranslator]::FromHtml('#D9B871')
    $cream = [System.Drawing.ColorTranslator]::FromHtml('#F8F6F0')
    $g.Clear($forest)
    $scale = $size / $Visible
    $g.ScaleTransform($scale, $scale)
    $g.TranslateTransform(($Visible - 108) / 2, ($Visible - 108) / 2)
    $goldBrush = New-Object System.Drawing.SolidBrush $gold
    $forestBrush = New-Object System.Drawing.SolidBrush $forest
    $g.FillEllipse($goldBrush, 26, 28, 52, 52)
    $g.FillEllipse($forestBrush, 40, 27, 42, 42)
    $pen = New-Object System.Drawing.Pen $cream, 5.5
    $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
    [System.Drawing.PointF[]]$check = @(
        (New-Object System.Drawing.PointF 51, 48.5),
        (New-Object System.Drawing.PointF 58.5, 56),
        (New-Object System.Drawing.PointF 73.5, 40.5))
    $g.DrawLines($pen, $check)
    $g.Dispose()
    return $bitmap
}

function Save-Icon($Master, [int]$Size, [string]$Path) {
    # 24-bit output: the App Store rejects icons with an alpha channel.
    $out = New-Object System.Drawing.Bitmap $Size, $Size, ([System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($out)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.PixelOffsetMode = 'HighQuality'
    $attributes = New-Object System.Drawing.Imaging.ImageAttributes
    $attributes.SetWrapMode('TileFlipXY')
    $target = New-Object System.Drawing.Rectangle 0, 0, $Size, $Size
    $g.DrawImage($Master, $target, 0, 0, $Master.Width, $Master.Height, 'Pixel', $attributes)
    $g.Dispose()
    $out.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose()
}

$master = New-Master 76
$ios = Join-Path $root 'ios/Runner/Assets.xcassets/AppIcon.appiconset'
Get-ChildItem $ios -Filter 'Icon-App-*.png' | ForEach-Object {
    if ($_.Name -match 'Icon-App-([\d.]+)x[\d.]+@(\d)x') {
        $pixels = [int]([double]::Parse($Matches[1], [cultureinfo]::InvariantCulture) * [int]$Matches[2])
        Save-Icon $master $pixels $_.FullName
    }
}
$densities = @{ mdpi = 48; hdpi = 72; xhdpi = 96; xxhdpi = 144; xxxhdpi = 192 }
foreach ($density in $densities.Keys) {
    Save-Icon $master $densities[$density] (Join-Path $root "android/app/src/main/res/mipmap-$density/ic_launcher.png")
}
New-Item -ItemType Directory -Force (Join-Path $root 'store') | Out-Null
Save-Icon $master 512 (Join-Path $root 'store/play-store-icon-512.png')
$master.Dispose()
Write-Output 'Icons generated.'
