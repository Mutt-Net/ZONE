# Frametime: inplace1

Engine `feature/mt-integration@c3d9a2b5` (dirty), exe built 2026-10-20T15:48:35. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.47 | 55.76 | 43.15 | 1.134 | 17.934 | 43.253 | 2.439 | 13.015 | 4.752 | 6.892 | 5.505 | 0 | 18.6 | 98.1 |
