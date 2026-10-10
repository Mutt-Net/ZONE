<#
.SYNOPSIS
  Frametime band: N fresh launches, each records per-frame timings from the engine's
  FrameTimeRecorder (xrEngine/FrameTimeRecorder.h) and writes CSVs + a band summary.

.DESCRIPTION
  Keeps TEST_SCENARIO.md's protocol rules: one fresh launch per run, an unrecorded
  warm-up, 3 runs by default, band-vs-band comparison (not single medians). Default
  scenario is the pinned real-level save (see ZoneHarness.psm1 New-ZonePinnedSave);
  -Mode new uses the small test level instead.

  Per run: launch -> force session cvars (r__framelimit 0, rs_v_sync off,
  keypress_on_start off, experimental native-VK G-buffer path off, plus -Cvars) ->
  start game -> warm up -> record -RecordSec with no debug-API traffic (GPU util sampled
  via nvidia-smi) -> optional capture (run 1) -> restore, quit, log health.
  -PreLaunch edits user.ltx for settings only read at startup (e.g. r4_hdr10_on); the
  file is restored byte-for-byte afterwards.

  Columns per frame (ms): frame, move (FrameMove), render (Begin..End incl. present),
  present (End alone), join (waiting on MT secondary tasks), main_cpu / render_cpu
  (main-thread CPU actually consumed), vk_fence / km_acquire (CPU blocked in
  vkWaitForFences+vkQueueWaitIdle / IDXGIKeyedMutex::AcquireSync), sync_waits (count).
  render_cpu well below render = main thread waiting, not working.

  Session-to-session drift is ~1 ms / ~2 fps: treat BETTER/WORSE verdicts on deltas that
  small with suspicion, and use Invoke-SameSessionAB.ps1 for small A/B questions.

.EXAMPLE
  .\Invoke-FrametimeTest.ps1 -Label baseline
  .\Invoke-FrametimeTest.ps1 -Label no-bridges -Cvars @{ r__vk_bloom_test = "0" } -Capture
  .\Invoke-FrametimeTest.ps1 -Label sdr -PreLaunch @{ r4_hdr10_on = "0" } -Baseline <dir>
#>
param(
    [string]$Label = "run",
    [int]$Runs = 3,
    [int]$WarmupSec = 20,
    [int]$RecordSec = 60,
    [ValidateSet("load", "new")]
    [string]$Mode = "load",
    [string]$SaveName,
    [System.Collections.IDictionary]$Cvars = @{},
    [System.Collections.IDictionary]$PreLaunch = @{},
    [string[]]$ExtraArgs = @(),
    # Another build to measure (e.g. a baseline from a worktree, copied into bin under its own
    # name). Defaults to the deployed bin\AnomalyVulkanAVX2.exe.
    [string]$Exe,
    [switch]$TestExperimentalVkPath,
    [switch]$Capture,
    [switch]$KeepDebugArgs,   # keep --vk-dbg/--dxgi-dbg from commandline.txt (perf tests strip them)
    [string]$Baseline,
    [int]$Port = 9000,
    [string]$OutRoot = "B:\Z.O.N.E\measurements\harness"
)

$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "ZoneHarness.psm1") -Force
if (-not $SaveName) { $SaveName = (Get-ZonePaths).PinnedSave }

$session = [ordered]@{ r__framelimit = "0"; rs_v_sync = "off"; keypress_on_start = "off" }
if (-not $TestExperimentalVkPath) { $session["r__vk_gpud_flip_legacy_draw"] = "0"; $session["r__vk_gpud_test"] = "0"; $session["r__gpu_driven"] = "0" }
foreach ($k in $Cvars.Keys) { $session[$k] = [string]$Cvars[$k] }

