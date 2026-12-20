# Frametime: lr_double

Engine `feature/mt-integration@94314386` (dirty), exe built 2026-10-20T15:17:46. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.8 | 53.14 | 39.22 | 1.188 | 18.82 | 43.81 | 2.47 | 12.885 | 4.969 | 7.108 | 5.406 | 0 | 30.2 | 98.1 |
| 2 | 63.71 | 54.69 | 36.63 | 1.158 | 18.283 | 43.923 | 2.452 | 13.173 | 4.911 | 7.043 | 5.451 | 0 | 17.8 | 98 |
