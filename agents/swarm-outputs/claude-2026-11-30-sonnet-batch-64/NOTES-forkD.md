# NOTES — fork D (ferrofluid-spikes, liquid-warp), 2026-11-30

SwiftShader renders only; no visual-QA claim. "px" = share of left-panel pixels differing by more than 2 / 16 levels.

## ferrofluid-spikes
New ideas (neither claims a §12.2 row):
- Idea 3 softbox wrap: mirror direction into two strip softboxes on the file's key and fill directions, F_Schlick weighted;
  Highlight Sharpness narrows them. Alone: 5.36 / 3.67 % (384x224), 5.97 / 4.23 % (768x432).
- Idea 4 magnetic mound: analytic slope of a Gaussian dome (radius .17, height .065 x Magnet Strength) added to the normal.
  Alone: 13.45 / 5.39 % (384x224), 13.30 / 5.61 % (768x432).

Rescues, each proven on HEAD:
- Sheen overflow: NdotH < -0.001 gave a positive exponent (debug render: sheen > 1 exactly there; 100 NaN px). White dashes
  with black holes, and white crescents on click rings. Default picture CHANGES: rescue-only vs HEAD 10.27 / 5.72 %, meanL .020 -> .016.
- Dead spring in extraBuffer[133..138] removed (pixel-identical: zeroed every frame).
- plasmaBuffer[1..8] bands were dead (HEAD FFT 0 vs .8: 0.00 %); now FFT bins, interpolated across 8 columns (13.51 / 8.05 %).
- Audio multiplied absolute time. +0.01 bass / mids / treble at t=600 moved HEAD 6.11 / 4.95 / 2.79 % of px, now 0.44 / 0.00 / 0.00 %.
  Phases equal HEAD at zero audio; audio still drives amplitudes.

Defaults, t=4, 384x224: HEAD vs NEW 15.55 / 8.56 %, meanL .020 -> .021, meanA .53 -> .53.
Sliders min->max, % px >2 (HEAD): p1 27.18 (22.31), p2 14.34 (11.91), p3 10.11 (8.23), p4 27.24 (25.91).
Timing 5 rounds, 256: p25 ratio median 1.11x (paired 1.11x; HEAD-copy control 1.07x). Gates 4/4.
400 frames, loud + viscous: raw output finite, no NaN. A packing unchanged (pre-ACES HDR history RGBA). Params byte-exact.
JSON: removed the false "bounded magnet inertia" phrase and "spring-interaction" feature; appended one sentence.

Open calls (HEAD behaviour, not changed):
- x-meta param descriptions are stale (viscosity "magnet spring" never ran; bass no longer drives eruption speed). Additive-only
  rule, so left for the coordinator.
- Output is premultiplied by alpha (~.53) and the present blit ignores alpha, so the display is about half as bright.
- Depth writes spikes as larger values (far, under 0 = near).
- Normal strength falls with resolution (eps = 1.3/res.y, difference not divided by eps): spikes flatten at high res. The mound
  is resolution independent.
- Mottled backdrop comes from the noise-based "AO".

## liquid-warp
Rescue (proven on HEAD, zero audio, defaults, 384x224): median |v| .0017 (f1) -> .175 (f20) -> 3.6e7 (f60) -> 9e25 (f150);
by f300 the state is NaN and the frame is black (meanL 0). Broken since 978a8b3c; the one stable older version is a different
pointer-only effect, so nothing to restore. THE DEFAULT PICTURE CHANGES COMPLETELY after the first second.
- Principal stretch lengthens the sampling displacement (x4 reach) instead of multiplying stored velocity.
- Forcing injected against the .965 retention (currents 12, pointer 12, bass rotation 6, click rings .5); loaded velocity
  clamped to +-.12 (also guards a foreign C).
- Strain stencil constant on screen (res.y/128 texels); vorticity / anisotropy display gains re-fitted.
- Quintic value-noise fade (cubic drew boxes once strain was visible); thread gate (weak anisotropy broke them into dots);
  solid core (.05) on the bass rotation, which pinched a star at screen centre.
- plasmaBuffer[1,4,7] -> FFT bins (the "per-band-fft" tag is now true).

New ideas (neither claims a §12.2 row; Idea 3 replaced vorticity confinement, see briefs):
- Idea 3 Bernoulli surface gloss: relief eta ~ -|v|^2 from the four stored taps, upper-left glint plus soft shading.
- Idea 4 refraction caustics: brightness x clamp(|det F|^-2, .65, 1.6).

State (256x144; HEAD ran away on these):
- Defaults, frames 60 / 150 / 300 / 600: median |v| .0142 / .0133 / .0128 / .0124, max .025 / .024 / .022 / .022, no NaN.
- Held + ripples, zero audio, f400: median .0083, max .031. Start at t=600: median .0125.
- Foreign C = (1,1,1,1): f1 .161 (clamped) -> f20 .042 -> f100 .014.
- All sliders 1 + audio 1 + held, 900 frames: no NaN, median .04, max .12 (at the clamp); picture heavily distorted.
- Frames looked at: no blow-up, drift or accumulating speckle. 768 and 1024 wide look like 384.

Defaults, t=4, 384x224: HEAD vs NEW 99.98 / 96.43 % (HEAD already diverged), meanL .514 -> .470, meanA .999 -> .934.
Alone at defaults (384x224, f150): Idea 3 86.52 / 12.05 %, Idea 4 81.38 / 15.06 %, Idea 1 threads .76 / .31 %, Idea 2 eye 1.49 / .71 %.
Sliders min->max (px >2 / >16): p1 56.30 / 10.99, p2 97.09 / 45.03, p3 17.88 / 3.42, p4 62.43 / 24.51.
FFT bins 0 vs 1: 94.58 / 31.05 % (the flow field differs).
Timing 6 rounds, 256: p25 ratio median 1.08x (paired 1.09x; HEAD-copy control 0.99x). HEAD side runs on a diverging state.
Gates 4/4. A packing unchanged (raw velocity.xy, displacement, vorticity-visual; never tone-mapped). Params byte-exact.

Open calls:
- Idea 1 gate smoothstep(.18,.45) on anisotropy is a change to a named idea: HEAD's formula (footprint 7.0 %) paints dot speckle
  over the whole frame once the state is stable; gated it survives only on strongly stretched fluid (.76 %).
- Held pointer is a small local vortex (HEAD envelope radius ~.05); 10 % of px differ from not held.
- Thin ring outlines come from HEAD's depth-edge damping on the harness's synthetic depth discontinuities.
