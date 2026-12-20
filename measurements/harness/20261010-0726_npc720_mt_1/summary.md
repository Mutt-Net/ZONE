# Frametime: npc720_mt_1

Engine `feature/mt-integration@ae46b53e`, exe built 2026-10-10T07:11:36. Scenario: save 'zone-harness-npc', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 52.3 | 36.51 | 16.39 | 10.623 | 27.39 | 468.985 | 3.778 | 14.987 | 7.194 | 10.867 | 0.004 | 0.098 | 27.6 | 57.7 |
