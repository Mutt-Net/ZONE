# Frametime: npc720b_dev_2

Engine `feature/mt-integration@ae46b53e` (dirty), exe built 2026-10-10T05:44:56. Scenario: save 'zone-harness-npc', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 53.5 | 32.69 | 14.14 | 10.255 | 30.594 | 443.194 | 7.651 | 10.722 | 4.986 | 12.366 | 0 | 0 | 0 | 52.8 |
