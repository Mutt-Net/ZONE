# Frametime: vk-bridges-off

Engine `feature/mt-integration@c6369d5d`, exe built 10/09/2026 09:17:44. Scenario: new game, idle at spawn, 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | present ms | join ms | main CPU ms | fence wait ms | keyed-mutex wait ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 126.22 | 78.62 | 73.81 | 1.42 | 12.719 | 14.016 | 0.74 | 7.162 | 1.374 | 0.363 | 0.006 | 2.059 | 0.023 | 0.089 | 6 | 82.1 |
| 2 | 136.48 | 110.99 | 91.31 | 0.617 | 9.01 | 13.609 | 0.659 | 6.652 | 1.313 | 0.306 | 0.001 | 1.971 | 0.022 | 0.077 | 6 | 89.7 |
| 3 | 149.69 | 62.22 | 55.47 | 1.356 | 16.073 | 18.813 | 0.63 | 6.027 | 1.194 | 4.914 | 0.008 | 1.815 | 4.564 | 0.077 | 6 | 99.3 |
