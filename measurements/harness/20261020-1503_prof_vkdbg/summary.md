# Frametime: prof_vkdbg

Engine `feature/mt-integration@7c5c2028` (dirty), exe built 2026-10-20T14:59:38. Scenario: save 'zone-harness-bunker', 15s warm-up, 15s recorded. Settings: rs_screenmode=borderless, r4_hdr10_on=1, r__fsr2=0, vid_mode=2560x1440, renderer=renderer_r5vk.

| Run | Avg FPS | 1% low | 0.1% low | sd ms | p99 ms | max ms | move ms | render ms | render CPU ms | main CPU ms | fence ms | keyed-mutex ms | sync waits | GPU % |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1 | 31.1 | 28.59 | 16.25 | 1.66 | 34.981 | 61.547 | 2.904 | 29.231 | 26.661 | 29.313 | 0.044 | 0 | 18.6 | 48.2 |
