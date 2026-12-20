# Frametime: bunker_vk_zones

Engine `feature/mt-integration@7c5c2028` (dirty), exe built 2026-10-20T14:59:38. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 64.04 | 54.43 | 45.36 | 1.193 | 18.373 | 45.484 | 2.39 | 13.173 | 4.532 | 6.606 | 0.527 | 0 | 18.7 | 96.2 |
