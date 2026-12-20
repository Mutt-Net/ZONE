# Frametime: occq_probe

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:23:21. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 25.87 | 24.41 | 10.59 | 2.738 | 40.973 | 94.461 | 2.654 | 35.978 | 11.643 | 14.253 | 0.034 | 0.093 | 25.7 | 75.2 |
