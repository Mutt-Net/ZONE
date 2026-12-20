# Frametime: repro_plain

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:04:55. Scenario: save 'zone-harness-bunker', 20s warm-up, 25s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 60.19 | 42.23 | 19.36 | 3.951 | 23.68 | 82.713 | 2.464 | 14.105 | 5.649 | 8.036 | 0.003 | 0.09 | 26.6 | 65.3 |
