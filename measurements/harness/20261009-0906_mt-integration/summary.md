# Frametime: mt-integration

Engine `feature/mt-integration@5ed4dbbb` (dirty), exe built 10/09/2026 09:04:57. Scenario: new game, idle at spawn, 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | present ms | join ms | main CPU ms | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 47.43 | 32.49 | 31.54 | 1.892 | 30.775 | 34.547 | 0.98 | 20.08 | 5.198 | 0.427 | 0.001 | 6.077 | 73.5 |
| 2 | 47.66 | 32.65 | 31.89 | 1.88 | 30.624 | 32.379 | 0.953 | 20.009 | 5.152 | 0.407 | 0.001 | 6 | 74.3 |
| 3 | 49.89 | 33.36 | 32.65 | 1.968 | 29.978 | 30.948 | 0.984 | 19.035 | 5.444 | 0.443 | 0.001 | 6.35 | 70.6 |
