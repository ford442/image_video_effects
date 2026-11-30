# NOTES — fork A (gen-relay-psychedelia, iridescent-oil-slick)

All numbers are SwiftShader, 384x224, 40 frames, JSON defaults, audio 0.3/0.2/0.1, pointer centre unless stated. "Moved" =
pixels differing by > 2/255 in any channel. No visual-QA claim. Scratch: `<S>/a/`.

## gen-relay-psychedelia

Kept verbatim: relay chain order; frozen utilities and `finalComposite`; warp levels and curl octave; 6-fold fold; field,
ridge, seam; both palettes; oil level set (0.52), meniscus, lens rim; drag striations; trail smear and feedback weights;
param roles; held-pointer roles; saved params byte-exact. A packing: ACES display RGBA (unchanged). Depth pass-through.

New ideas in the diff (both inside the palette chunk; `// ── Idea n` comments):
- 6 satellite bead lace — `beadLace()`; screen-space staggered lattice (pitch 0.068, turns with the fold spin, ~78 % of
  cells host a bead). Only the centre goes through warp + fold + `oilEdge`, so beads are round with ~1 px soft edges
  whatever the warp does. Cost gate: only pixels with level set in [-0.108, 0.03] pay for it (against no gate: 0 / 3 of
  86016 pixels differ at t=4 / 17). Moves 4.6 % (t=4) / 3.2 % (t=17), meanAbs 0.004 / 0.003, max delta 0.43. Checked by
  eye at 4x (app gamma) at t=4, t=17, held+loud, and at 1024x576.
- 7 drop-dome lamp optics — `dropDome()`; one extra 3-octave tap toward the lamp: caustic crescent far side, shade lamp
  side. Moves 18.2 % (t=4) / 49.3 % (t=17).
`oilCells` now returns vec4 (adds the signed level set), built on the new `oilEdge()`.

