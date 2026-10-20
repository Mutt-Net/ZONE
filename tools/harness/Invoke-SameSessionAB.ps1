<#
.SYNOPSIS
  A/B inside ONE game session: switch console settings live between phases, record
  frametimes and capture a frame per phase, then compare. For questions whose answer
  is smaller than session-to-session drift (~1 ms / ~2 fps, plus a new game's random
  weather/time of day), which separate launches can't resolve.

.DESCRIPTION
  launch -> session cvars -> start game -> warm up -> for each phase in -Sequence
  (default A,B,A): apply that side's cvars, settle -SettleSec, record -RecordSec, capture.
  The repeated A phase is the noise floor: an A/B difference only counts if it is clearly
  larger than A vs A-again (both for frametimes and for the image diff).

  Only settings that can change live belong in -A/-B (e.g. the r__vk_*_test bridge
  cvars). Startup-only settings (e.g. r4_hdr10_on) go in -PreLaunch and apply to the
  whole session -- compare those with two runs instead.

  Image comparison uses frame_tools.py (python, numpy, Pillow) if available.

  -Pause pauses the game (device():pause(true)) after -SetupLua: the world stops but
  rendering continues, so every phase sees the same scene and the image diff measures
  only the switched path. Use it for any image-correctness question -- clouds, weather
  and particles move even with a near-zero time factor, which buries small differences
  (an SMAA texture-swizzle bug at 0.31 mean / p99 9 was invisible without it and exact
  with it). Frametimes under -Pause exclude game logic.

