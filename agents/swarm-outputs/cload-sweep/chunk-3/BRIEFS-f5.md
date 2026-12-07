# BRIEFS — fork f5 (chunk 3): chromatic-focus, gen-luminescent-singularity-loom

## chromatic-focus (artistic, image input)

### Frame graph
- **Inputs.** readTexture is the photo; readDepthTexture is depth.
- **writeTexture.** ACES display RGB, premultiplied by finalAlpha (`out = finalColor * finalAlpha, finalAlpha`). Alpha is the bloom-based coverage.
- **dataTextureA.** HEAD stores `(focusMask, blurMask, spectralSpread*40, finalAlpha)`, a mask record that no pass reads. A is **not colour**, so the C read reads these fields back as fields.
- **Depth.** `mix(pixDepth, 0.20 + blurMask*0.65, 0.24)`.
- **No chain.** It is absent from `src/renderer/multipassRegistry.ts`, and no other definition uses this WGSL.
- **C** is the previous frame's A in the same slot.

### Idea Card 6 — rack-focus lag (THE READ, §12.9 I motion-masked history)
- **What it is.** A real lens cannot jump focus: when the subject changes (the cursor moves, or bass breathes the focus radius), the focus pulls over a few frames. The old subject softens while the new one sharpens.
- **How.** A.x now stores the displayed focus mask `fShown`. Next frame, `fPrev = C.x` from an exact `textureLoad(dataTextureC, gid, 0)`, and:
  - `fShown = fPrev + (focusMask - fPrev) * 0.22` (per-frame k = 0.78; about 0.2 s at 60 fps to settle 95%);
  - `blurMask = 1 - fShown`;
  - every downstream term that uses focusMask or blurMask uses the lagged pair.
- **Static frame.** With a still cursor the steady state is exactly HEAD's mask, so a still photo stays bit-identical to HEAD apart from the new swirl. That is the motion mask by construction.
- **Validity.** History counts only if `abs(C.z - spectralSpread*40) < 1e-5` and `0.059 < C.w < 0.981`, where C.w is HEAD's finalAlpha range.
  - A zero C fails (z = 0 vs ≥ 0.04): there is no fade-in, and the mask is used directly.
  - A foreign colour C almost never matches z exactly.
  - Moving the spread slider resets for one frame, which is harmless.
- **Bounds.** It is a convex mix of two [0,1] masks: bounded, it cannot run away, and it cannot strobe (monotone approach).
- **Packing.** A.x changes meaning from "focus mask" to "displayed (lagged) focus mask", and A.y holds the matching blur. There is no reader.

### Idea Card 7 — Petzval swirl
- Old portrait lenses (Petzval) have strong field curvature and astigmatism. Off-axis bokeh discs are squeezed radially, which makes the out-of-focus background swirl around the frame centre.
- **How.** Each tap offset is split into radial and tangential components about the frame centre (aspect-corrected). The radial part is scaled by `1 - 0.55*smoothstep(0.1, 0.7, r)`, which stretches discs into tangential ellipses at the edges.
- Visible at defaults wherever blurMask > 0. No new taps; a few ALU ops per tap.

### §12.1
- Subject: a lens or camera, with focus and bokeh.
- Both ideas are optics-native: the rack focus is temporal, the swirl is spatial.
- Formulas: no SATURATED rows (`upgrades:idea-usage`).

## gen-luminescent-singularity-loom (generative)

### Frame graph
- **Packing.** A = writeTexture = `(pow(ACES(col*1.25), 1/2.2), alpha)`, i.e. ACES+gamma **display** RGBA. Alpha is semantic coverage; no reader.
- **Depth.** `t/20`.
- **No chain.** It is absent from the multipass registry.
- **C** is the previous display frame.

### Idea Card 8 — weft afterglow (THE READ)
- **What it is.** The shuttle beads are bright packets running along the threads. Luminescent yarn keeps glowing briefly where a bead just ran, leaving a short comet tail behind each shuttle.
- **History store.** The bead excitation E lives in A.a, in band (-29,-28]: `A.a = -28 - E`, with E in [0, 0.999].
- **Read and update.** One exact `textureLoad(dataTextureC, id.xy, 0)` gives `ePrev = -28 - C.a` when C.a is inside the band, and 0 otherwise (zero C and foreign C both give 0). Then:
  - `E = max(bead, ePrev*0.78)`;
  - `trail = E - bead` (the deficit form: a resting bead adds nothing);
  - it is added in display space after ACES+gamma, in the bead's own palette colour.
- **Masking.** It applies only on thread pixels: `isHit * threadMask`. Off-thread pixels store E = bead = 0, so the trail cannot smear into the void.
- **Bounds.** E ≤ 1 with gain < 1. A.rgb keeps the trail-free display colour; the trail is written to writeTexture only.
- **Alpha.** writeTexture alpha is unchanged (HEAD's semantic alpha); only A.a is repurposed.

### Idea Card 9 — yarn sheen (Kajiya–Kay anisotropic fibre highlight)
- Spun fibres scatter a highlight band that runs across the thread, perpendicular to the fibre direction (the Kajiya–Kay hair/yarn model).
- **How.** The tangent T is the gradient of the thread-axis coordinate: 3 forward differences of `threadField(p).axis`, on hit pixels only. Then `sinTH = sqrt(1 - dot(T,H)^2)` with H the half vector to the key light, and `spec = pow(sinTH, 48)`, as a soft warm-white band on threadMask.
- Visible at defaults (the frame is mostly close-up threads).
- Cost: 3 threadField evaluations per hit pixel, against ~80 map() calls in the march.

### §12.1
- Subject: luminescent textile threads.
- Both ideas are textile-native: the afterglow is temporal, the fibre sheen spatial.
- No SATURATED formulas.
