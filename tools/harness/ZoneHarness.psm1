# ZoneHarness.psm1 -- shared helpers for the PowerShell test harness (build/launch/
# soak/frametime/A-B). Drives the engine's loopback debug API (engine/src/xrGame/
# zone_debug_http.h). The Python package tools/zone_harness is the separate client
# library for scripted UI tests; this module is the process-level runner.
#
# Lessons baked in (see README.md "Pitfalls"):
#  - Boot is detected by a /lua round-trip, never by tailing the live log (buffered).
#  - The log is truncated on every launch; read it whole, only after the process exits.
#  - The engine writes console state back to user.ltx on exit, so any cvar a test
#    forces must be restored before quit (Use-ZoneUserLtx does both, and also puts
#    the file back byte-for-byte afterwards in case the session died).
#  - "start server(all/single/alife/new)" spawns into a small test level with no
#    dynamic objects; real-level bugs need a real save (Start-ZoneGame -Mode load).

$script:Root     = "B:\STALKER-ZONE"
$script:UserLtx  = Join-Path $script:Root "appdata\user.ltx"
$script:CmdLineTxt = Join-Path $script:Root "commandline.txt"
$script:LogPath  = Join-Path $script:Root "appdata\logs\xray_fredd.log"
$script:DumpDir  = Join-Path $script:Root "appdata\logs"
$script:SaveDir  = Join-Path $script:Root "appdata\savedgames"
$script:DefaultExe = Join-Path $script:Root "bin\AnomalyVulkanAVX2.exe"

# Pinned real-level save used by default for gameplay tests (a copy, so it doesn't
# drift as the player's own autosave does). Created by New-ZonePinnedSave.
$script:PinnedSave = "zone-harness-bunker"

function Get-ZonePaths {
    [pscustomobject]@{ Root = $script:Root; UserLtx = $script:UserLtx; Log = $script:LogPath
                       DumpDir = $script:DumpDir; SaveDir = $script:SaveDir; Exe = $script:DefaultExe
                       PinnedSave = $script:PinnedSave }
}

# --- debug API -------------------------------------------------------------------

function Invoke-ZoneLua([string]$Code, [int]$TimeoutSec = 10, [int]$Port = 9000) {
    Invoke-RestMethod -Uri "http://127.0.0.1:$Port/lua" -Method Post -Body $Code -ContentType "text/plain" -TimeoutSec $TimeoutSec
}

function Set-ZoneCvars([System.Collections.IDictionary]$Map, [int]$Port = 9000) {
    if (-not $Map -or $Map.Count -eq 0) { return }
    $cmds = ($Map.GetEnumerator() | ForEach-Object { "exec_console_cmd('$($_.Key) $($_.Value)')" }) -join "; "
    $r = Invoke-ZoneLua $cmds 10 $Port
    if (-not $r.ok) { throw "setting cvars failed: $($r.error)" }
}

function Get-ZoneCapture([int]$Port = 9000) {
    # Returns @{ Raw = <bytes incl. 12-byte header>; Width; Height; Pq = <bool> }.
    # "ZCAP" = SDR BGRA8; "ZCPQ" = HDR10 swapchain, ST2084/Rec.2020 signal at 8 bits.
    $raw = (Invoke-WebRequest -Uri "http://127.0.0.1:$Port/capture" -Method Get -TimeoutSec 15 -UseBasicParsing).Content
    if ($raw.Length -lt 12) { throw "/capture returned $($raw.Length) bytes" }
    $magic = [System.Text.Encoding]::ASCII.GetString($raw[0..3])
    if ($magic -notin @("ZCAP", "ZCPQ")) { throw "/capture returned unknown header '$magic'" }
    $w = [System.BitConverter]::ToInt32($raw, 4); $h = [System.BitConverter]::ToInt32($raw, 8)
    if ($raw.Length - 12 -ne $w * $h * 4) { throw "/capture size mismatch for ${w}x${h}" }
    [pscustomobject]@{ Raw = $raw; Width = $w; Height = $h; Pq = ($magic -eq "ZCPQ") }
}

