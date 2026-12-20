# Frametime: bunker_dx11_zones

Engine `feature/mt-integration@7c5c2028` (dirty), exe built 2026-10-20T15:00:11. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 78.15 | 64.42 | 36.4 | 0.921 | 15.524 | 32.047 | 2.033 | 10.699 | 10.126 | 12.058 | 0 | 0 | 38.6 | 99.4 |
