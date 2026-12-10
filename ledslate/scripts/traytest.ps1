# LED Slate tray stress test on the real desktop. Sends a running LED Slate the same tray
# messages Windows sends for a right-click (menu), left-click (open window) and double-click,
# many times, and checks the process survives each one. Start the app first (a build-folder
# copy with --nodetect and the self-test config touches no hardware), then pass its process id.
# Run the app with LEDSLATE_TRAYTEST=1 so every right-click also opens the Profiles submenu.
param([Parameter(Mandatory)] [int] $ProcessId, [int] $Cycles = 25)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace LedSlateTray -Name W -MemberDefinition @'
public delegate bool EnumProc(System.IntPtr h, System.IntPtr l);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, System.IntPtr l);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(System.IntPtr h, out uint pid);
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet=System.Runtime.InteropServices.CharSet.Unicode)] public static extern int GetClassName(System.IntPtr h, System.Text.StringBuilder s, int n);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool PostMessage(System.IntPtr h, uint m, System.IntPtr w, System.IntPtr l);
'@

$p = Get-Process -Id $ProcessId
$tray = [IntPtr]::Zero
[LedSlateTray.W]::EnumWindows({ param($h, $l) $id = 0; [LedSlateTray.W]::GetWindowThreadProcessId($h, [ref]$id) | Out-Null
    if ($id -eq $ProcessId) { $sb = New-Object System.Text.StringBuilder 256; [LedSlateTray.W]::GetClassName($h, $sb, 256) | Out-Null
        if ($sb.ToString() -like '*TrayIconMessageWindow*') { $script:tray = $h } }; $true }, [IntPtr]::Zero) | Out-Null
if ($tray -eq [IntPtr]::Zero) { Write-Output 'FAIL: no tray icon window in that process'; exit 1 }

$MSG = 0x8000 + 101                       # Qt's tray callback message (WM_APP + 101)
$pos = [IntPtr]((1040 -shl 16) -bor 1800) # anchor point near the taskbar
function Send([int] $event, [string] $what, [int] $waitMs) {
    [LedSlateTray.W]::PostMessage($tray, $MSG, $pos, [IntPtr]$event) | Out-Null
    Start-Sleep -Milliseconds $waitMs
    $p.Refresh()
    if ($p.HasExited) { Write-Output "FAIL: LED Slate died after $what"; exit 2 }
}
for ($i = 1; $i -le $Cycles; $i++) {
    Send 0x007B "right-click $i" 1300      # WM_CONTEXTMENU: tray menu (+ Profiles with LEDSLATE_TRAYTEST)
}
Send 0x0400 'left-click' 1200              # NIN_SELECT: open the window
Send 0x0203 'double-click' 1200            # WM_LBUTTONDBLCLK
Send 0x007B 'right-click with the window open' 1300
Write-Output "OK: $Cycles right-clicks, a left-click, a double-click and a right-click with the window open; LED Slate still running"
