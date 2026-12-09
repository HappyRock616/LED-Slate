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

$started = Get-Date
$p = Start-Process -FilePath $exe -WorkingDirectory $release -PassThru -WindowStyle Hidden `
       -ArgumentList '--gui', '--nodetect', '--noautoconnect', '--config', "`"$config`""
if (-not $p.WaitForExit(90000)) {
    Stop-Process -Id $p.Id -Force
    Write-Output 'FAIL: self-test did not finish within 90 s (stopped it)'
}
else {
    $code = $p.ExitCode
    $hint = switch ($code) { 0 { 'passed' } 2 { 'finished with warnings' } -1073741515 { 'a DLL is missing (0xC0000135)' } -1073741819 { 'crashed (access violation)' } default { '' } }
    Write-Output ("Exit code: {0} {1}" -f $code, $hint)
}

# OpenRGB opens its log in %APPDATA%\OpenRGB\logs before it reads --config: move this
# run's log into the self-test folder so nothing is left outside the project.
$stray = Join-Path $env:APPDATA 'OpenRGB\logs'
$keep  = Join-Path $config 'logs'
New-Item -ItemType Directory -Force -Path $keep | Out-Null
if (Test-Path $stray) {
    Get-ChildItem $stray -Filter 'OpenRGB_*.log' |
        Where-Object { $_.CreationTime -ge $started.AddSeconds(-2) } |
        Move-Item -Destination $keep -Force
}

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
