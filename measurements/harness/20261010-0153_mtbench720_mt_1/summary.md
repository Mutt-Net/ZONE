# Frametime: mtbench720_mt_1

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:44:31. Scenario: save 'zone-harness-bunker', 20s warm-up, 60s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 52.01 | 40.91 | 32.08 | 1.874 | 24.445 | 92.395 | 2.328 | 16.878 | 10.766 | 13.056 | 0.029 | 0.097 | 20.7 | 53.7 |
