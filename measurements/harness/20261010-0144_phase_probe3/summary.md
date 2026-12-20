# Frametime: phase_probe3

Engine `feature/mt-integration@e22c2004` (dirty), exe built 2026-10-10T01:44:31. Scenario: save 'zone-harness-bunker', 20s warm-up, 30s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=0, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 26.22 | 22.81 | 10.01 | 3.227 | 43.845 | 99.913 | 2.714 | 35.399 | 11.743 | 14.412 | 0.035 | 0.094 | 26.6 | 73.9 |
