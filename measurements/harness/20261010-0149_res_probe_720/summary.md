# Frametime: res_probe_720

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:44:31. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=1280x720, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 51.13 | 39.61 | 30.58 | 2.303 | 25.247 | 91.333 | 2.372 | 17.166 | 11.066 | 13.402 | 0.031 | 0.096 | 38.6 | 52.2 |
