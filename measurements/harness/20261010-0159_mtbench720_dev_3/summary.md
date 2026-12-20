# Frametime: mtbench720_dev_3

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:06:36. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 53.32 | 38.86 | 32.48 | 2.011 | 25.736 | 92.258 | 4.282 | 14.461 | 10.355 | 14.526 | 0 | 0 | 0 | 54.1 |