Rescues (HEAD proof):
1. `animTime = time * timeScale(mids, treble, LFOs)`: speed grew with run time. One 60 fps frame apart, silent, meanAbs
   HEAD 0.003-0.006 at t=10, up to 0.029 at t=600, 0.063-0.097 at t=3600; NEW 0.002-0.012 over t=10..3600. Bass 0.30 -> 0.34
   at t=600 moved 99.8 % of HEAD pixels (meanAbs 0.064; at t=4: 29 %, 0.006). Now `time + bounded offset`
   (LFO term = integral of HEAD's swing; mids x1.2 s, treble 0.25 s). NEW same bass step at t=600: meanAbs 0.022 (t=4: 0.010).
2. Same class: `sin(time * (2.2 + 0.6*bass))` in pulse and `time * (1 + heat(bass))` in oil convection -> bounded.
3. `fract(hueSlider + drift)`: slider 0, t 2.76 -> 2.80 flashed 99.9 % of the frame (meanAbs 0.183 vs 0.0175 normal);
   NEW 0.029. fract removed (palette is continuous in t).
4. Held pointer: y mirrored for generative present, x not aspect corrected, and the fold origin was offset AFTER the spin so
   it orbited. Measured origin on screen, pointer (0.20,0.20): HEAD (0.45,0.58) / (0.41,0.49) / (0.47,0.34) at t=1/20/45;
   NEW (0.41,0.40) / (0.40,0.39) / (0.41,0.41) = the intended 35 % of the way.

Default look: head vs rescue-only moved 72.6 % (t=4) / 95.6 % (t=17), meanAbs 0.016 / 0.064, meanL .553->.559 / .623->.620 —
this is the animation clock landing on a different phase, same character. head vs final: 79.8 % / 98.2 %, meanAbs
0.029 / 0.082, meanL .553->.546 / .623->.603.
Sliders (0->1, meanAbs): x .069, y .051, z .092, w .017. NaN 0 in all runs incl. held + audio 1.5/1.2/1.0 at t=1800.
Stability with the final beads, one frame apart: meanAbs .002-.011 over t=10/600/3600; at t=601 pixels changing > 0.10
were 67 with beads, 57 without (no popping). The rescue proofs
above were measured before the bead rework; the rescue code is unchanged.
Timing (box load 10-16, 80 rounds): paired-median 1.26 and 1.21 against a HEAD-copy control of 0.99 and 0.92; p25 1.27 /
1.28 vs control 0.98 / 0.95. About 1.2-1.3x, close to the cap; rescue + idea 7 alone measured 1.05-1.06. The first
screen-space version was 1.3-1.4x, hence the gate. No real-GPU timing.

Not changed (noted): feedback mixes ACES display history into linear colour before the second ACES. Decoding it moved at most
0.013 per channel at default (0.033 at Trail 1.0), so left as HEAD. Bead limits: they swell and fade where they sit on the
dish lattice rather than travelling with the dye; where the shed band is wide they form 2-3 loose rows; at 384x224 a bead
is only ~3-5 px across.

## iridescent-oil-slick

Kept verbatim: simplex flow, 5-octave thickness, hex cells / Marangoni ridges / microlenses, 8-wavelength film, finger push +
black film + rim, surfactant fronts, sheen advection, highlight, vignette, ACES fit, param roles, pointer mapping (image
mode). A packing unchanged: rgb pre-ACES display, a = 4 + push. B unused. Depth pass-through.

New ideas:
- 6 dewetted windows + retraction rim — `holeDepth` = broad flow noise (`flowNoise.x`) + surfactant - pointer oil - bass,
  threshold 0.55; in the band around a hole the film follows a retraction profile (660 -> 140 nm, so ordered Newton rings
  ring it); the core is dim blue-grey water (97 % mix, alpha 0.72). Open water: 5.0 % (t=4), 4.7 % (t=17), 1.7 %
  held+loud, 13.4 % with two clicks. Moves 16.3 % / 16.8 %, meanAbs .029 / .026.
- 7 Marangoni-damped capillary rings — only inside windows, crests parallel to the contact line, amplitude 0 at the oil,
  +-14 % of the water colour. Moves 4.7 % / 4.2 %, max delta 0.06 (faint on purpose).
Rejected by eye: rupture from the fine thickness field (scratch slivers, near-black stickers); three plane-wave trains
(white bars / dot lattice). `fbm` is back to HEAD's signature. Checked at 4x (app gamma) at t=4, t=17, held+loud, two
clicks, and at 1024x576.

Rescue (HEAD proof): hue matrix passed row formulae as columns. Grey 0.5 -> (0.75,0.38,0.36) at 0.5 rad, (0.99,0.54,-0.03) at
90 deg, (0.40,1.26,-0.16) at 180 deg. HEAD frame mean RGB at Color Shift 0 / .25 / .5 / .75: (.54,.49,.49) /
(.74,.51,.12) / (.54,.76,.21) / (.39,.74,.50), luma .505->.628. NEW luma .476-.481 across all four, blue stays >= .41.
`transpose()` only. The time term (flowSpeed*0.1 rad/s) used the same matrix, so the default drifted into casts.

Default look CHANGES LOUDLY: rescue-only vs HEAD moved 96.8 % (t=4, meanAbs .040) and 99.7 % (t=17, meanAbs .147; HEAD's
magenta/yellow cast at that time is gone and the slick reads paler). head vs final: meanL .507->.496 / .498->.501, meanA
.998->.980 / .982.
Sliders (0->1, meanAbs): x .115, y .144, z .115, w 0 (HEAD .141 / .159 / .141 / 0) — Color Shift 0 and 1 are the same
2*pi rotation; .25/.5/.75 all differ. Window cores and rim bands do not follow Film Scale or Turbulence. NaN 0, including
held push, two clicks, t=600 loud. Loud bass and the pointer's oil close some windows.
Timing: paired-median 0.92, p25 0.95, HEAD-copy control 1.03 / 1.06 -> ~1.0x.
Aliasing in the dense fringe areas is HEAD's and is unchanged.

## Gates (both files, re-run after the review revision)
precommit 2/2, naga-wasm 2/2, dead sliders PASS (2 defs, 0 new), extraBuffer audit PASS (neither file touches it).
JSON: one sentence appended to each `description`; params, features, x-meta untouched.
Unverified: no real GPU, no app run; held-pointer fix checked only via the harness uniforms.
