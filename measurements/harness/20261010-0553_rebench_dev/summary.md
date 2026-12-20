# Frametime: rebench_dev

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:44:56. Scenario: save 'zone-harness-bunker', 20s warm-up, 25s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 73.09 | 46.52 | 20.48 | 2.546 | 21.497 | 81.219 | 3.72 | 9.922 | 4.273 | 7.894 | 0 | 0 | 0 | 75.8 |
