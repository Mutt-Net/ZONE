<#
.SYNOPSIS
  Gameplay soak: get into a level, let it tick under load, check state + a real frame,
  shut down cleanly. Catches lifetime/ownership/render-graph bugs a boot test can't.

.DESCRIPTION
  -Scenario (default: load, new):
    load  pinned real-level save (zone-harness-bunker by default; New-ZonePinnedSave in
          ZoneHarness.psm1 creates it). Real levels have NPCs, weapons, particles and
          doors -- the dynamic-object paths that a test level never exercises (the
          69cd220e add_Visual crash only showed up here).
    new   "start server(all/single/alife/new)" -- a small test level with no dynamic
          objects. Cheap and deterministic, but NOT representative on its own.

  Per scenario: launch -> force session cvars (keypress_on_start off so the game isn't
  held at "press any key"; experimental native-VK G-buffer path off unless
  -TestExperimentalVkPath) -> start game -> soak -SoakSec while watching for a new crash
  dump (a crashed process sits in the crash handler rather than exiting) -> actor state
  sanity via /lua -> /capture (non-black check; HDR10 "ZCPQ" frames are accepted) ->
  restore cvars, quit -> post-exit log health.

.OUTPUTS
  PASS/FAIL per scenario; exit 0 only if every scenario passed. Captures go to -OutDir.
#>
param(
    [ValidateSet("load", "new")]
    [string[]]$Scenario = @("load", "new"),
    [string]$SaveName,
    [int]$Port = 9000,
    [int]$SoakSec = 30,
    [string[]]$ExtraArgs = @(),
    [switch]$TestExperimentalVkPath,
    [string]$OutDir = "B:\Z.O.N.E\measurements\harness\soak"
)

$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "ZoneHarness.psm1") -Force
if (-not $SaveName) { $SaveName = (Get-ZonePaths).PinnedSave }
New-Item -ItemType Directory -Force $OutDir | Out-Null

$session = [ordered]@{ keypress_on_start = "off" }
if (-not $TestExperimentalVkPath) {
    # Known-incomplete coverage: leaves most geometry undrawn when on.
    $session["r__vk_gpud_flip_legacy_draw"] = "0"; $session["r__vk_gpud_test"] = "0"; $session["r__gpu_driven"] = "0"
}
$original = Get-ZoneUserLtxValues @($session.Keys)
$restore = [ordered]@{}; foreach ($k in $session.Keys) { if ($original.ContainsKey($k)) { $restore[$k] = $original[$k] } }

$allPass = $true
foreach ($sc in $Scenario) {
    $label = if ($sc -eq "load") { "load '$SaveName'" } else { "new game (test level)" }
    Write-Host "`n=== Soak: $label ===" -ForegroundColor Cyan
    $problems = @()
    $dumpsBefore = Get-ZoneCrashDumps
    $st = @{ proc = $null }   # holder: the -Body scriptblock runs in a child scope
    try {
        Use-ZoneUserLtx -Body {
            $proc = Start-ZoneEngine -ExtraArgs $ExtraArgs -Port $Port
            $st.proc = $proc
            Set-ZoneCvars $session $Port
            Start-ZoneGame -Mode $sc -SaveName $SaveName -Process $proc -Port $Port
            Write-Host "In game. Soaking ${SoakSec}s..." -ForegroundColor Green

            $deadline = (Get-Date).AddSeconds($SoakSec)
            while ((Get-Date) -lt $deadline) {
                if ($proc.HasExited) { throw "process exited during soak (code $($proc.ExitCode))" }
                $new = Get-ZoneCrashDumps | Where-Object { $dumpsBefore -notcontains $_ }
                if ($new) { throw "crash dump appeared during soak: $($new -join ', ')" }
                Start-Sleep -Seconds 2
            }

            $r = Invoke-ZoneLua "local p = db.actor:position(); return {p.x, p.y, p.z, db.actor.health}" 5 $Port
            if (-not $r.ok) { throw "actor state query failed: $($r.error)" }
            foreach ($v in $r.result) { if ($null -eq $v -or [double]::IsNaN([double]$v) -or [double]::IsInfinity([double]$v)) { throw "actor state non-finite: $($r.result -join ',')" } }
            Write-Host "Actor state sane: $($r.result -join ', ')" -ForegroundColor Green

            $cap = Get-ZoneCapture $Port
            $base = Join-Path $OutDir "soak_$sc"
            Save-ZoneCapture $cap $base
            # Channel-aligned sampling (never mix in alpha -- it's ~255 everywhere and once
            # made an all-black frame look "non-black").
            $sum = 0L; $n = 0
            for ($i = 12; $i -lt $cap.Raw.Length; $i += 4 * 997) { $sum += $cap.Raw[$i] + $cap.Raw[$i + 1] + $cap.Raw[$i + 2]; $n += 3 }
            $avg = $sum / [double]$n
            Write-Host ("Capture {0}x{1} {2}, avg channel {3:N1} -> {4}.*" -f $cap.Width, $cap.Height, $(if ($cap.Pq) { "HDR10/PQ" } else { "SDR" }), $avg, $base) -ForegroundColor Cyan
            if ($avg -lt 2.0) { throw "captured frame looks black (avg channel $([math]::Round($avg, 2)))" }

            if (-not (Stop-ZoneEngine $proc $restore $Port)) { throw "did not exit cleanly after quit" }
        }
    } catch {
        $problems += $_.Exception.Message
        Stop-ZoneProcessHard $st.proc
    }
    $problems += Test-ZoneLogHealth (Get-ZoneLogText)
    $newDumps = Get-ZoneCrashDumps | Where-Object { $dumpsBefore -notcontains $_ }
    if ($newDumps -and -not ($problems -match "crash dump")) { $problems += "new crash dump(s): $($newDumps -join ', ')" }

    if ($problems) {
        $allPass = $false
        Write-Host "FAIL -- $label" -ForegroundColor Red
        $problems | Select-Object -Unique | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    } else {
        Write-Host "PASS -- ${label}: soaked ${SoakSec}s, actor sane, real frame, clean shutdown." -ForegroundColor Green
    }
}

exit $(if ($allPass) { 0 } else { 1 })
