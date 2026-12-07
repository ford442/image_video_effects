# BRIEFS — chunk 10, fork f5 (kaleido-scope, cursor-aura)

## kaleido-scope (band (-173,-172], tag -172.5)
**Frame graph.** Single pass. A = ACES display RGBA (copy of writeTexture), read by nothing (C never read at HEAD).
Alpha = semantic (boundary/depth/vertex/crease/src mix, 0.1..0.95). Depth = source depth + seam/vertex/crease lift.
Not in multipassRegistry, no nextShader into/out of it (`grep` clean at 51cabea).

**Idea Card 5 — mirror-edge glint wake (C read).** The silvered seams and the HDR vertex sparkles sweep as the tube turns
and the symmetry morphs. Real glints off a turning mirror leave a brief retinal streak. Hold the seam/vertex glint
(soft, wider profile than the drawn seam so a 10 fps step does not comb) in A.r, decay in real time (τ 0.15 s),
validity = tag in band + dt ≤ 0.5 s (clock in A.g). Draw only the deficit (held − now) after ACES as warm white, gain ≤ 0.35.
Static frame: glint = held → 0. Zero C: invalid → held = now → 0 (no fade-in).
**Idea Card 6 — dust specks in the object cell.** Real kaleidoscopes replicate every speck in the object cell. A sparse
hashed speck field evaluated in SOURCE space (at the sample UV, so it tumbles with the cell and is mirrored into every
wedge) darkens the picture slightly. Cheap (one hash per pixel).
**§12.1.** Subject = mirror tube + object cell: both ideas belong to the instrument. No new params.
**Formula admission.** Afterglow/persistence (hold-max with real-time decay) is the sweep's standard read, domain-native here
(glint streak). Hash speck field: not saturated, domain-native.

## cursor-aura (band (-174,-173], tag -173.5)
**Frame graph.** Single pass. A = ACES display RGBA copy, read by nothing. Alpha = semantic (glow alpha, clamped).
Depth = passthrough source depth. No chain, not in registry.

**Idea Card 3 — aura wake (C read).** When the pointer moves, the glowing disc leaves a fading comet of its own hue
behind it, like an ionised trail. Hold the aura coverage × intensity (mask·glowStrength, bounded) in A.r, τ 0.25 s,
real-time, same validity scheme. Draw only the deficit after ACES in glowColor, gain ≤ 0.4. Still pointer → 0.
**Idea Card 4 — outer halo ring.** A faint secondary ring at ~1.7× the aura radius in a hue a little off the glow,
like the outer halo of a glow in haze. Thin, gentle (≤ 0.12 × intensity).
**§12.1.** Subject = pointer glow; both ideas are properties of the glow. No new params.
**Formula admission.** Same hold-max persistence (domain-native trail); thin analytic ring: not saturated.
