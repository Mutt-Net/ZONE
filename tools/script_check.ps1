# script_check.ps1 - preliminary gate for gamedata/scripts (run before deploy)
#
# Two checks per .script file, via the engine's own LuaJIT (tools\luajit.exe,
# built from the xray-monolith submodule with LUAJIT_BUILD_APP=ON):
#   1. syntax  - `luajit -bl` fails on any parse error
#   2. globals - the GGET set (every global the file reads) is compared to
#                tools\globals_baseline.txt; NEW globals fail the check.
#                Catches the refactor class of bug where relocated code
#                silently reads a now-undefined name (e.g. an upvalue left
#                behind in the source file) - seen live 2026-06-11 with the
#                ui_inventory mode split (snd_open et al).
#
# Usage:  tools\script_check.ps1                  (check)
#         tools\script_check.ps1 -UpdateBaseline  (accept current sets)
param([switch]$UpdateBaseline)

$tools = Split-Path -Parent $MyInvocation.MyCommand.Path
$luajit = Join-Path $tools "luajit.exe"
$scriptsDir = Join-Path (Split-Path -Parent $tools) "gamedata\scripts"
$baselineFile = Join-Path $tools "globals_baseline.txt"
$env:LUA_PATH = "$tools\?.lua;;"

$baseline = @{}
if (Test-Path $baselineFile) {
    foreach ($line in [IO.File]::ReadAllLines($baselineFile)) {
        $p = $line -split ': ', 2
        if ($p.Count -eq 2) { $baseline[$p[0]] = $p[1] }
    }
}

$scripts = Get-ChildItem $scriptsDir -Filter *.script | Sort-Object Name
$out = @()
$fail = $false

foreach ($s in $scripts) {
    $bl = & $luajit -bl $s.FullName 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Output "SYNTAX FAIL: $($s.Name): $($bl -join ' ')"
        $fail = $true
        continue
    }
    $globals = ($bl | Select-String "GGET" | ForEach-Object { ($_.Line -split '"')[1] } | Sort-Object -Unique) -join ' '
    $out += "$($s.BaseName): $globals"
    if (-not $UpdateBaseline) {
        $known = if ($baseline.ContainsKey($s.BaseName)) { $baseline[$s.BaseName] -split ' ' } else { @() }
        $new = ($globals -split ' ') | Where-Object { $_ -and ($known -notcontains $_) }
        if ($new) {
            Write-Output ("NEW GLOBALS in {0}: {1}" -f $s.Name, ($new -join ', '))
            $fail = $true
        }
    }
}

if ($UpdateBaseline) {
    [IO.File]::WriteAllLines($baselineFile, $out)
    Write-Output "script_check: baseline updated ($($scripts.Count) scripts)"
} elseif (-not $fail) {
    Write-Output "script_check: $($scripts.Count) scripts, syntax OK, no new globals"
}
if ($fail) { exit 1 } else { exit 0 }
