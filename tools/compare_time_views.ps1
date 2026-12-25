param(
    [Parameter(Mandatory=$true)][string]$InputJson,
    [Parameter(Mandatory=$true)][string]$Captures,
    [Parameter(Mandatory=$true)][string]$Output
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$points = Get-Content -LiteralPath $InputJson -Raw -Encoding UTF8 | ConvertFrom-Json
$rendered = Get-Content -LiteralPath (Join-Path $Captures 'captures.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$byId = @{}
foreach ($r in $rendered) { $byId[[string]$r.id] = $r }
$null = New-Item -ItemType Directory -Force -Path $Output
$width = 1600; $rowHeight = 486; $titleHeight = 66; $perPage = 4
$font = [Drawing.Font]::new('Segoe UI', 19)
$small = [Drawing.Font]::new('Segoe UI', 13)
$brush = [Drawing.SolidBrush]::new([Drawing.Color]::White)
$accent = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(27,37,75))
$gray = [Drawing.SolidBrush]::new([Drawing.Color]::FromArgb(55,61,72))
function Draw-Fit([Drawing.Graphics]$gfx, [string]$path, [int]$x, [int]$y, [int]$w, [int]$h, [double]$aspect = 0) {
    $im = [Drawing.Image]::FromFile($path)
    try {
        # Centre crop only to compare identical aspect ratios. The original
        # Godot frame remains untouched in Captures.
        $sw = $im.Width; $sh = $im.Height
        if ($aspect -gt 0) {
            if ($sw / $sh -gt $aspect) { $sw = [int]($sh * $aspect) }
            else { $sh = [int]($sw / $aspect) }
        }
        $sourceRect = [Drawing.Rectangle]::new([int](($im.Width-$sw)/2),[int](($im.Height-$sh)/2),$sw,$sh)
        $factor = [Math]::Min($w / $sw, $h / $sh)
        $dw = [int]($sw * $factor); $dh = [int]($sh * $factor)
        $rect = [Drawing.Rectangle]::new([int]($x + ($w-$dw)/2), [int]($y+($h-$dh)/2), $dw, $dh)
        $gfx.DrawImage($im,$rect,$sourceRect,[Drawing.GraphicsUnit]::Pixel)
    } finally { $im.Dispose() }
}
try {
    for ($i=0; $i -lt $points.Count; $i += $perPage) {
        $group = @($points[$i..([Math]::Min($points.Count-1, $i+$perPage-1))])
        $height = $titleHeight + $group.Count*$rowHeight
        $bmp = [Drawing.Bitmap]::new($width,$height)
        $gfx = [Drawing.Graphics]::FromImage($bmp)
        try {
            $gfx.Clear([Drawing.Color]::FromArgb(235,235,230)); $gfx.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $gfx.FillRectangle($accent,0,0,$width,$titleHeight)
            $gfx.DrawString('SUBIDA AL TIME · comparación geográfica', $font, $brush, 16, 8)
            $gfx.DrawString('Mapillary · CC BY-SA 4.0  |  Godot 4.7.2 · cámara de inspección; GPS al carril, altura/FOV/pitch estimados', $small, $brush, 18, 38)
            for ($n=0; $n -lt $group.Count; $n++) {
                $p = $group[$n]; $r = $byId[[string]$p.id]
                if ($null -eq $r) { throw "No existe captura $($p.id)" }
                $y = $titleHeight + $n*$rowHeight
                $gfx.FillRectangle($gray,0,$y,$width,40)
                $text = ('#{0:000} | PK {1:N0} m | rumbo {2:N1}° | ajuste GPS {3:N1} m | ID {4}' -f $p.index,$p.chainage_m,$r.heading_deg,$r.gps_lateral_adjustment_m,$p.id)
                $gfx.DrawString($text,$small,$brush,16,$y+10)
                $gfx.DrawString('Foto real — Mapillary', $small,$accent,16,$y+47)
                $gfx.DrawString('Godot · recorte central al formato de foto', $small,$accent,816,$y+47)
                Draw-Fit $gfx ([string]$p.image_path) 10 ($y+75) 780 400
                $reference = [Drawing.Image]::FromFile([string]$p.image_path)
                try { $aspect = $reference.Width / $reference.Height } finally { $reference.Dispose() }
                Draw-Fit $gfx (Join-Path $Captures $r.game) 810 ($y+75) 780 400 $aspect
            }
            $name = 'time-comparison-{0:00}.png' -f (1+[int]($i/$perPage))
            $bmp.Save((Join-Path $Output $name),[Drawing.Imaging.ImageFormat]::Png)
            Write-Output "Saved $name"
        } finally { $gfx.Dispose(); $bmp.Dispose() }
    }
} finally { $font.Dispose(); $small.Dispose(); $brush.Dispose(); $accent.Dispose(); $gray.Dispose() }
