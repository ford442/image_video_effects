# Notes: gen-celestial-forge re-upgrade (2026-12-13)

Card: `BRIEFS-celestial-forge.md`.

## Kept verbatim
`map()`, `ringRot()`, the six earlier ideas, all four saved params (byte-exact; JSON only gained
words in `description`), held / click / audio behaviour, ACES, alpha, depth, A packing.

## Ideas in the diff
- Idea 7, photosphere: the `granulation()` helper (27-cell Worley, `F2 - F1`) and `mu`, `limb`,
  `gran` in the `matId == 1.0` branch.
- Idea 8, corona: the `if (t >= maxDist)` block before the hit shading (`rCore` is the core's
  projected silhouette radius, `1.8 * tan(asin(coreR / dcam))`; `streamer`, `fall`, `rays`).

## Rescue in the diff
- R1: `cursorUV` and the ripple centre use `1 - y`. HEAD render: a top click's cyan front fills
  the lower half and a bottom click's the upper half; after the fix they match the click.

## Sliders (JSON min to max, 192 px, 4 frames, % of pixels moving more than 2 %)
rotation_speed 44.0, complexity 45.5, ring_scale 92.8, core_intensity 91.9.

## Cost
Interleaved SwiftShader timing at 160 px, 4 rounds, median per-round ratio 1.05 x HEAD.

## Tried and changed
The first granulation scale (6.5) read as pixel-grain dot noise; 3.4 gives about six cells across
the core. The corona gain was raised a little so the streamers read against the star field.

## Proof limits
SwiftShader at 480 px, 4 frames, t = 3 (frames are slow here: about 1 s at 480 px); t = 600
with audio and a held pointer, and a two-click run: nan = 0. Real-GPU look at full size and
frame rate is still needed. The corona is a soft haze, not a crisp photograph of one.

## Open, not changed
See the card: the negated `uv.y` in the ray direction, and `time * Rotation Speed`.
