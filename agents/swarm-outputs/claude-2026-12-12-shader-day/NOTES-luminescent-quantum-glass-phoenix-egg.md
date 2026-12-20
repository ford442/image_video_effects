# Notes: gen-luminescent-quantum-glass-phoenix-egg re-upgrade (2026-12-14)

Card: `BRIEFS-luminescent-quantum-glass-phoenix-egg.md`. Two rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD)
1. Core Activity x time. Core Activity 0.50 -> 0.52, core region only (r < 0.14 of the frame, 96 px): HEAD changes 22.5 % of pixels at t0 = 4 (image correlation 0.995) and 34.3 % at t0 = 600 (0.990); the larger region (r < 0.28) 28.5 % and 43.4 %. Fixed: 0.0 % / 0.5 % in the core and 1.2 % / 1.5 % in r < 0.28 (the remaining 1 % is the amplitude step 0.400 to 0.408), correlation 1.000 at both times. The step is now the same at any t.
2. Parked pointer. HEAD with the pointer at the centre vs HEAD with it off-canvas: 72.9 % of the frame changes (correlation 0.61; the egg turns to a different side). Fixed with the pointer off-canvas vs HEAD with the pointer at the centre: 0.0 % of pixels differ (an identity), because both read m = 0.

## Ideas
- 5, embryo heartbeat: `exp(-((f - 0.12) / 0.05)^2) + 0.6 exp(-((f - 0.36) / 0.06)^2)` with `f = fract(time)`, set once per pixel into a private `gBeat`. It enters `mapCore` as `- 0.05 gBeat`, the core glow as `* (1 + 0.8 gBeat)` and the crack leak as `* (1 + 0.6 gBeat)`. The lub is placed at 0.12 so the envelope is continuous across the wrap.
- 6, tap ring: ripple xy is canvas uv with y top-down; the pixel uv has y up, so the click's ray is `((x - 0.5) aspect, 0.5 - y, -1)` through the same orbit rotation; sphere radius 1.5, then three `t += mapEgg(...)` steps onto the real shell. On the shell, `acos(dot(normalize(p), tapDir)) - 1.7 age`, a crisp core `exp(-d^2 / 0.005)` plus a soft halo `0.3 exp(-d^2 / 0.05)`, faded by `exp(-0.7 age)`; it lights the crack leak `(1 + 3 tap)` and adds a cool white-cyan `1.4 tap` to the shell.
- 7, pip fracture arms: tangent basis of PIP_DIR, `phi = atan2(...)`, jitter `snoise(vec3(angle * 9, cos(phi) * 1.2, sin(phi) * 1.2))` (periodic), `|cos(3 (phi + jitter))|^(4..30)` for six arms, reach `pipR + 0.62 (0.35 + activity)(1 + 0.6 bass)`, shell knocked out to 15 % along them and a gold glow `2 * (0.8 + density 1.2) glow`. My first version used reach 0.30 and gains 1.0 and moved only 3.8 % of pixels (a faint hairline); the final reach is 0.62 and it moves 15.8 %.

## Proof (160 px, defaults 0.5 / 0.5 / 0.3 / 0.5, audio 0.3 / 0.3 / 0.2, t = 3.0 to 3.2 so the pip faces the camera; baseline = HEAD plus both rescues; % changed by more than 2 % / more than 10 %)
- heartbeat at the lub peak (t = 3.12): 24.5 % / 16.0 %, whole-frame luma 1.12x, core region (r < 0.14) 1.20x; between beats (t = 3.62) 0.0 % / 0.0 % (an exact baseline).
- tap ring (click (0.45, 0.55), age 0.5): 33.3 % / 21.4 %; ring crisp at age 0.3, near the rim at 0.7 (stills at ages 0.15, 0.3 and 0.7 checked).
- pip arms: 15.8 % / 9.6 % at the default Core Activity, 25.6 % / 15.8 % at Core Activity 1.0 (longer arms).
- all three with a click: 48.0 % / 31.0 %.
- Sliders (min to max, 96 px, 2 frames): hue 0.0 (0 and 1 are the same colour; 0 -> 0.5 moves 44.4 %), Core Activity 34.5, Glass Refraction 27.7, Glow 46.2.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, four live clicks (one at age 0), a parked pointer, a click at age 0 with Core Activity 1.5.

## Cost (SwiftShader, interleaved, 128 px, 4 rounds, vs HEAD)
0.79x at the beat peak, 0.99x between beats, 0.92x with two clicks live: within the noise of HEAD's own 53 to 86 ms frames. The ideas add a few exp calls per pixel, one snoise and one atan2 on shell hits, and up to four acos.

## Proof limits
SwiftShader only, stills; the heartbeat's rhythm and the ring's travel were not watched. Real-GPU look not checked.

## Open, not changed
1. The "egg" profile is `p2.y *= 1 - 0.2 y` with a radius of 1.5. On the axis the SDF is negative from y = -1.2 to y = 6.2 (y - 0.2 y^2 never exceeds 1.25), so the shell is a bulb at the origin, a neck near y = 2.5 and a second bulb out to y = 6.2. The default camera shows |y| < 2, so the second bulb is off-screen and the top reads as a teardrop leaving the frame; a pointer at the very top of the canvas puts the camera at (0, 3.6, -1.7), right beside it. A closed egg is a different silhouette and moves every surface point, so it is the owner's call.
2. The camera snaps to the centre view when the pointer leaves the canvas (HEAD snapped to a view a full turn away). Holding the last position needs state the A packing has no channel for.
3. Core Activity no longer changes the core's speed (it scaled time); it scales the turbulence amplitude, the cracks and the pip, and now the arms. A rate control would need a phase held in a buffer.
