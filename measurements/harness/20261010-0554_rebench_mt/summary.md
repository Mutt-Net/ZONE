# Frametime: rebench_mt

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:42:23. Scenario: save 'zone-harness-bunker', 20s warm-up, 25s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 57.22 | 40.98 | 38.21 | 4.172 | 24.4 | 93.306 | 2.333 | 15.112 | 5.9 | 8.149 | 0.003 | 0.092 | 25.7 | 68 |
