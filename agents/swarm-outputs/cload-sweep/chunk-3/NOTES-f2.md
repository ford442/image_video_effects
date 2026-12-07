# NOTES — fork f2 (opus/cload-sweep-3)

Fork f2 covers infinite-zoom and gen-acoustic-obsidian-resonator. The A.a band (-23,-22] is split between the two files, so a slot switch between them cannot pass history across:
- infinite-zoom uses (-22.5, -22]: A.a = -22 − 0.49·E.
- gen-acoustic-obsidian-resonator uses (-23, -22.5]: A.a = -22.5 − 0.49·D.

**Tools.** `agents/mr_render_f2.mjs` is a copy of mr_render with one addition, `BEAT=<period s>`. It multiplies bass by exp(−6·phase) every frame, giving a decaying kick. The stock harness has constant audio, so a ring-down cannot show in it.

## infinite-zoom (distortion, SRC=img, defaults 0.5,0.5,0.5,0.5)

**Idea 10, THE READ: Möbius flow streaks.**
- **What it shows.** The etched lattice and the isometric circle leave a fading long-exposure trail along the Möbius flow.
- **What is stored.** E is the line strength. It uses a soft profile, 1−smoothstep(0, 0.11, ld)², which is wider than the engraved line, plus 0.5·isoRing. E goes in C.a.
- **The read.** Same-pixel clamped `textureLoad`. History is held ×0.75 per frame; only the deficit (held − now) shows, as a silver tint of gain 0.07 + 0.12·mids.
- **Where it is applied.** In display space after ACES, to writeTexture only. A keeps the streak-free colour.
- **Still photo.** Zoom Speed 0 moves no lines, so the read is isolated at 0.0% px.

**Idea 11: Möbius fixed points.**
- The fixed points are the roots of cz² + (d−a)z − b = 0. Each is classified by the multiplier |ad−bc|/|cz+d|².
- The sink is a warm core with a ring; the source is a cool one. Both are aspect-corrected and ride the pointer pole.
- Alone it moves 0.8% px (>4/255) at defaults, at about 11 px radius on 256².

**JSON.** HEAD had no `description` key, so one sentence was added as a new `description`, plus `temporal`. Params are untouched.

**Measurements.** Pixel figures are the share of pixels that differ by more than 4/255.

| check | result |
|---|---|
| HEAD vs NEW at f40 | 42.4%; meanL 0.490 → 0.506 |
| frame N−1 vs N (HEAD → NEW) | 96.6% → 96.8%. The zoom moves everything; no strobe added. |
| frame 1 (zero C) | 0.6%: the fixed-point marks only |
| magenta seed | identical to no seed at f3 (0.0%); HEAD vs NEW 78% at f3 is the early streaks |
| own-key seed (−22.25), f3 at 60 fps | 36.5% |
| own-key seed, f6 | 0.0% |
| T600, loud audio, mouse held | no NaN; meanL 0.510 → 0.541 |
| read isolated, 60 fps step, T0 = 3.34 | 34.7%; meanL +0.012 |
| read isolated, 60 fps step, T0 = 0 (fast, hazy opening) | 71.8%; meanL +0.023 |
| read isolated, 10 fps step | 41.8%; meanL +0.015 |

- **60 fps look:** soft continuous streaks.
- **10 fps look:** soft ghost copies, no hard shards.
- **History:** a first version with a thin stored line and ×0.8 hold drew a ladder of thin repeats and +0.06 meanL. The widened soft profile and the lower gain fixed it.

**Timing** (paired median; columns are HEAD-copy, NEW):

| size | run | copy | NEW |
|---|---|---|---|
| 256² | 1 | 0.78 | 1.22 |
| 256² | 2 | 0.90 | 1.06 |
| 256² | 3 | 1.09 | 1.19 |
| 384² | 1 | 0.77 | 0.72 |

The box is very noisy: 10 forks share it. NEW is within about 1.2x.

## gen-acoustic-obsidian-resonator (generative, defaults 0.5,2.0,1.0,1.5)

**Idea 5, THE READ: resonant ring-down.**
- **What is stored.** C.a holds the resonator's held bass drive D = max(bass, D_prev × 0.88). Every pixel carries the same value.
- **Ring light.** The excess (D − bass) lights the gold-emissive geometry that is visible this frame (smoothstep(0.8, 1, ao)·ao) and the molten cores, tinted redder (1, 0.72, 0.42) because the melt is cooling.
- **Effect.** After a bass hit the gold and the melt keep ringing for about 0.1 s at 60 fps, instead of snapping off with the beat.
- **Packing.** writeTexture = ACES(col + ring); A = ACES(col), with D in A.a.
- **Deviation (coordinator, please judge).** The C-derived value is a scalar drive state, not colour history, and it feeds emission before ACES. No C colour is ever mixed in.

**Why the per-pixel version was dropped.** The first version held per-pixel excitation in C.a. At T600 with loud audio and the mouse held, at the 10 fps step, it washed the moving geometry gold: +0.094 meanL, 65% px. Geometry moves a lot per frame there. The drive-state form cannot smear, because the light always sits on the current geometry.

**Idea 6: snowflake spherulites.**
- White cristobalite rosettes on the flat faces, edged by |cos 3θ|. Lit like the Chladni dust.
- One hashed candidate per 0.45-unit face cell; about 55% of cells hold a rosette.
- Alone it moves 1.8% px at defaults (subtle at distance).

**Measurements.** Pixel figures are the share of pixels that differ by more than 4/255.

| check | result |
|---|---|
| HEAD vs NEW at f40 | 1.8%; meanL 0.387 → 0.389. Constant audio, so this is spherulites only. |
| read isolated, constant audio, both steps | 0.0%. Honest: the stock harness cannot excite a ring-down. |
| read isolated, BEAT = 0.5 s, bass 0.8, 60 fps step, phase 0.2 | 59.8%; meanL 0.195 → 0.249. Amber ring-down on gold faces, crisp geometry. |
| read isolated, BEAT, 10 fps step, phase 0.3 | 94%; meanL 0.12 → 0.495. It rings much longer per second: frame-rate-dependent decay, an open call. |
| frame N−1 vs N | 79.8% → 80.4% |
| frame 1 | 5.4%: spherulites |
| magenta seed | 5.5% vs HEAD, the same as no seed |
| own-key seed (D = 1), f3 at 60 fps | 54.4% |
| own-key seed, f12 | 0.0% |
| T600, loud audio, mouse held | no NaN; meanL 0.552 → 0.554 |
| BEAT at T600 | no NaN |

**Sliders** (min → max; each figure is the % px moved):

| file | p0 | p1 | p2 | p3 |
|---|---|---|---|---|
| infinite-zoom | 99.6 | 100 | 99.8 | 100 |
| obsidian | 96.9 | 0.0 | 77.4 | 98.1 |

Obsidian's p1 is shockwave_force, which only acts while the mouse is held. That is HEAD behaviour, and the dead-slider audit passes.

**Timing** (paired median; columns are HEAD-copy, NEW): 256² 1.08 / 0.97; 384² 1.15 / 1.07.

## Gates (both files)
- WGSL precommit gate: 2/2.
- naga-wasm: pass.
- Dead sliders: AUDIT PASS.
- extraBuffer: AUDIT PASS.

## Open calls (not fixed)
- Both holds decay per frame, so they are frame-rate dependent. The obsidian ring-down lasts about 6× longer in seconds at 10 fps.
- infinite-zoom: alpha keeps HEAD's physics alpha (0.4–1, ignored by present).
- Obsidian: shockwave_force is inert without the mouse held (HEAD).
