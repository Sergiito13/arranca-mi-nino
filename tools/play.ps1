param(
    [string]$Godot = "$env:USERPROFILE\dev-tools\Godot-4.7.2-stable\Godot_v4.7.2-stable_win64.exe"
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw "Godot 4.7.2 executable not found: $Godot"
}
# No scene override: project.godot owns the application entry.
Start-Process -FilePath $Godot -WorkingDirectory $root -ArgumentList @('--path', ('"' + $root + '"')) -WindowStyle Normal
