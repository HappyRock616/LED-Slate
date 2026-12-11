# LED Slate: hand lighting control over from OpenRGB, or give it back.
#
#   handover-from-openrgb.ps1         OpenRGB no longer starts at login
#   handover-from-openrgb.ps1 -Undo   OpenRGB starts at login again
#
# What it changes (nothing is deleted; OpenRGB stays installed):
#   1. %APPDATA%\OpenRGB\OpenRGB.json  "AutoStart" -> "enabled": false
#      (otherwise opening OpenRGB re-creates its Startup shortcut). A .bak goes to backups\ first.
#   2. %APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\OpenRGB.lnk is moved to
#      backups\OpenRGB.lnk (moved back by -Undo).
param([switch]$Undo)
$ErrorActionPreference = 'Stop'

$root    = Resolve-Path "$PSScriptRoot\..\.."
$backups = Join-Path $root 'backups'
$json    = Join-Path $env:APPDATA 'OpenRGB\OpenRGB.json'
$link    = Join-Path ([Environment]::GetFolderPath('Startup')) 'OpenRGB.lnk'
$saved   = Join-Path $backups 'OpenRGB.lnk'
$stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'

if (Get-Process OpenRGB, LEDSlate -ErrorAction SilentlyContinue) {
    throw "Close OpenRGB and LED Slate first (OpenRGB rewrites OpenRGB.json when it exits)."
}
New-Item -ItemType Directory -Force -Path $backups | Out-Null

# 1. OpenRGB's own Start at Login setting
$text = [IO.File]::ReadAllText($json)
$from = if ($Undo) { 'false' } else { 'true' }
$to   = if ($Undo) { 'true' }  else { 'false' }
$re   = '("AutoStart"\s*:\s*\{[^}]*?"enabled"\s*:\s*)' + $from
if ($text -match $re) {
    $bak = Join-Path $backups "OpenRGB.json.bak_${stamp}_before_handover$(if ($Undo) { '_undo' })"
    Copy-Item $json $bak
    $new = [regex]::Replace($text, $re, '${1}' + $to, 1)
    [IO.File]::WriteAllText($json, $new, (New-Object Text.UTF8Encoding($false)))
    Write-Host "OpenRGB.json: AutoStart enabled -> $to (backup: $bak)"
} else {
    Write-Host "OpenRGB.json: AutoStart already $to"
}

# 2. OpenRGB's Startup shortcut
if ($Undo) {
    if (Test-Path $saved) {
        if (Test-Path $link) { throw "$link already exists; leaving $saved where it is." }
        Move-Item $saved $link
        Write-Host "Startup shortcut restored: $link"
    } else { Write-Host "No saved OpenRGB shortcut in $backups" }
} else {
    if (Test-Path $link) {
        if (Test-Path $saved) { $saved = Join-Path $backups "OpenRGB_$stamp.lnk" }
        Move-Item $link $saved
        Write-Host "Startup shortcut moved: $link -> $saved"
    } else { Write-Host "OpenRGB has no Startup shortcut" }
}
