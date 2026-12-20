# Notes: gen-quantum-fluorescent-aether-moth-swarm re-upgrade (2026-12-14)

Card: `BRIEFS-quantum-fluorescent-aether-moth-swarm.md`. One rescue and three ideas; saved params byte-exact; the JSON only gained words in `description`.

## Rescue (verified on HEAD)
Pointer y. HEAD with the pointer at screen-top 0.8 matches the fixed shader with the pointer at 0.2 in 0.1 % of pixels (192 px, 24 frames, the ideas switched off in the fixed build); HEAD and fixed at the same coordinate differ in 91.2 %. The held scatter and the lantern lure share that coordinate.

## Ideas
- 7, wisp lantern: `wisp = (0.85 sin(0.21 t + 0.6) aspect, 0.6 sin(0.33 t + 2.1))`, pull `0.03 / (d^2 + 0.1)` plus the same swirl ratio as the pointer lantern, lure `exp(-4 d^2)` adds 0.14 to the spawn noise, cool halo `0.3 lure^3`.
- 8, click flush: ring radius `1.3 age`, band `exp(-d^2 / 0.03) exp(-1.4 age)` for 2.5 s; outward push `2.4 band`, spawn noise `+ 0.45 band`, moth gain `1 + 1.6 band`. Ripple xy is top-down, so the click is at `(2x - 1, 1 - 2y)`.
- 9, heading dichroism: `mix(cyan, magenta, 0.5 + 0.5 cos(heading))` with gold `pow(0.5 + 0.5 cos(2 heading + 1), 4) 0.6`, mixed in at `0.75 saturate(1.5 speed)`. A first version used a full cosine palette and turned the frame into a rainbow (hue spread 0.39), too far from the cyan / magenta identity; this one is constrained.

## Proof (192 px, defaults 1 / 0.5 / 2 / 1, audio 0.3 / 0.3 / 0.2, 24 frames; baseline = HEAD plus the rescue)
The whole-frame footprint saturates (about 92 % of pixels move) because every force change shifts every trail, so each idea is measured where it acts:
- wisp: mean luma within 0.3 of the wisp 0.304 -> 0.671 (2.21x) at t0 = 6 and 0.270 -> 0.331 (1.23x) at t0 = 20; the rest of the frame rises 15 % and 29 % through the shifted flow.
- dichroism: hue bins held (of 12) 2 -> 3, circular hue spread 0.01 -> 0.10 (t0 = 6) and 0.13 (t0 = 20), in cyan / magenta / gold.
- click flush (click at (0.3, 0.4), age 1.0, ring radius 1.30): mean luma in the band 0.309 -> 0.392 (1.27x).
- all three: whole-frame brightness 1.22x (t0 = 6) and 1.27x (t0 = 20).
- Sliders (min to max, 128 px, 20 frames, % of pixels moving more than 2 %): swarm density 84.5, curl intensity 95.7, glow strength 87.6; audio sensitivity 65.6 with audio 0.6 / 0.5 / 0.5 (0.0 with audio off, by design).
- nan = 0 at t = 600 and 1200 with audio, max sliders with audio 1, all-zero, four live clicks (one at age 0), a parked pointer.

## Cost (SwiftShader, interleaved, 256 px, 5 rounds, vs HEAD)
1.21x at t0 = 6, 1.06x at t0 = 20, 1.31x with three clicks live (the ripple loop). Frame times are 17 to 28 ms, so the noise is a few ms.

## Proof limits
SwiftShader only, stills; the wisp's path and the ring's spread were not watched. Real-GPU look not checked.

## Open, not changed
The default picture is dense and near-white where moths linger (HEAD's design: emission adds into a 0.92 trail); at the defaults 10.8 % of pixels are above 0.9. Glow Strength 0.5 gives 4.2 %. A max() history in place of the sum would keep the colours; that changes the look and is the owner's call.
