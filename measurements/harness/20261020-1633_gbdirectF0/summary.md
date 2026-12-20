# Frametime: gbdirectF0

Engine `feature/mt-integration@01c395fc` (dirty), exe built 2026-10-20T16:30:47. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.67 | 53.51 | 29.9 | 1.222 | 18.689 | 42.957 | 2.576 | 12.828 | 7.57 | 9.88 | 0.006 | 0 | 23.7 | 98 |
| 2 | 65.49 | 49.94 | 23.12 | 1.995 | 20.025 | 60.923 | 2.472 | 12.732 | 7.641 | 9.849 | 0.006 | 0 | 24.8 | 97.8 |