.EXAMPLE
  # Is the native VK post host pixel-identical to the D3D11 passes it replaces?
  .\Invoke-SameSessionAB.ps1 -Label host -LabelA host -LabelB d3d11 -A @{ r__vk_post_host = "1" } `
      -B @{ r__vk_post_host = "0" } -Sequence ABABAB -SettleSec 2 -RecordSec 3 -Pause

.EXAMPLE
  # Cost and image effect of all bridged VK passes, measured in one session:
  $bridges = @{}; Get-Content B:\STALKER-ZONE\appdata\user.ltx | Where-Object { $_ -match '^r__vk_\S+_test 1$' } |
      ForEach-Object { $bridges[($_ -split ' ')[0]] = "0" }
  .\Invoke-SameSessionAB.ps1 -Label bridges -LabelA on -LabelB off -B $bridges
#>
param(
    [string]$Label = "ab",
    [System.Collections.IDictionary]$A = @{},
    [System.Collections.IDictionary]$B = @{},
    [string]$LabelA = "A",
    [string]$LabelB = "B",
    [ValidatePattern('^[AB]+$')]
    [string]$Sequence = "ABA",
    [int]$WarmupSec = 20,
    [int]$SettleSec = 5,
    [int]$RecordSec = 20,
    [ValidateSet("load", "new")]
    [string]$Mode = "load",
    [string]$SaveName,
    [System.Collections.IDictionary]$PreLaunch = @{},
    # Lua run once after the warm-up, before the first phase (e.g. aim the camera:
    # "db.actor:set_actor_direction(h, p)"). Must return a value; a failure aborts.
    [string]$SetupLua,
    # Seconds to wait after -SetupLua before pausing / the first phase (e.g. for actions it
    # schedules with CreateTimeEvent -- drawing a weapon, aiming).
    [int]$SetupWaitSec = 2,
    [switch]$Pause,
    [switch]$KeepDebugArgs,
    [switch]$TestExperimentalVkPath,  # leave r__gpu_driven / r__vk_gpud_* to -PreLaunch / -A / -B   # keep --vk-dbg/--dxgi-dbg from commandline.txt (perf tests strip them)
    [string[]]$ExtraArgs = @(),
    # Another build to run (e.g. AnomalyDX11AVX2.exe copied into bin, with -PreLaunch
    # @{ renderer = "renderer_r4" }). Defaults to the deployed bin\AnomalyVulkanAVX2.exe.
    [string]$Exe,
    # Skip the per-phase /capture (it is native-VK only: use it for a D3D11 exe).
    [switch]$NoCapture,
    # Normalized screen points "x y x y ..." to read back from the G-buffer (POST /gbuffer,
    # native-VK build) in every phase; JSON saved next to each capture as <phase>.gbuffer.json.
    [string]$GbufferPoints = "",
    [int]$Port = 9000,
    [string]$OutRoot = "B:\Z.O.N.E\measurements\harness"
)

$ErrorActionPreference = "Stop"
Import-Module (Join-Path $PSScriptRoot "ZoneHarness.psm1") -Force
if (-not $SaveName) { $SaveName = (Get-ZonePaths).PinnedSave }
if (-not $Exe) { $Exe = (Get-ZonePaths).Exe }

# Every key either side touches must be defined on both sides, or a phase would inherit
# the previous phase's value. Missing values default to the current user.ltx value.
$keys = @($A.Keys) + @($B.Keys) | Select-Object -Unique
$current = Get-ZoneUserLtxValues $keys
$sideA = [ordered]@{}; $sideB = [ordered]@{}
foreach ($k in $keys) {
    $sideA[$k] = if ($A.Contains($k)) { [string]$A[$k] } elseif ($current.ContainsKey($k)) { $current[$k] } else { throw "no value for '$k' on side A (not in user.ltx either)" }
    $sideB[$k] = if ($B.Contains($k)) { [string]$B[$k] } elseif ($current.ContainsKey($k)) { $current[$k] } else { throw "no value for '$k' on side B (not in user.ltx either)" }
}

$session = [ordered]@{ r__framelimit = "0"; rs_v_sync = "off"; keypress_on_start = "off" }
# The experimental native-VK G-buffer path stays off unless asked for (as Invoke-FrametimeTest).
if (-not $TestExperimentalVkPath) { $session["r__vk_gpud_flip_legacy_draw"] = "0"; $session["r__vk_gpud_test"] = "0"; $session["r__gpu_driven"] = "0" }
$stamp = Get-Date -Format "yyyyMMdd-HHmm"
$OutDir = Join-Path $OutRoot "${stamp}_$Label"
New-Item -ItemType Directory -Force $OutDir | Out-Null
$phases = @(); $i = 0
foreach ($ch in $Sequence.ToCharArray()) {
    $i++
    $name = if ($ch -eq 'A') { $LabelA } else { $LabelB }
    $phases += [pscustomobject]@{ Index = $i; Side = "$ch"; Name = ("{0:D2}_{1}" -f $i, $name); Cvars = $(if ($ch -eq 'A') { $sideA } else { $sideB }) }
}
Write-Host "Same-session A/B '$Label': $($phases.Name -join ' -> '), record ${RecordSec}s each. Output $OutDir" -ForegroundColor Cyan

$st = @{ proc = $null; results = (New-Object System.Collections.Generic.List[object]); prov = $null }
$problems = @(); $dumpsBefore = Get-ZoneCrashDumps
try {
    Use-ZoneUserLtx -PreLaunch $PreLaunch -StripDebugArgs:(-not $KeepDebugArgs) -Body {
        $st.prov = Get-ZoneProvenance -Exe $Exe
        $st.proc = Start-ZoneEngine -Exe $Exe -ExtraArgs $ExtraArgs -Port $Port
        Set-ZoneCvars $session $Port
        Start-ZoneGame -Mode $Mode -SaveName $SaveName -Process $st.proc -Port $Port
        Write-Host "In game. Warm-up ${WarmupSec}s..." -ForegroundColor Green
        Start-Sleep -Seconds $WarmupSec
        if ($SetupLua) {
            $r = Invoke-ZoneLua $SetupLua 10 $Port
            if (-not $r.ok) { throw "-SetupLua failed: $($r.error)" }
            Write-Host "SetupLua -> $($r.result | ConvertTo-Json -Compress)" -ForegroundColor Cyan
            Start-Sleep -Seconds $SetupWaitSec
        }
        if ($Pause) {
            $r = Invoke-ZoneLua "device():pause(true); return device():is_paused()" 10 $Port
            if (-not $r.ok -or -not $r.result) { throw "-Pause failed: $($r.error)" }
            Write-Host "Game paused (rendering continues)." -ForegroundColor Cyan
            Start-Sleep -Seconds 10  # exposure adaptation keeps converging after the pause (3 s left phase 1 at 0.4 off)
        }
        foreach ($ph in $phases) {
            Set-ZoneCvars $ph.Cvars $Port
            Start-Sleep -Seconds $SettleSec
            Start-ZoneFrameRecording -Port $Port
            $gpu = Wait-ZoneRecording -Seconds $RecordSec -Process $st.proc -DumpsBefore $dumpsBefore
            $rec = Stop-ZoneFrameRecording -Port $Port
            [System.IO.File]::WriteAllText((Join-Path $OutDir "$($ph.Name).csv"), $rec.Csv)
            if (-not $NoCapture) { Save-ZoneCapture (Get-ZoneCapture $Port) (Join-Path $OutDir $ph.Name) }
            if ($GbufferPoints) {
                try {
                    $gb = Invoke-RestMethod -Uri "http://127.0.0.1:$Port/gbuffer" -Method Post -Body $GbufferPoints -TimeoutSec 15
                    ($gb | ConvertTo-Json -Depth 6) | Set-Content -Encoding utf8 (Join-Path $OutDir "$($ph.Name).gbuffer.json")
                } catch { Write-Host "  /gbuffer failed: $($_.Exception.Message)" -ForegroundColor Yellow }
            }
            $s = Get-ZoneFrameStats $rec.Rows $gpu
            $s["phase"] = $ph.Name; $s["side"] = $ph.Side
            $st.results.Add([pscustomobject]$s)
            Write-Host ("{0,-16} {1}" -f $ph.Name, (Format-ZoneFrameStats $s)) -ForegroundColor Green
        }
        # Session cvars and A/B cvars are both put back by Use-ZoneUserLtx restoring the file.
        Stop-ZoneEngine $st.proc @{} $Port | Out-Null
    }
} catch {
    $problems += $_.Exception.Message
    Stop-ZoneProcessHard $st.proc
}
$problems += Test-ZoneLogHealth (Get-ZoneLogText)
$results = $st.results.ToArray()   # @() on a generic List throws "Argument types do not match" in PS 5.1

# --- comparison --------------------------------------------------------------------
if ($results.Count -ge 2) {
    $first = $results[0]
    Write-Host "`nFrametime vs $($first.phase) (repeat of the same side = noise floor):" -ForegroundColor Cyan
    foreach ($r in $results | Select-Object -Skip 1) {
        Write-Host ("  {0,-16} avg fps {1,7} ({2,6:+0.0;-0.0}%)  frame {3,7} ms  main cpu {4,6} ms  fence {5,6} ms" -f $r.phase, $r.avg_fps,
            (100.0 * ($r.avg_fps - $first.avg_fps) / $first.avg_fps), $r.frame_avg_ms, $r.main_cpu_avg_ms, $r.vk_fence_avg_ms)
    }
    $py = Get-Command python -ErrorAction SilentlyContinue
    if ($NoCapture) { }
    elseif ($py) {
        Write-Host "`nImage diff vs $($first.phase):" -ForegroundColor Cyan
        $tool = Join-Path $PSScriptRoot "frame_tools.py"
        $others = @($results | Select-Object -Skip 1 | ForEach-Object { Join-Path $OutDir "$($_.phase).bgra" }) # (an array even for one: splatting a string passes its characters)
        & python $tool diff (Join-Path $OutDir "$($first.phase).bgra") @others
        & python $tool preview @($results | ForEach-Object { Join-Path $OutDir "$($_.phase).bgra" }) | Out-Null
    } else { Write-Host "(python not found: skipping image diff; run frame_tools.py later)" -ForegroundColor Yellow }
}

[ordered]@{ label = $Label; timestamp = (Get-Date -Format s); engine = $st.prov; sequence = $Sequence
            sides = [ordered]@{ A = [ordered]@{ label = $LabelA; cvars = $sideA }; B = [ordered]@{ label = $LabelB; cvars = $sideB } }
            prelaunch = $PreLaunch; scenario = [ordered]@{ mode = $Mode; save = $SaveName }; phases = $results
} | ConvertTo-Json -Depth 6 | Set-Content (Join-Path $OutDir "summary.json") -Encoding utf8

if ($problems) { Write-Host "`nPROBLEMS:" -ForegroundColor Red; $problems | Select-Object -Unique | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }; exit 1 }
Write-Host "`nDONE -- data in $OutDir" -ForegroundColor Green
exit 0
