# opus/batch-39 — Idea Cards (written before WGSL, one per fork)

SHADER: analog-film-degrade
IDENTITY (one sentence): an aged projected print — density grain, gate-weave hairlines, dust, halation, sepia fade, C print-through and vignette.
KEEP VERBATIM: per-channel density grain, weave + hairline + dust, halation taps, sepia/fade mix, 10%·Fade C print-through, smoothstep vignette, the four params and roles, ACES display A.
ADD (2 native ideas):
  1. Stalled-gate burn-through (pointer, held) — holding the press stalls the film in the gate: from the press point (newest click's uv, age from its startTime) a lamp-heat burn grows as sqrt(age): emulsion melt warps the picture radially outward ahead of the front, a blistered amber/char ring of bubble cells, then a white-hot hole that shows the lamp. Release => projector runs on, burn gone (C print-through leaves a brief ghost). Belongs: the classic projector failure of exactly this effect's medium.
  2. Lamp flicker — per-projected-frame (24 Hz) exposure flutter plus a breathing vignette radius, amplitude riding Fade Amount (an aged print in an old projector). Belongs: projection, not a generic glitch.
FORBID on this file: ripple shockwave rings, springs, VHS tracking, palettes.
A PACKING: ACES display RGBA (unchanged).

SHADER: green-tracer
IDENTITY (one sentence): green phosphor world — the picture tinted green with persistent edge-weighted motion trails held in A, strike colour, bloom and grain.
KEEP VERBATIM: trail fade / motion threshold / edge gate formulas, strike colour, 4-tap bloom, grain, ACES on display, A packing (trail RGB untonemapped, A.a coverage), all four params.
HEAD bug: JSON features claim `mouse-driven` but the WGSL never reads the pointer (only a comment mentions zoom_config).
ADD (native ideas):
  1. Light pen — while the pointer is held the beam writes into the phosphor at the cursor: the picture under a small aspect-correct spot is deposited into the stored trail (with a green-biased excitation and the fresh-strike colour), so drags leave glowing strokes that then decay through the existing persistence.
  2. Storage-mode clicks — a click (u.ripples) switches a disc around it into storage-scope mode for a few seconds: fade there goes to ~0.9995 so traces freeze in place, then the disc relaxes back to normal persistence as the click ages (variable-persistence storage CRT).
FORBID on this file: springs, ripple shockwave rings, palettes, extraBuffer state.
A PACKING: trail RGB (not tonemapped) in A.rgb, A.a coverage — unchanged.

SHADER: hyperbolic-dreamweaver
IDENTITY (one sentence): the image folded into an angular-tiled Poincaré disk that drifts by a hyperbolic translation, with curved-space chroma, geodesic ring glow, a warp/weft weave and seam threads.
KEEP VERBATIM: tile_count / curvature / aberration / glow_intensity roles, the time-driven hyperbolicTranslate drift and rotation, angular wrap tiling, chroma split, geoRing, weave, seam threads, ACES display A.
ADD (2 native ideas):
  1. Pointer Möbius drag — the pointer picks the disk point a; every pixel first goes through the disk automorphism z → (z − a)/(1 − āz), so the pointer's point becomes the centre: tiles, rings and spokes re-centre on it and crowd hyperbolically toward the rim. Pointer at the canvas centre (the default) gives a = 0, the identity, so the default picture is HEAD. The JSON already claimed "Mouse centers the dream" but HEAD never read the pointer.
  2. Geodesic ripple fronts — each click is a wavefront at constant hyperbolic speed: the ring sits at hyperbolic distance age·v from the click point, so it is an off-centre Euclidean circle that slows and thins toward the rim and never reaches it. The front buckles the weave (offsets the weft phase) and lights a thin band. The JSON already claimed "ripples perturb the fabric".
FORBID on this file: springs, Euclidean click rings, IQ palette, new fractal.
A PACKING: ACES display RGBA (unchanged).

SHADER: rd-on-video-pass2
IDENTITY (one sentence): four-stop Turing palette over pass 1's V field, with isochrone threads and a cool substrate core.
KEEP VERBATIM: palette(), Pattern Gamma / Edge Gain / Seed Gain / Hue Shift roles, isochrones, substrate core, B packing (palette rgb, pattern), reads C (pass-1 chemistry), never writes A.
ADD (2 native ideas):
  1. Counter-stain objective (pointer) — while the pointer is held (the same press that makes pass 1 inoculate), a circular objective field around it re-stains the slide with a second, differential stain: U depletion (1-U) in safranin red over a crystal-violet V ground, framed by a dark field-stop ring. It is a microscope slide, and a counter-stain is how a slide shows a second species.
  2. Young-growth tint from the activity channel — pass 1 writes reaction activity in C.a and HEAD used it only for alpha; where V is still changing the colour lifts toward a pale, desaturated "fresh colony" tone, so growth fronts read apart from settled spots.
FORBID on this file: springs, click ripples, IQ palettes, writing A, new B packing.
A PACKING: does not write A. B = pre-ACES palette rgb + pattern (unchanged).

SHADER: rd-on-video-pass3
IDENTITY (one sentence): the reaction field (pass-1 chemistry from C) composited over the video through a luma gate, with dye take-up and a gate meniscus.
KEEP VERBATIM: luma gate / mask softness / glow / blend roles, activity-driven simMask, dye take-up, gate meniscus, reads C as (U, V, luma, activity), never writes A.
ADD (2 native ideas):
  1. Microscope objective (pointer) — while held (pass 1 inoculates there at the same time), a circular objective around the pointer bypasses the luma gate and shows the V pattern itself rather than only its activity, with a dark field-stop ring at its edge; you watch the inoculation grow under the lens.
  2. Agar sheen — the V field's forward-difference gradient (2 extra exact loads) is lit as a gel surface: a small specular glint on the pattern's slopes, only where the composite already shows chemistry (blend) or under the objective. The chemistry lives in a dish; pass 1 already treats V as relief in its depth.
FORBID on this file: springs, ripple shockwaves, palettes from other families, writing A.
A PACKING: does not write A (display ACES RGBA on writeTexture only).

SHADER: spectrogram-displace-pass1
IDENTITY (one sentence): a scrolling log-frequency waterfall field (synth harmonic stack + live FFT ink, Hann sidelobes, peak-hold) written to A for pass 2 to displace the photo with.
KEEP VERBATIM: synth generator, 4 colour schemes, Hann shoulder, FFT ink (extraBuffer[5..132] read-only), peak-hold from exact C.a, cursor band highlight (±30 % of cursor frequency), click blob boost; A packing (spectroColor.rgb, magnitude); writeTexture passthrough; all four params.
ADD (native ideas):
  1. Zoom-FFT lens on press — holding the pointer warps the analysis frequency axis around the cursor row (monotonic Gaussian fisheye, ~4x at the centre), the way an analyser's zoom-FFT spends its bins on the band you point at. Pass 2 recomputes the same warp from u.zoom_config so its bin ticks agree.
  2. Harmonic cursor comb — the cursor already marks a fundamental f0; rows at 2f0..6f0 get thin harmonic-marker lines (1/k weighted), like an analyser's harmonic cursors. Press-only (coordinator: hover-faint version changed the released default). The synth is a harmonic stack, so the comb lands on real partials.
  3. Click = broadband impulse column — a click is an impulse, and an impulse is a vertical line across all frequencies in a spectrogram. Each live ripple adds a column that rides the waterfall scroll (x = click x − age·scroll speed), strongest near the click row, fading over the existing 3 s window. The HEAD blob boost is kept.
FORBID on this file: springs, circular ripple shockwaves, IQ palettes, writing display RGBA into A, writing extraBuffer.
A PACKING: raw (spectroColor.rgb, magnitude) — unchanged.

SHADER: spectrogram-displace-pass2
IDENTITY (one sentence): the photo torn by pass 1's spectrogram field (R−B horizontal push, G vertical push, wave), spectrogram ink blended in, ACES display.
KEEP VERBATIM: displacement formulas, spectral shear, raster bin ticks, low/high freq tint, vignette, ACES, alpha formula; does NOT write A (pass 1's field must survive); all four params.
ADD (native ideas):
  1. Band solo on press — holding the pointer solos the analysed band under the cursor: displacement, wave and ink outside a Gaussian band around the cursor's (warped) analysis row fall to 15 %, so only the selected frequency band tears the photo. Idle (not held) is HEAD.
  2. Zoom-aware bin ticks — the raster bin ticks are laid on the same warped analysis axis pass 1 uses (same function, same u.zoom_config), so while held the ticks spread apart over the magnified band and pack together outside it: the zoom is legible in the picture.
FORBID on this file: writing dataTextureA, springs, ripple rings, palettes not from pass 1.
A PACKING: does not write A; C is pass 1's field; display ACES on writeTexture.

SHADER: tone-histogram-apply
IDENTITY (one sentence): pass-2 auto-grade from the frame's own in-pass luma histogram — auto-exposure to Target Luma, clip-limited CDF equalisation, percentile levels, luma-held saturation / hue.
KEEP VERBATIM: 32x32 stratified in-pass histogram, CLAHE clip CDF, p05/p95 reduction, extended-Reinhard white point, softEnds, luma-hold, Dynamic Hue Mode, params and roles, raw stats A packing.
ADD (2 native ideas):
  1. Tap-and-hold spot metering — while the pointer is pressed, each histogram sample is counted with an integer weight 1..16 by a Gaussian around the cursor (aspect-correct), so exposure, white point, contrast span and the CDF all meter the region under the finger (camera tap-to-meter). Released => all weights 1 => HEAD histogram exactly. Totals come from a workgroup atomic instead of the 1024 constant.
  2. Grey-world auto white balance from the same samples — the sample loop accumulates (weighted) R,G,B in fixed point; per-channel gains toward the grey mean, clamped 0.8..1.25, applied at 65% only while spot-metering (coordinator: was 25% released; made press-only so the released grade stays HEAD) (tap-to-white-balance on whatever is under the cursor). Belongs: this pass is the auto-exposure/auto-grade stage; AWB is the other half of camera auto.
FORBID on this file: ACES (A is a raw stats field), springs/ripples, overlay rings, writing display colour into A.
A PACKING: raw stats field (exposure/3.5, meanLuma, peakBinNorm, saturation) — unchanged, never ACES.

SHADER: tone-histogram
IDENTITY (one sentence): single-pass local adaptive histogram stretch with a film toe/shoulder curve, split-tone, density grain and depth haze removal, metered from the cursor.
KEEP VERBATIM: 3x3 localStats + adaptGain stretch, Wallis coarse mean, filmCurve (H&D knee), per-channel dye shoulder, split tone, density grain, Koschmieder haze inversion, hover spot-meter bias on stretchRef, the four params and their roles.
ADD (2 native ideas):
  1. Zone-V dodge/burn under the held meter — HEAD's press was a flat x1.4 brighten disc. A darkroom printer dodges a dark region and burns a bright one: the press now moves exposure in STOPS toward middle grey (exp2(clamp(log2(0.45/meterLuma), -1.25, 1.25))), with a feathered card edge that is range-weighted against the metered tone so the correction does not spill across a real edge. Belongs: the effect already meters at the cursor; this acts on what it metered.
  2. Soft-clipped stretch — the adaptive gain (up to x2.5) slammed stretched luma into a hard clamp(0,1), giving flat posterised highlight/shadow plates. Replace with a value- and slope-continuous soft knee on both ends (identity on 0.08..0.92). Belongs: it is the stretch itself, done without clipping.
FORBID on this file: springs, click ripples, palettes, a second meter UI ring.
A PACKING: ACES display RGBA (unchanged).

SHADER: vortex-pass1
IDENTITY (one sentence): four drifting Lamb-Oseen/Biot-Savart vortices (two orbiting, one pairing jet) written as a raw velocity/vorticity field for pass 2.
KEEP VERBATIM: the four Vortex structs and their orbits, calculateVelocity / calculateVorticity / vorticityConfinement, pairing jet, FBM turbulence, the 0.42 viscous memory gate (C.a > 1.5), photo passthrough on writeTexture, the four params and their roles.
ADD (2–4 native ideas):
  1. Pointer-held fifth core — while the pointer is held a Lamb-Oseen core sits at the cursor; its circulation is set OPPOSITE to the background vorticity measured at the cursor, so it forms a counter-rotating dipole with the nearest core (the same physics as the existing pairing jet). Bass thickens its circulation. Only in the held state, so idle = HEAD.
  2. Cursor-core pairing jet — the cursor core and the strongest-opposite existing core get the same mutual-induction jet the 0/1 pair already has, so the dipole visibly swims rather than just spins.
  3. Self-advected viscous memory — HEAD's memory read last frame's velocity at the SAME pixel (Eulerian smear). It now back-traces along this frame's velocity (semi-Lagrangian exact textureLoad) so remembered flow — including the cursor core after release — drifts downstream with the field.
FORBID on this file: spring cursor, click ripple shockwaves, palettes (this pass writes no colour), extraBuffer state.
A PACKING: raw (vx, vy, vorticity, velMag+2) — unchanged.

SHADER: vortex-pass2
IDENTITY (one sentence): renders pass 1's vortex field as a chromatic velocity-blur warp of the photo with an iridescent curl tint, a dark Rankine eye and braided eyewall.
KEEP VERBATIM: simGate on C.a > 1.5 and the photo-as-flow fallback, upstream warp centre, RGB velocity blur loop, curl hue tint, Rankine eye + eyewall braids, pressure grading, ACES, no A write, the four params.
ADD (2–4 native ideas):
  1. Dye-injection needle at the held pointer — a streakline: each pixel near the cursor back-traces 4 steps through the C velocity field; if its path passes the needle tip it carries dye (tinted by the local curl hue), so the pointer releases a ribbon that bends around the cores. Gated on mouse held and a reach radius (idle = HEAD, far workgroups skip the trace).
  2. Cyclonic / anticyclonic hue split — HEAD's tint used |curl|, so the counter-rotating cores (rotationDir ±1, and the pointer core from pass 1) were indistinguishable. Curl sign now offsets the hue warm vs cool, so each pair reads as a dipole.
FORBID on this file: writing A (pass 1 owns it), spring cursor, ripple rings, new palette families.
A PACKING: pass 1 owns raw (vx, vy, vorticity, velMag+2); this pass does not write A.

