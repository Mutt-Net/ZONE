# Frametime: npc720b_mt_2

Engine `feature/mt-integration@ae46b53e` (dirty), exe built 2026-10-10T11:08:50. Scenario: save 'zone-harness-npc', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 50.48 | 37.01 | 18.41 | 10.639 | 27.023 | 474.374 | 3.467 | 16.024 | 7.477 | 10.841 | 0.003 | 0.098 | 24.9 | 59.6 |
