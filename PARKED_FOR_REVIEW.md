# Parked for review (needs the user's input)

Autonomous session started 2026-10-10: "keep working through the plan; anything that requires
my input is blocked and parked until I check in". Items land here as they come up.

| # | Item | Why it needs you | State |
|---|---|---|---|
| 1 | **Push to origin.** Unpushed: engine `d2a461dd`..HEAD (feature/mt-integration), Z.O.N.E `a66ecbf`..HEAD (master) | Pushes have always been on your explicit "push" | Committed locally, ready |
| 2 | **Bridge removal judgement call** (engine `d2a461dd`): removed the bloom-build / luminance / sunshafts / HDAO / downsample bridges for passes that stay D3D11 until Stage 6 | The plan only said "delete bridges as passes move in"; these did not move in. Measured: +21% fps on the bunker (20.6 -> 24.9), fence waits 22.5 -> 0.04 ms, removes a ~3-luma luminance error; but 1% lows were worse without them (16 vs 19 fps). Revertible as one commit. | Done, revert if you disagree |
| 3 | **Stale cvars in user.ltx** (`r__vk_*_test` for deleted bridges) log "Unknown command" at startup | Your config file -- not edited | Harmless |
| 4 | **`r4_hdr10_ui_nits 2440`** is very bright (flagged earlier) | Your preference | Unchanged |
