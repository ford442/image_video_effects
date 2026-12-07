# NOTES — fork f2 (opus/cload-sweep-1)

## complex-exponent-warp
Kept verbatim: Ideas 1–7, params roles, Julia/Newton/cardioid overlays, alpha recipe, depth passthrough.
In the diff:
- Idea 8 iterated-map echo (THE READ): `textureLoad(dataTextureC, clamp(vec2<i32>(uvOut·res)), 0)` for sheet A and (inside the
  cut crossfade) sheet B, mixed by sheetW. C(f(x)) = src(f(f(x))) → faint z^(w²) second iterate, one frame behind the map.
  Display space after ACES; k = 0.36·UV Warp × smoothstep(C alpha) × (1 − smoothstep(1.5, 4, footprint)). The footprint fade
  was added after the T0=600 / w far from 1 render showed point-sampled C speckle where the map compresses (C has no LOD).
- Idea 9 domain-colouring phase hue: hue wheel of arg z^w per sheet (crossfaded), luma-preserving tint, weight 0.34·exp(−0.9|z|²),
  faded in the last few px around z = 0 where a complex w winds faster than the pixel grid.
A packing: ACES display RGBA (unchanged; C read back as display colour).
Renders 256², SRC=img, defaults: HEAD meanL 0.420 → 0.416; echo alone 66 % px > 4/255 (mean |Δ| 0.020), hue alone 39 %.
Mouse 0.7,0.35 held: echo alone 13 % (footprint fade hides it where the map squeezes), hue 36 %.
Frame N vs N−1: HEAD 47 % px > 4/255, NEW 44 % (no strobe added). Zero C frame 1: identical to no-echo build. SEEDC magenta:
gone by frame 3 (meanL 0.461 at f1 → 0.417 at f3, = steady state). T0=600, p 0.2,0,1,1, mouse 0.9,0.1, audio 1,1,1: no NaN,
meanL 0.265 → 0.263, no speckle after the fade. Sliders: all four move ≥ 99 % px.
Timing (256², 8×4, mouse held, interleaved): copy control 0.98, NEW paired-median 1.15 (min 1.12).
Gates: precommit PASS, naga-wasm valid, dead sliders PASS, extraBuffer PASS. JSON: description sentence + `temporal`.

## gen-cyber-organic-void-mycelium-pulsar
Kept verbatim: all header ideas, march, camera, alpha recipe (extended with max()), params roles.
In the diff:
- Idea 9 pulsar sweep phosphor (THE READ): `textureLoad(dataTextureC, coords, 0)`; held = C·(0.72, 0.90, 0.93) (§12.9 I per-
  channel lag; red dies first) × luma gate smoothstep(0.22, 0.5) × cyan/green gate smoothstep(0.08, 0.25, max(g,b) − r);
  `col = max(col, held)` in display space after ACES; alpha = max(HEAD alpha, held luma). Cannot darken; gain < 1.
- Idea 10 Spitzenkörper tip glow: map() returns vec4 (w = distance to the three root-fan apices in the twisted cell frame); the
  march keeps the closest approach + its cell; pale-gold halo exp(−11·d) × Spore Glow × per-cell "extension" pulse.
A packing: ACES display RGBA (unchanged).
Renders 256², 40 fr, defaults: meanL 0.230 → 0.239; 14 % px moved; tips alone 13.6 %, phosphor alone 1.9 % px > 4/255
(localized glints trailing moving beams/spore glow — honest but subtle at the harness 0.1 s frame step; the camera drifts slowly
so trails are short). Frame N vs N−1: HEAD 79 %, NEW 82 % (scene is a moving camera; no strobe added). Zero C frame 1: identical
to the no-phosphor build. SEEDC magenta: fails the cyan gate, nothing latched (1.4 % diff at f3 = the phosphor's own light).
T0=600, Spore Glow 5, Twist 2, audio 1,1,1: meanL 0.498 → 0.515, no NaN, no runaway. Sliders: all live (86–100 % px).
Timing (256², 8×2): copy control 1.15, NEW 0.87 (paired-median; box noisy, min ratio 0.96).
Gates: precommit PASS, naga-wasm valid, dead sliders PASS, extraBuffer PASS. JSON: description sentence + `temporal`.

## Open calls
- Pulsar: depth is near = 1 (HEAD convention, left). Phosphor decay per frame → trail length scales with frame rate.
- Complex warp: echo gain is per frame too (frame-rate dependent steady state is the same, convergence speed differs).
