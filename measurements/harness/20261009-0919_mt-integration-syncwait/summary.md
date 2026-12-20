# Frametime: mt-integration-syncwait

Engine `feature/mt-integration@303467ca` (dirty), exe built 10/09/2026 09:17:44. Scenario: new game, idle at spawn, 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | present ms | join ms | main CPU ms | fence wait ms | keyed-mutex wait ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 47.18 | 32.45 | 31.71 | 1.833 | 30.815 | 31.562 | 0.926 | 20.245 | 5.251 | 0.42 | 0.001 | 6.086 | 13.369 | 0.785 | 88 | 73.4 |
| 2 | 46.75 | 32.3 | 31.69 | 1.893 | 30.96 | 32.079 | 0.955 | 20.412 | 5.237 | 0.42 | 0.001 | 6.095 | 13.549 | 0.782 | 88 | 73.5 |
| 3 | 46.12 | 31.94 | 31.23 | 1.9 | 31.308 | 32.357 | 1.019 | 20.642 | 5.503 | 0.429 | 0.001 | 6.414 | 12.943 | 0.785 | 88 | 72.8 |