function Save-ZoneCapture($Capture, [string]$PathNoExt) {
    # Always writes <PathNoExt>.bgra (raw, for tools/harness/frame_tools.py). Writes a
    # .png too for SDR frames; PQ frames need decoding (frame_tools.py preview).
    [System.IO.File]::WriteAllBytes("$PathNoExt.bgra", $Capture.Raw)
    if ($Capture.Pq) { return }
    Add-Type -AssemblyName System.Drawing
    $w = $Capture.Width; $h = $Capture.Height
    $bmp = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
    $data = $bmp.LockBits((New-Object System.Drawing.Rectangle(0, 0, $w, $h)), [System.Drawing.Imaging.ImageLockMode]::WriteOnly, $bmp.PixelFormat)
    try {
        for ($y = 0; $y -lt $h; $y++) {
            [System.Runtime.InteropServices.Marshal]::Copy($Capture.Raw, 12 + $y * $w * 4, [IntPtr]($data.Scan0.ToInt64() + $y * $data.Stride), $w * 4)
        }
    } finally { $bmp.UnlockBits($data) }
    $out = New-Object System.Drawing.Bitmap($w, $h, [System.Drawing.Imaging.PixelFormat]::Format24bppRgb)
    $g = [System.Drawing.Graphics]::FromImage($out); $g.DrawImage($bmp, 0, 0, $w, $h); $g.Dispose()
    $out.Save("$PathNoExt.png", [System.Drawing.Imaging.ImageFormat]::Png)
    $out.Dispose(); $bmp.Dispose()
}

# --- user.ltx --------------------------------------------------------------------

function Get-ZoneUserLtxValues([string[]]$Keys) {
    $vals = @{}
    foreach ($line in Get-Content $script:UserLtx) {
        $parts = $line.Trim() -split '\s+', 2
        if ($parts.Count -eq 2 -and $Keys -contains $parts[0]) { $vals[$parts[0]] = $parts[1] }
    }
    $vals
}

function Use-ZoneUserLtx([System.Collections.IDictionary]$PreLaunch = @{}, [scriptblock]$Body, [switch]$StripDebugArgs) {
    # Runs $Body with user.ltx temporarily edited (for settings only read at startup,
    # e.g. r4_hdr10_on), then restores the original file byte-for-byte -- including
    # whatever the engine wrote back on exit.
    # -StripDebugArgs also drops --vk-dbg/--dxgi-dbg from commandline.txt for the run (restored
    # after). Perf tests need it: --vk-dbg turns on the D3D11 debug layer and Vulkan validation
    # in R5VK, which inflated main-thread render CPU in every R5VK measurement before 2026-10-10.
    $backup = [System.IO.File]::ReadAllBytes($script:UserLtx)
    $cmdBackup = if ($StripDebugArgs -and (Test-Path $script:CmdLineTxt)) { [System.IO.File]::ReadAllBytes($script:CmdLineTxt) } else { $null }
    try {
        if ($null -ne $cmdBackup) {
            $cl = [System.Text.Encoding]::ASCII.GetString($cmdBackup) -replace '(^|\s)--(vk|dxgi)-dbg(?=\s|$)', ''
            [System.IO.File]::WriteAllText($script:CmdLineTxt, $cl.Trim(), [System.Text.Encoding]::ASCII)
        }
        if ($PreLaunch.Count) {
            $lines = Get-Content $script:UserLtx
            foreach ($k in $PreLaunch.Keys) {
                $found = $false
                $lines = $lines | ForEach-Object { if ($_ -match "^$([regex]::Escape($k))\s") { $found = $true; "$k $($PreLaunch[$k])" } else { $_ } }
                if (-not $found) { $lines += "$k $($PreLaunch[$k])" }
            }
            Set-Content -Path $script:UserLtx -Value $lines -Encoding ascii
        }
        & $Body
    } finally {
        [System.IO.File]::WriteAllBytes($script:UserLtx, $backup)
        if ($null -ne $cmdBackup) { [System.IO.File]::WriteAllBytes($script:CmdLineTxt, $cmdBackup) }
    }
}

# --- process lifecycle -----------------------------------------------------------

function Stop-ZoneProcessHard($Process) {
    # Kill and WAIT: a crashed engine sits in its crash handler holding the exe and the
    # log open, so copying an exe or reading the log straight after Kill() can fail.
    if (-not $Process -or $Process.HasExited) { return }
    try { $Process.Kill() } catch { }
    try { [void]$Process.WaitForExit(20000) } catch { }
}

