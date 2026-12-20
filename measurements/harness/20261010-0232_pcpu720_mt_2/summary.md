# Frametime: pcpu720_mt_2

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T02:25:49. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 49.79 | 38.53 | 31.23 | 2.265 | 25.955 | 98.803 | 2.258 | 17.81 | 11.264 | 13.49 | 0.029 | 0.098 | 26.7 | 52.9 |
