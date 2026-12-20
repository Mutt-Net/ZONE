# Frametime: bunker_dx11_zones2

Engine `feature/mt-integration@863abbb9` (dirty), exe built 2026-10-20T15:05:49. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r4.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 77.01 | 58.34 | 30.93 | 1.337 | 17.142 | 46.654 | 2.171 | 10.722 | 10.184 | 12.26 | 0 | 0 | 13.8 | 98.8 |
