# BRIEFS — fork f4 (opus/cload-sweep-1)

## gen-astral-plasma-accretion-forge
FRAME GRAPH: single pass. A = ACES display RGBA (alpha = max(plasma coverage, horizon, display luma)), identical to writeTexture.
HEAD never reads C (an older revision used C as an audio proxy; replaced by plasmaBuffer in batch-58 — not restored, it was not
a temporal idea). Depth = 1 - t/10 (near = 1, HEAD convention, kept). No nextShader / multipass (grep shader_definitions +
multipassRegistry: only its own JSON). Camera always aims at the hole at the origin → hole projects at screen centre; disk
rotates (time·spin + Keplerian shear), camera auto-orbits at 0.1 rad/s when not dragging.
HEAD render (256², 40 fr, t=4, defaults): orange sheared disk, black shadow + photon ring, meanL 0.061, nan 0. T0=600 + loud audio:
meanL 0.199, pole flares lit, no NaN.
IDENTITY: blackbody accretion disk with dust lanes, lensed far side, black shadow and photon ring.
KEEP VERBATIM: all 9 header ideas, the geodesic march, params roles (Core Density / Accretion Spin / Flux Intensity / Core Temp),
A packing.
ADD:
 10. Orbital cooling tails (THE READ) — gas that was heated at a knot (Rossby eyes, plunge streams, the hot spot below) keeps
     radiating as it orbits on and cools. Read C where that gas was one frame ago: the screen point rotated BACK about the
     projected hole centre by a Keplerian angle δ ∝ r⁻¹·⁵ (r measured in the de-projected disk ellipse), exact textureLoad at the
     clamped advected coord. held = C.rgb · (0.90, 0.74, 0.55) (cooling → redder), gated to hot history (C luma 0.12..0.35) and
     away from the shadow; out = max(now, held). Display space (C = ACES display). Gain < 1 → bounded; zero C → no-op; foreign C
     decays ≥ 10 %/frame and drops below the gate within a few frames. Static frame: max(x, 0.9x) = x → no smear.
 11. ISCO hot-spot (QPO flare) — a compact hot spot orbiting at the inner edge of the stable disk (r ≈ 1.1, inside the existing
     plunging-region window) with Keplerian angular speed; evaluated at the bent ray's midplane crossing like Idea 9, so it is
     lensed (and gets a secondary image over the shadow) for free. Brightness breathes on a slow quasi-period (≈ 7 s, not a strobe);
     bass lifts it. Its orbit is what Idea 10's tail traces.
FORBID: generic full-frame trails, IQ palette, ripple rings, springs.
§12.1: (1) subject = accreting black hole: tails = synchrotron/thermal cooling of orbiting heated gas; hot spot = observed
Sgr A* / QPO flares. (2) mechanism already present: Keplerian Ω used by Ideas 2, 7; midplane crossing used by Idea 9.
(3) one new layer each. (6) cost: one textureLoad + a few ALU per pixel; hot spot = a few ALU per midplane crossing.
Formula admission: §12.9 I "per-channel lag" flavour (cooling tint), domain-native; no saturated row.
A PACKING: ACES display RGBA (unchanged; C now read as display colour).
RESCUES: none found.

## gen-stellar-plasma-ouroboros
FRAME GRAPH: single pass. A = ACES display RGBA (alpha = shell/glow/corona coverage, 0.85 void), identical to writeTexture.
HEAD never reads C. Depth = 1 - hitT/50 on surface hits, else 0 (near = 1, HEAD convention). No chain (grep: only own JSON).
Static camera; the coil sways via pathDistort(time) and the bolus travels +z.
HEAD render (256², 40 fr, t=4, defaults 10,2,0.5,1): amber glass-scale coil curling into the frame over a blue corona, meanL 0.358,
meanA 0.938, nan 0. T0=600 + loud: meanL 0.511, no NaN.
IDENTITY: serpent coil of hinged amber glass hex plates with a plasma river and travelling peristaltic bolus.
KEEP VERBATIM: all 8 header ideas, march, OkLab/blackbody palette, params roles, A packing.
ADD:
  9. Annealing-glass afterglow (THE READ) — glass heated by the passing bolus stays hot and cools red last: per-channel lag on
     the glass only. held = C.rgb · (0.93, 0.80, 0.62) (red decays slowest), exact textureLoad at the same pixel (static camera),
     applied only on surface hits and only to warm (amber-dominant, C.r − C.b > 0) history; out = max(now, held). Display space.
     Bounded (< 1 gain), zero C → no-op, static frame unchanged (max(x, kx) = x), foreign C decays and is gated by warmth.
 10. Coronal loops over the bolus — magnetic loops arch out of the seam between two neighbouring rings, in the (radius, z) plane
     of each plate sector, and light up while the bolus passes (like prominences threading the scales). Accumulated in the
     existing march as a thin emissive tube glow around a half-circle spanning one ring cell; treble thins/brightens them.
FORBID: generic trails over the void, ripple rings, springs, new palettes.
§12.1: (1) subject = plasma serpent with glass scales: annealing glass glows dull red as it cools; flux loops are what plasma
threading a magnetised body does. (2) bolus phase and ring cell (ringCount/10) already exist. (6) one textureLoad; loop glow is
a few ALU per march step.
Formula admission: per-channel lag (§12.9 I), domain-native; no saturated row.
A PACKING: ACES display RGBA (unchanged; C now read as display colour).
RESCUES: none. Open call (left): `time = config.x · Time Warp · 0.2` is time × slider (phase jump on slider change).
