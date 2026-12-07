# NOTES — fork f3 (opus/cload-sweep-1)

## gen-photonic-crystal-brain
Kept verbatim: all 8 header ideas, lattice SDF/march, primary controls, params, ACES display packing, alpha recipe, depth (near = 1).
In the diff:
- Idea 9 persistent-phosphor afterglow streaks (THE READ): exact `textureLoad(dataTextureC, prevCoord, 0)`, prevCoord =
  flight reprojection centre + (px - centre)·(1 - (0.5/60)/max(t,1)) (camera advances 0.5 u/s; assumes 60 fps), clamped.
  released = max(luma(C) - luma(now), 0), gated smoothstep(0.04, 0.25); afterglow = (0.32,1,0.72)·released·0.75 added after
  the primary controls (display space), clamped; alpha = max(alpha, released·0.75). Steady rods keep their palette colour.
  Harness (0.1 s/frame, 6x app motion) shows green-cyan trailing edges on the rods as they stream outward: 7.1 % px alone.
- Idea 10 nodal regeneration flash: nodalFlash() — packet rod hash/axis/phase as waveguideSpike; the node gap the packet
  crossed mid-leap (seg - 0.825) flashes, fading over the next dwell; added to the march glow (volumetric halo) next to the
  spike term. 0.2–1.8 % px alone depending on time (few packet rods in view at default spacing: sparse but visible as
  white-cyan halos at node gaps). A first surface-only version moved < 0.2 % px; made volumetric.
Renders 256², 40 fr, t=4: HEAD meanL 0.098 → 0.104, 8.2 % px moved. N vs N-1: 35.1 % px (HEAD 35.1 %: flight dominates).
Zero C f1/f2: 4.0/5.8 % px vs HEAD (= nodal flash; afterglow 0). SEEDC magenta: f1 strong green ghost (meanL 0.264),
f3 meanAbs 0.026, f4 back to HEAD level (0.0045) — no latch. T0=600 + audio 1,1,1 + held: meanL 0.171 (HEAD 0.159), nan 0.
Slider sweep min→max: Intensity 100 %, Speed 45.6 %, Scale 100 %, Mouse 55.2 % px. Timing (load 48, 192², 12×3):
paired-median 1.04 (control 0.96), min 1.07. Gates: precommit PASS, naga-wasm PASS, dead sliders 0, extraBuffer PASS.
JSON: description sentence + `temporal`. Open calls: depth near = 1 (inverted, HEAD); afterglow decay is per frame.

## gen-crystalline-nebula-weaver-forge
Kept verbatim: all 8 header ideas, KIFS, refraction/Cauchy, Strömgren, pressure front, params, packing, alpha, depth.
In the diff:
- Idea 9 thermoluminescent afterglow (THE READ): crystal hits only (hit && !hitCore); exact same-pixel
  `textureLoad(dataTextureC, global_id.xy, 0)` (structure rotates ~0.1 rad/s → coherent); released = max(luma(C) - luma(now), 0)
  re-emitted as (0.78,0.6,1)·released·0.72 after ACES (display space), clamped. Violet glow lingers on facets after each
  front/beat and as trailing embers of rotating lit facets: 13.3 % px alone. Loop gain < 0.6. (First plan, an outward
  "light echo" reading C one step toward the core, rejected on paper: it turns the steady radial gradient into a static halo.)
- Idea 10 Bok-globule dust silhouettes: 3-octave value-noise fBm on uv, slow drift, smoothstep(0.48, 0.66); attenuates the
  nebula gas glow by (0.7 + 0.25·density)·dust and the background by 0.7·dust (not crystals, core, threads): 22.6 % px alone.
Renders 256², 40 fr, t=4: HEAD meanL 0.264 → 0.262, 34.5 % px moved. N vs N-1 69.2 % (HEAD 69.6 %). Zero C f1: 21 % px vs HEAD
(= dust; afterglow 0). SEEDC magenta vs zero-C NEW: f1 10.8 % (meanAbs 0.005), f3 0.0004, f4 0.0001 — gone. T0=600 + loud +
held: meanL 0.305 (HEAD 0.315), nan 0. Sliders min→max: 99.3 / 98.8 / 26.7 / 99.2 % px. Timing 256², 10×4: paired-median
0.99 (control 0.97). Gates: precommit PASS, naga-wasm PASS, dead sliders 0, extraBuffer PASS.
JSON: description sentence + `temporal`. Open calls: depth near = 1 (HEAD); afterglow decay is per frame.
