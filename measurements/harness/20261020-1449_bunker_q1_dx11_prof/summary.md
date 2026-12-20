# Frametime: bunker_q1_dx11_prof

Engine `feature/mt-integration@7c5c2028`, exe built 2026-10-20T14:37:18. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 75.62 | 57.33 | 39.17 | 1.102 | 17.442 | 32.793 | 2.332 | 10.806 | 10.218 | 12.428 | 0 | 0 | 19.7 | 100 |
