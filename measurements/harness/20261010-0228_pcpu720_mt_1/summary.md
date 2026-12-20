# Frametime: pcpu720_mt_1

Engine `feature/mt-integration@8490b455` (dirty), exe built 2026-10-10T02:25:49. Scenario: save 'zone-harness-bunker', 20s warm-up, 40s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 51.02 | 38.22 | 30.98 | 2.331 | 26.166 | 96.276 | 2.33 | 17.252 | 10.797 | 13.098 | 0.03 | 0.096 | 25.8 | 54.6 |
