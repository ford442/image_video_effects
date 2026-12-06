# NOTES — grok/batch-68 (2026-12-06)

SwiftShader only (`scripts/shader-minirender.mjs`, `SRC=img`). Not a real-GPU check. Proof size 112 (astral 96). Slider sweep at 96. `nan=0` on every render, including `T0=600` for the five shaders that use absolute time.

No §12.2 row was added except dot gain on `cmyk-halftone-explosion` (halftone-screens, 13 files). Saturated rows (Cauchy, Beer–Lambert, Fresnel, orbit trap, step-count AO, domain twist, thin-film, inverse-square) were not used. Fold-count and domain twist stay on `hyb-kaleidoscope-pulse` because they were already in that header.

## Per shader

### astral-kaleidoscope-julia
Kept: integer mirrors, spiral, seam gap and bevel, Schlick photo reflection, step colour, click-to-orbit. A is raw colour; ACES is only on `writeTexture`.
Rescue: `log(r+0.1)` is negative over the frame, so the old radius pulse threw every ray off the set (0 hits in a 32² probe). Radius now breathes by ±12%. Zoom stays a constant, but 2.75 from z=−2.5 was still a dot (~1% hits); camera is z=−1.15 and zoom is 1.2 (~45% hits in the probe). Pointer no longer drives morph speed, colour cycles, or detail (those were `zoom_config`, so dragging jumped `time * morphSpeed`); frozen at the centred un-clicked values. Rotation Speed no longer scales absolute time; default rate stays `time * 0.25`. `log` in the DE is floored.
Added: quaternion w-slice (`q.w = 0.12*sin(time*0.17)`); skim filament from the march's closest approach on a miss.
HEAD meanL 0.365 stdL 0.091 (a photo pinwheel, no bulb). Edit meanL 0.344 stdL 0.109 meanA 0.612 frameMs 83 (was 81). The default picture changes on purpose: the pinwheel was the miss. `T0=600` still a kaleidoscope fractal, nan 0, meanL 0.266. Sliders move 47–92% of pixels.

### particle-disperse
Kept: offset/velocity in A, exact C, wind, spring, damping, shared radius/opacity, Laplacian coupling, streaks, dust, coast, clump shadow.
Added: per-texel grain sorting (fines take more wind, coarse grains more spring); at the 0.5 travel cap the outward velocity is shed so grains skid along the ring.
HEAD meanL 0.434. Edit meanL 0.451 stdL 0.188 frameMs 56 (was 70). Still the blown cloud. Sliders 10–92%.

### cmyk-halftone-explosion
Kept: angles 15/75/0/45, prism per plate, black plate nearer registration, shock-stretched dots, ripples. Quiet frames stay round.
Rescue: `totalDisp * 2.5` pinned alpha at 1. Alpha is now ink coverage plus `1-exp(-dispersion)`. meanA 1.000 → 0.551. RGB path of that line is unchanged.
Added: Murray-Davies dot gain inside the existing `sqrt` radius; wet trap so M, Y, then K shrink where an earlier plate printed.
HEAD meanL 0.544 stdL 0.177. Edit meanL 0.585 stdL 0.110 frameMs 45 (was 56). Still a rosette.
Angle Offset: round dots on a square lattice are unchanged at 0°, 90°, and 180° (slider 0, 0.5, 1; max channel delta 1 level). At 45° (slider 0.25), coarse screen, 87% of pixels move. The binding is live. Density, spread, and prism move 87–92%.

### particle-dreams-hdr
Kept: five layers, ping-pong, flow noise, vortex, hollow eye, energy-conserving bloom, depth chroma, fog, click flash. A is raw HDR plus exposure. C is not read.
Rescue: bloom keyed on `max(channel-1, 0)`, which is 0 on an LDR photo, so Bloom Intensity only moved the frame by scaling layer zoom with absolute time. Knee is now 0.88, so the bright disc blooms and midtones do not. Layer zoom rate is frozen at the old default per layer (`0.30+0.20*depth`); the two bloom sliders add phase and still own the kernel. The old "edge glow" was `exp(-|grad|)` (bright on smooth depth). It now follows the gradient.
Added: sideways step per layer; a bright ring on the lip of the existing pupil.
HEAD meanL 0.475 stdL 0.170 frameMs 112. Edit meanL 0.605 stdL 0.098 meanA 0.493 frameMs 84. Brighter because the bloom the slider already asked for is no longer zero. The sine of echoed discs is still the picture. `T0=600` meanL 0.604, nan 0 (no rate runaway). Sliders 20–100%.

