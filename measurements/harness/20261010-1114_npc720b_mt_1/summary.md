# Frametime: npc720b_mt_1

Engine `feature/mt-integration@ae46b53e` (dirty), exe built 2026-10-10T11:08:50. Scenario: save 'zone-harness-npc', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 48.48 | 36.86 | 10.48 | 10.48 | 27.129 | 458.185 | 3.931 | 16.369 | 7.753 | 11.566 | 0.004 | 0.099 | 24.1 | 58.1 |
