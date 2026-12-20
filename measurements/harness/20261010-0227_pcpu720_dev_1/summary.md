# Frametime: pcpu720_dev_1

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T02:24:30. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 52.5 | 36.99 | 33.88 | 2.511 | 27.034 | 96.048 | 4.454 | 14.582 | 10.413 | 14.746 | 0 | 0 | 0 | 53.9 |
