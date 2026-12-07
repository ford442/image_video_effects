# BRIEFS f6 — chunk 5: gen-quasicrystal-iridescence, quantum-foam-bilateral

## gen-quasicrystal-iridescence (band (-75,-74])

**Frame graph.**
- A stores per texel the ACES display RGBA, identical to writeTexture. Alpha is a coverage mix (edges, fresnel, Ammann lines, depth, seams).
- Depth = pattern depth.
- No chain: not in multipassRegistry, no nextShader. C = previous A in this slot, never read in HEAD.
- Generative: no readTexture. The JSON says advanced-hybrid, but `defs` classifies it as gen (y-flip in the app).

**HEAD motion.** The frame rotates slowly (t·0.05 rad/s, about 0.1 px/frame at the frame edge at 60 fps), plus per-frame hash noise in the film thickness (turbulence). N vs N−1 at a 60 fps step: 20.7% px > 4/255 (15.4% with the noise removed). A held-colour trail of the slow pattern would be invisible, so the read is NOT a trail.

**Idea 5 — viscous film healing (THE READ).**
- Idea Card:
  - **Subject:** the soap film on the metal.
  - **Physics:** a pressed film dimple does not vanish when the press stops; the viscous film heals over about half a second, and the dimple's interference rings keep ringing while they flatten.
  - **Today, HEAD:** the held pointer adds `mouseInfluence·300 nm·sin(3t + 30·d)`, and on release the bump vanishes in one frame.
  - **NEW:** the dimple depth D is held per texel: D = max(influenceNow, D_prev·exp(−dt/0.45 s)), in real time (frame clock). A dragged pointer leaves a healing trough along its path, and a release leaves rings that fade instead of snapping.
- A is now STATE, not colour: A = (D, clock = t mod 8, 0, −74.5). Nothing else reads this A.
- Validity: tag in (−75,−74] and dt ≤ 0.5 s, otherwise D = influenceNow (zero C = HEAD, no fade-in).
- Measured with MPATH (drag, then release).

**Idea 6 — Fibonacci terrace steps (STM).**
- Real five-fold quasicrystal surfaces image in STM as flat terraces separated by step edges whose heights follow the golden ratio (L and S steps).
- Two extra iso-levels of the density sum, at qc = 0.30 and 0.30·φ = 0.485. Each is drawn as a constant-width step edge (|qc − L| / |∇qc|), lit on the side facing the lamp and shadowed on the far side.
- Uses the analytic gradient already computed (qcG): no new taps.

**§12.1 answers.**
- Native? Yes: the film and the STM imaging are this shader's own subjects (Ideas 1–3).
- Cost: one textureLoad plus a few ALU ops.
- No colour is reused, so nothing can smear or strobe. The gain is < 1, toward a bounded target.

**Formula admission.** Max-hold with real-time decay; iso-contour distance via |f|/|∇f|. Neither is a SATURATED row.

## quantum-foam-bilateral (band (-76,-75])

**Frame graph.**
- A stores the ACES display RGB plus alpha (edge confidence × src.a). Depth passes through.
- No chain. C is never read in HEAD.
- Image effect.

**HEAD motion.** The Voronoi seeds and every fbm octave hash `time` directly, so the whole foam re-rolls every frame: N vs N−1 = 96.6% px > 4/255 on a still photo. The bilateral filter smooths only in space.

**Idea 3 — temporal bilateral tap (THE READ, §12.9 I range-gated history).**
- Idea Card:
  - **Subject:** the bilateral filter itself.
  - **Native extension:** the joint spatio-temporal bilateral used for video denoising. The previous output is one more kernel tap, weighted by the same range kernel (colour distance in display space) times a temporal weight.
  - **Effect:** on a still photo the foam's frame-to-frame white-noise sparkle settles into a calmer shimmer. The photo stays sharp because it does not change. Moving content fails the range test and is not ghosted.
- Mix in display space after ACES: out = (cur + w·prev) / (1 + w), where w = wT·exp(−|prev − cur|² / 2σ²) and wT = 0.9·exp(−dt/0.12 s). Real time, frame clock in A.
- A packing: A.rgb = display colour (the history the tap reads); A.a = −75 − 0.99·fract(t/8) (band tag plus clock). writeTexture keeps HEAD's alpha.
- Validity: tag in band, dt in (0, 0.5] s; otherwise w = 0 (zero C = HEAD).
- Gain: per frame ≤ 0.47 (w ≤ 0.9), and a convex combination, so it cannot run away.

**Idea 4 — Casimir dimming in narrow foam necks.**
- Between two close membranes the vacuum loses modes, so the narrow necks of the foam (cells squeezed thin) read darker.
- Neck width ≈ cell.y + cell.x (the distances to the two nearest seeds) is already computed. Small → darken by up to 25% inside the foam layer (× detail).
- No new taps.

**§12.1 answers.**
- The read is a filter-native kernel extension, not a whole-frame blend: it is range-gated per pixel.
- Static photo: unchanged except the foam's own per-frame noise (which is what it calms).
- Cost: one textureLoad and a few ALU ops.
