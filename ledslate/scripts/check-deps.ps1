# Checks that every DLL that LEDSlate.exe and its DLLs (plugins included) need is in the
# release folder, next to the DLL that needs it, or in System32. Exits 1 and lists what
# is missing, so a build that would show a Windows "DLL was not found" box is never launched.
# Needs dumpbin on PATH (env.bat sets that up).
param([Parameter(Mandatory)] [string] $Release)
$ErrorActionPreference = 'Stop'
$Release = (Resolve-Path $Release).Path
$sys     = Join-Path $env:SystemRoot 'System32'
$missing = @{}

$binaries = Get-ChildItem $Release -Recurse -Include *.dll, *.exe
foreach ($bin in $binaries) {
    $deps = & dumpbin /nologo /dependents $bin.FullName |
            ForEach-Object { $_.Trim() } |
            Where-Object { $_ -match '^[A-Za-z0-9_.\-]+\.dll$' }
    foreach ($d in $deps) {
        if ($d -match '^(api|ext)-ms-') { continue }
        if (Test-Path (Join-Path $Release $d))            { continue }
        if (Test-Path (Join-Path $bin.DirectoryName $d))  { continue }
        if (Test-Path (Join-Path $sys $d))                { continue }
        $missing[$d] = $bin.FullName.Substring($Release.Length + 1)
    }
}

if ($missing.Count -gt 0) {
    foreach ($k in $missing.Keys) { Write-Output "MISSING DLL: $k (needed by $($missing[$k]))" }
    Write-Output 'Dependency check FAILED'
    exit 1
}
Write-Output ("Dependency check OK ({0} binaries)" -f $binaries.Count)
