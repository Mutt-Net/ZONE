# Frametime: dx11_720_2

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T05:06:22. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 100 | 45.3 | 41.55 | 4.023 | 22.074 | 97.849 | 1.896 | 7.865 | 5.016 | 6.86 | 0 | 0 | 20.6 | 91.9 |
