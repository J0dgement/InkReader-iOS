Add-Type -AssemblyName System.Drawing

$outPath = Join-Path $PSScriptRoot "..\InkReader\Assets.xcassets\AppIcon.appiconset\AppIcon.png"
$outPath = [System.IO.Path]::GetFullPath($outPath)

$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

# 1. Deep ink-blue gradient background (opaque 24-bit RGB for iOS App Store / actool compliance)
$rect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
$cTop = [System.Drawing.Color]::FromArgb(255, 38, 54, 72)
$cBottom = [System.Drawing.Color]::FromArgb(255, 20, 29, 40)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $cTop, $cBottom, 45.0)
$g.FillRectangle($bgBrush, $rect)

# Helper function for rounded rectangle path
function New-RoundedRectPath([float]$x, [float]$y, [float]$w, [float]$h, [float]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = $r * 2
    $path.AddArc($x, $y, $d, $d, 180, 90)
    $path.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $path.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $path.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $path.CloseFigure()
    return $path
}

# 2. Drop shadow + warm parchment book silhouette
$shadowPath = New-RoundedRectPath 242 178 556 690 56
$shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(90, 0, 0, 0))
$g.FillPath($shadowBrush, $shadowPath)

$bookRect = New-Object System.Drawing.RectangleF(232, 164, 556, 690)
$bookPath = New-RoundedRectPath 232 164 556 690 56
$bookBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $bookRect,
    [System.Drawing.Color]::FromArgb(255, 247, 239, 222),
    [System.Drawing.Color]::FromArgb(255, 233, 220, 195),
    60.0
)
$g.FillPath($bookBrush, $bookPath)

# Book left spine accent
$spinePen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(55, 80, 60, 40), 6)
$g.DrawLine($spinePen, 294, 174, 294, 844)

# 3. Main character "墨"
$fontName = "KaiTi"
$installed = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }
foreach ($candidate in @("STKaiti", "KaiTi", "SimSun", "Microsoft YaHei")) {
    if ($installed -contains $candidate) {
        $fontName = $candidate
        break
    }
}

$mainFont = New-Object System.Drawing.Font($fontName, 250, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$inkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 42, 36, 33))
$sf = New-Object System.Drawing.StringFormat
$sf.Alignment = [System.Drawing.StringAlignment]::Center
$sf.LineAlignment = [System.Drawing.StringAlignment]::Center
$textRect = New-Object System.Drawing.RectangleF(260, 200, 520, 470)
$g.DrawString([string][char]0x58A8, $mainFont, $inkBrush, $textRect, $sf)

# 4. Vermilion red seal stamp "阅"
$sealPath = New-RoundedRectPath 595 660 124 124 22
$sealBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 186, 54, 44))
$g.FillPath($sealBrush, $sealPath)

$sealFont = New-Object System.Drawing.Font($fontName, 74, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 250, 246, 240))
$sealRect = New-Object System.Drawing.RectangleF(595, 662, 124, 124)
$g.DrawString([string][char]0x9605, $sealFont, $whiteBrush, $sealRect, $sf)

$bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)

$g.Dispose()
$bmp.Dispose()
Write-Output "Generated AppIcon at: $outPath"
