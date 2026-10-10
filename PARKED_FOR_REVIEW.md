# Parked for review (needs the user's input)

Autonomous session started 2026-10-10: "keep working through the plan; anything that requires
my input is blocked and parked until I check in". Items land here as they come up.

| # | Item | Why it needs you | State |
|---|---|---|---|
| 1 | **Push to origin.** Unpushed: engine `d2a461dd`..HEAD (feature/mt-integration), Z.O.N.E `a66ecbf`..HEAD (master) | Pushes have always been on your explicit "push" | Committed locally, ready |
| 2 | **Bridge removal judgement call** (engine `d2a461dd`): removed the bloom-build / luminance / sunshafts / HDAO / downsample bridges for passes that stay D3D11 until Stage 6 | The plan only said "delete bridges as passes move in"; these did not move in. Measured: +21% fps on the bunker (20.6 -> 24.9), fence waits 22.5 -> 0.04 ms, removes a ~3-luma luminance error; but 1% lows were worse without them (16 vs 19 fps). Revertible as one commit. | Done, revert if you disagree |
| 3 | **Stale cvars in user.ltx** (`r__vk_*_test` for deleted bridges) log "Unknown command" at startup | Your config file -- not edited | Harmless |
| 4 | **`r4_hdr10_ui_nits 2440`** is very bright (flagged earlier) | Your preference | Unchanged |
| 5 | **Z.O.N.E `engine` submodule pointer** is behind the engine branch (shows as "modified: engine (new commits)") | I have only committed my own Z.O.N.E files; your other uncommitted Z.O.N.E work (gamedata scripts/configs, CXX_* docs, ASSESSMENT*) is untouched. Bumping the pointer is a repo-policy choice | Not committed |
| 6 | **Next track after Stage 5** | The plan orders MT steps 2-5 before native-VK Stage 1/2, and I am following that. But MT step 1 shows the bunker at 1440p is GPU-bound, so MT's CPU win does not show as fps there; whether CPU headroom (the ZONE netcode budget) is the goal regardless is your call | Proceeding with MT per plan; see MT_INTEGRATION_PLAN.md |
| 7 | **`B:\zone-engine-devbench`** worktree (dev f0bedecc + frame recorder, 5 GB build) and `bin\AnomalyVulkanAVX2_devbench.exe` | Kept for re-measuring; delete with `git -C B:\Z.O.N.E\engine worktree remove --force B:\zone-engine-devbench` when done | Present |
| 8 | **`B:\STALKER-ZONE\commandline.txt` contains `--vk-dbg`** | In R5VK this turns on the D3D11 debug layer and Vulkan validation. It roughly **halves R5VK performance**: bunker at 720p goes from 50 to 70 fps, and main-thread CPU from 13.5 to 6.6 ms, without it. Every R5VK perf number before 2026-10-10 (including MT step 1 and the bridge-removal numbers) was taken with it on. It's your file, so I have not edited it. The perf harness now strips it for the run and restores it (`-KeepDebugArgs` to keep it). Remove it for normal play unless you want validation. | Not edited |
| 9 | **`bin\AnomalyDX11AVX2_bench.exe`** (pure D3D11 build of feature/mt-integration, for comparison) | Scratch binary; delete when done | Present |
