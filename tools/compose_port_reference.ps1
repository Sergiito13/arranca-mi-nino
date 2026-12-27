param(
  [Parameter(Mandatory=$true)][string]$Captures,
  [Parameter(Mandatory=$true)][string]$Photos,
  [string]$PointFile = 'game/world/subida_al_time/port/reference_points.json'
)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$Captures=(Resolve-Path $Captures).Path
$Photos=(Resolve-Path $Photos).Path
$points=Get-Content $PointFile -Raw -Encoding utf8 | ConvertFrom-Json
$records=Get-Content (Join-Path $Captures 'captures.json') -Raw | ConvertFrom-Json
$white=[Drawing.Brushes]::White
$muted=[Drawing.Brushes]::LightGray
$title=[Drawing.Font]::new('Segoe UI',28,[Drawing.FontStyle]::Bold)
$caption=[Drawing.Font]::new('Segoe UI',19)
$small=[Drawing.Font]::new('Segoe UI',14)
function Draw-ImageFit($graphics,[string]$path,[Drawing.Rectangle]$bounds) {
  $source=[Drawing.Image]::FromFile($path)
  try {
    $scale=[Math]::Min($bounds.Width/[double]$source.Width,$bounds.Height/[double]$source.Height)
    $w=[int]($source.Width*$scale); $h=[int]($source.Height*$scale)
    $rect=[Drawing.Rectangle]::new($bounds.X+[int](($bounds.Width-$w)/2),$bounds.Y+[int](($bounds.Height-$h)/2),$w,$h)
    $graphics.DrawImage($source,$rect)
  } finally { $source.Dispose() }
}
try {
  foreach($point in $points) {
    $record=$records | Where-Object id -eq $point.id
    if(-not $record){throw "Missing $($point.id)"}
    $bitmap=[Drawing.Bitmap]::new(1920,760)
    $graphics=[Drawing.Graphics]::FromImage($bitmap)
    try {
      $graphics.Clear([Drawing.Color]::FromArgb(20,25,32))
      $graphics.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
      $graphics.DrawString("$($point.id) | Las Angustias - Puerto de Tazacorte | $($point.station_m.ToString('0.0')) m | Azimut $($point.azimuth_deg) grados",$title,$white,20,10)
      $graphics.DrawString('Foto real — Panoramax (diciembre 2025)',$caption,$white,20,60)
      $graphics.DrawString('Godot — mapa regenerado, luz de tarde',$caption,$white,980,60)
      Draw-ImageFit $graphics (Join-Path $Photos $point.file) ([Drawing.Rectangle]::new(20,100,920,517))
      Draw-ImageFit $graphics (Join-Path $Captures $record.game) ([Drawing.Rectangle]::new(980,100,920,517))
      $graphics.DrawString("mcliquid / motocultrice y mcliquid | CC BY-SA 4.0 | https://creativecommons.org/licenses/by-sa/4.0/",$small,$muted,20,625)
      $graphics.DrawString("$($point.photo)",$small,$muted,20,650)
      $graphics.DrawString("GPS precision 4 m; ajuste lateral $([Math]::Round($record.gps_lateral_adjustment_m,2)) m; altura 1,65 m y FOV estimados. Foto sin recorte, redimensionada.",$small,$muted,20,679)
      $graphics.DrawString($point.observed,$small,$white,20,707)
      $bitmap.Save((Join-Path $Captures "$($point.id)-comparison.png"),[Drawing.Imaging.ImageFormat]::Png)
    } finally { $graphics.Dispose(); $bitmap.Dispose() }
  }
} finally { $title.Dispose(); $caption.Dispose(); $small.Dispose() }
