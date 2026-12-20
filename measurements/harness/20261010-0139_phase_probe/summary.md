# Frametime: phase_probe

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:37:55. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 25.35 | 24.09 | 9.89 | 2.517 | 41.504 | 101.104 | 2.873 | 36.556 | 12.243 | 15.07 | 0.035 | 0.095 | 37.7 | 75 |
