# harness — build, launch, soak and measure the engine

PowerShell runner for `AnomalyVulkanAVX2.exe`: builds and deploys it, launches it with
the loopback debug API (`engine/src/xrGame/zone_debug_http.h`), drives it into a level,
and checks or measures it. Sibling of `tools/zone_harness` (the Python client library
for scripted UI tests); this one owns the process lifecycle.

Install location assumptions (edit `ZoneHarness.psm1` if they change): game at
`B:\STALKER-ZONE`, engine repo at `B:\Z.O.N.E\engine`, build dir
`engine\_build\MSVS.MSVC.Ninja.AVX2`.

## Scripts

| Script | What it does |
|---|---|
| `Test-Zone.ps1` | Entry point: build + deploy, smoke test, optionally `-Gameplay` soak and `-Frametime` band. |
| `Build-Zone.ps1` | Builds the AVX2 Vulkan exe (`-KeepGoing` = `ninja -k 0`, surfaces every error in one run) and copies exe+pdb into `B:\STALKER-ZONE\bin`. `-CheckDX11` also compiles `AnomalyDX11AVX2.exe` (not deployed): use it for any change to shared renderer code. |
| `Invoke-SmokeTest.ps1` | Boot to main menu, clean shutdown, log + crash-dump checks. |
| `Invoke-GameplaySoakTest.ps1` | Into a level, soak, actor sanity, real frame, clean shutdown. Scenarios: `load` (pinned real save) and `new` (test level); both by default. |
| `Invoke-FrametimeTest.ps1` | N fresh launches, per-frame timings from the engine's `FrameTimeRecorder`, CSVs + band summary, `-Baseline` band-vs-band verdicts. |
| `Invoke-SameSessionAB.ps1` | Switch cvars live inside ONE session (A,B,A by default), record + capture each phase, compare frametimes and images against the repeated-A noise floor. |
| `frame_tools.py` | Offline capture analysis: `diff`, `transfer` (luma curve), `preview` (decodes HDR10/PQ captures to nits + tonemapped PNG). Needs numpy + Pillow. |
| `ZoneHarness.psm1` | Shared helpers used by all of the above. |

Output goes to `B:\Z.O.N.E\measurements\harness\<stamp>_<label>\` (raw `.bgra`
captures, logs and PNGs are gitignored; summaries and CSVs can be committed).

## Scenarios

- **`load` (default)** — the pinned save `zone-harness-bunker`, a copy of a real
  playthrough save so it doesn't drift as the player's autosave does. Real levels have
  NPCs, weapons, particles and doors. Re-pin with
  `Import-Module .\ZoneHarness.psm1; New-ZonePinnedSave -From "<save>" -Force`.
- **`new`** — `start server(all/single/alife/new)`: a small brick-corridor test level
  with **no dynamic objects**. Cheap and deterministic, but it hid a real-level crash
  for a day (69cd220e) — never rely on it alone.

## Measuring: which tool

- Comparing two **builds** or a **startup-only setting** (e.g. `r4_hdr10_on` via
  `-PreLaunch`): `Invoke-FrametimeTest.ps1`, 3 runs each, band vs band.
- Comparing two **live settings** (e.g. the `r__vk_*_test` bridges): `Invoke-SameSessionAB.ps1`.
  Session-to-session drift is ~1 ms / ~2 fps and a new game randomises weather and time
  of day; inside one session the repeated-A noise floor can be as low as 0.1 luma.
- Asking whether two paths render the **same image**: add `-Pause`. The world stops,
  rendering doesn't, so the diff contains only the switched path (exact matches read
  0.00). Without it, clouds/particles/light flicker add 0.1-1+ of noise even with game
  time slowed to ~0.

Frametime columns: `frame`, `move` (FrameMove), `render` (Begin..End incl. present),
`present`, `join` (waiting on MT secondary tasks), `main_cpu`/`render_cpu` (main-thread
CPU actually consumed — `render_cpu` well below `render` means waiting, not working),
`vk_fence`/`km_acquire` (CPU blocked in Vulkan fence waits / D3D11 keyed-mutex acquires),
`sync_waits`. GPU utilisation is sampled with `nvidia-smi` during recording.

## Pitfalls (each one bit us once)

- **Boot detection**: a `/lua` round-trip is the only reliable "main loop running"
  signal. The engine's log writes are buffered; a live log tail misses the boot marker.
- **The log is truncated on every launch** and read only after exit. Never offset-diff it.
- **The engine writes console state back to `user.ltx` on exit.** Every forced cvar is
  restored before quit, and `Use-ZoneUserLtx` additionally restores the file
  byte-for-byte afterwards.
- **`keypress_on_start`** holds the game at "press any key" after load; forced off.
- **`exec_console_cmd('load <save>')` silently no-ops from the main menu**; use
  `start server(<save>/single/alife/load) client(localhost)` (what `Start-ZoneGame` does).
- **A crashed engine doesn't exit** — it sits in its crash handler. Tests watch for new
  `.mdmp` files during soaks/recordings, and kills always wait for the process to go
  away (`Stop-ZoneProcessHard`) before touching the exe or the log.
- **Brightness heuristics**: sample channel-aligned and never average alpha (≈255
  everywhere) — that once made an all-black frame "pass".
- **HDR10**: with an HDR10 swapchain `/capture` returns `ZCPQ` (PQ-encoded Rec.2020 at
  8 bits/channel). Decode with `frame_tools.py preview` before judging by eye.
- **PowerShell 5.1**: keep scripts ASCII (BOM-less UTF-8 is read as ANSI);
  `@($genericList)` throws "Argument types do not match" — use `.ToArray()`;
  scriptblocks passed to `Use-ZoneUserLtx -Body` run in a child scope, so mutate a
  holder (`$st.x = ...`) rather than assigning outer variables.