function Get-ZoneLogText {
    # Whole-file read. Only meaningful after the process has exited (buffered writes).
    if (-not (Test-Path $script:LogPath)) { return "" }
    $fs = [System.IO.File]::Open($script:LogPath, 'Open', 'Read', 'ReadWrite')
    try {
        $len = [int]$fs.Length; $buf = New-Object byte[] $len; $read = 0
        while ($read -lt $len) { $n = $fs.Read($buf, $read, $len - $read); if ($n -le 0) { break }; $read += $n }
        [System.Text.Encoding]::UTF8.GetString($buf, 0, $read)
    } finally { $fs.Dispose() }
}

function Get-ZoneCrashDumps { if (Test-Path $script:DumpDir) { @(Get-ChildItem $script:DumpDir -Filter *.mdmp | ForEach-Object Name) } else { @() } }

function Get-ZoneCrashStack([string]$LogText) {
    # Engine source frames of the first "stack trace:" block, or $null if none.
    if ($LogText -notmatch "(?s)stack trace:(.*?)at address") { return $null }
    $frames = $Matches[1] -split "`n" | Where-Object { $_ -match "\.cpp \(\d+\)" -and $_ -notmatch "StackWalker|xrDebugNew" } |
        ForEach-Object { ($_ -replace '^\[[^\]]*\]\s*', '').Trim() }
    @($frames | Select-Object -First 8)
}

function Start-ZoneEngine([string]$Exe = $script:DefaultExe, [string[]]$ExtraArgs = @(), [int]$Port = 9000, [int]$BootTimeoutSec = 120) {
    # Launches with the debug API and waits for a /lua round-trip (= main loop running).
    if (-not (Test-Path $Exe)) { throw "Exe not found: $Exe" }
    $args2 = @($ExtraArgs | Where-Object { $_ }) + @("--zone-debug-http", "--zone-debug-http-port", "$Port")
    $proc = Start-Process -FilePath $Exe -ArgumentList $args2 -WorkingDirectory $script:Root -PassThru
    $deadline = (Get-Date).AddSeconds($BootTimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if ($proc.HasExited) { throw "process exited during boot (code $($proc.ExitCode))" }
        try { if ((Invoke-ZoneLua "return 1" 2 $Port).ok) { return $proc } } catch { Start-Sleep -Milliseconds 500 }
    }
    Stop-ZoneProcessHard $proc
    throw "debug HTTP API never came up within ${BootTimeoutSec}s"
}

function Start-ZoneGame([ValidateSet("new", "load")][string]$Mode = "load", [string]$SaveName = $script:PinnedSave,
                        $Process, [int]$Port = 9000, [int]$TimeoutSec = 180) {
    # Same commands the main-menu UI uses (gamedata\scripts\ui_main_menu.script).
    # NOT "load <name>": that only works once an ALife session already exists.
    if ($Mode -eq "load" -and -not (Test-Path (Join-Path $script:SaveDir "$SaveName.scop"))) {
        throw "save '$SaveName' not found in $script:SaveDir (create the pinned one with New-ZonePinnedSave)"
    }
    $cmd = if ($Mode -eq "new") { "start server(all/single/alife/new) client(localhost)" } else { "start server($SaveName/single/alife/load) client(localhost)" }
    Invoke-ZoneLua "exec_console_cmd('$cmd')" 10 $Port | Out-Null
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if ($Process -and $Process.HasExited) { throw "process exited while loading (code $($Process.ExitCode))" }
        try { $r = Invoke-ZoneLua "return (db.actor ~= nil)" 5 $Port; if ($r.ok -and $r.result -eq $true) { break } } catch { }
        Start-Sleep -Seconds 1
    }
    if ((Get-Date) -ge $deadline) { throw "level never finished loading (db.actor stayed nil) within ${TimeoutSec}s" }
    # Even with keypress_on_start off, make sure the game isn't sitting paused.
    try { if ((Invoke-ZoneLua "return device():is_paused()" 5 $Port).result) { Invoke-RestMethod -Uri "http://127.0.0.1:$Port/input" -Method Post -Body '{"dik":57,"action":"tap"}' -TimeoutSec 5 | Out-Null } } catch { }
}

function Stop-ZoneEngine($Process, [System.Collections.IDictionary]$RestoreCvars = @{}, [int]$Port = 9000, [int]$TimeoutSec = 30) {
    # Restores session cvars (engine persists them on exit), quits, waits. Returns $true on a clean exit.
    if ($Process.HasExited) { return $false }
    try { Set-ZoneCvars $RestoreCvars $Port } catch { }
    try { Invoke-ZoneLua "exec_console_cmd('quit')" 10 $Port | Out-Null } catch { }
    if ($Process.WaitForExit($TimeoutSec * 1000)) { return $true }
    Stop-ZoneProcessHard $Process
    $false
}

