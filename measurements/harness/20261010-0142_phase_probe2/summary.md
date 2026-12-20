# Frametime: phase_probe2

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:42:28. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 25.24 | 20.45 | 8.66 | 3.758 | 48.891 | 115.408 | 2.82 | 36.778 | 12.098 | 14.87 | 0.035 | 0.095 | 31.7 | 75.1 |
