# Frametime: post_removal

Engine `feature/mt-integration@0993058d` (dirty), exe built 2026-10-10T13:55:47. Scenario: save 'zone-harness-npc', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 53.68 | 37.65 | 11.41 | 10.996 | 26.563 | 440.708 | 3.894 | 14.33 | 6.827 | 10.615 | 0.004 | 0.096 | 27.6 | 57.3 |
