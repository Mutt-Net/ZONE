# Frametime: mtbench720_dev_2

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:06:36. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 52.84 | 38.21 | 33.53 | 1.983 | 26.174 | 87.373 | 4.568 | 14.341 | 10.376 | 14.823 | 0 | 0 | 0 | 54.3 |
