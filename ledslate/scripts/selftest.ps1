# LED Slate self-test: runs the built app invisibly (Qt offscreen), with OpenRGB's fake
# debug devices instead of real hardware and a throwaway config inside the build folder.
# Saves a screenshot of every screen and a log, then prints the result.
# Nothing on the PC (lights, OpenRGB settings, profiles) is touched.
$ErrorActionPreference = 'Stop'
$root    = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$release = Join-Path $root 'build\ledslate\release'
$config  = Join-Path $root 'build\ledslate\selftest-config'
$exe     = Join-Path $release 'LEDSlate.exe'

if (-not (Test-Path $exe)) { Write-Output "FAIL: $exe not built"; exit 1 }
New-Item -ItemType Directory -Force -Path $config | Out-Null

# Child processes inherit this: Windows won't show "DLL not found" or crash boxes,
# the app just fails and the exit code / log says why.
Add-Type -Namespace LedSlate -Name Win32 -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);'
[LedSlate.Win32]::SetErrorMode(0x0001 -bor 0x0002 -bor 0x8000) | Out-Null   # FAILCRITICALERRORS | NOGPFAULTERRORBOX | NOOPENFILEERRORBOX

$env:LEDSLATE_SELFTEST = '1'
$env:QT_QPA_PLATFORM   = 'offscreen'
$env:QT_QUICK_BACKEND  = 'software'
$env:QT_QPA_FONTDIR    = Join-Path $env:SystemRoot 'Fonts'   # offscreen mode can't see Windows fonts otherwise

# Settings-folder test: the app runs with %APPDATA% pointed at a fresh sandbox inside the
# build folder (the real one is never touched). The sandbox holds an "OpenRGB" settings
# folder like an older LED Slate left behind; the app must copy it into "LED Slate" on
# start and leave the OpenRGB folder exactly as it was.
$stamp   = Get-Date -Format 'yyyyMMdd_HHmmss'
$sandbox = Join-Path $release "logs\selftest\appdata_$stamp"
$oldDir  = Join-Path $sandbox 'OpenRGB'
New-Item -ItemType Directory -Force -Path (Join-Path $oldDir 'profiles') | Out-Null
$utf8 = New-Object System.Text.UTF8Encoding($false)
[IO.File]::WriteAllText((Join-Path $oldDir 'OpenRGB.json'), '{ "LEDSlate": { "theme": "selftest-marker" } }', $utf8)
[IO.File]::WriteAllText((Join-Path $oldDir 'profiles\Sample.json'), '{ "name": "Sample" }', $utf8)
$oldHash = (Get-ChildItem $oldDir -Recurse -File | Get-FileHash | ForEach-Object Hash) -join ','

$realAppData  = $env:APPDATA
$env:APPDATA  = $sandbox
$started = Get-Date
$p = Start-Process -FilePath $exe -WorkingDirectory $release -PassThru -WindowStyle Hidden `
       -ArgumentList '--gui', '--nodetect', '--noautoconnect', '--config', "`"$config`""
$env:APPDATA  = $realAppData
if (-not $p.WaitForExit(90000)) {
    Stop-Process -Id $p.Id -Force
    Write-Output 'FAIL: self-test did not finish within 90 s (stopped it)'
}
else {
    $code = $p.ExitCode
    $hint = switch ($code) { 0 { 'passed' } 2 { 'finished with warnings' } -1073741515 { 'a DLL is missing (0xC0000135)' } -1073741819 { 'crashed (access violation)' } default { '' } }
    Write-Output ("Exit code: {0} {1}" -f $code, $hint)
}

$newDir   = Join-Path $sandbox 'LED Slate'
$problems = @()
$copied   = Join-Path $newDir 'LEDSlate.json'
if (-not (Test-Path $copied)) { $problems += 'LEDSlate.json was not created' }
elseif ((Get-Content $copied -Raw) -notmatch 'selftest-marker') { $problems += 'LEDSlate.json is not a copy of the OpenRGB settings' }
if (-not (Test-Path (Join-Path $newDir 'profiles\Sample.json'))) { $problems += 'the profile was not copied' }
if (Test-Path (Join-Path $newDir 'LEDSlate.json.copying')) { $problems += 'a half-copied settings file was left behind' }
$nowHash = (Get-ChildItem $oldDir -Recurse -File | Get-FileHash | ForEach-Object Hash) -join ','
if ($nowHash -ne $oldHash) { $problems += 'the OpenRGB folder was changed' }
if ($problems.Count -eq 0) { Write-Output "Settings folder: OK (OpenRGB settings and profile copied to its own folder, OpenRGB folder unchanged; sandbox $sandbox)" }
else { Write-Output ("Settings folder: FAIL - " + ($problems -join '; ') + " (sandbox $sandbox)") }

$logs = Join-Path $release 'logs'
if (-not (Test-Path $logs)) { New-Item -ItemType Directory -Force -Path $logs | Out-Null }
$log = Get-ChildItem $logs -Filter 'ledslate_*.log' |
       Where-Object { $_.LastWriteTime -ge $started.AddSeconds(-2) } |
       Sort-Object LastWriteTime | Select-Object -Last 1
if ($log) {
    Write-Output "Log: $($log.FullName)"
    Get-Content $log.FullName
}
else {
    Write-Output 'FAIL: no log written (the app ended before LED Slate started)'
}
