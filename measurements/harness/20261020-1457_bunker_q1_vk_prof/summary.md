# Frametime: bunker_q1_vk_prof

Engine `feature/mt-integration@7c5c2028` (dirty), exe built 2026-10-20T14:57:09. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 63.71 | 51.6 | 40.39 | 1.304 | 19.379 | 43.286 | 2.511 | 13.112 | 4.525 | 6.704 | 0.442 | 0 | 17.8 | 97.1 |
