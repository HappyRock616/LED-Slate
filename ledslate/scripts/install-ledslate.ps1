# LED Slate: install the current build to dist\LEDSlate and start it at login.
#
#   install-ledslate.ps1            copy the build, create the Startup shortcut
#   install-ledslate.ps1 -NoStart   same, but don't start LED Slate afterwards
#
# The installed copy runs from dist\LEDSlate, so rebuilding never fights a running app.
# Startup shortcut: %APPDATA%\Microsoft\Windows\Start Menu\Programs\Startup\LED Slate.lnk
#   -> dist\LEDSlate\LEDSlate.exe --startminimized --server
#   (--server keeps the OpenRGB SDK server on port 6742 for any app that used OpenRGB's)
param([switch]$NoStart)
$ErrorActionPreference = 'Stop'

$root    = Resolve-Path "$PSScriptRoot\..\.."
$build   = Join-Path $root 'build\ledslate\release'
$dist    = Join-Path $root 'dist\LEDSlate'
$exe     = Join-Path $dist 'LEDSlate.exe'
$startup = [Environment]::GetFolderPath('Startup')
$link    = Join-Path $startup 'LED Slate.lnk'
$launchArgs = '--startminimized --server'

if (-not (Test-Path (Join-Path $build 'LEDSlate.exe'))) { throw "No build found at $build. Run build-ledslate.bat first." }

$openrgb = Get-Process OpenRGB -ErrorAction SilentlyContinue
if ($openrgb) { Write-Host "Note: OpenRGB is running. Close it so the two don't both drive the lights." }

# Stop the installed copy (only the one in dist) so its files can be replaced
Get-Process LEDSlate -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | ForEach-Object {
    Write-Host "Stopping the installed LED Slate (pid $($_.Id))"
    $_.CloseMainWindow() | Out-Null
    if (-not $_.WaitForExit(3000)) { Stop-Process -Id $_.Id }
    $_.WaitForExit()
}

# Copy the build. No /MIR or /PURGE: nothing in dist is ever removed, only refreshed.
New-Item -ItemType Directory -Force -Path $dist | Out-Null
robocopy $build $dist /E /XD logs /XF *.log *.dmp /NFL /NDL /NJH /NJS /NP | Out-Null
if ($LASTEXITCODE -ge 8) { throw "Copy failed (robocopy code $LASTEXITCODE)" }
Write-Host "Installed: $exe"

# Startup shortcut
$shell = New-Object -ComObject WScript.Shell
$s = $shell.CreateShortcut($link)
$s.TargetPath       = $exe
$s.Arguments        = $launchArgs
$s.WorkingDirectory = $dist
$s.IconLocation     = "$exe,0"
$s.Description      = 'LED Slate lighting control'
$s.Save()
$check = $shell.CreateShortcut($link)
if ($check.TargetPath -ne $exe -or $check.Arguments -ne $launchArgs) { throw "Startup shortcut didn't save correctly: $link" }
Write-Host "Starts at login: $link -> `"$exe`" $launchArgs"

# Desktop shortcut. Opens the window; if LED Slate is
# already running in the tray, that copy just shows its window.
$desk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'LED Slate.lnk'
$d = $shell.CreateShortcut($desk)
$d.TargetPath       = $exe
$d.Arguments        = ''
$d.WorkingDirectory = $dist
$d.IconLocation     = "$exe,0"
$d.Description      = 'LED Slate lighting control'
$d.Save()
if ($shell.CreateShortcut($desk).TargetPath -ne $exe) { throw "Desktop shortcut didn't save correctly: $desk" }
Write-Host "Desktop shortcut: $desk"

if (-not $NoStart) {
    # Let Explorer start it, as at login. Started from here it would inherit this script's
    # environment: under a packaged (MSIX) app that means a private copy of %APPDATA%, so
    # LED Slate would run on a second, out-of-date copy of its settings.
    $start = Join-Path $dist 'Start LED Slate (tray).lnk'
    $t = $shell.CreateShortcut($start)
    $t.TargetPath       = $exe
    $t.Arguments        = $launchArgs
    $t.WorkingDirectory = $dist
    $t.IconLocation     = "$exe,0"
    $t.Save()
    & "$env:SystemRoot\explorer.exe" "`"$start`""
    $p = $null
    for ($i = 0; $i -lt 40 -and -not $p; $i++) {
        Start-Sleep -Milliseconds 250
        $p = Get-Process LEDSlate -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $exe } | Select-Object -First 1
    }
    if (-not $p) { throw "LED Slate didn't start from $start" }
    Write-Host "Started LED Slate (pid $($p.Id)), minimized to the tray"
}
