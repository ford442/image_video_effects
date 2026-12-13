# Notes: gen-prismatic-bismuth-lattice re-upgrade (2026-12-13)

Card: `BRIEFS-prismatic-bismuth-lattice.md`.

## Kept verbatim
The six Ideas already in the header, the fold DE, the camera and its held-orbit, the temporal history with its `acesInverse` decode, the alpha rule, the four saved params (byte-exact; the JSON only gained words in `description`).

## Ideas in the diff (all shading-side; the 110-step march is untouched)
- 7, metallic Fresnel reflection: `studioEnv()` (cool sky gradient, warm key softbox, horizon strip) reflected by Schlick Fresnel with a bismuth F0 of (0.72, 0.64, 0.66), tinted by the film colour, reduced in the pits. Blended as `crystalColor * 0.85 + metal * 0.5` so the frame keeps its brightness (mean 0.996x at t = 4, 1.06x at t = 25 for the idea alone).
- 8, cleavage-facet flash: each terrace ring on each box face gets a hashed normal tilt (`hash31` of face axis and sign, terrace level and box id) and a tight specular lobe (exponent 80) against the key-light half vector, so terraces flash in turn.
- 9, tarnish creep: `16 * sin(time * 0.35 - terrace.y * 7 + id * 1.3)` added to the oxide thickness in nm: slow waves (period ~18 s, constant rate) across the terrace levels.

## Rescues in the diff
- R1: the click oxidation front was mirrored in y. HEAD: a click at screen-top 0.2 puts the front's diff centroid at 0.629 and 0.8 at 0.370. After: 0.370 and 0.629 (the click is placed at `(r.x, 1 - r.y)`).
- R2: time x audio in the screw spirals. `time * (1 + bass * 1.2)` became `time + bass * 1.5`. A bass step 0.10 -> 0.14 changes 49.5 % of pixels at t = 4 and 71.8 % at t = 600 on HEAD (ratio 1.45: the phase jump grows with time) and 46.5 % / 42.3 % after (ratio 0.91; the remainder is the fold's audio-scaled geometry, `scale = 1.5 + bass * 0.2`, which is unchanged).
  Silent audio with no clicks is bit-identical to HEAD (max difference 0.00000 at t = 4 and t = 600).
  A first, gentler test (bass 0.1000 vs 0.1001) was too small to see (a 0.07 rad step) and showed the same figures for both.

## Dropped
A distance-field crevice occlusion (three DE taps along the normal) was tried as idea 8 and removed: `bismuthDE` returns half the box distance and the fold's step rounding makes it inexact, so it darkened every face by ~10 % (mean 0.896x) and amplified HEAD's vertical marching hairlines. It cannot see the hopper pits either, which are shading on flat faces. It is not in the diff.

## Sliders (JSON min to max, 160 px, 4 frames, % of pixels moving more than 2 %)
complexity 100.0, iridescence 99.9, crystalScale 100.0, fogDensity 23.7.

## Footprints against the rescue-only baseline (384 px, % changed by more than 2 % / more than 10 %)
t = 4: metal 84.1 / 3.9, facets 0.3 / 0.0, creep 78.1 / 1.0, all 97.5 / 12.1. t = 25: metal 66.9 / 12.4, facets 14.4 / 3.4, creep 62.0 / 0.3, all 87.3 / 19.8.
These are moderate: the picture keeps its composition. The facet flash is sparse by design (a tight lobe): 0.3 % at t = 4 (nothing lined up that frame), 14.4 % at t = 25. The creep is a colour shift of up to about 0.8 rad of film phase.

## Cost
Interleaved SwiftShader timing at 192 px, 5 rounds, median per-round ratio 1.03 x HEAD.

## Proof limits
SwiftShader only, 384 px stills at t = 4 and t = 25. The facet flash and the creep waves are motion effects that were checked by footprint, not watched; the 0.6 trail blend smears flashes. nan = 0 at t = 600 with audio and a held pointer, at complexity 6 / scale 5 with audio 1, at near-zero sliders, and with three clicks at different ages. At complexity 6 / scale 5 the frame is a uniform fill (stdL 0.015) on HEAD too: the camera sits inside the fold.
Real-GPU look not checked.

## Open, not changed
See the card: holding the pointer jumps the camera (`theta += (mouse.x - 0.5) * 1.5 pi`, zoom * 0.85) with no easing, since there is no state to ease with; the display's bass boost `(1 + bass * 0.12)` is read back into the trail through the decode, so a held full bass settles at about 1.22x rather than 1.12x (note only).
The camera is right-side-up in generative (`rd` uses `+uv.y`), so unlike several siblings there is no orientation call here.
