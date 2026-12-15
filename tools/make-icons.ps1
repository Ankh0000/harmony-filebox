[CmdletBinding()]
param(
    [string]$OutDir = (Join-Path (Split-Path -Parent $PSScriptRoot) 'entry\src\main\resources\base\media')
)

# 生成低版本设备用的文件类型图标（白色剪影 + 透明底，运行时由 Image.fillColor 着色）。
# SymbolGlyph 与 sys.symbol.* 资源从 API 11 才有，兼容版本降到 4.0（API 10）后改用这些 PNG。
# 96x96、四周留 8px，线条统一 6px，和系统符号图标的视觉粗细接近。

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$size = 96
$white = [System.Drawing.Color]::White
$clear = [System.Drawing.Color]::Transparent

function New-Icon {
    $bmp = New-Object System.Drawing.Bitmap($size, $size, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    return @{ Bitmap = $bmp; Graphics = $g }
}

function New-Brush([System.Drawing.Color]$color) {
    return New-Object System.Drawing.SolidBrush($color)
}

function New-Pen([double]$width) {
    $pen = New-Object System.Drawing.Pen($white, [single]$width)
    $pen.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
    $pen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    return $pen
}

function New-RoundedRect([double]$x, [double]$y, [double]$w, [double]$h, [double]$r) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $path.AddArc([single]$x, [single]$y, [single](2 * $r), [single](2 * $r), 180, 90)
    $path.AddArc([single]($x + $w - 2 * $r), [single]$y, [single](2 * $r), [single](2 * $r), 270, 90)
    $path.AddArc([single]($x + $w - 2 * $r), [single]($y + $h - 2 * $r), [single](2 * $r), [single](2 * $r), 0, 90)
    $path.AddArc([single]$x, [single]($y + $h - 2 * $r), [single](2 * $r), [single](2 * $r), 90, 90)
    $path.CloseFigure()
    return $path
}

function New-Polygon([double[][]]$points) {
    $path = New-Object System.Drawing.Drawing2D.GraphicsPath
    $flat = New-Object 'System.Collections.Generic.List[System.Drawing.PointF]'
    foreach ($p in $points) { $flat.Add((New-Object System.Drawing.PointF([single]$p[0], [single]$p[1]))) }
    $path.AddPolygon($flat.ToArray())
    return $path
}

function Save-Icon($icon, [string]$name) {
    $path = Join-Path $OutDir ($name + '.png')
    $icon.Bitmap.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    $icon.Graphics.Dispose()
    $icon.Bitmap.Dispose()
    Write-Host "已生成 $path"
}

function Clear-Hole($g, $path) {
    $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceCopy
    $g.FillPath((New-Brush $clear), $path)
    $g.CompositingMode = [System.Drawing.Drawing2D.CompositingMode]::SourceOver
}

if (-not (Test-Path -LiteralPath $OutDir)) { throw "输出目录不存在：$OutDir" }

# 文件夹：标签页 + 主体
$icon = New-Icon
$g = $icon.Graphics
$g.FillPath((New-Brush $white), (New-RoundedRect 8 18 38 22 6))
$g.FillPath((New-Brush $white), (New-RoundedRect 8 30 80 52 8))
Save-Icon $icon 'ic_folder'

# 图片：相框 + 太阳 + 山
$icon = New-Icon
$g = $icon.Graphics
$g.DrawPath((New-Pen 6), (New-RoundedRect 11 19 74 58 9))
$g.FillEllipse((New-Brush $white), 56, 28, 14, 14)
$g.FillPath((New-Brush $white), (New-Polygon @(@(19, 70), @(36, 48), @(50, 62), @(60, 54), @(77, 70))))
Save-Icon $icon 'ic_picture'

# 文档（带文字行）
$icon = New-Icon
$g = $icon.Graphics
$page = New-Polygon @(@(22, 10), @(60, 10), @(76, 26), @(76, 86), @(22, 86))
$g.DrawPath((New-Pen 6), $page)
$g.DrawLines((New-Pen 5), [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF(60, 12)), (New-Object System.Drawing.PointF(60, 26)), (New-Object System.Drawing.PointF(74, 26))))
$pen = New-Pen 5
foreach ($y in 44, 58, 72) { $g.DrawLine($pen, 34, $y, 64, $y) }
Save-Icon $icon 'ic_doc_text'

# 其他文件（空白页）
$icon = New-Icon
$g = $icon.Graphics
$page = New-Polygon @(@(22, 10), @(60, 10), @(76, 26), @(76, 86), @(22, 86))
$g.DrawPath((New-Pen 6), $page)
$g.DrawLines((New-Pen 5), [System.Drawing.PointF[]]@(
    (New-Object System.Drawing.PointF(60, 12)), (New-Object System.Drawing.PointF(60, 26)), (New-Object System.Drawing.PointF(74, 26))))
Save-Icon $icon 'ic_doc'

# 音频：音符
$icon = New-Icon
$g = $icon.Graphics
$g.FillEllipse((New-Brush $white), 20, 56, 24, 18)
$g.DrawLine((New-Pen 6), 42, 64, 42, 18)
$g.FillPath((New-Brush $white), (New-Polygon @(@(40, 16), @(72, 27), @(72, 40), @(40, 29))))
Save-Icon $icon 'ic_music'

# 视频：胶片框 + 播放三角
$icon = New-Icon
$g = $icon.Graphics
$g.DrawPath((New-Pen 6), (New-RoundedRect 11 22 74 52 9))
$g.FillPath((New-Brush $white), (New-Polygon @(@(40, 35), @(40, 61), @(63, 48))))
Save-Icon $icon 'ic_video'

# 压缩包：箱体 + 提手孔
$icon = New-Icon
$g = $icon.Graphics
$g.FillPath((New-Brush $white), (New-RoundedRect 8 22 80 18 5))
$g.FillPath((New-Brush $white), (New-RoundedRect 12 36 72 46 6))
Clear-Hole $g (New-RoundedRect 34 52 28 14 4)
Save-Icon $icon 'ic_archivebox'

# 搜索：放大镜
$icon = New-Icon
$g = $icon.Graphics
$g.DrawEllipse((New-Pen 7), 16, 16, 50, 50)
$g.DrawLine((New-Pen 9), 60, 60, 82, 82)
Save-Icon $icon 'ic_search'

# 刷新：环形箭头
$icon = New-Icon
$g = $icon.Graphics
$g.DrawArc((New-Pen 8), 22, 24, 52, 52, 20, 300)
$g.FillPath((New-Brush $white), (New-Polygon @(@(78.2, 45.5), @(76.3, 26.2), @(59.5, 40.4))))
Save-Icon $icon 'ic_refresh'
