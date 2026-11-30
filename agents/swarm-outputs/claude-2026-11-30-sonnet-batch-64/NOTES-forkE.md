# NOTES — fork E (liquid_crystal_birefringence, gen-topological-phase-weave)

All numbers are SwiftShader, 384x224, 40 frames, JSON defaults, audio 0.3/0.2/0.1, pointer centre and up unless stated.
"Changed" = pixels differing by > 6/255 in any channel. No real-GPU or in-app visual QA. Scratch: `<S>/e/`.
Saved `params` and `x-meta` unchanged; no new bindings, state or ids. Nothing committed.

## liquid_crystal_birefringence

Kept: slider roles; `rotatePolarization` Mueller form; 650/530/460 nm retardation; Newton hue mix; Malus analyser;
isogyres and melatope rings; e-ray walk-off; asymmetric Frederiks lag through C; click voltage fronts; vignette; depth.
A packing: ACES display RGBA x vignette (unchanged); C is now decoded to linear (vignette divide, exact ACES inverse).

New ideas (`// ── Idea n` comments):
- 5 Williams electroconvection rolls — onset on the file's `effectiveVoltage`, pitch follows Cell Thickness, rolls lens the
  photo and leave focal lines; far above onset they break into milky dynamic scattering. Moves 5.8 % at defaults (around
  the pointer, meanAbs 0.8); spreads over the frame from Voltage ~0.3 and under clicks.
- 6 Grandjean-Cano disclinations — twist terraces toward half-turns; thin dark line with a bright flank where the zone
  jumps. Follows a slow twist (no audio-rate wobble or click fronts). Moves 66.6 % (meanAbs 9.0).

Rescues (HEAD proof):
- R1 ACES history fed back as linear: silent static frame meanL 0.356 / 0.545 / 0.546 at 3 / 40 / 200 frames (1 frame
  0.199 -> 200 frames 0.548 at another setting): grey wash with posterised magenta/yellow blobs. NEW 40 = 200 frames (0.331).
- R2 pointer spring in extraBuffer[133..134] is zeroed each frame and written by pixel (0,0) while others read it: with
  history removed HEAD shows hard 16x16 tiles. Now reads the live pointer.
- R3 fringes read plasmaBuffer[1..8] (never written). Now 8 bands of FFT slots 6..85. FFT 0 -> 0.7: HEAD 5.1 % (race
  noise), NEW 51.7 % with visible rings.
- R4 two seams left of the pointer (half-angle director and held analyser lerped across the atan2 cut). Doubled-angle blend;
  blend of the two transmissions.
- R5 negative linear colour into ACES (~122 px at defaults, frame 3) -> clamped. R6 alpha up to 1.21 -> clamped.
  R7 `pow(negative, 2.0)` in the isogyre -> product.

Default look: LOUD change. HEAD vs NEW 100 % changed, meanAbs 49.9, meanL 0.539 -> 0.351 (mostly R1: the photo is visible
again, as in the pre-wash revision fe7193f5^, meanL 0.22). The engine's gamma 1/2.2 present makes both brighter in app.
Sliders (min vs max): thickness 100 %, twist 82 %, birefringence 100 %, voltage 99.9 %. NaN 0 (defaults, t=600, high
voltage + bass, twist 0/1, held, corner held, click ripple).
Timing (SRC=img, 256, 160 cycles, 2 runs): min 1.10/1.10 (HEAD-copy control 0.86/0.87), p25 1.21/1.18 (0.93/1.00),
paired-median 1.22/1.21 (0.94/0.98). About 1.2x.
Not changed: `length(schlierenTexture())` is always 1, so the "schlieren overlay" is a constant blue lift.
JSON: description appended; dropped the now-false `spring-damper-pointer` feature.

## gen-topological-phase-weave

Kept: 8-defect orbit layout and charges; Frank anisotropy; LIC kernel; order-parameter coherence; glyphs; splay/bend tint;
iridescent map; slider roles. A packing: ACES display RGBA (unchanged); C decoded to linear before the trail mix.

New ideas:
- 6 Kibble-Zurek pairs — two +-1/2 pairs on 11 s cycles: born together, separate, close as sqrt(t_a - t), annihilate with
  a flash ring. Moves 77.7 % (t=4) / 84.9 % (t=17). Frame-to-frame change across birth and death (20.1-22.5/255) is close to
  an ordinary frame pair (19.5): no visible pop.
- 7 isotropic-nematic coexistence — REVISED after coordinator review (v1: noise-threshold blobs, flat fill, broad halo,
  merged over the centre; rejected). Now one small droplet per cell of a warped drifting lattice, periphery only, each
  nucleating, growing and shrinking on R ~ sqrt(t_end - t) over 9-16 s; the weave inside is lensed and fades to extinction;
  hair-thin meniscus; tangential anchoring; bass and the held field shrink them. Coverage at defaults 5.2-10.2 % over
  t=4..600 (mean ~7.4 %), central half-frame <= 1.1 %. Moves 13.5 % (t=4) / 16.2 % (t=17). Checked 4x crops at t=4/17/60
  and held+loud (mostly re-ordered away there) and a six-frame life strip of one droplet.

Rescues (HEAD proof):
- R1 `mix(perturbAngle, atan2(...), w)`: hard rectangular seams round the pointer at defaults (3x crop). Doubled-angle blend.
- R2 straight edge at the nearest-defect bisector (glyph/glow tint switch): both fade out there.
- R3 held pointer at (0.15, 0.20) made its defect at (0.15, 0.80) on screen (generative present is y-up). Now 1 - mouse.y.
- R4 mids x absolute time: mids 0.20 -> 0.23 changed HEAD 82.7 % / meanAbs 21 at t=4 and 87.3 % / 62 at t=600; NEW 15.9 and
  13.0 (no growth with run time). mids is now a bounded phase offset; audio 0 matches HEAD's orbit.
- R5 negative blue before ACES -> clamp; trail mixed ACES display colour into linear light -> decoded (meanL 0.328 -> 0.314,
  measured before the droplet revision).

SwiftShader quirk (verified with a probe): `atan2(-0.0, positive)` returns pi. A zero-weight nematic blend hits it and
tears the whole frame; `nematicBlend` early-outs and `pairTerm` biases the numerator. Real GPUs not checked.

Default look: HEAD vs NEW 89.8 % (t=4) / 92.1 % (t=17), meanAbs 48 / 60 (fine speckle, so small shifts flip pixels),
meanL 0.345 -> 0.316 / 0.352 -> 0.319 (droplets ~0.013-0.015, trail decode ~0.014). Same character.
Sliders (min vs max): density 89 %, mobility 89 %, perturbation 93 %, saturation 83 %. NaN 0 incl. all-max, all-min,
held, corner pointer, t=600. mids .20 -> .23: 16.0 (t=4) / 13.7 (t=600).
Noted, not changed: treble scales the LIC noise frequency, so treble changes re-seed the speckle.
Timing of the revised version (256, 100 cycles, 4 runs, box load 6-10): paired-median 1.23/1.21/1.27/1.26 (HEAD-copy
control 0.97/0.99/1.07/0.99), p25 1.34/1.24/1.23/1.25 (control 1.01/0.97/1.02/1.02), min 1.43/1.13/1.18/1.17.
About 1.25x; the same as the blob version.
JSON: description appended only.

Gates (both files, final): precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. They regenerated
`reports/*`; left for the coordinator.