$prov = $null
if (-not $Exe) { $Exe = (Get-ZonePaths).Exe }
Use-ZoneUserLtx -PreLaunch $PreLaunch -StripDebugArgs:(-not $KeepDebugArgs) -Body { $script:prov = Get-ZoneProvenance -Exe $Exe }
$stamp = Get-Date -Format "yyyyMMdd-HHmm"
$OutDir = Join-Path $OutRoot "${stamp}_$Label"
New-Item -ItemType Directory -Force $OutDir | Out-Null
$scenarioText = if ($Mode -eq "load") { "save '$SaveName'" } else { "new game (test level)" }
Write-Host "Frametime '$Label': $Runs run(s), $scenarioText, warm-up ${WarmupSec}s, record ${RecordSec}s" -ForegroundColor Cyan
Write-Host "Engine $($prov.branch)@$($prov.commit)$(if ($prov.dirty) {' (dirty)'}), exe built $($prov.exe_built); output $OutDir" -ForegroundColor Cyan

$runResults = @(); $anyProblem = $false
for ($run = 1; $run -le $Runs; $run++) {
    Write-Host "`n=== Run $run/$Runs ===" -ForegroundColor Cyan
    $problems = @(); $dumpsBefore = Get-ZoneCrashDumps
    $st = @{ proc = $null; notes = (New-Object System.Collections.Generic.List[string]) }   # holder: -Body runs in a child scope
    try {
        Use-ZoneUserLtx -PreLaunch $PreLaunch -StripDebugArgs:(-not $KeepDebugArgs) -Body {
            $st.proc = Start-ZoneEngine -Exe $Exe -ExtraArgs $ExtraArgs -Port $Port
            $original = Get-ZoneUserLtxValues @($session.Keys)
            Set-ZoneCvars $session $Port
            Start-ZoneGame -Mode $Mode -SaveName $SaveName -Process $st.proc -Port $Port
            Write-Host "In game. Warm-up ${WarmupSec}s..." -ForegroundColor Green
            Start-Sleep -Seconds $WarmupSec
            Start-ZoneFrameRecording -MaxFrames ([math]::Max(36000, $RecordSec * 1000)) -Port $Port
            $gpu = Wait-ZoneRecording -Seconds $RecordSec -Process $st.proc -DumpsBefore $dumpsBefore
            $rec = Stop-ZoneFrameRecording -Port $Port
            [System.IO.File]::WriteAllText((Join-Path $OutDir "run$run.csv"), $rec.Csv)
            if ($rec.Dropped -gt 0) { $st.notes.Add("$($rec.Dropped) frame(s) dropped (recorder buffer full)") }
            if ($rec.Rows.Count -lt 100) { throw "only $($rec.Rows.Count) frames recorded -- something stalled" }
            if ($Capture -and $run -eq 1) { Save-ZoneCapture (Get-ZoneCapture $Port) (Join-Path $OutDir "run1") }
            $stats = Get-ZoneFrameStats $rec.Rows $gpu
            $stats["run"] = $run
            $script:runResults += [pscustomobject]$stats
            Write-Host (Format-ZoneFrameStats $stats) -ForegroundColor Green
            if (-not (Stop-ZoneEngine $st.proc $original $Port)) { $st.notes.Add("did not exit cleanly after quit") }
        }
    } catch {
        $problems += $_.Exception.Message
        Stop-ZoneProcessHard $st.proc
    }
    $problems += $st.notes
    $log = Get-ZoneLogText
    $problems += Test-ZoneLogHealth $log
    [System.IO.File]::WriteAllText((Join-Path $OutDir "run$run.log"), $log)
    if ($problems) { $anyProblem = $true; Write-Host "Run $run problems:" -ForegroundColor Red; $problems | Select-Object -Unique | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red } }
}

if ($runResults.Count -eq 0) { Write-Host "`nFAIL -- no run produced data." -ForegroundColor Red; exit 1 }

