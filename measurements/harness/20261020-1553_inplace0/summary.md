# Frametime: inplace0

Engine `feature/mt-integration@c3d9a2b5` (dirty), exe built 2026-10-20T15:48:35. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 63.94 | 54.04 | 41.01 | 1.299 | 18.506 | 45.977 | 2.422 | 13.149 | 4.79 | 6.894 | 5.512 | 0 | 17.7 | 97.6 |
