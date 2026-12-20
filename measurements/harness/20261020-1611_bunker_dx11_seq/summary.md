# Frametime: bunker_dx11_seq

Engine `feature/mt-integration@c34a70af` (dirty), exe built 2026-10-20T16:10:24. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 76.41 | 63.72 | 52.29 | 0.91 | 15.694 | 33.302 | 2.135 | 10.889 | 10.298 | 12.329 | 0 | 0 | 31.7 | 99.8 |
