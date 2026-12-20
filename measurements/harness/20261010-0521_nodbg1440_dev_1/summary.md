# Frametime: nodbg1440_dev_1

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T02:24:30. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 30.03 | 17.51 | 16.82 | 4.229 | 57.095 | 86.548 | 6.103 | 27.186 | 5.142 | 11.085 | 0 | 0 | 0 | 87.7 |
