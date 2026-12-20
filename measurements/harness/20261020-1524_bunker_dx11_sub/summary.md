# Frametime: bunker_dx11_sub

Engine `feature/mt-integration@94314386` (dirty), exe built 2026-10-20T15:22:57. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 77.12 | 58.22 | 31.97 | 1.311 | 17.176 | 42.545 | 2.225 | 10.658 | 10.091 | 12.206 | 0 | 0 | 14.6 | 99.8 |
