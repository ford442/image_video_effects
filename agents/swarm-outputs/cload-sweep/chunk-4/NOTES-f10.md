# NOTES f10 — chunk 4 extras: gen-radiant-chrono-glass-nautilus, ink-dispersion-guided

All renders 256², defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1. "read" = the same NEW file with NOFB=1 vs feedback.

## gen-radiant-chrono-glass-nautilus (A.a band (-61,-60], tag -60.5)

**Idea 10, plasma recombination afterglow (THE READ).**
- Same-texel `textureLoad(dataTextureC, coord, 0)`. A holds state, not colour: (G, clock = time mod 8 s, 0, −60.5).
- g = 1 − exp(−0.12·glow). G = max(g, G_prev·exp(−dt/0.12 s)), real time.
- Only the deficit G − g is drawn, as a violet-blue add after ACES, on writeTexture only. Each escapement drop leaves a fading ghost of the plasma band behind its new position.
- History is valid only if the tag is in (−61, −60] and dt ≤ 0.5 s.

**Idea 11, pallet-drop plasma surge.**
- The chamber glow is × (1 + 0.6·exp(−12·beatF)): about 80 ms of surge after each landing, which the afterglow then lets fade.
- Change from BRIEFS: the planned "escapement impact flash" on the septum tooth tips is invisible. id 3 (septum) is never the nearest surface at defaults, so HEAD's septum colouring is dead code; see open calls. I replaced it with the surge.

**Measurements.**

| Check | Result |
|---|---|
| Isolated read, 60 fps step | 15.0% px>4, meanL 0.408 → 0.412 |
| Isolated read, 10 fps step | 14.2% px>4 |
| HEAD vs NEW at t = 4.0 (a landing frame, surge at its peak) | 42.8%, meanL 0.407 → 0.429 |
| HEAD vs NEW mid-beat (t = 0.66) | 15.0% (the read only) |
| N vs N−1 (10 fps) | 99.5% px, unchanged from HEAD 99.5%: the escapement already moves the whole spiral every step |
| Zero C, frame 1 | 0.0% |
| Magenta seed | 0.0% |
| Forged own-tag seed (0.9, clock 0) | 98% at f1 → 65% at f3 → 0.0% by f6 |
| T600, audio 1,1,1, mouse down | NaN 0, meanL 0.441 → 0.448 |
| Slider sweep (min → max) | 98 / 64 / 63 / 81% px, NaN 0 |
| Timing, paired median (copy control) | 256² 1.00 (1.02); 384² 1.00 (1.08) |
| Gates | precommit, naga-wasm, dead sliders and extraBuffer all PASS |

## ink-dispersion-guided (A.a band (-62,-61], tag -61.5)

**Idea 9, wet-ink dry-down (THE READ).**
- Same-texel `textureLoad`. A = (ink coverage, wetness W, clock, −61.5). writeTexture keeps the display colour and the coverage alpha; depth is unchanged.
- laid = max(inkα − C.coverage, 0). W = max(smoothstep(0.04, 0.25, laid), W_prev·exp(−dt/0.45 s)).
- Wet ink is drawn after ACES: darker by up to 30%·W·inkα, slightly cooler, with a faint gloss.
- A still photo lays no new ink and stays exactly HEAD. Zero or foreign C, or a stale clock, reads as "nothing laid, dry".

**Idea 10, dot gain.** The dot radius grows by 0.3·r·(1 − r/0.7)·(0.5 + Ink Density): midtone-peaked, zero for an empty or full cell.

**Measurements.**

| Check | Result |
|---|---|
| HEAD vs NEW (defaults) | 35.8% px>4, meanL 0.389 → 0.379; all of it is dot gain |
| Isolated read, still photo, both steps | 0.0% (by design) |
| Isolated read, moving disc (agents/mr_render_f4.mjs DISC), 60 fps step | 4.1% px>4: a short dark wet trail where the disc re-inks the paper behind it |
| Isolated read, moving disc, 10 fps step | 1.2% |
| N vs N−1 (still photo) | 0.0% (HEAD 0.0%) |
| Magenta seed | 0.0% |
| Forged own-tag seed (0, W = 1) at f3 | 49.9%, then dries out in real time |
| T600, audio 1,1,1, mouse down | NaN 0, meanL 0.385 → 0.381 |
| Slider sweep (min → max) | 69 / 83 / 95 / 94% px, NaN 0 |
| Timing, paired median (copy control) | 256² 1.12 (1.00); 384² 1.16 (1.02) |
| Gates | precommit, naga-wasm, dead sliders and extraBuffer all PASS |

The JSONs get one description sentence each, plus `"temporal"` in features. Params are byte-exact.

## Open calls (not fixed)
- **nautilus:** HEAD's septum branch (id 3: septum colour and neck collar) never renders at defaults, because the septum is never the nearest surface. Ideas "logarithmic chamber septa", "septal neck" and "ratchet-toothed septa" therefore show only through the SDF shape.
- **nautilus:** the escapement ticks are `time`-locked, 4 per second. At the harness's 10 fps step every frame lands on a beat phase, so the HEAD-vs-NEW difference depends on the frame time (the surge peaks on landings).
- **ink:** the read needs a changing picture (video, pointer, ripples). It is 0% on a still photo by design.
- **reports/:** the gates rewrote files in `reports/`; I left them for the coordinator.
