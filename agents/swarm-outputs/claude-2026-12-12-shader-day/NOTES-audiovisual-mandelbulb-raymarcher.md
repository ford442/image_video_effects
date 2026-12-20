# Notes: gen-audiovisual-mandelbulb-raymarcher re-upgrade (2026-12-14)

Card: `BRIEFS-audiovisual-mandelbulb-raymarcher.md`. Four rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD, 96 px; identities against a HEAD-plus-rescues build)
1. Cursor bloom. With the camera pinned (so only the bloom follows the pointer), a pointer at left 0.25 / top 0.20 puts the bloom's centroid at (x 0.280, y 0.765) on HEAD, the mirror of the pointer, and at (0.281, 0.224) fixed.
2. Shock rings. HEAD with a click at (0.3, 0.8) equals the fixed shader with a click at (0.3, 0.2) (0.0 % of pixels differ); at the same coordinate they differ in 83.0 %. A click moves 68.4 % of HEAD's frame (the shock changes the power and the dolly per pixel).
3. Parked pointer. HEAD with the pointer at the centre vs off-canvas: 99.8 % of the frame changes (the camera is over the top). The fixed shader off-canvas matches HEAD's centre with its bloom switched off in 0.0 % of pixels; the bloom itself is now off while parked.
4. Depth, code-level (the harness does not export the depth texture): `1 - t / escapeRadius` (near = 1, a miss 0) is `t / escapeRadius` and 1.

## Ideas
- 5, crevice embers: `crev = 1 - AO`, `crev^2 * (0.6 + 0.4 sin(30 trap - 1.8 t)) * (0.5 + 1.2 bass)` through `blackbody(0.35 + 0.5 crev)`, gain 0.8.
- 6, pointer lantern: ray `cam * normalize(((x - 0.5) aspect, y - 0.5, 1.25))` (the pixel mapping at the pointer's screen position: HEAD's `rd.y = -uv.y`) met with r = 1.5, the point pushed out to r = 1.75; per surface point `max(n . L, 0) / (1 + 2.2 d^2)` times the albedo plus a 32-power highlight, 1.0 / 0.5 gain, x2.2 held. Off when the pointer is off-canvas. The lantern lives in the same camera as the pixels, so it is under the cursor regardless of the scene's orientation.
- 7, strata wave: `pow(0.5 + 0.5 cos(TAU (0.2 esc + 0.4 t)), 8)` in the shells' hue steps, gain 0.3, x(1 + shock).
- My first gains (1.4 / 1.5 / 0.6) washed the saturated green toward yellow-white (HEAD's frame is already near the top of the tone curve); they were cut to 0.8 / 1.0 / 0.3.

## Proof (256 px and 128 px, defaults 0.5 / 0.5 / 0.3 / 0.4, audio 0.3 / 0.3 / 0.2, t = 4.2; baseline = HEAD plus the rescues; % changed by more than 2 % / more than 10 %)
- crevice embers 75.7 / 19.6; strata wave 53.0 / 24.4; lantern (pointer at (0.3, 0.35)) 71.1 / 10.2 (the held flare was measured only at the first, higher gains and is not reported); all three 87.8 / 61.8, mean luma 172 -> 188 of 255.
- The bulb fills the frame at the default camera, so every footprint is a large share of the image; the luma figures say how much it moved.
- Sliders (min to max, 80 px, % of pixels moving more than 2 %): iterations 50.5, escape radius 68.5, glow 99.9, video blend 91.8.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, three live clicks (one at age 0), a parked pointer, the pointer at the (0,0) and (1,1) corners held.

## Cost (SwiftShader, interleaved, 96 px, 9 rounds, vs HEAD)
About 1.0x: three repeats of the same idle configuration measured 1.03, 0.92 and 1.28 (the harness script has no mouse argument, so the repeats are the noise estimate); HEAD plus the rescues is 1.03x. The ideas add a handful of flops per surface point and no DE call.

## Proof limits
SwiftShader only, stills; the wave's travel and the lantern's motion were not watched. Real-GPU look not checked.

## Open, not changed
1. The scene is displayed upside down: `rd = normalize(vec3(uv.x, -uv.y, 1.25))` with the comment "uv.y grows downward; world +y = screen up", but uv.y is up in generative mode, so world +y (and the key light, which comes from +y) is screen-down. Flipping moves the whole bulb and the light; the owner's call. The new lantern uses the same mapping, so it is correct either way.
2. The default frame is a saturated green field at most times; every added light desaturates it toward yellow, so the new ideas are deliberately small.