$metrics = @("avg_fps","low1_fps","low01_fps","frame_avg_ms","frame_p95_ms","frame_p99_ms","frame_max_ms","frame_sd_ms","move_avg_ms","render_avg_ms","present_avg_ms","join_avg_ms","main_cpu_avg_ms","render_cpu_avg_ms","vk_fence_avg_ms","km_acquire_avg_ms","sync_waits_avg","gpu_util_avg")
$band = [ordered]@{}
foreach ($m in $metrics) {
    $vals = @($runResults | ForEach-Object { $_.$m } | Where-Object { $null -ne $_ } | ForEach-Object { [double]$_ })
    $band[$m] = if ($vals.Count) { [ordered]@{ min = ($vals | Measure-Object -Minimum).Minimum; max = ($vals | Measure-Object -Maximum).Maximum } } else { $null }
}
[ordered]@{
    label = $Label; timestamp = (Get-Date -Format s); engine = $prov; cvars_forced = $session; prelaunch = $PreLaunch
    scenario = [ordered]@{ mode = $Mode; save = $(if ($Mode -eq "load") { $SaveName } else { $null }); warmup_sec = $WarmupSec; record_sec = $RecordSec; extra_args = $ExtraArgs }
    runs = $runResults; band = $band
} | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $OutDir "summary.json") -Encoding utf8

$md = @("# Frametime: $Label", "",
        "Engine ``$($prov.branch)@$($prov.commit)``$(if ($prov.dirty) {' (dirty)'}), exe built $($prov.exe_built). Scenario: $scenarioText, ${WarmupSec}s warm-up, ${RecordSec}s recorded. Settings: $(($prov.settings.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" }) -join ', ').", "",
        "| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |",
        "|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|")
foreach ($r in $runResults) {
    $md += "| $($r.run) | $($r.avg_fps) | $($r.low1_fps) | $($r.low01_fps) | $($r.frame_sd_ms) | $($r.frame_p99_ms) | $($r.frame_max_ms) | $($r.move_avg_ms) | $($r.render_avg_ms) | $($r.render_cpu_avg_ms) | $($r.main_cpu_avg_ms) | $($r.vk_fence_avg_ms) | $($r.km_acquire_avg_ms) | $($r.sync_waits_avg) | $($r.gpu_util_avg) |"
}
$md | Set-Content (Join-Path $OutDir "summary.md") -Encoding utf8

Write-Host "`nBand across $($runResults.Count) run(s):" -ForegroundColor Cyan
foreach ($m in $metrics) { if ($band[$m]) { Write-Host ("  {0,-17} {1} - {2}" -f $m, $band[$m].min, $band[$m].max) } }

if ($Baseline) {
    $basePath = Join-Path $Baseline "summary.json"
    if (-not (Test-Path $basePath)) { Write-Host "Baseline summary not found: $basePath" -ForegroundColor Yellow }
    else {
        $base = Get-Content $basePath -Raw | ConvertFrom-Json
        Write-Host "`nVs baseline '$($base.label)' ($($base.engine.branch)@$($base.engine.commit)):" -ForegroundColor Cyan
        foreach ($m in $metrics) {
            $b = $base.band.$m; $c = $band[$m]
            if ($null -eq $b -or $null -eq $c) { continue }
            if ($m -in @("gpu_util_avg", "sync_waits_avg")) { Write-Host ("  {0,-17} base {1}-{2}  now {3}-{4}" -f $m, $b.min, $b.max, $c.min, $c.max); continue }
            $higherBetter = $m -like "*fps"
            $verdict = if ($higherBetter) { if ($c.min -gt $b.max) { "BETTER" } elseif ($c.max -lt $b.min) { "WORSE" } else { "overlap" } }
                       else { if ($c.max -lt $b.min) { "BETTER" } elseif ($c.min -gt $b.max) { "WORSE" } else { "overlap" } }
            Write-Host ("  {0,-17} base {1}-{2}  now {3}-{4}  {5}" -f $m, $b.min, $b.max, $c.min, $c.max, $verdict)
        }
    }
}

if ($anyProblem) { Write-Host "`nDONE WITH PROBLEMS -- see run messages above. Data in $OutDir" -ForegroundColor Yellow; exit 1 }
Write-Host "`nPASS -- data in $OutDir" -ForegroundColor Green
exit 0
