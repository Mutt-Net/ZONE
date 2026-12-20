# Frametime: npc720_mt_2

Engine `feature/mt-integration@ae46b53e`, exe built 2026-10-10T07:11:36. Scenario: save 'zone-harness-npc', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 51.81 | 36.75 | 14 | 9.959 | 27.207 | 425.181 | 3.632 | 15.341 | 7.27 | 10.777 | 0.003 | 0.099 | 27.6 | 60 |