function Test-ZoneLogHealth([string]$LogText) {
    # Returns a list of problems found in a post-exit log (empty = healthy).
    $problems = @()
    if ($LogText -match "FATAL ERROR") { $problems += "FATAL ERROR in log" }
    if ($LogText -match "Debug Assertion Failed") { $problems += "Debug Assertion Failed in log" }
    if ($LogText -match "R_ASSERT") { $problems += "R_ASSERT in log" }
    if ($LogText -match "Access violation") { $problems += "Access violation in log" }
    if ($LogText -match "unhandled exception|what\(\):") { $problems += "unhandled C++ exception text in log" }
    $stack = Get-ZoneCrashStack $LogText
    if ($stack) { $problems += "crash stack: " + ($stack -join " <- ") }
    $problems
}

function New-ZonePinnedSave([string]$From = "fredd - autosave", [string]$To = $script:PinnedSave, [switch]$Force) {
    # Copies a save (.scop/.scoc/.dds) to a harness-owned name so gameplay tests load
    # the same real level every run.
    foreach ($ext in ".scop", ".scoc", ".dds") {
        $src = Join-Path $script:SaveDir "$From$ext"; $dst = Join-Path $script:SaveDir "$To$ext"
        if (-not (Test-Path $src)) { if ($ext -ne ".dds") { throw "missing $src" } else { continue } }
        if ((Test-Path $dst) -and -not $Force) { throw "$dst exists (use -Force to overwrite)" }
        Copy-Item $src $dst -Force
    }
    "pinned '$From' as '$To'"
}

# --- frametime recording (engine FrameTimeRecorder, /frametimes/*) -------------------

function Start-ZoneFrameRecording([int]$MaxFrames = 100000, [int]$Port = 9000) {
    $r = Invoke-RestMethod -Uri "http://127.0.0.1:$Port/frametimes/start" -Method Post -Body "$MaxFrames" -ContentType "text/plain" -TimeoutSec 10
    if (-not $r.ok) { throw "/frametimes/start failed" }
}

function Wait-ZoneRecording([int]$Seconds, $Process, [string[]]$DumpsBefore = @()) {
    # Sleeps through a recording window with no debug-API traffic, sampling GPU
    # utilisation via one-shot nvidia-smi calls (~1/s; its -lms logger loses its
    # buffer when killed). Returns the samples. Throws on exit/crash.
    $hasSmi = [bool](Get-Command nvidia-smi -ErrorAction SilentlyContinue)
    $gpu = New-Object System.Collections.Generic.List[double]
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        if ($Process -and $Process.HasExited) { throw "process exited during recording (code $($Process.ExitCode))" }
        $new = Get-ZoneCrashDumps | Where-Object { $DumpsBefore -notcontains $_ }
        if ($new) { throw "crash dump appeared during recording: $($new -join ', ')" }
        if ($hasSmi) {
            $u = (& nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>$null | Select-Object -First 1)
            if ("$u".Trim() -match '^\d+$') { $gpu.Add([double]"$u".Trim()) }
        }
        Start-Sleep -Milliseconds 1000
    }
    ,$gpu
}

function Stop-ZoneFrameRecording([int]$Port = 9000) {
    # Returns @{ Csv = <text>; Rows = <objects>; Dropped = <int> }.
    $resp = Invoke-WebRequest -Uri "http://127.0.0.1:$Port/frametimes/stop" -Method Post -TimeoutSec 30 -UseBasicParsing
    $csv = if ($resp.Content -is [byte[]]) { [System.Text.Encoding]::ASCII.GetString($resp.Content) } else { [string]$resp.Content }
    $rows = @(($csv -split "`n" | Where-Object { $_ -and -not $_.StartsWith("#") }) | ConvertFrom-Csv)
    $dropped = if ($csv -match "# dropped=(\d+)") { [int]$Matches[1] } else { 0 }
    [pscustomobject]@{ Csv = $csv; Rows = $rows; Dropped = $dropped }
}

