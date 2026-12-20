# Frametime: mtbench_dev_2

Engine `feature/mt-integration@e22c2004`, exe built 2026-10-10T01:06:36. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 26.18 | 16.41 | 15.61 | 4.004 | 60.956 | 100.289 | 6.689 | 31.5 | 11.204 | 17.758 | 0 | 0 | 0 | 75.7 |
