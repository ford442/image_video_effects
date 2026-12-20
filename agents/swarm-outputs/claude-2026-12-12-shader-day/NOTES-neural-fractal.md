# Notes: gen-neural-fractal re-upgrade (2026-12-14)

Card: `BRIEFS-neural-fractal.md`. Two rescues and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescues (verified on HEAD, 192 px, t = 10; identities against a HEAD-plus-rescues build)
1. Pointer. HEAD with the pointer at y 0.8 equals the fixed shader with it at y 0.2 (0.0 % of pixels differ); HEAD at 0.2 vs fixed at 0.2 differ in 47.1 %. Held, the identity also holds (0.0 %): the held shift reads the same flipped y.
2. Click. HEAD with a click at (0.3, 0.8) equals the fixed shader with one at (0.3, 0.2) (0.0 %); at the same coordinate they differ in 32.0 %.

## Ideas
- 5, layer tint: `select` chain over `(dendIter / 10) % 4`, `col = mix(col, col * tint * 1.15, clamp(0.9 dendrite, 0, 0.55))`.
- 6, Golgi stain: `terrP = p * 2.2`, a soft disc `1 - smoothstep(0.22, 0.46, |fract(terrP) - 0.5|)`, picked where `hash21(cell + epoch) < 0.3`, crossfaded to the next epoch over the last 22 % of each 14 s; ink `clamp(2.2 dendrite + 0.8 glow1, 0, 1)` to sepia (0.10, 0.06, 0.03) at 92 %.
- 7, backprop sweep: `front = mix(0.75, 0.05, fract(0.11 t))`, a Gaussian of `(branchOrder - front) / 0.09`, a multiplicative indigo (0.4, 0.34, 1.0) weighted by `clamp(1.5 dendrite + 0.3, 0, 0.95)`. My first version swept 1.0 to 0 and moved 4.6 % (branch order has its 5th to 95th percentile at 0.08 to 0.7, so most of the sweep was over empty range).

## Proof (192 px, defaults 0.5 / 0.5 / 0.5 / 0.3, audio 0.3 / 0.3 / 0.2, 2 frames; baseline = HEAD plus the rescues; % changed by more than 2 % / more than 10 %)
The look is time-dependent (the growth cone follows `0.55 + 0.45 sin(0.15 t)`: dendrite coverage is 67 % of the frame at t = 10 and 23 % at t = 40), so the footprints are reported at four times:
- t = 10: layer tint 58.9 / 2.6, Golgi 11.6 / 5.3, backprop 21.8 / 17.4, all 70.6 / 27.5.
- t = 13: 12.6 / 3.3, 5.0 / 0.6, 10.3 / 4.1, all 17.4 / 9.6.
- t = 25: 30.3 / 4.7, 10.0 / 4.8, 14.7 / 0.0, all 50.6 / 9.5.
- t = 40: 21.4 / 7.8, 4.3 / 3.3, 10.8 / 3.4, all 22.8 / 11.4.
- Sliders (min to max, 128 px, % of pixels moving more than 2 %): zoom 98.2, color cycling 99.8, iteration depth 95.1, mutation 99.1.
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, four live clicks (one at age 0), a parked pointer, the pointer at the corners held.

## Cost (SwiftShader, interleaved, 192 px, 9 rounds, vs HEAD)
1.17x at t = 10 and 1.08x at t = 25; HEAD plus the rescues is 0.90x (noise). The ideas add a select chain, one hash pair and a few mixes per pixel.

## Proof limits
SwiftShader only, stills; the sweep's and the stain's motion were not watched. Real-GPU look not checked.

## Open, not changed
1. The default is a pale pastel field with low contrast (mean luma 0.76, std 0.07; the committed thumbnail is similar). The pastel comes from the OkLab mix of the cosine palette and the blackbody, not from the rim (switching the rim off moves the mean luma by 0.04); a re-grade is the owner's call.
2. Color Cycling is a rate slider multiplied by absolute time: moving it at a large t jumps the palette phase. Holding a phase needs a buffer the A packing has no channel for.
3. The "Fresnel" rim `pow(1 + n.z, 3)` is centre-hot (up to 3.4x on the glow at the centre vs 1.5x at the edge), a sign slip; fixing it changes the mean luma by about 1 % (0.719 to 0.727), switching the rim off by 5 % (to 0.757).
4. The Golgi stain's territories drift with the domain (the pointer's pull and the click ripples move the domain), and its picks change every 14 s.
