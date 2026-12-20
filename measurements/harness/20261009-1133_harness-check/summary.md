# Frametime: harness-check

Engine `feature/mt-integration@3ae19360`, exe built 2026-10-09T11:08:17. Scenario: save 'zone-harness-bunker', 10s warm-up, 15s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 15.82 | 12.87 | 5.56 | 9.672 | 77.678 | 179.898 | 3.844 | 59.314 | 20.471 | 24.063 | 30.775 | 1.037 | 97.3 | 64.9 |
