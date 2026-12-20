# Frametime: lr_wait

Engine `feature/mt-integration@94314386` (dirty), exe built 2026-10-20T15:14:04. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.19 | 53.24 | 22.61 | 1.701 | 18.784 | 60.027 | 2.458 | 13.044 | 4.372 | 6.523 | 0.531 | 0 | 30.6 | 97.2 |
