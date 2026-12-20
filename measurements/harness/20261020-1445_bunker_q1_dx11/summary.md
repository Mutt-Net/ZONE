# Frametime: bunker_q1_dx11

Engine `feature/mt-integration@7c5c2028`, exe built 2026-10-20T14:37:18. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 74.96 | 55.93 | 47.71 | 1.402 | 17.878 | 34.504 | 2.186 | 11.057 | 10.454 | 12.539 | 0 | 0 | 20.6 | 98.9 |
| 2 | 76.11 | 56.72 | 30.36 | 1.864 | 17.63 | 46.707 | 2.165 | 10.878 | 10.235 | 12.295 | 0 | 0 | 20.4 | 99.5 |
