# Frametime: bunker_q1_fsr2q

Engine `feature/mt-integration@7c5c2028`, exe built 2026-10-20T14:37:08. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=1, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 90.01 | 60.23 | 47.76 | 1.278 | 16.603 | 38.769 | 2.626 | 8.353 | 4.446 | 6.534 | 0.998 | 0 | 30.6 | 95.4 |
| 2 | 88.47 | 58.14 | 42.41 | 1.57 | 17.2 | 54.953 | 2.743 | 8.418 | 4.34 | 6.496 | 1.119 | 0 | 23.8 | 94.7 |
