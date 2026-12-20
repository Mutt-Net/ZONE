# Frametime: nodbg1440_mt_2

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:04:55. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 29.39 | 26.17 | 17.35 | 3.057 | 38.207 | 93.994 | 2.514 | 31.49 | 5.415 | 7.883 | 0.004 | 0.102 | 19.8 | 87.5 |
