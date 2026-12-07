# chunk-4 f3 notes — hex-lens, gen-ethereal-neon-bismuth-origami

## hex-lens (image)
- C read — Idea 3, viscoelastic lenslet relaxation: `textureLoad(dataTextureC, gid.xy, 0)`; C.x = last frame's held pointer
  influence, valid only when C.a in (-47,-46] (A.a = -46 - 0.9*alpha). influence = max(now, held*0.95). The pointer's bulge
  stays in each cell and relaxes over ~0.3 s at 60 fps. k=0.9 was too faint (1.4 % px at 60 fps), so I settled on 0.95.
- Idea 4, Shack-Hartmann spot field: a warm Gaussian focal spot per cell, shifted by the photo's luminance gradient at the
  cell centre (4 extra taps). Newton rings were rejected because thin-film is SATURATED.
- A packing: (held influence, hexMask, rim+bokeh, -46-0.9*alpha). Nothing else reads A. writeTexture is unchanged in packing.
- Measurements, 256², defaults 0.5x4:
  - HEAD vs NEW (static pointer, 40 fr): 2.3 % px>4 (spots), meanL .397→.398.
  - Isolated read with a still pointer: 0.0 % (no smear on a still photo).
  - Isolated read with a moving pointer: 13.0 % at 60 fps, 13.2 % at 10 fps (cell-structured lag, no blocks).
  - SEEDC=1,0,1,1 at frames 2–4: 0.0 % (band gate).
  - T0=600 with loud audio and mouse down: nan 0, meanL .406.
- Timing p25 (NEW / control), 16 rounds: 256² 1.01 / 1.02; 384² 1.20 / 1.06. Earlier 8-round runs were noisier.
- Gates: precommit, naga-wasm, dead-sliders and extrabuffer all PASS.
- Open calls: decay is per frame (frame-rate dependent); the read is invisible with a still pointer (by design).

## gen-ethereal-neon-bismuth-origami (generative)
- C read — Idea 3, neon crease persistence: E = max(crease, E_prev*0.8), stored in A.a = -47 - 0.99*E, band (-48,-47].
  The strong deficit (smoothstep(.25,.9, E-crease)) tints writeTexture toward violet/pink at 0.4 in display space, after
  the tone map. A.rgb stays trail-free. First version (additive glow ×0.55): at 10 fps it covered 74 % px and pushed meanL
  .73→.83 (violet wash), so I switched to a thresholded display tint.
- Idea 4, mountain/valley folds: sign of dot(n2-n, tang) (reuses n2). Valleys are electric blue, mountains keep the magenta.
- A packing: A.rgb = ACES+gamma colour (as HEAD); A.a was coverage and is now the history tag. writeTexture.a is still
  coverage. Nothing reads this shader's A.a downstream; checked with grep on shader_definitions and multipassRegistry.
- Measurements, 256², defaults 0.5,1,2,1:
  - HEAD vs NEW (40 fr, 60 fps step): 7.2 % px>4, meanL .730→.729. Idea 4 alone (NOFB vs HEAD): 2.2 %.
  - Isolated read: 5.0 % at 60 fps, 37.5 % at 10 fps (thin violet ghost lines, meanL flat).
  - SEEDC frames 2–4: 0.0 %.
  - T0=600 with loud audio: nan 0, meanL .722.
  - Slider sweep (scale .1 and 1.0, a high-param set): no NaN; diffs 0–18 %.
- Timing paired-median (NEW / control), 20 rounds: 256² 1.17 / 0.98; 384² 1.17 / 1.07.
- Gates: precommit, naga-wasm, dead-sliders and extrabuffer all PASS.
- Open calls: HEAD's double tone map (ACES+gamma in col, then acesToneMap again on writeTexture); per-frame decay
  (frame-rate dependent; 10 fps shows the trail far more).
