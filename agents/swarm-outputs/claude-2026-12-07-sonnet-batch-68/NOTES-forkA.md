# NOTES — fork A (chronos-brush-explosion, cursor-aura-explosion)

Harness: `scripts/shader-minirender.mjs`, 384 sq, JSON default params (0.5 x4), `SRC=img` unless stated (`tex` = the gratings / steps / speckle
source), 40 frames over 4 s (50 for the release case). Pointer cases: `stroke` = held, 0.2 -> 0.7 at y .5; `held` = held still at (.5,.5);
`after` = 0.2 -> 0.8, button released at the midpoint. Scratch and PNGs: `/dev/shm/r68/<id>/`, helpers `/dev/shm/r68/forkA/` (diff.py, diffm.py,
run1.sh, perf.mjs). "frame %" = share of pixels whose rgb moved by more than 6/255; "in stroke %" = the same inside alpha > .05. Machine load
average was 25-38 on 8 cores for the whole session.

## chronos-brush-explosion
KEPT VERBATIM: brush mask + hold gate, Decay rate form, rim thaw, rim prism share, three prism taps, ripple block, exact C loads,
live-fallback mix, edge saturation, spectral glow, meniscus, freeze depth (cap 4), semantic alpha, depth pass-through, R1-R4 repairs of batch 66.
A PACKING: unchanged, raw freeze RGBA (rgb frozen photo, a coverage and depth <= 4). The only audio that reaches the store is the bass
multiplier on the thaw factor; Ideas 5 and 6 are display only.
AUDIO (all bounded; silence reproduces the picture without them):
  - bass holds the thaw: `mix(0.9, 1.0, clamp(decay + 0.30 * bass, 0, 1))`.
  - mids slosh the meltwater: meniscus x `(1 + 1.6 * mids)`.
  - treble shivers the shards (offset x `1 + 1.5 treble`) and flares their seams (`x 1 + 1.2 treble`).
IDEAS (findable by `// ── Idea 5`, `// ── Idea 6`):
  - Idea 5 fracture shards in the deep freeze (§12.9G Voronoi cell walls, 3x3 F2-F1; `shardField`, `deep = smoothstep(1, 2.4, C.a)`).
    Frozen taps are shifted by their shard's hash (0.013 of frame height max), pale cold seam on the walls, alpha +0.25 on the seam.
  - Idea 6 stale-frame chill (domain-native: how far the held frame lags the live scene; no §12 claim). `0.45 * lag` toward a cool, desaturated luma.
NUMBERS
  - HEAD -> new at silence, defaults: `stroke` frame 0.69 % (7.5 % in stroke), `held` 0.29 % (9.8 %), `stroke` on `tex` 1.52 % (16.4 %), `held` on
    `tex` 0.77 % (25.7 %); `after` 0.00 % (the cracks have healed by the last frame). meanL .504 -> .504, nan 0, T0 = 600 identical to T0 = 0
    (no absolute-time term). The default picture is HEAD plus pale cracks in the part of a stroke that dwelt.
  - Idea 6 on a static still is 0 by construction (frozen == live). Proof that it works: C seeded with a mismatched frozen colour
    (`SEEDC=0.9,0.3,0.2,1 NOFB=1`, 12 frames): HEAD -> new 100 % of pixels, mean saturation .488 -> .269, meanL .501 -> .541. This is the
    extreme (lag saturates at 1); on real video the cast scales with how much moved.
  - Audio vs silence on the same case: bass .8 `after` 7.19 % frame / 95.4 % in stroke (a held bass keeps the stroke standing: meanA .014 -> .045);
    mids .6 `after` 1.87 % / 36 %, `held` 1.16 % / 33 %; treble .6 `held` 0.29 % / 9.7 % on `img`, 0.66 % / 21.9 % on `tex`; all three on `stroke`
    8.83 % / 68 %, on `after` 7.47 % / 97 %. Treble is the quiet band: a smooth photo hides a 2-5 px shard shift, the seam flare is what shows.
  - Sliders, `stroke` case, default vs min / max (frame %): Brush Size 11.9 / 24.2, Decay 8.9 / 8.1, Prism Strength 11.6 / 11.3, Dispersion
    11.3 / 10.5. All live. `audit_dead_sliders` pass (0 new).
  - Cost, interleaved-min harness (`perf.mjs`, 256 px, 20 frames, held click = deepest freeze, 4 rounds, ms): HEAD 36 / 47 / 28 / 47,
    new 34 / 35 / 34 / 47; paired new/HEAD 0.94 / 0.74 / 1.21 / 1.00, min-of-min 28 -> 34 = 1.21. The box was at load 25-38, ms resolution is
    coarse: not a trustworthy ratio, coordinator to re-time. Added work: 9 hash cells only inside `deep > 0.002`, one extra C load there, ~15 ALU ops elsewhere.
  - Gates: `wgsl_precommit_gate` 2/2 (naga OK, bindgroup compatible), `audit_dead_sliders` pass, `audit_extrabuffer` pass (0 new; 1 known baseline, not mine).
