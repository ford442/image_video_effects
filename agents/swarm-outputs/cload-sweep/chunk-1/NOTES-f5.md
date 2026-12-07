# NOTES — fork f5 (opus/cload-sweep-1)

Renders: SwiftShader 256², SRC=img, 40 frames / 4 s, JSON defaults, audio 0.3,0.2,0.1. Moving-source proof used a private harness
copy `agents/mr_render_f5.mjs` (= mr_render.mjs + `SRCMOVE=<px/frame>` that scrolls the synthetic photo each frame).

## soft-vignette-bloom
Kept verbatim: Ideas 1–5, 2026-11-28 rescue, bloom pyramid / flare / starburst / bokeh / vignette, params, alpha rule.
In the diff:
- Idea 6 highlight lag / comet tails (THE READ): exact `textureLoad(dataTextureC, clamp(coord), 0)` after ACES (display space,
  same as A). held = prev.rgb × (0.86, 0.80, 0.70) × smoothstep(0.5, 0.75, prevL) × (0.75 + 0.25·BloomIntensity); out = max(now,
  held). Still photo: prev == now → no change (static diff nolag vs new = 0.0 % px). Moving source (SRCMOVE=12): amber comet
  crescents trail the bright disc, 1.4 % px. Cursor-driven flare is too faint on this scene to leave a visible tail.
- Idea 7 veiling glare: 9 stratified mip-2 source taps → frame bright-light mean → warm, shadow-weighted lift before ACES
  (× 0.3 × BloomIntensity × (1 + 0.5·bass)). At defaults: 46.8 % px > 4/255, meanL 0.290 → 0.302 (shadows slightly lifted, warm).
A packing: graded display RGBA, alpha rule unchanged; C read back as the same display colour.
Zero C (1 frame): identical to no-lag variant. SEEDC magenta: 0.0 % px at frames 1–4 (luma below the gate). SEEDC white: frame 1
held at most 0.86 × gate, gone by frame 6 (0.0 %). T0=600 + audio 1,1,1: meanL 0.318, no NaN, no runaway (max of bounded terms).
Frame N vs N-1 (static source): HEAD 27.2 % / NEW 26.8 % px > 1/255 (grain + slow starburst rotation; unchanged).
Timing (box load avg ~46 on 4 cores, so only min is meaningful): 160²×16 rounds: min ratio 1.05 (control 1.01).
Gates: precommit 1/1, naga-wasm valid, dead sliders PASS, extraBuffer PASS. rg C-read count 1.
JSON: description sentence + `temporal`; params untouched.

## crystalline-shatter
Kept verbatim: all 7 header ideas + both fixes, params roles, alpha recipe, depth relief.
In the diff:
- Idea 8 fractoluminescent afterglow (THE READ): exact `textureLoad(dataTextureC, clamp(coord), 0)` after ACES. held = prev ×
  (0.70, 0.82, 0.95) gated by bright (pMax 0.55..0.8) × near-neutral prev (crack tint) × crack band (nearCrack or inside the
  impact web, × smoothstep(0, 0.3, EdgeGlow)); out = max(display, held). Moving pointer (MPATH 0.3,0.3 → 0.7,0.6): fading blue
  ghost of the impact star's lines trails the star, 0.7 % px; static defaults 0.0 % (shard interiors and a still photo stay sharp).
- Idea 9 Hertzian cone crack: closed ring at r = 0.034 (aspect-corrected) around the crushed point, lit on its key-light side,
  halo; the cone plug inside refracts as one piece (lookup offset × 0.35·refStr). Rides Edge Glow; alpha takes max(star, cone).
  At defaults 1.9 % px > 1/255, 0.9 % > 4/255 (it is a small feature by nature).
A packing: ACES display RGBA (now read back as display colour in the crack band).
Zero C: identical to no-glow variant. SEEDC white: 52 % px at frame 1 (one frame of foreign C in the crack band), 0.2 % at frame 2,
0.0 % from frame 3. SEEDC magenta: 0.0 % (not neutral). T0=600 + audio 1,1,1: meanL 0.535, no NaN.
Frame N vs N-1: HEAD 51.1 % / NEW 51.0 % px > 1/255 (glint pulse + key light sweep; unchanged).
Timing (same loaded box): 256²×16 rounds: min ratio 1.11 (control 1.05) — added work is one textureLoad + a ring SDF.
Gates: precommit 1/1, naga-wasm valid, dead sliders PASS, extraBuffer PASS. rg C-read count 1.
JSON: description sentence + `temporal`; params untouched.

## Open calls
- Both afterglows decay per frame (frame-rate dependent length), as every C-history decay in the catalog.
- soft-vignette-bloom's lag is invisible on a still image by design; it shows on video / moving highlights only.
