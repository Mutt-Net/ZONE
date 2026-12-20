# Frametime: nodbg720_dev_2

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T02:24:30. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 72.14 | 49.27 | 25.71 | 2.161 | 20.295 | 88.044 | 3.642 | 10.18 | 4.504 | 8.07 | 0 | 0 | 0 | 73.3 |
