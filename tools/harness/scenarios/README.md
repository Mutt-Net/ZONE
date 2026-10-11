# A/B setup scenarios

`-SetupLua` scripts for `Invoke-SameSessionAB.ps1` (pass with `-SetupLua (Get-Content <file> -Raw)`).
Each pins the camera so paused same-session A/Bs compare the same view:

| Script | Save | View | `-SetupWaitSec` |
|---|---|---|---|
| `pin_bunker.lua` | zone-harness-bunker / zone-harness-npc | bunker corridor, heading 0, pitch 0 | 8 |
| `yantar_open_spot.lua` | zone-harness-bunker | open spot outside at Yantar (terrain, huts, tarp), snapped to a level vertex | 35 (area streams in) |
| `npc_in_front.lua` | zone-harness-npc | bunker camera; nearest living stalker moved 2.5 m in front (skinned-character tests) | 6 |

Sessions are not pixel-reproducible (sub-pixel camera residue, HUD news); compare sides within one
session, and use `-GbufferPoints` (POST /gbuffer) for per-channel G-buffer comparisons.
`r__vk_skin_test` is pinned to 1 in appdata/user.ltx, so dynamic/skinned items are native in every run.
The harness strips `--vk-dbg` unless `-KeepDebugArgs` is passed: validation is OFF in plain A/B runs.
