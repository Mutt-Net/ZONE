# Frametime: fsr2_vkdbg

Engine `feature/mt-integration@d6841540` (dirty), exe built 2026-10-20T18:21:20. Scenario: save 'zone-harness-bunker', 15s warm-up, 15s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=1, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 31.22 | 28.4 | 12.6 | 2.712 | 35.213 | 79.366 | 3.007 | 28.995 | 26.733 | 29.487 | 0.083 | 0 | 19.6 | 48.7 |
