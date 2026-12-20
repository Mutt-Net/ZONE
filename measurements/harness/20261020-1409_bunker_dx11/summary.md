# Frametime: bunker_dx11

Engine `feature/mt-integration@ad750955`, exe built 2026-10-20T10:09:53. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 2 | 34.14 | 29.21 | 24.82 | 1.744 | 34.233 | 41.117 | 2.616 | 26.654 | 15.253 | 17.744 | 0 | 0 | 26.7 | 100 |
