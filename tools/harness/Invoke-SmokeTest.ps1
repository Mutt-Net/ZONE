<#
.SYNOPSIS
  Boot to main menu and shut down cleanly: the fastest "does it still start" check.

.DESCRIPTION
  Launches the deployed exe with the debug API, waits for a /lua round-trip (the
  only reliable "main loop is running" signal -- see README Pitfalls), lets it run
  -SettleSec, quits over /lua, then (only after exit, when the log is flushed)
  checks the log for "Starting Main Loop" / "Destroying Direct3D", fatal errors,
  asserts, crash stacks, and for new .mdmp dumps.

.OUTPUTS
  PASS/FAIL on the console; exit code 0 on pass, 1 on fail.
#>
param(
    [int]$Port = 9000,
    [string[]]$ExtraArgs = @(),
    [int]$SettleSec = 5
)

$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "ZoneHarness.psm1") -Force

$problems = @()
$dumpsBefore = Get-ZoneCrashDumps
try {
    Write-Host "Launching (main menu only)..." -ForegroundColor Cyan
    $proc = Start-ZoneEngine -ExtraArgs $ExtraArgs -Port $Port
    Write-Host "Debug API up (main loop running)." -ForegroundColor Green
    Start-Sleep -Seconds $SettleSec
    if (-not (Stop-ZoneEngine $proc -Port $Port)) { $problems += "did not exit cleanly after quit" }
} catch { $problems += $_.Exception.Message }

$log = Get-ZoneLogText
if ($log -notmatch "Starting Main Loop") { $problems += "'Starting Main Loop' not in log" }
if ($log -notmatch "Destroying Direct3D") { $problems += "'Destroying Direct3D' not in log -- shutdown path may not have run" }
$problems += Test-ZoneLogHealth $log
$newDumps = Get-ZoneCrashDumps | Where-Object { $dumpsBefore -notcontains $_ }
if ($newDumps) { $problems += "new crash dump(s): $($newDumps -join ', ')" }

if ($problems) {
    Write-Host "`nFAIL" -ForegroundColor Red
    $problems | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    exit 1
}
Write-Host "`nPASS -- clean boot to main menu, clean shutdown, no errors or crash dumps." -ForegroundColor Green
exit 0
