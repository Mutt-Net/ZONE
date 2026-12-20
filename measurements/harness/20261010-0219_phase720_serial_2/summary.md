# Frametime: phase720_serial_2

Engine `feature/mt-integration@8490b455`, exe built 2026-10-10T02:04:49. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 44.4 | 28.9 | 23.87 | 4.09 | 34.604 | 91.107 | 2.318 | 15.686 | 11.075 | 17.664 | 0.03 | 0.093 | 26.6 | 46.3 |
