# Notes: gen-audio-reactive-aurora-ribbons re-upgrade (2026-12-13)

Card: `BRIEFS-audio-reactive-aurora-ribbons.md`.

## Kept verbatim
The three Ideas already in the header (asymmetric curtain profile, altitude emission colour, fold limb-brightening), the exact-texel trail read, the raw-HDR A packing (aurora only; ACES on writeTexture only), the four saved params and defaults (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff
- 4, auroral rays: in `ribbonField`, `rayMod = mix(1, 0.3 + 1.4 * ray, smoothstep(0, 0.1, alt))` with `alt = max(-dy, 0)`. `ray` is a drifting noise along the warped x (`x * 26`) mixed with a sine, flickering at a constant rate. Solid at the border, striated with altitude, mean 1. Expressed in the altitude coordinate, so it follows the field line if the orientation is ever flipped.
- 5, starlight through the veil: one cell in ten of a 64-cell grid holds a twinkling star, scaled by `exp(-density * 2.5)`. Added to the premultiplied output with alpha raised by its coverage (the 0.1 alpha floor would otherwise dim a star in dark sky tenfold). Kept out of the trail history.
- 6, substorm surge: each click is an expanding front (0.55 uv/s, 0.09 wide, `exp(-age * 0.45)`, 6 s life) that multiplies the curtain gain by `1 + 2.2 * surge` and tints toward 557.7 nm green-white. The shader never read `ripples`.

## Rescue in the diff
- R1: Ribbon Intensity scales ribbon brightness by `1 + (p1 - 0.55) * 0.9`. At the saved default 0.55 this is exactly 1.0: HEAD and the rescue-only variant are bit-identical (max difference 0.00000 at t = 4 and t = 600, audio on, pointer held).
  Before: mean luminance over the slider's range 0.121 -> 0.128 at silence and 0.287 -> 0.263 with audio (it FELL). After: 0.060 -> 0.124 -> 0.167 at silence and 0.207 -> 0.274 -> 0.299 with audio.

## Sliders (JSON min to max, 192 px, 8 frames, silent, % of pixels moving more than 2 %)
ribbon_intensity 99.8 (was 71.6 on HEAD, mostly its hue shift), ribbon_count 98.1, wave_frequency 77.1, trail_persistence 37.8.

## Footprints against the rescue-only baseline (384 px, audio 0.5 / 0.4 / 0.3, % changed by more than 2 % / more than 10 %)
t = 4: rays 69.50 / 18.51, stars 0.65 / 0.18, all 69.68 / 18.67. t = 11: rays 71.85 / 21.19, stars 0.60 / 0.14, all 72.02 / 21.34.
The rays modulate every curtain pixel, so their footprint is large by construction (mean-preserving, softened from a first 0.2 + 1.6 range). Stars are small because the curtains cover most of the frame; they show in the dark gaps.
Surge at age 0.5 (alone): 46 to 47 % / 25 to 29 %, peak 111 of 255. Centroid for a click at screen-top (0.50, 0.35): (0.478, 0.372); for (0.50, 0.65): (0.523, 0.615). At age 1.0 the ring is wider than the frame, so only its far side shows.

## Cost
Interleaved SwiftShader timing at 256 px, 5 rounds, median per-round ratio 1.14 x HEAD (the rays add a noise and a sine per ribbon).

## Proof limits
SwiftShader only, 384 px stills at t = 4 and t = 11; ray drift, flicker, star twinkle and the surge's travel were not watched. The test setup for the surge first parked the pointer at (5, 5), which shoves the curtain field out of frame and showed a 0 % footprint; the numbers above use a centred pointer.
nan = 0 at t = 600 with audio and a held pointer, at all sliders 1 with audio 1, at all 0, and with three clicks at different ages. Real-GPU look not checked.

## Open, not changed
See the card: the curtains are upside down in the app (`ribbonField` documents "uv.y is DOWN on screen", but generative presents row 0 at the screen bottom, so the razor border is on the top edge); the pointer's x moves the curtain pattern opposite to the pointer.
