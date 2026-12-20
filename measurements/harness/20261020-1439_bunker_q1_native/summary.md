# Frametime: bunker_q1_native

Engine `feature/mt-integration@7c5c2028`, exe built 2026-10-20T14:37:08. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 63.22 | 57.18 | 48.83 | 0.938 | 17.488 | 44.707 | 2.287 | 13.493 | 4.248 | 6.242 | 0.505 | 0 | 17.8 | 97.4 |
| 2 | 64.22 | 52.63 | 23.12 | 5.726 | 19.002 | 265.453 | 2.568 | 12.918 | 4.464 | 6.699 | 0.466 | 0 | 19.6 | 97 |
