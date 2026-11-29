# NOTES — fork C (accretion forge, supernova core). SwiftShader only; no real-GPU visual QA.

Scratch: `<scratch>/c/` (`sweep.sh`, `contrib.sh`, sheets s1..s17). Saved `params` and `x-meta` byte-identical for both files.
Percentages = pixels with any channel moving > 2/255 at 384x224.

## gen-astral-plasma-accretion-forge

Kept: torus SDF + fbm + two-phase shear + flare smin, volumetric march, dust lanes, redshift, Rossby knots, Doppler, bloom / flare glow, reconnection knots, photon ring, auto + drag orbit, slider roles, ACES. A = ACES display RGBA (C unread).

Ideas (both domain-native, no §12.2 rows):
- Idea 8, Schwarzschild ray bending: `vel += -1.5 rs h² p / r⁵ dl`, symplectic Euler (conserves h), rs = HEAD's 0.2; capture replaces the straight-ray sphere; shadow radius = HEAD's photon-ring 0.5196. Disabling the bend alone moves 15.1 % (t 4), 15.7 % (t 33).
- Idea 9, plunging-region inspiral streams: log-spiral filaments with infalling clumps, evaluated at the bent ray's midplane crossing, reddened by `redshift_g`. 3.3 % of pixels (2.5 % > 8/255): bright arcs hugging the shadow.

Rescues:
- Camera never aimed at the hole (disk centre 87 % down the storage frame at t 0/15/40; half off screen). View basis now looks at the origin.
- HEAD march skipped most of the far side of the disk (y-squashed torus SDF overstates distance up to 4x; shown by an aim-only render, `s7.png`). Step limited by height over the annulus.
- `pow(negative, 2.0)` in Rossby knots -> square (SwiftShader squares it, so no change there).
- Core Density moved 3.7 % of pixels (extinction only); now also scales emission, factor 1.0 at 0.5. Sweep: 14.0 %. Accretion Spin 6.5 -> 13.6 %; Flux, Core Temp 100 %.

Performance changes to HEAD code (visible only as slightly different disk grain):
- fbm 5 -> 4 octaves (mean of the 5th added back); noise only for d_torus < 0.25 (was both layers < 1.2, one layer always); min step 0.05 -> 0.075 with emission weighted by 0.075/max(d, 0.05).
- exact-identity: dust early-out and reuse of map()'s two sheared frames (verified max diff 0.0).
- `wound` weight fades light bent > ~70° (removed a dotted sub-pixel ring at the shadow edge).

Default picture: 61.7 % of pixels differ from HEAD, meanL 0.036 -> 0.042 (t 4); mostly the framing rescue.
Cost: ~1.15x HEAD after coordinator review (was ~1.4x). mr_ab 384^2, 4 rounds x 30 cycles interleaved, load 8-12: min 1.17 / 1.13 / 1.14 / 1.05, p25 1.22 / 1.12 / 1.20 / 1.03; HEAD-copy control min 0.98-1.06, p25 0.96-1.04. One quieter round (load 2.6): min 1.26, p25 1.17.
Fix is bit-identical to the reviewed picture (max float diff 0.0 at t 4, 33, 97 drag/max sliders, 36011): snoise computes the 6 wrapped lattice coordinates once per cell instead of 24 (`corner()`), and both sheared frames share one atan2/pow/twist (`kepler_frames`). Far-side rescue untouched.
Sweeps/extremes: no NaN (t 0, 4, 33, 100, 36011; drag views; all sliders min/max). min sliders is black, as HEAD's `get_color(0)`.

## supernova-core

Kept: Sedov r~t^0.4 constants, four shells, RT fbm, reverse shock, light echoes, shadow cone, convection cells, rays, click rings, cobalt flare, fog, ACES + gamma + dither, premultiplied alpha, slider roles. A = premultiplied ACES display RGBA (C unused).

Ideas:
- Idea 4, limb-brightened O III / S II filament shell (near and far hemispheres, counter-drifting). Disabled alone: 43.8 % (t 4), 71.1 % (t 14). Strong; gain was lowered once.
- Idea 5, pulsar lighthouse (soft inverse-square §12.2F, row C): tilted rotating twin cones lighting ejecta, core flash once per turn (0.39 Hz at default, <= 0.64 Hz). 20.3 % (t 4), 31.8 % (t 14).

Rescues (proof on HEAD):
- atan2 seam in RT fingers: visible horizontal step left of centre at every t. Periodic noise, 19 cells.
- Companion spring in zeroed `extraBuffer[133..134]`: pointer never reached; now stateless. Pointer and click y flipped for generative present (HEAD click at screen top-left drew bottom-left in flipped view).
- Exposed by that: HEAD's `(1+dot)³` rim becomes a half-disc white-out once the pointer works -> restricted to outer ejecta facing the star, brightest near it. Pointer now moves 6.8-9.0 % at t 14 (shadow cone + local light); sweep at t 10 reads lower (1.6 % at 0.85,0.25, before the last rim broadening).
- Rays read `plasmaBuffer[1..8]` (never uploaded): HEAD FFT 0.9 vs 0 moves 0.00 %; now 8 bands of `extraBuffer[5..132]` (read only), 9.3 %.
- Unbounded blast radius (T 600/1500: only noise fingers, shells gone): 25 s epoch, ejecta fade in the last 3 s. t < 22 s timed as HEAD. NEW at T 1514 shows the full composition.
- `pow(negative, 2.0)` x2 -> squares.
- Chromatic Shift moved 0.2 % across its range: now also splits shock fronts (quadratic, ~sub-pixel at default 0.2); 14.1 %.

Sweep NEW (t 10): Expansion 88.5 %, Ray Count 5.4 % (HEAD 3.5; rays are faint at HEAD, left), Shockwave 94.2 %, Chromatic 14.1 %.
Default picture: 61.0 % differ (t 4), 83.7 % (t 14); meanL 0.078 -> 0.154, 0.104 -> 0.217.
Cost: ~1.15x (60-cycle run: p25 1.16, paired 1.18; noisier 40-cycle runs 0.96-1.69).
JSON: description appended; `mouse-driven` added (true now).

## Gates (per file)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass.

## Open calls
1. Accretion drag orbit keeps HEAD's pitch sense (generative flip not applied to camera drag).
2. Supernova ray shimmer is still HEAD's per-frame hash (flicker); untouched.
3. Supernova keeps gamma after ACES, so the new filament colours read pastel.
