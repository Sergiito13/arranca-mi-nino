param(
    [string]$Godot = "$env:USERPROFILE\dev-tools\Godot-4.7.2-stable\Godot_v4.7.2-stable_win64_console.exe",
    [switch]$FullRoute
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$expected = '4.7.2.stable.official.ed1daf0bf'
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw "Godot portable executable not found: $Godot"
}
$version = (& $Godot --version).Trim()
if ($LASTEXITCODE -ne 0 -or $version -ne $expected) {
    throw "Expected $expected, found $version"
}

function Invoke-CheckedGodot([string[]]$arguments) {
    $result = & $Godot @arguments 2>&1
    $code = $LASTEXITCODE
    $result | ForEach-Object { Write-Output $_ }
    if ($code -ne 0 -or ($result | Select-String -Pattern 'SCRIPT ERROR:|Parse Error:|^ERROR:')) {
        throw "Godot validation failed (exit $code): $($arguments -join ' ')"
    }
}

Invoke-CheckedGodot @('--headless', '--editor', '--import', '--path', $root)
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/test_runner.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/vehicle_audio_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/truck_dimensions_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/time_geodata_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/time_route_coverage.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/time_tazacorte_port.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/world_streaming_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/terrain_lod_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/world_lifecycle_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/hud_index_smoke.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/time_cliff_seams.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--script', 'res://tests/time_mirador_access.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', '60', '--script', 'res://tests/time_bridge_parking.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', '60', '--script', 'res://tests/time_angustias_access.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', '60', '--script', 'res://tests/time_angustias_visual.gd')
Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', '60', '--script', 'res://tests/time_mirador_drive.gd')
foreach ($fps in 30, 60, 120) {
    Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', "$fps", '--script', 'res://tests/camera_smoke.gd')
    Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', "$fps", '--script', 'res://tests/handling_smoke.gd')
}
if ($FullRoute) { Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', '60', '--script', 'res://tests/driving_route_smoke.gd', '--', '--all') }
Invoke-CheckedGodot @('--headless', '--path', $root, '--fixed-fps', '60', '--script', 'res://tools/validate_driving_comparison.gd', '--', '--quick')
Invoke-CheckedGodot @('--headless', '--path', $root, '--quit-after', '4')
Write-Output 'All phase 0 validation steps passed.'
