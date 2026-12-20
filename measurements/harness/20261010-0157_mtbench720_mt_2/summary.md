# Frametime: mtbench720_mt_2

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:44:31. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 45.23 | 33.09 | 25.25 | 3.621 | 30.222 | 95.656 | 2.32 | 19.768 | 11.723 | 13.989 | 0.03 | 0.1 | 19.8 | 51.8 |
