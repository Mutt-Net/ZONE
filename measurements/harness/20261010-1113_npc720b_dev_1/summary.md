# Frametime: npc720b_dev_1

Engine `feature/mt-integration@ae46b53e` (dirty), exe built 2026-10-10T05:44:56. Scenario: save 'zone-harness-npc', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 66.08 | 39.6 | 18.23 | 9.556 | 25.253 | 484.92 | 7.362 | 7.42 | 4.705 | 11.794 | 0 | 0 | 0 | 63.8 |
