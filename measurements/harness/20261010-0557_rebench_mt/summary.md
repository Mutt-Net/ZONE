# Frametime: rebench_mt

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:42:23. Scenario: save 'zone-harness-bunker', 20s warm-up, 25s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 60.27 | 42.22 | 18.12 | 4.167 | 23.686 | 94.859 | 2.207 | 14.349 | 5.714 | 7.847 | 0.003 | 0.09 | 32.7 | 66.4 |