OPEN CALLS
  - Idea 6 is invisible on a still image by design; its look on video needs real-GPU / real-footage QA (strength 0.45 may want halving).
  - Bass hold: a loud sustained bass keeps strokes standing much longer than the Decay slider says (that is the effect); capped at +0.30 of the slider range.
  - The shard shift is a fraction of frame height (about 2.5 px at 384, 7 px at 1080) so the look scales with resolution; a pixel constant is the alternative.

## cursor-aura-explosion
KEPT VERBATIM: breathing radius, mask, limb dispersion, three taps, ripple block, edge high-pass, mix / saturation, cosine-palette ring, secondary
bow + Alexander band, sundogs, core + violet glow, alpha structure, depth pass-through, R1-R2 repairs of batch 66.
A PACKING: unchanged, ACES display RGBA (C unread).
AUDIO (all bounded; silence = HEAD + Ideas 5/6):
  - bass swells the halo: `swell = 0.04 * bass * smoothstep(0.02, 0.08, radius)` added to `currentRadius`; both ring hues subtract `swell`, so rings move
    and do not recolour.
  - mids answer in the second bow: ring2 `x (1 + mids)`, Alexander band `x (1 + 0.8 mids)`.
  - treble glitters the ice: per-cell twinkle (cells of 1/170 frame height, 0.4 Hz per cell, phase from `hash21` of the cell, no per-frame re-roll),
    `glitter = 1 + 2.5 * treble * twinkle`, multiplied into the sundog tails, the parhelic circle and the tangent arc. 1.0 exactly at treble 0.
IDEAS (findable by `// ── Idea 5`, `// ── Idea 6`):
  - Idea 5 parhelic circle (domain-native, halo optics; no §12 claim): `exp(-0.5 (dy / 0.006)^2) * exp(-|dx| / 0.55)`, x0.35 inside the ring, white, `0.40 * intensity`.
  - Idea 6 upper tangent arc (domain-native): parabola `R + 1.2 x^2 / R` tangent to the ring top, inner edge sharp and red, tail to blue-white, wings gone by |x| = R.
  Both gated by `bowGate` (empty at Radius 0) and scaled by Intensity, same as the sundogs.
NUMBERS
  - HEAD -> new at silence, defaults: frame 3.81 % (3.48 % on `tex`), meanL .501 -> .504; pointer held 3.81 %, pointer at (.3,.6) 3.60 %; off-canvas pointer
    (-1,-1) 0.00 %; Radius 0 0.00 % (gate holds, also with bass .8). nan 0 everywhere. T0 = 600: meanL .503 / stdL .152 against .506 / .157 at T0 = 0 (the
    breathing and ring hue are constant-rate sin / fract, so the phase differs by design, 29.7 % of pixels; no growth).
  - Audio vs silence: bass .8 33.6 % (the disc's channel scramble moves with the radius; meanL .504 -> .500), mids .6 4.41 %, treble .6 2.49 % (2.37 % on `tex`),
    all three 35.2 %.
  - Sliders, static pointer, default vs min / max (frame %): Radius 35.5 / 90.8, Intensity 34.8 / 34.5, Prism Strength 23.6 / 20.7, Dispersion 23.0 / 19.8.
    All live. `audit_dead_sliders` pass.
  - Cost (same harness, 256 px static pointer): HEAD 57 / 34 / 40 / 36, new 33 / 31 / 33 / 41; paired 0.58 / 0.91 / 0.83 / 1.14, min-of-min 34 -> 31 = 0.91.
    Noise (load 25-38); added per-pixel work is one `pow`, one `sin`, one `hash21`, a few `exp` / `smoothstep`. Coordinator to re-time.
  - Gates: precommit 2/2, dead sliders pass, extraBuffer pass.
OPEN CALLS
  - Bass swell moves the radius by up to 0.04 (16 % of the default 0.25) at kick rate, and the interior channel scramble (HEAD's `k / dist` deflection, left
    alone) re-forms as the radius moves: on a real GPU at beat rate the disc interior may boil. Halve 0.04 if so.
  - The treble glitter cells are hard-edged squares (about 2 px at 384); a smoother falloff is a taste call.
  - HEAD's prism offset scale (a scramble, not a fringe) is still left alone (batch 66 open call).

## Formula names (for COORDINATOR_REVIEW)
chronos: fracture shards = §12.9G Voronoi cell walls; stale-frame chill = domain-native. aura: parhelic circle, upper tangent arc = domain-native (halo
optics). Audio rows: chronos bass hold / mids meniscus / treble shard shiver; aura bass swell / mids second bow / treble ice glitter (band-to-scale
mapping §12.9K as a pattern; no row claimed twice). No saturated row used.
