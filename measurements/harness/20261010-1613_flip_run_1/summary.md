# Frametime: flip_run_1

Engine `feature/mt-integration@bb65b9a7`, exe built 2026-10-10T16:01:44. Scenario: save 'zone-harness-npc', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 40.22 | 30.77 | 15.73 | 9.935 | 32.495 | 486.389 | 3.805 | 20.796 | 13.125 | 16.835 | 0.455 | 0.239 | 35.7 | 47.8 |
