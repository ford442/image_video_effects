# Fork D notes — sonnet/batch-61

All numbers are SwiftShader, 384x224, harness `agents/mr_wide.mjs`, defaults unless said. No real-GPU visual QA.
Images / raw dumps: `<scratch>/d/out/`.

## gen-singularity-forge-blackbody

Kept: 4 params byte-exact and their roles; Keplerian Doppler; orbiting hotspots (now on the bounded shear clock); cooling jet knots; photon ring at 1.5 Rs; same radial gravity warp; ACES; A = ACES display RGBA.

Ideas (visible, measured by disabling each; % of pixels moved >0.02, after review round):
- Idea 3 lensed far-side arc: 6.1% (t=4 and t=17).
- Idea 4 Keplerian-sheared lanes: 3.3% / 3.6% (lanes damped to 0.4 strength on the arc; frame is mostly black).

Rescues (HEAD proof):
1. Photon ring summed per step through a 3-D shell → solid white ball. HEAD variant with the ring zeroed shows the hole. Now one evaluation per ray in impact parameter.
2. Jet emission per step with a 1/r tail → grey fog over the frame. HEAD jet zeroed: meanL 0.49 → 0.20. Now evaluated once at closest approach to the spin axis, occluded by shadow/disk.
3. Blackbody fit took kilokelvin where it needs hectokelvin: red below 6500 K, hard step to white at it.
4. Disk: squashed-space distance overshoot → patchy disk; conservative step + feathered graze rim; fbm only near the disk.
5. 11 clicks (`config.y`) multiplied jet glow by 1+sin(n) → jets gone (HEAD meanL .467 → .197 with 11 ripples). Factor removed; clicks still reseed the turbulence as before.
6. Audio multiplied absolute time (disk noise, camera yaw). Now a bounded offset (new: bass 0→0.1 at t=400 moves 0.24% of pixels).
7. Pointer y mirrored in generative mode, and pointer frame ignored the camera orbit. Centre pointer unchanged.
8. Hotspot differential rotation wound up without limit with run time (aliasing, by inspection of the formula, not rendered at HEAD); now two-phase bounded.

**Default picture changes completely: 100% of pixels, luma .499 → .050, meanA .522 → .168** (t=17: .493 → .049).
Sliders vs default (t=4, % pixels moved): Density 0 22.9 / 1 27.4; Jet 5.5 / 5.4; Warp 6.5 / 5.8; Time Dilation 1: 7.7.
Cost vs HEAD (interleaved, 256², HEAD-copy control 1.02): paired median 0.77, min 0.81.

Review round (coordinator):
1. Gradient: cause was the ramp (HEAD law spans radii 1..2.5; the eye only sees ~1.8..2.4, all 4800-7700 K) plus ACES paling every hue. `diskRadial` now spreads a geometric 7600 → 1300 K ramp over the visible radii (follows Disk Density), chromaticity ^1.9 before ACES, radiance 0.42 + 2.0·inward³; haze, halo and photon ring warmed. Jets stay blue-white. This replaces the "diskTemperature unchanged" statement above.
2. Arc lanes at 0.4 strength (no tree rings); under-image 0.45x width, 0.13 weight; lower half of the photon ring dimmed to 0.3; far jet lobe hidden inside the ring, emerging between impact 1.35 and 2.15.

## gen-luminescent-singularity-loom

Kept: 4 params byte-exact; fold lattice; mouse well; ray bending; shuttle beads; bass pluck; heddle shed; antinode glint; palette; fog; lensing rim; ACES+gamma; A = display RGBA.

Ideas (final):
- Idea 4 spun-yarn ply: 11.1% (t=4), 5.7% (t=17) after the review tone-down.
- Idea 5 singularity key light (soft inverse-square, §12.2F): 15.7% / 21.5%.

Rescues:
1. Overshooting march: HEAD classification at t=4 had ~19% of pixels ending deeper than −0.01 inside geometry and shaded as hits. Now relaxed step 0.7 that can step back, hits only when converged, graze rays feathered. Isolated-pixel speckle (3x3 median test): rgb 4.0→2.6% / 6.2→4.5%, alpha 8.0→5.0% / 11.1→7.1% (t=4 / t=17). **Not eliminated**: sub-pixel far threads still sparkle.
2. mids multiplied loom time in the bead phase (HEAD: mids 0→0.1 at t=400 moves 12.3% of pixels; new 5.9%, same at any run time).
3. Thread Density 0 rendered one flat colour (camera inside a thread; HEAD stdL 0). A clearing opens only while a thread engulfs the eye (0.00% change at defaults, t=4/17).
Support changes: 4-tap normal, march 100→80 steps.

Review round (coordinator):
3. Octagon: threads inside the smooth-min radius (k=0.5) pulled the core into flat sides. Fused blob capped to r ≤ 0.815 near the core (thin gap out to r≈1.03); core now round at t=4/17.
4. Speckle: cover fades with `t + 2.5·bend` (6 → 12) and with step count on far rays; stalled silhouette rays and their beads damped by facing angle; march ends once fully faded. Isolated pixels rgb HEAD 3.97 / 6.20% → **0.26 / 0.88%**, alpha 7.95 / 11.13% → 0.09 / 0.51%. Faint dim dither remains at t=17 in far grazing regions. Cost to the look: far threads are dimmer or gone (meanA .560→.436 / .673→.440).
5. Candy-cane: mostly the far shuttle beads, not the ply. Beads fade to 15% between t=3.8 and 6.2; ply amplitude .42→.30, highlight .16→.10, faster distance falloff.

Default picture vs HEAD: 50.5% (t=4) / 66.0% (t=17) pixels, luma .307→.275 / .309→.277.
Sliders were re-rendered (density 0/1, speed, glow, shift, pointer down): all live, no NaN.
Cost vs HEAD: field calls per pixel 39.4/40.5 → 49 (≈1.21x; 4-lane-max 1.12-1.16x); interleaved paired median 1.12 / 1.21 / 1.26 (HEAD-copy control 1.00-1.07). Interleaved **min** ratio reads ~1.5 because its cheapest HEAD frames are the flat ones (t≈2, camera inside a thread, 9 calls vs 18.5 new). **Coordinator: re-time on a quiet box if the min matters.**

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 2/2 (1 def scanned each, 0 new), audit:extrabuffer PASS, no NaN in any render.
JSON: description appended on both; params and features untouched.