### chromatic-folds-gemini
Kept: three hue-gradient octaves, foldHue, branch cut, zero darkening, prism along the fold, crease light, pointer vortex, 0.875 history mix. A is pre-ACES; C is that colour.
Rescue: jitter was `hash(uv+time)`. Same amplitude, a slow sine. `pow(depth)` guards a negative depth.
Added: fibre along the fold tangent, only where the fold is actually strong; a pale scuff where this hue and the stored hue disagree, on that same crease.
HEAD meanL 0.388 stdL 0.196. Edit meanL 0.423 stdL 0.202 meanA 0.310 frameMs 30 (was 47). 18% of pixels move. Still the folded photo. Sliders 12–97%. `T0=600` nan 0.

### hyb-kaleidoscope-pulse
Kept: integer wedges, FBM warp, fold-count tint and seam, object-cell twist, pulse, star, attractor, chroma split, dither. A/B/C still unwritten.
Rescue: Pulse Speed scaled absolute time in the ring and in the twist. Default rate stays (mapped default 1.32 → phase rate 5.28, twist rate 0.462). The slider adds phase. Speed 0 no longer freezes the pulse.
Added: tube stop with a bright rim, scaled by Effect Mix; the existing pulse brightens on the existing mirror groove.
HEAD meanL 0.340. Edit meanL 0.292 stdL 0.174 frameMs 58 (was 61). Corners fall off; the mandala stays. `T0=600` meanL 0.306, nan 0. Sliders 12–99%.

### ink_dispersion_alpha
Kept: the four param roles (dot size, edge, posterize, ink amount — the JSON names stay Diffusion / Viscosity / Intensity / Reaction), fibre octaves, coffee ring, wet-bleed warp, 4-neighbour wick, dye fringe.
Rescue: display had no ACES. `writeTexture` is ACES; A stays pre-ACES so the wick does not compound. `upgraded-rgba` added to features. Params byte-exact.
Added: the dot metric is squashed along the stronger fibre octave; a darker band where the wick is only partial.
HEAD meanL 0.268 meanA 0.194. Edit meanL 0.305 stdL 0.173 meanA 0.195 frameMs 63 (was 58). Still posterised dots. Sliders 46–93%.

### circuit-breaker-explosion
Kept: grid, prism, per-channel shocks, voltage drop, Schmitt latch in A.a, spectral traces, scanline. Latch is not tone-mapped.
Rescue: jitter was `hash(uv+time)`. It is a sine on the cell id, still scaled by Jitter. Alpha was `totalDisp*3` and pinned at 1 (meanA 1.000 → 0.372).
Added: an unlatched node inside the pointer disk breaks the trace and strikes a short arc; the middle of each grid segment runs hotter with Overload, still multiplied by the voltage drop.
HEAD meanL 0.506. Edit meanL 0.507 stdL 0.103 frameMs 27 (was 57). Grid and photo stay. `T0=600` meanL 0.502, nan 0. Sliders 11–96%.

## Slider sweep

Percent of RGB pixels moving by more than 6/255, min and max against the JSON default, at 96². `nan=0`.

| Shader | p0 | p1 | p2 | p3 |
|---|---|---|---|---|
| astral | 86 / 81 | 87 / 87 | 89 / 89 | 48 / 58 |
| disperse | 27 / 10 | 33 / 30 | 17 / 23 | 32 / 91 |
| cmyk | 87 / 87 | 0 / 0 (see above; 87 at 0.25) | 92 / 88 | 90 / 90 |
| dreams | 36 / 21 | 32 / 20 | 100 / 100 | 100 / 100 |
| folds | 95 / 92 | 67 / 61 | 47 / 49 | 16 / 12 |
| hyb | 90 / 72 | 71 / 64 | 50 / 12 | 97 / 89 |
| ink | 64 / 65 | 46 / 50 | 93 / 70 | 65 / 90 |
| circuit | 17 / 16 | 13 / 13 | 11 / 22 | 95 / 79 |

## Packing

| Shader | A | C |
|---|---|---|
| astral | raw colour + alpha, no reader | unread |
| disperse | offset.xy, vel.xy | exact load of that state |
| cmyk | ACES display RGBA | unread |
| dreams | raw HDR rgb + exposure | unread |
| folds | pre-ACES RGB | colour history |
| hyb | not written | unread |
| ink | pre-ACES ink RGBA | same, exact load |
| circuit | ACES rgb, latch in A.a | latch only |
