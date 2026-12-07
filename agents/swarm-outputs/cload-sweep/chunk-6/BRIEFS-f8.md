# BRIEFS f8 — chunk 6: neon-edge-glow, electric-contours

Written before any WGSL. HEAD = origin/main c3e3b68.

## Frame graph

**neon-edge-glow** (single pass, visual-effects; no multipassRegistry entry, no nextShader in or out)
- writeTexture: ACES display RGB; alpha = tube excitation × intensity × depth, clamped 0.25..0.98.
- writeDepthTexture: copies the input depth.
- dataTextureA: duplicate of writeTexture (ACES display RGBA). Nothing reads it; C was never read.
- After this change: A becomes STATE (held striation excitation H, frame clock, 0, tag −98.5), band (−99,−98]. writeTexture and depth unchanged in meaning.

**electric-contours** (single pass; no registry entry, no chain)
- writeTexture: ACES display RGB; alpha = field-line density × dielectric displacement × depth + sparks.
- dataTextureA: raw field diagnostics (R potential, G |E|, B edge+spark, A dielectric/corona energy), never tonemapped. Nothing reads them.
- After this change: every texel keeps HEAD's diagnostics EXCEPT texel (0,0), which carries the probe-charge state (eased x, eased y, eased charge q, tag/clock = −99 − 0.99·fract(t/8), band (−100,−99]). One corner texel of an unread diagnostic texture; documented in the header.

## Idea cards

### neon-edge-glow — Idea 5 (THE READ): striation afterglow
- **Subject:** the positive-column striations (Idea 2) travel along the tube at 1.4 bands/s. Neon recombines slowly, so a bright band leaves a red-orange afterglow on the gas behind it before the next band arrives.
- **Read:** an exact same-texel `textureLoad(dataTextureC, gid, 0)`.
- **State:** the excitation is X = edgeMask × striBand. H = max(X, H_prev · exp(−dt/τ)) with τ ≈ 0.12–0.2 s, in real time from a clock in A.g. History is valid only if the tag is in band and dt ≤ 0.5 s.
- **Draw:** only the deficit (H − X), as a dim neon-red recombination glow added after ACES, to writeTexture only.
- **Safety:** a still photo with still striations is HEAD. A zero or foreign C starts at H = X (no deficit), so there is no fade-in. Gain < 1, so it is bounded.
- **Cost:** one same-texel load. HEAD already makes ~11 fetches.

### neon-edge-glow — Idea 6: glass-envelope glint
- **Subject:** the tube is a glass cylinder, and its envelope catches the room light as a thin specular line on the side facing the light.
- **Rule:** where the tube geometry is present and the gradient normal faces a fixed upper-left light, add a faint white line on that flank only. Reuses `gDir`; no new taps.

### electric-contours — Idea 5 (THE READ): Debye dielectric relaxation of the probe charge
- **Subject:** the medium is a dielectric, and its polarisation follows a moved or re-charged probe with a relaxation time.
- **Behaviour:** the field pattern lags a moving pointer and eases after a press (the charge ramps from the 0.25 probe level to 1.15 instead of jumping). Bass and treble swings of the probe charge are smoothed the same way.
- **Read:** an exact `textureLoad(dataTextureC, vec2(0,0), 0)`. The state is spatially uniform, so one texel serves all (chunk-5 lesson).
- **State:** eased mouse position τ 0.15 s, eased charge τ 0.12 s rising and 0.3 s falling, in real time. Invalid tag or dt > 0.5 s means start at the target: no glide, no fade-in.
- **Safety:** no colour is reused, so nothing can smear or strobe.

### electric-contours — Idea 6: grass-seed field alignment
- **Subject:** the classic demonstration of electric field lines: grass seeds (or semolina) floating in oil align with E.
- **Rule:** a hashed cell grid (~10 px), with one short seed per cell, oriented along the local E and drawn as a thin pale capsule. It is faded where |E| is tiny (random orientation) and inside the electrodes.
- **Cost:** no texture taps, a few ALU ops.

## §12.1 answers
- **Subject-native?** Yes. Neon striations and recombination afterglow are gas-discharge physics; dielectric relaxation and seed alignment are electrostatics.
- **Visible at defaults?**
  - Neon glint: yes, on the disc rims.
  - Neon afterglow: yes, on the moving striations, though small, since rims are a few % of pixels.
  - Contours seeds: yes.
  - Contours relaxation: only with pointer, press or audio change (stock harness 0%). Reported with a moving pointer and a press.
- **Formula admission:** none of my four ideas uses a SATURATED family (no fresnel, inverse-square, ripple-front or spring-overlay). The glint is a fixed-light half-plane glint, not fresnel.
