# Frametime: bunker_vk_zones2

Engine `feature/mt-integration@863abbb9` (dirty), exe built 2026-10-20T15:05:41. Scenario: save 'zone-harness-bunker', 20s warm-up, 20s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 62.46 | 51.06 | 22.83 | 1.785 | 19.585 | 59.624 | 2.566 | 13.361 | 4.804 | 7.025 | 0.554 | 0 | 17.8 | 96.4 |
