param(
    [string]$Godot = "$env:USERPROFILE\dev-tools\Godot-4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe"
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$expected = '4.7.2.stable.official.ed1daf0bf'
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot not found: $Godot" }
if ((& $Godot --version).Trim() -ne $expected) { throw "Expected $expected" }
$build = Join-Path $root 'build'
New-Item -ItemType Directory -Force -Path $build | Out-Null
$pack = Join-Path $build 'arranca-mi-nino-preview.pck'
& $Godot --headless --path $root --export-pack 'Windows Desktop' $pack
if ($LASTEXITCODE -ne 0) { throw 'Pack export failed' }
# Use an outside working directory to avoid accidentally reading the source.
Push-Location -LiteralPath $env:TEMP
try {
    & $Godot --headless --main-pack $pack --script (Join-Path $PSScriptRoot 'export_smoke.gd')
    if ($LASTEXITCODE -ne 0) { throw 'Export smoke failed' }
} finally { Pop-Location }
Get-Item -LiteralPath $pack | Select-Object Name,Length
