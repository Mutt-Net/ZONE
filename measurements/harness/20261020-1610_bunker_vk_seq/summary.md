# Frametime: bunker_vk_seq

Engine `feature/mt-integration@c34a70af` (dirty), exe built 2026-10-20T16:09:42. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 65.59 | 55.67 | 42.16 | 1.189 | 17.962 | 42.718 | 2.427 | 12.78 | 5.026 | 7.135 | 5.229 | 0 | 18.6 | 97.4 |
