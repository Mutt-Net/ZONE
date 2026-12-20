# Frametime: inplaceB0

Engine `feature/mt-integration@e38c32a6` (dirty), exe built 2026-10-20T15:55:42. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.21 | 51.78 | 40.99 | 1.282 | 19.314 | 44.242 | 2.333 | 13.186 | 4.696 | 6.733 | 5.692 | 0 | 18.6 | 98 |
