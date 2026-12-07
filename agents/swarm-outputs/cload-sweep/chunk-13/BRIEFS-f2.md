# BRIEFS — chunk 13, fork f2 (spec-spherical-harmonics-light, pixel-sort-radial)

Written before any WGSL. Defaults from `chunk13-defs.txt`; both are image effects (`SRC=img`).

## Frame graph (both files)
- `grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts`: each id appears only in its own JSON. Not in
  multipassRegistry, no `nextShader` into or out of it. Single pass; C = previous frame's A in the same slot.
- Neither file touches extraBuffer. Two HEAD runs are deterministic (no race to rescue).

### spec-spherical-harmonics-light
- A = writeTexture = ACES display RGBA (`aces(litColor)`), alpha = 0.6·src.a + specular·0.45 + |SH|·0.25. Nothing reads A.
- Depth out = depth in (pass-through). Depth 0 = near.
- HEAD at defaults is STATIC: frame N vs N-1 = 0.0 % (the only animation is a ±10 % SH coefficient wobble with a 31 s
  period). The pointer acts only while PRESSED: it bends the normal toward the pointer inside a ~0.045 uv Gaussian.

### pixel-sort-radial
- A = writeTexture = ACES display RGBA; alpha = source alpha + stretch/bloom/seam/spoke/pile terms inside the active zone.
  Nothing reads A. Depth pass-through.
- HEAD animates at defaults: frame N vs N-1 16.7 % px >4/255 (breathing radius `radius·(1+0.15 sin(t(1.5+bass)))`,
  radial runners, per-frame jitter hash).

## Idea cards (§2)

### spec-spherical-harmonics-light — REVISED: Idea 4 "SH probe hysteresis" (C read)
Revision (before any commit): the first card below ("viscoelastic dent recovery") was implemented and measured 0.0 %:
HEAD's press bend is itself inert (pressed vs not pressed = 0.0 % px; inside the 0.045 uv Gaussian the bent normal
`normalize(toMouse·2, 1)` is within ~0.1 of flat). It was replaced by:
- Subject: SH lighting of a relief from an environment fitted to the local image (a light probe per texel).
- Native temporal behaviour: real-time SH / irradiance probes update with hysteresis; when the environment gets darker the
  probe releases the old light over a moment.
- Mechanism: A.rgb holds the SH irradiance (linear lighting STATE, never the photo), clamped 0..4; held =
  max(now, prev·exp(-dt/0.35 s)), band (-227,-226] + clock validity. Brighter light is taken at once → a still photo is
  bit-identical to HEAD. Lighting multiplies the LIVE base colour, so nothing of the old photo is reused.
- Packing note: the held quantity enters before ACES, but it is bounded lighting state (max form, clamp 4), not HDR colour.

### (superseded) spec-spherical-harmonics-light — Idea 4 "viscoelastic dent recovery"
- Subject: a lit relief surface whose normals come from depth. A press dents it (HEAD's mouse normal bend).
- Native temporal behaviour: a real soft surface does not snap flat on release; it creeps back (viscoelastic recovery).
- Mechanism: A.r holds the dent strength as STATE: `held = max(dentNow, prevHeld · exp(-dt/0.35 s))`, valid only if C.a is in
  band (-227,-226] and 0 < dt ≤ 0.5 s (clock in A.a). The normal bend uses `held` instead of the live press term. The lighting is
  recomputed from the current photo every frame → no colour reuse, nothing can smear.
- Visible: a pressed drag leaves a trail of relaxing dents; on release the dent fades out over ~0.35 s instead of vanishing.
- §12.1: not a blur, not a mix of colour; a state quantity with real-time decay; bounded (max of ≤1 values, decay < 1).
- Zero-C: held = live press (no fade-in). Foreign C: band test rejects it.
- Other idea: none. Considered depth-curvature cavity AO; `step-ao` and `sdf-curvature` are SATURATED in the idea ledger,
  so it is dropped. The C read is the one new idea.

### pixel-sort-radial — Idea 5 "sorted-run relaxation" (C read)
- Subject: radial pixel sorting around the pointer; the sort pressure is HEAD's `influence` field (breathing disc).
- Native temporal behaviour: a sorted run that loses pressure does not snap back to the photo; the smeared run relaxes
  (like a smeared paint/pixel streak settling).
- Mechanism: A.r holds the sort pressure as STATE: `held = max(influence, prevHeld · exp(-dt/0.3 s))` (τ raised from 0.2 s, which read 0 %) (same band/clock
  validity, band (-228,-227]). `held` replaces `influence` in the stretch, twist, active-zone and gutter terms. The stretched
  colour is re-sampled from the CURRENT photo, so no colour is reused.
- Visible at defaults: the breathing rim shrinks every ~4 s, and the runs it leaves relax rather than cut off; a moving pointer
  leaves a relaxing wake of sorted runs.
- Other idea: none (HEAD already has four ideas).

## Formula admission
`npm run -s upgrades:idea-usage`: no SATURATED family used (no fresnel/spring/ripple-front additions; the C reads are
real-time exponential holds of native state).
