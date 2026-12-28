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

# Start-look test: short starts, each with its own throwaway config, and what the app came up with.
#  - new install: no settings yet, must follow the calendar from this PC
#  - calendar install: the new install again with the user's own brightness, which must stay
#  - older install: a look picked by hand before this default existed, which must stay
$looks = Join-Path $sandbox 'start-look'
function Get-StartLook([string]$name, [string]$settings) {
    $dir = Join-Path $looks $name
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    if ($settings) { [IO.File]::WriteAllText((Join-Path $dir 'LEDSlate.json'), $settings, $utf8) }
    $state = Join-Path $looks "$name.txt"
    $env:LEDSLATE_SELFTEST_START = $state
    $q = Start-Process -FilePath $exe -WorkingDirectory $release -PassThru -WindowStyle Hidden `
           -ArgumentList '--gui', '--nodetect', '--noautoconnect', '--config', "`"$dir`""
    $env:LEDSLATE_SELFTEST_START = $null
    if (-not $q.WaitForExit(30000)) { Stop-Process -Id $q.Id -Force; return 'did not finish within 30 s' }
    if (Test-Path $state) { return [IO.File]::ReadAllText($state) }
    return "no result, exit code $($q.ExitCode)"
}
$lookProblems = @()
$new = Get-StartLook 'new' ''
if ($new -notmatch '^calendar=1 pc=1 theme=(\w+) today=\1 ') { $lookProblems += "new install: $new" }
$newJson = Join-Path $looks 'new\LEDSlate.json'
$kept = 'not run'
if (Test-Path $newJson) {
    $own  = [IO.File]::ReadAllText($newJson) -replace '("brightness"\s*:\s*)\d+', '${1}61'
    $kept = Get-StartLook 'calendar' $own
}
if ($kept -ne ($new -replace 'brightness=\d+', 'brightness=61')) { $lookProblems += "calendar install: $kept" }
$old = Get-StartLook 'older' '{ "LEDSlate": { "effect": "spectrum", "speed": 33, "brightness": 44 } }'
if ($old -notmatch '^calendar=0 pc=0 theme= .*effect=spectrum speed=33 brightness=44$') { $lookProblems += "older install: $old" }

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

if ($lookProblems.Count -eq 0) { Write-Output "Start look: OK (new install: $new; own brightness and older installs' looks kept)" }
else { Write-Output ('Start look: FAIL - ' + ($lookProblems -join '; ')) }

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
