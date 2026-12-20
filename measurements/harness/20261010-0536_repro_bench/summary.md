# Frametime: repro_bench

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:04:55. Scenario: save 'zone-harness-bunker', 20s warm-up, 25s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 60.23 | 42.44 | 30.9 | 3.95 | 23.562 | 87.197 | 2.245 | 14.323 | 5.643 | 7.814 | 0.003 | 0.091 | 20.6 | 67.5 |
