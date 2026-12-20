# Frametime: mtbench720_dev_1

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:06:36. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 51.89 | 37.4 | 32.62 | 2.172 | 26.738 | 91.983 | 4.318 | 14.944 | 10.404 | 14.621 | 0 | 0 | 0 | 54.3 |
