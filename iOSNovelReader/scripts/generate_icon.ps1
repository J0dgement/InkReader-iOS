Add-Type -AssemblyName System.Drawing

$outPath = Join-Path $PSScriptRoot "..\InkReader\Assets.xcassets\AppIcon.appiconset\AppIcon.png"
$outPath = [System.IO.Path]::GetFullPath($outPath)

$size = 1024
$bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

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

function Fill-RadialGlow($graphics, [float]$cx, [float]$cy, [float]$radius, $centerColor) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddEllipse($cx - $radius, $cy - $radius, $radius * 2, $radius * 2)
    $pgb = New-Object System.Drawing.Drawing2D.PathGradientBrush($path)
    $pgb.CenterColor = $centerColor
    $pgb.SurroundColors = @([System.Drawing.Color]::FromArgb(0, $centerColor.R, $centerColor.G, $centerColor.B))
    $graphics.FillPath($pgb, $path)
    $pgb.Dispose()
    $path.Dispose()
}

# 1. Deep liquid aurora backdrop
$rect = New-Object System.Drawing.Rectangle(0, 0, $size, $size)
$bgBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $rect,
    [System.Drawing.Color]::FromArgb(255, 22, 42, 68),
    [System.Drawing.Color]::FromArgb(255, 13, 22, 36),
    55.0
)
$g.FillRectangle($bgBrush, $rect)

# Aurora light orbs behind glass
Fill-RadialGlow $g 240 210 460 ([System.Drawing.Color]::FromArgb(165, 86, 178, 255))
Fill-RadialGlow $g 820 790 460 ([System.Drawing.Color]::FromArgb(140, 128, 108, 245))
Fill-RadialGlow $g 780 230 340 ([System.Drawing.Color]::FromArgb(115, 76, 214, 186))

# 2. Soft ambient shadow under frosted glass book
$shadowPath = New-RoundedRectPath 238 192 560 676 74
$shadowBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(100, 6, 12, 22))
$g.FillPath($shadowBrush, $shadowPath)

# 3. Translucent Liquid Glass book slab
$bookRect = New-Object System.Drawing.RectangleF(228, 166, 568, 684)
$bookPath = New-RoundedRectPath 228 166 568 684 74

$glassFill = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $bookRect,
    [System.Drawing.Color]::FromArgb(210, 244, 248, 255),
    [System.Drawing.Color]::FromArgb(150, 214, 232, 248),
    50.0
)
$g.FillPath($glassFill, $bookPath)

# Curved top-left specular sheen inside glass
$g.SetClip($bookPath)
$sheenRect = New-Object System.Drawing.RectangleF(228, 166, 568, 320)
$sheenBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $sheenRect,
    [System.Drawing.Color]::FromArgb(145, 255, 255, 255),
    [System.Drawing.Color]::FromArgb(0, 255, 255, 255),
    90.0
)
$g.FillRectangle($sheenBrush, $sheenRect)

# Frosted left book spine groove
$spineRect = New-Object System.Drawing.RectangleF(228, 166, 62, 684)
$spineBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(60, 255, 255, 255))
$g.FillRectangle($spineBrush, $spineRect)
$spineLine = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(75, 40, 65, 95), 4)
$g.DrawLine($spineLine, 290, 166, 290, 850)
$g.ResetClip()

# 4. Crisp Fresnel specular rim highlight around glass book
$rimBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $bookRect,
    [System.Drawing.Color]::FromArgb(245, 255, 255, 255),
    [System.Drawing.Color]::FromArgb(120, 185, 225, 255),
    45.0
)
$rimPen = New-Object System.Drawing.Pen($rimBrush, 7)
$g.DrawPath($rimPen, $bookPath)

# 5. Main character "墨"
$fontName = "KaiTi"
$installed = (New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object { $_.Name }
foreach ($candidate in @("STKaiti", "KaiTi", "SimSun", "Microsoft YaHei")) {
    if ($installed -contains $candidate) {
        $fontName = $candidate
        break
    }
}

$mainFont = New-Object System.Drawing.Font($fontName, 256, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$inkBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(235, 22, 34, 48))
$sf = New-Object System.Drawing.StringFormat
$sf.Alignment = [System.Drawing.StringAlignment]::Center
$sf.LineAlignment = [System.Drawing.StringAlignment]::Center
$textRect = New-Object System.Drawing.RectangleF(264, 200, 512, 460)
$g.DrawString([string][char]0x58A8, $mainFont, $inkBrush, $textRect, $sf)

# 6. Translucent coral-vermilion glass seal "阅"
$sealRect = New-Object System.Drawing.RectangleF(590, 656, 130, 130)
$sealPath = New-RoundedRectPath 590 656 130 130 34
$sealBrush = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
    $sealRect,
    [System.Drawing.Color]::FromArgb(225, 224, 76, 66),
    [System.Drawing.Color]::FromArgb(210, 172, 42, 46),
    55.0
)
$g.FillPath($sealBrush, $sealPath)

$sealRim = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(190, 255, 228, 224), 3.5)
$g.DrawPath($sealRim, $sealPath)

$sealFont = New-Object System.Drawing.Font($fontName, 74, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
$whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 255, 252, 248))
$g.DrawString([string][char]0x9605, $sealFont, $whiteBrush, $sealRect, $sf)

$bmp.Save($outPath, [System.Drawing.Imaging.ImageFormat]::Png)

$g.Dispose()
$bmp.Dispose()
Write-Output "Generated Liquid Glass AppIcon at: $outPath"
