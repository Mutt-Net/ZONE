# Frametime: bunker_vk

Engine `feature/mt-integration@ad750955`, exe built 2026-10-20T10:08:47. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 29.93 | 26.35 | 22.12 | 2.073 | 37.948 | 65.285 | 2.764 | 30.607 | 5.349 | 7.991 | 0.581 | 0 | 23.8 | 97.8 |
| 2 | 29.59 | 25.44 | 15.18 | 2.182 | 39.31 | 76.18 | 2.903 | 30.862 | 5.311 | 8.078 | 0.539 | 0 | 18.2 | 98.4 |
