# Frametime: qsync_probe

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:27:10. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 26.08 | 17 | 9.72 | 5.367 | 58.827 | 102.924 | 2.657 | 35.669 | 11.825 | 14.437 | 0.035 | 0.095 | 26.6 | 74.4 |
