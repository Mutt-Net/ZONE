# Frametime: inplaceB1

Engine `feature/mt-integration@e38c32a6` (dirty), exe built 2026-10-20T15:55:42. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 65.21 | 54.2 | 42.94 | 1.176 | 18.452 | 43.048 | 2.374 | 12.898 | 4.876 | 6.94 | 5.434 | 0 | 24.1 | 97.9 |
