# Starts LED Slate on the real hardware (normal OpenRGB settings), with Windows error
# pop-ups suppressed, waits a little and prints LED Slate's log. The app keeps running.
param([int] $Seconds = 20)
$ErrorActionPreference = 'Stop'
$root    = Resolve-Path (Join-Path $PSScriptRoot '..\..')
$release = Join-Path $root 'build\ledslate\release'
$exe     = Join-Path $release 'LEDSlate.exe'

if (Get-Process -Name OpenRGB -ErrorAction SilentlyContinue) { Write-Output 'STOP: OpenRGB is running; close it first.'; exit 1 }
if (Get-Process -Name LEDSlate -ErrorAction SilentlyContinue) { Write-Output 'STOP: LED Slate is already running.'; exit 1 }

Add-Type -Namespace LedSlate -Name Win32 -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);'
[LedSlate.Win32]::SetErrorMode(0x0001 -bor 0x0002 -bor 0x8000) | Out-Null

$started = Get-Date
$p = Start-Process -FilePath $exe -WorkingDirectory $release -PassThru
Start-Sleep -Seconds $Seconds
if ($p.HasExited) { Write-Output ("LED Slate exited with code {0}" -f $p.ExitCode) } else { Write-Output ("LED Slate running, pid {0}" -f $p.Id) }

$log = Get-ChildItem (Join-Path $release 'logs') -Filter 'ledslate_*.log' |
       Where-Object { $_.LastWriteTime -ge $started.AddSeconds(-2) } |
       Sort-Object LastWriteTime | Select-Object -Last 1
if ($log) { Write-Output "Log: $($log.FullName)"; Get-Content $log.FullName } else { Write-Output 'No LED Slate log written.' }
