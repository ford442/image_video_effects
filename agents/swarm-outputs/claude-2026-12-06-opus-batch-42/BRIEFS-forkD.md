# BRIEFS — fork D (supernova-core, gen-alien-flora-ecosystem) — written before WGSL

## supernova-core
FRAME GRAPH (HEAD d982e0ef): single pass, no nextShader/multipass. A = writeTexture = premultiplied, gamma-encoded
(pow 1/2.2 inside the shader) ACES display RGBA; alpha = luma key / depth / Beer-Lambert ejecta coverage. C never read.
Depth = ejecta density + temperature. No state texels.
HEAD render (384², t=4, defaults): blast rings, RT web, pearl ring, faint rays; meanL 0.239, meanA 0.346, no NaN.
§3b checklist: (2) STROBE — spectrum-ray shimmer `hash21(vec2(rf, time))` re-rolls every frame (continuous time
into a hash = white noise per frame) → RESCUE: smooth value-noise in time (~3 Hz). (9) in-shader pow(1/2.2) is a
second gamma encode on top of the present blit — OPEN CALL, not changed (fixing it darkens the whole picture).
Pointer y already flipped correctly; time is periodic (25 s epoch).
IDENTITY: Sedov blast remnant with nickel core, shells, RT fingers, pulsar, pearls, bullets.
KEEP VERBATIM: all 7 header ideas, sliders, packing, alpha recipe.
ADD:
 1. Shock-heated afterglow (THE READ): gas a shock front / pulsar beam / flare has just lit keeps glowing and cools
    redward for a fraction of a second: out = max(cur, C · k_rgb), k = (0.93, 0.88, 0.80) per frame (blue fades first
    = blackbody cooling). Exact textureLoad(dataTextureC). Display space, premultiplied: rgb and alpha decayed together,
    so no tone-map compounding. Static parts: C≈cur → no change; zero C → max(cur,0)=cur. Gain < 1, bounded.
    Gated by `epoch` so the re-detonation reset still clears. Why native: the remnant's emission IS cooling
    after-shock radiation; the pulsar sweep leaves a synchrotron wake.
 2. Pulsar wind nebula: Crab-like equatorial torus (tilted ellipse) around the core with wisps that travel outward
    along it, plus a short polar jet along the spin axis, synchrotron blue-violet; bass brightens wisps. Why native:
    the file already has the pulsar (idea 5) but nothing it inflates.
RESCUES: ray shimmer per-frame re-roll.
FORBID: generic cursor spring, ripple rings, IQ palette, full-frame blur.
A PACKING: premultiplied gamma-encoded ACES display RGBA (C now read as display colour for the afterglow).

## gen-alien-flora-ecosystem
FRAME GRAPH: single pass, no chain. A = pre-ACES HDR colour + coverage alpha (0.85–1); writeTexture = ACES(A rgb).
C never read. Depth = t/100. No state texels.
HEAD render: column of capped mushrooms, gills, foxfire spokes, primordia; meanL 0.154, no NaN. Camera dollies
+z at 1 unit/s with slow yaw.
§3b checklist: nothing new found (2026-11-30 pass fixed flip, cap overshoot, cell slicing). Sway `time*swaySpeed`
is slider×absolute time (phase jump when Sway moves) — pre-existing, noted, not changed (it is a saved-param role).
IDENTITY: raymarched alien mushroom grove with luminous gills.
KEEP VERBATIM: all header ideas, cells, ecosystem state, sliders, packing.
ADD:
 1. Luminous spore fall (ballistospory): glowing basidiospores drop from under every cap and drift down through the
    air, swaying with the stem; sampled at 3 ray slices before the hit, only inside the cap shadow column of the
    cell; foxfire hue × Glow; treble (pollination already) thickens the fall.
 2. Luciferin afterglow (THE READ): fungal bioluminescence decays slowly, so moving glowing parts (falling spores,
    swaying lit gills, the dollying camera's foxfire) leave a short decaying luminous wake: out = max(cur,
    C·k) applied only to the foxfire-hued excess (prev green-dominant, prev − cur > 0), k = 0.86/frame. C is HDR
    pre-ACES (A packing), so mixing in HDR is consistent. Zero C → no-op. Bounded.
FORBID: full-frame smear, cursor overlay, palette swap.
A PACKING: pre-ACES HDR display RGBA in A (unchanged); ACES on writeTexture.
