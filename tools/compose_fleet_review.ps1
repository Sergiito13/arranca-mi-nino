param(
    [Parameter(Mandatory=$true)][string]$Captures,
    [Parameter(Mandatory=$true)][string]$References,
    [string]$Output = $Captures
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$Captures = (Resolve-Path -LiteralPath $Captures).Path
$References = (Resolve-Path -LiteralPath $References).Path
[IO.Directory]::CreateDirectory($Output) | Out-Null
$Output = (Resolve-Path -LiteralPath $Output).Path
$items = @(
    @{id='dyna'; label='Toyota Dyna 150'; source='dyna\image(1).jpeg' },
    @{id='bus_tilp'; label='Guagua TILP'; source='bus\image.jpeg' },
    @{id='lancia_037'; label='Lancia 037'; source='lancia\image(3).jpeg' },
    @{id='corsa_cicar'; label='Opel Corsa CICAR — Thrixel'; source='corsa\image(2).jpeg' }
)
$views = @(
    @{name='front-three-quarter'; label='Tres cuartos delantera' },
    @{name='rear-three-quarter'; label='Tres cuartos trasera' },
    @{name='front'; label='Frente' },
    @{name='side'; label='Lateral' },
    @{name='rear'; label='Trasera' }
)
$fontTitle = New-Object Drawing.Font('Segoe UI', 40, [Drawing.FontStyle]::Bold)
$fontLabel = New-Object Drawing.Font('Segoe UI', 24, [Drawing.FontStyle]::Bold)
$fontInfo = New-Object Drawing.Font('Segoe UI', 19)
$brush = New-Object Drawing.SolidBrush([Drawing.Color]::FromArgb(245,245,245))
function Draw-ImageFit($graphics, [string]$path, [Drawing.Rectangle]$bounds) {
    $source = [Drawing.Image]::FromFile($path)
    try {
        $scale = [Math]::Min($bounds.Width / [double]$source.Width, $bounds.Height / [double]$source.Height)
        $w = [int]($source.Width * $scale)
        $h = [int]($source.Height * $scale)
        $dest = [Drawing.Rectangle]::new($bounds.X + [int](($bounds.Width-$w)/2), $bounds.Y + [int](($bounds.Height-$h)/2), $w, $h)
        $graphics.DrawImage($source, $dest)
    } finally { $source.Dispose() }
}
try {
    foreach ($item in $items) {
        $ref = Join-Path $References $item.source
        if(-not (Test-Path -LiteralPath $ref -PathType Leaf)){throw "Missing original reference: $ref"}
        $canvas = New-Object Drawing.Bitmap(3000, 1700)
        $g = [Drawing.Graphics]::FromImage($canvas)
        try {
            $g.Clear([Drawing.Color]::FromArgb(25,30,34))
            $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $g.DrawString($item.label, $fontTitle, $brush, 40, 20)
            $g.DrawString('Referencia facilitada por Sergio', $fontLabel, $brush, 40, 100)
            $g.DrawString('Capturas del modelo actual en Godot, luz original del juego', $fontLabel, $brush, 1330, 100)
            Draw-ImageFit $g $ref ([Drawing.Rectangle]::new(40,150,1250,1490))
            for($i=0;$i -lt $views.Count;$i++){
                $view=$views[$i]
                $path=Join-Path $Captures ($item.id+'-'+$view.name+'.png')
                if(-not (Test-Path -LiteralPath $path -PathType Leaf)){throw "Missing capture: $path"}
                $x = 1330 + ($i % 2)*815
                $y = 160 + [Math]::Floor($i/2)*510
                if($i -eq 4){$x=1738}
                $g.DrawString($view.label, $fontInfo, $brush, [float]$x,[float]$y)
                Draw-ImageFit $g $path ([Drawing.Rectangle]::new([int]$x,[int]($y+40),800,450))
            }
            $canvas.Save((Join-Path $Output ($item.id+'-comparison.png')), [Drawing.Imaging.ImageFormat]::Png)
        } finally { $g.Dispose(); $canvas.Dispose() }
    }
} finally { $fontTitle.Dispose(); $fontLabel.Dispose(); $fontInfo.Dispose(); $brush.Dispose() }