function Get-ZonePercentile([double[]]$Sorted, [double]$P) {
    if ($Sorted.Count -eq 0) { return [double]::NaN }
    $idx = [math]::Ceiling($P / 100.0 * $Sorted.Count) - 1
    $Sorted[[math]::Max(0, [math]::Min($Sorted.Count - 1, $idx))]
}

function Get-ZoneFrameStats($Rows, $GpuSamples) {
    # "1% low"/"0.1% low" are percentile FPS (1000/p99, 1000/p99.9), CapFrameX P1/P0.1.
    $ft = [double[]]($Rows | ForEach-Object { [double]$_.frame_ms })
    $sorted = [double[]]($ft | Sort-Object)
    $n = $ft.Count; $sum = ($ft | Measure-Object -Sum).Sum; $mean = $sum / $n
    $var = ($ft | ForEach-Object { ($_ - $mean) * ($_ - $mean) } | Measure-Object -Sum).Sum / $n
    $avgOf = { param($col) [math]::Round((($Rows | ForEach-Object { [double]$_.$col }) | Measure-Object -Average).Average, 3) }
    $p99 = Get-ZonePercentile $sorted 99; $p999 = Get-ZonePercentile $sorted 99.9
    [ordered]@{
        frames = $n
        avg_fps = [math]::Round(1000.0 * $n / $sum, 2)
        low1_fps = [math]::Round(1000.0 / $p99, 2)
        low01_fps = [math]::Round(1000.0 / $p999, 2)
        frame_avg_ms = [math]::Round($mean, 3)
        frame_p95_ms = [math]::Round((Get-ZonePercentile $sorted 95), 3)
        frame_p99_ms = [math]::Round($p99, 3)
        frame_max_ms = [math]::Round($sorted[$n - 1], 3)
        frame_sd_ms = [math]::Round([math]::Sqrt($var), 3)
        move_avg_ms = & $avgOf "move_ms"
        render_avg_ms = & $avgOf "render_ms"
        present_avg_ms = & $avgOf "present_ms"
        join_avg_ms = & $avgOf "join_ms"
        main_cpu_avg_ms = & $avgOf "main_cpu_ms"
        render_cpu_avg_ms = & $avgOf "render_cpu_ms"
        vk_fence_avg_ms = & $avgOf "vk_fence_ms"
        km_acquire_avg_ms = & $avgOf "km_acquire_ms"
        occq_avg_ms = & $avgOf "occq_ms"
        qsync_avg_ms = & $avgOf "qsync_ms"
        sync_waits_avg = [math]::Round((($Rows | ForEach-Object { [double]$_.sync_waits }) | Measure-Object -Average).Average, 1)
        gpu_util_avg = if ($GpuSamples -and $GpuSamples.Count) { [math]::Round(($GpuSamples | Measure-Object -Average).Average, 1) } else { $null }
    }
}

function Format-ZoneFrameStats($S) {
    "avg {0} fps | 1% low {1} | 0.1% low {2} | sd {3} ms | move {4} render {5} (cpu {6}, present {7}) join {8} | main cpu {9} ms | sync: fence {10} + keyed-mutex {11} + occq {14} + qsync {15} ms / {12} waits | GPU {13}%" -f `
        $S.avg_fps, $S.low1_fps, $S.low01_fps, $S.frame_sd_ms, $S.move_avg_ms, $S.render_avg_ms, $S.render_cpu_avg_ms,
        $S.present_avg_ms, $S.join_avg_ms, $S.main_cpu_avg_ms, $S.vk_fence_avg_ms, $S.km_acquire_avg_ms, $S.sync_waits_avg, $S.gpu_util_avg, $S.occq_avg_ms, $S.qsync_avg_ms
}

function Get-ZoneProvenance([string]$Exe = $script:DefaultExe) {
    $repo = "B:\Z.O.N.E\engine"
    $exeItem = Get-Item $Exe
    [ordered]@{
        branch = (& git -C $repo rev-parse --abbrev-ref HEAD 2>$null)
        commit = (& git -C $repo rev-parse --short HEAD 2>$null)
        dirty = [bool](& git -C $repo status --porcelain --untracked-files=no 2>$null)
        exe = $exeItem.FullName; exe_built = $exeItem.LastWriteTime.ToString("s")
        settings = Get-ZoneUserLtxValues @("renderer", "vid_mode", "rs_screenmode", "r__fsr2", "r4_hdr10_on")
    }
}

Export-ModuleMember -Function *-Zone*
