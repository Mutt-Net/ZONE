# Frametime: vk-bridges-on-capture

Engine `feature/mt-integration@c6369d5d`, exe built 10/09/2026 09:17:44. Scenario: new game, idle at spawn, 20s warm-up, 15s recorded. Settings: rs_screenmode=borderless, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | present ms | join ms | main CPU ms | fence wait ms | keyed-mutex wait ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 46.48 | 32.1 | 31.24 | 1.872 | 31.157 | 32.007 | 1.003 | 20.491 | 5.322 | 0.425 | 0.001 | 6.213 | 13.568 | 0.784 | 88 | 73 |
