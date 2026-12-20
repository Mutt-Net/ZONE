# Frametime: bunker_vk_sub

Engine `feature/mt-integration@94314386` (dirty), exe built 2026-10-20T15:22:49. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.7 | 53.39 | 32.77 | 1.343 | 18.732 | 43.259 | 2.392 | 12.981 | 4.939 | 7.011 | 5.507 | 0 | 36.2 | 97.7 |
