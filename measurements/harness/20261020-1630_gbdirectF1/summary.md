# Frametime: gbdirectF1

Engine `feature/mt-integration@01c395fc` (dirty), exe built 2026-10-20T16:30:47. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 70.44 | 57.85 | 22.49 | 1.714 | 17.286 | 60.243 | 2.219 | 11.894 | 7.045 | 8.996 | 0.006 | 0 | 24.6 | 98.3 |
| 2 | 70.68 | 55.58 | 40.52 | 1.238 | 17.991 | 43.887 | 2.458 | 11.599 | 6.895 | 9.028 | 0.006 | 0 | 18.6 | 98.1 |
