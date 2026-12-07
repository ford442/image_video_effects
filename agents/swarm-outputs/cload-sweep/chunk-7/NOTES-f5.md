# NOTES — chunk 7 fork f5

## conv-fractal-kernel (band (-113,-112])
- C read (Idea 5, **focus pull**): `textureLoad(dataTextureC, vec2<i32>(0,0), 0)`, a single texel (uniform state). A = STATE (r = held focal
  depth, g = clock time mod 8 s, a = tag -112.5). focusHeld = mix(depthUnderPointer, C.r, exp(-dt/0.35 s)), valid only with the tag and
  0 < dt ≤ 0.5 s, else focus snaps (HEAD behaviour). Drives the existing defocus CoC (Idea 2), so moving the pointer racks focus across the scene.
- Idea 6, **focus breathing**: tap lattice centred on `axis + (uv-axis)·(1 − 0.06·(0.5 − focusHeld))`. Near focus is slightly larger.
- First attempt (set-boundary afterimage) dropped: mean membership ≈ 1 at defaults (alpha p1 = 0.99), boundary on 0.7 % px → invisible.
- writeTexture keeps the HEAD RGBA (alpha = mean membership). Only A changed meaning.
- HEAD vs NEW at a static pointer (0.5,0.5), 20 frames: 0.1 % px > 1/255, 0.0 % > 4/255 (breathing at depth ≠ 0.5). meanL 0.495 → 0.495.
- Read alone (NOFB vs normal, MPATH (0.2,0.3)→(0.8,0.7)):
  - 60 fps step: 28.7 % px > 1/255, 1.8 % > 4/255, meanAbs 0.0028.
  - 10 fps, fast path (6 frames over 0.6 s): 17.8 % / 0.9 %.
  - 10 fps, slow path (20 frames over 2 s): 0.0 %. Lag ∝ pointer speed × τ.
  - Honest: SUBTLE. A soft blur/scale glide, not a trail. Needs depth (flat depth → coc = 1, only breathing remains).
- Zero C: f1 and f2 meanL 0.495 (= HEAD). SEEDC magenta and warm f3 vs zero-C f3: 0.0 %.
- N vs N-1 static: 88 % > 1/255 but 0.0 % > 4/255. That is HEAD's own palette drift (time·0.05). Nothing smears; the state is a scalar.
- T0=600 + audio 1,1,1 + MPATH: no NaN, meanL 0.551 (bass/mids from HEAD), bounded (focusHeld is a convex mix of depths in [0,1]).
- Sliders: every min/max moves the picture (meanL/meanA vary); dead-slider audit PASS.
- Timing (load ~6): paired median 0.96 (256) / 1.05 (384); control 0.97 / 1.02. One texel fetch against 225 taps.
- Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS; rg `textureLoad(dataTextureC` = 1.
- Open calls (not fixed): none new. The default picture moves ≤ 0.1 % px (breathing).

## reality-tear (band (-114,-113])
- C read: `textureLoad(dataTextureC, clamp(coord), 0)` per texel. A = STATE (r = held burn heat, g = clock, b = held scorch, a = -113.5).
  writeTexture keeps HEAD display + torn alpha.
- Idea 6, **ember wake**: heatNow is a soft band ≤ borderWidth·2 + 0.02 around the rim, or the burn border.
  - heat = max(now, prev·exp(-dt/0.35 s)); the deficit is drawn as an ember (dark red → the burn's orange, × sector treble), screen-added
    after ACES, outside the void.
- Idea 7, **scorch trail**: a wider band, held with τ 1.6 s. Its deficit multiplies the photo toward (0.45,0.33,0.22) by ≤ 40 % outside
  the border and void.
- First version held only the thin border: a fast pointer (0.02 uv/frame) left stacked rim contours. Widened bands → continuous wake.
- HEAD vs NEW at a static pointer: 1.2 % px (the writhing rim leaves its own embers).
- Read alone, static pointer: 2.3 % px > 1/255 at 60 fps; 2.9 % at 10 fps.
- Read alone, MPATH (0.3,0.35)→(0.7,0.65): 24.7 % > 1/255, 22.9 % > 4/255 at 60 fps; 22.7 % / 16.5 % at 10 fps. Crops checked: a warm
  ember band cooling behind the tear, faint brown scorch; faint per-frame ribbing on a fast path.
- N vs N-1 static: 8.0 % (HEAD 7.6 %). The rim animates in HEAD.
- Zero C: f1/f2 meanL 0.492 = HEAD. SEEDC magenta, warm, and own-tag-with-stale-clock at f3 vs zero-C f3: 0.0 %.
- T0=600 + audio 1,1,1 + MPATH: no NaN, meanL 0.483, bounded (max of a decaying value ≤ 1, gain < 1).
- Sliders: all 8 extremes render without NaN; dead-slider audit PASS.
- Timing (load ~1–6): paired median 1.24 (256) / 1.19 (384); control 1.26 / 0.96 (noisy at 256); ratio(min) 1.16 / 1.15.
- Gates: precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS; rg = 1.
- Open calls (listed, not fixed): HEAD `uv` lacks the +0.5 texel centre; the rim noise is time-driven (it writhes on a static frame,
  so the ember wake shows a little at rest, as intended).
