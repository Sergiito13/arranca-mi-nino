# Run in Windows PowerShell or pwsh after extracting the reference archive.
#   ./tools/compare_time_gps.ps1 -Round r1
#   ./tools/compare_time_gps.ps1 -Round r2
# The two panels contain the complete, unretouched 1024x768 frames.
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z_][A-Za-z0-9_]{0,11}$')][string]$Round,
    [string]$Godot = "$env:USERPROFILE\dev-tools\Godot-4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe",
    [switch]$ComposeOnly
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$review = Join-Path $root '.time-review'
$photos = Join-Path $root 'docs/referencias-mapillary'
$folder = Join-Path $review $Round
if (-not (Test-Path -LiteralPath (Join-Path $photos '.gdignore'))) {
    throw 'Extract the reference set with its .gdignore before opening Godot.'
}
if (-not $ComposeOnly) {
    if (Test-Path -LiteralPath $folder) { throw "Choose a new -Round to preserve $folder" }
    [void][IO.Directory]::CreateDirectory($review)
    $ignore = Join-Path $review '.gdignore'
    if (-not (Test-Path -LiteralPath $ignore)) { [IO.File]::WriteAllText($ignore, '') }
    & $Godot --path $root --resolution 320x240 --script res://tools/capture_time_gps.gd -- $Round
    if ($LASTEXITCODE -ne 0) { throw "Godot capture failed ($LASTEXITCODE)" }
}
$rows = @(Import-Csv -LiteralPath (Join-Path $folder 'samples.csv'))
$shots = @($rows | Where-Object { $_.render })
if ($rows.Count -ne 132 -or $shots.Count -ne 20) { throw 'Incomplete GPS capture' }

Add-Type -AssemblyName System.Drawing
$title = [Drawing.Font]::new('Segoe UI', 23, [Drawing.FontStyle]::Bold, [Drawing.GraphicsUnit]::Pixel)
$notes = [Drawing.Font]::new('Segoe UI', 20, [Drawing.FontStyle]::Regular, [Drawing.GraphicsUnit]::Pixel)
$white = [Drawing.Brushes]::White
$accent = [Drawing.Brushes]::Wheat
$dark = [Drawing.Color]::FromArgb(19, 34, 41)
$degrees = [char]176
$sheet = $null
$canvas = $null
try {
    for ($i = 0; $i -lt $shots.Count; $i++) {
        $row = $shots[$i]
        $number = '{0:D3}' -f [int]$row.photo
        if ($row.file -notmatch "^$($number)_[a-zA-Z0-9_-]+\.jpg$" -or $row.render -ne "godot-$number.png") {
            throw "Unexpected filenames for $number"
        }
        if ($i % 4 -eq 0) {
            $sheet = [Drawing.Bitmap]::new(1032, 1856)
            $canvas = [Drawing.Graphics]::FromImage($sheet)
            $canvas.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
            $canvas.Clear($dark)
        }
        $panel = [Drawing.Bitmap]::new(2064, 912)
        $g = [Drawing.Graphics]::FromImage($panel)
        try {
            $g.Clear($dark)
            $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAliasGridFit
            $orientation = if ($row.direction -eq '+') { 'subida' } else { 'bajada' }
            $g.DrawString("LP-1    /    $number    /    Mapillary    /    diciembre 2025    /    $orientation", $title, $accent, 14, 11)
            $g.DrawString("Godot   /   $Round   /   muestra $($row.sample)   /   lateral $($row.lateral_m) m (+ derecha al subir)", $title, $white, 1054, 11)
            $source = [Drawing.Image]::FromFile((Join-Path $photos $row.file))
            try {
                $render = [Drawing.Image]::FromFile((Join-Path $folder $row.render))
                try {
                    foreach ($frame in @($source, $render)) {
                        if ($frame.Width -ne 1024 -or $frame.Height -ne 768) { throw "Unexpected size for $number" }
                    }
                    $g.DrawImageUnscaled($source, 0, 54)
                    $g.DrawImageUnscaled($render, 1040, 54)
                } finally { $render.Dispose() }
            } finally { $source.Dispose() }
            $g.DrawString("GPS  $($row.lat), $($row.lon)   /   $($row.compass)$degrees   /   mapillary.com/app/?pKey=$($row.id)", $notes, $white, 14, 835)
            $g.DrawString('Foto sin recorte   /   CC BY-SA 4.0   /   https://creativecommons.org/licenses/by-sa/4.0/', $notes, $accent, 14, 869)
            $g.DrawString("Rumbo GPS sin ajustar    /    tangente de subida $($row.bearing)$degrees    /    diferencia $($row.delta)$degrees", $notes, $white, 1054, 835)
            $g.DrawString("Estimaciones   /   altura $($row.eye_m) m de juego   /   cabeceo $($row.pitch_deg)$degrees   /   FOV vertical $($row.vfov_deg)$degrees", $notes, $accent, 1054, 869)
            $panel.Save((Join-Path $folder "pair-$number.png"), [Drawing.Imaging.ImageFormat]::Png)
            $canvas.DrawImage($panel, 0, ($i % 4) * 464, 1032, 456)
        } finally {
            $g.Dispose()
            $panel.Dispose()
        }
        if ($i % 4 -eq 3) {
            $page = [int](($i + 1) / 4)
            $sheet.Save((Join-Path $folder "overview-$page.png"), [Drawing.Imaging.ImageFormat]::Png)
            $canvas.Dispose()
            $sheet.Dispose()
            $canvas = $null
            $sheet = $null
        }
    }
} finally {
    if ($canvas) { $canvas.Dispose() }
    if ($sheet) { $sheet.Dispose() }
    $title.Dispose()
    $notes.Dispose()
}
Write-Output "20 pairs at full size and 5 overview sheets in $folder"
