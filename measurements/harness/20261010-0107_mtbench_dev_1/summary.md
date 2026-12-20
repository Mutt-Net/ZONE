# Frametime: mtbench_dev_1

Engine `feature/mt-integration@e22c2004`, exe built 2026-10-10T01:06:36. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 26.78 | 17.26 | 16.32 | 3.855 | 57.95 | 95.213 | 6.765 | 30.558 | 11.383 | 17.994 | 0 | 0 | 0 | 74.9 |
