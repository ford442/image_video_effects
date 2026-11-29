# NOTES — fork A (pixel-explode, pixel-sort-glitch)

SwiftShader only. No real-GPU visual QA. Scratch: `<S>/a/`. Briefs: `BRIEFS-forkA.md`.
"px" = % pixels differing > 2/255 in rgb. Measurements are in the block at the end.

## pixel-explode
Kept verbatim: grid from Scale, search radius from Detail, force from Intensity, wobble from Speed, bass radius / mids force,
click detonations, nearest-to-pointer z-order, ideas 1-5 (hashed spin, drop shadow, bevel, throw stretch, corner chip), treble
crackle, navy gap colour, ACES, saved params. A packing: ACES display RGBA, C unread.
Added
- Idea 6, card tumble: out-of-plane flip (hash x strength squared, clamped under pi) about one local axis. Face and shadow
  foreshorten (floor 0.2), past edge-on the tile shows a slate back with faint print-through, a side wall (up to ~0.45 of the
  half size) shows on the receding edge, faces dim as they turn away. Resting tiles have flip = 0 and shade as before.
- Idea 7, torn-socket embers: the gap pixel's own home slot glows along a ragged rim, red to orange to pale with that slot's
  blast strength, per-slot share so it does not read as a grid, flicker from Speed / treble, click craters cool with the ripple
  decay, Intensity 0 gives no heat. Adds coverage alpha.
Rescue
- Depth polarity. HEAD wrote gap = 0 and lifted tiles = larger; app depth is 0 = near, so HEAD put the holes in front of the
  tiles. Now tile = clamp(src*0.8 - lift*0.3), gap = 1. Depth output only; picture unaffected by this item.
JSON: `description` added (the file had none). `params`, features, x-meta untouched.
Open
- The embers fill what was a black hole at the pointer; at default settings it is a loud new focal point.
- Tiles squashed by the tumble leave more gap in the blast core than HEAD.
- Cost is dominated by HEAD's neighbour loop (169 tiles x up to 50 ripples per pixel at default Detail); not touched.
  Added per-tile cost is kept free of new trig (cubic fit for the tumble cosine, shared flutter sine). A `continue` gate for
  far tiles was tried (bit-identical output) and dropped: it was slower on SwiftShader (min 1.15-1.52 vs 0.94-1.18 without).

## pixel-sort-glitch
Kept verbatim: threshold + pointer-y mix + epicentre boost, three direction modes, window 1-32, flowSort branch, ideas 1-3
(anchored span rank sort, FFT-banded span length, span-end R/B slip), click tear, glitch noise, ACES, saved params.
A packing: edgeDir*0.5+0.5, edgeMag, mask (C unread).
Added
- Idea 4, long-stride sort lines: ~30 % of 3-px line bands (more with bass) sample at stride 4 with the same sample count, so
  their intervals run four times longer. Pixels sharing a residue share one span, so each is still a true rank sort.
- Idea 5, melt drips (§12.2B dropout bursts): ~30 % of 2-px lines (more with bass) let protected pixels look back along the axis
  and take the nearest bright texel with an exponential tail; length follows Sort Window Size, FFT band and bass; adds alpha.
- Both new ideas are off / on the base axis in Angular/Edge mode: with the per-pixel axis they hashed into confetti (first
  version, seen on renders). Angular drips run horizontally; Angular has no long-stride lines.
Rescues (both proved on HEAD; R1 changes the default picture)
- R1: `uv = gid/res` sampled texel corners. 1-px checkerboard with sorting off: HEAD flat 0.616 (std 0.000). Now texel centres,
  the whole picture is sharper.
- R2: Angular mode, default Edge Influence 0.5: `normalize(mix((1,0),(-1,0),.5))` = normalize(0). Test card with a red 6x6
  top-left corner: 558 red pixels along right edges of bright shapes on HEAD. Now falls back to (1,0).
JSON: description sentence. `params`, features untouched.
Open
- Drips over regularly spaced bright bars (the test scene's diagonal stripes) bridge them into a striped band.
- HEAD behaviour left alone: Angular mode is speckly (per-pixel axis); a held pointer and the 8 FFT columns vary span length
  per pixel, so spans crossing those boundaries are not exact permutations.

## Measurements
Thumbnail scene, defaults, mouse (.5,.5) up, audio .3/.2/.1, one frame at t = 4 (both shaders are stateless).

pixel-explode (384x224)
- HEAD -> new 25.0 % px, meanL .396 -> .379, meanA .920 -> .920.
- Idea 6 alone 24.6 % px; idea 7 alone 0.63 % px (the crater at the pointer; 0.95 % with idea 6 on, because squashed tiles open
  more gap). With both ideas disabled the colour output matches HEAD (0.00 % px), so the depth rescue does not touch the picture.
- Exercised (t = 17, params .85,1,.35,.8, held pointer off-centre, two clicks, audio .9/.7/.8): 56.5 % px, meanL .396 -> .376.
- Depth probe: HEAD gap 0.000 / resting tiles 0.612 / lifted tiles 0.824; new gap 1.000 / 0.410 / 0.118.
- Sliders min -> max (256x144), HEAD in brackets: Intensity 43.1 (43.0), Speed 33.9 (29.4), Scale 74.3 (73.7), Detail 21.7 (22.1).
- NaN 0 / no validation errors at all-0 and all-1 (t = 300, held, corner clicks).

pixel-sort-glitch (768x448)
- HEAD -> new 21.7 % px, meanL .430 -> .433, meanA .884 -> .885. Rescues alone (both ideas disabled) 19.8 % px, meanL .429.
- Idea 4 alone 2.14 % px; idea 5 alone 2.14 % px (small share of this mostly smooth test photo; both obvious in crops at bright
  edges). FFT bins at 1.0 on the textured card: 55.7 % px change vs FFT 0 (HEAD 32.8 %), vertical mode.
- Angular mode exercised (t = 17, held, click, audio .9/.7/.8): 26.5 % px, meanL .433 -> .442.
- Sliders min -> max (384x224), HEAD in brackets: Threshold 21.1 (15.9), Direction 8.2 (7.0), Window 12.0 (7.5), Edge 16.0 (15.3).
- NaN 0 / no validation errors at all-0, all-1 (t = 300, held, clicks) and threshold 1.

Timing (SwiftShader, load average 30-50 from the other forks; HEAD / new / HEAD-copy control alternated per frame)
- pixel-sort: four rounds (384^2 x1, 256^2 x3), min ratio 1.01 / 1.02 / 1.43 / 1.14 (control 0.93 / 0.98 / 1.29 / 1.14), paired
  median 1.02 / 1.26 / 1.02 / 0.87 (control 0.98 / 1.19 / 1.05 / 1.02) -> about 1.0-1.1x.
- pixel-explode (192^2, four rounds, final code): min ratio 1.18 / 1.18 / 1.18 / 0.94 (control 0.97 / 1.02 / 1.19 / 1.04), p25
  1.18 / 1.24 / 1.27 / 1.01 (control 0.93 / 1.06 / 0.99 / 0.94), paired median 1.18 / 1.10 / 1.10 / 1.02 (control 0.88 / 0.97 /
  1.17 / 0.94) -> about 1.1-1.2x. The first version (cos per tile) measured min 1.21 / 1.31 / 1.35 / 1.48, hence the trim.

Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. Saved `params` and features identical to HEAD.
