# Frametime: mtbench_mt_1

Engine `feature/mt-integration@e22c2004`, exe built 2026-10-10T01:03:09. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 25.67 | 21.74 | 11.81 | 3.027 | 45.996 | 92.017 | 2.536 | 36.369 | 11.672 | 14.183 | 0.035 | 0.092 | 6 | 75.9 |
