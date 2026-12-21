# Notes: gen-laser-harp-haze re-upgrade (2026-12-21)

Card: `BRIEFS-gen-laser-harp-haze.md`. Three ideas. Saved params byte-exact; `description` extended only. No new params.

## Kept verbatim
String geometry and count, per-third tints and bands, travelling pluck, held-pointer pick, click and segment `hit`, fog = decayed previous glow, face guard (beams only, default 0), stage fallback, ACES, alpha, depth. The only non-idea edit is renaming the loop variable `u` (which shadowed the uniform) to `uS`; values unchanged.

## Ideas in the diff
- 1 Plucked standing wave (`stringWave`, `// ── Idea 1`): modes 1 and 2 (`sin(n pi v)`, weights `sin(n pi vm) / n^2`, rings 0.9 s / 0.56 s), fundamental `3 * 2^(s/8)` Hz so it rises an octave across the harp. Triggers: strum on a click or the segment hit with a 35 ms stagger (ages from `dropLastHit()` and the segment phase, no state); the pointer cutting a beam (sign change of the pointer's side of the string between this frame and last, crossing point sets the pluck point, speed sets the amplitude). State: A(1,0) = previous pointer, A(2..10,0) = per-string pluck records, tagged 0.4217. Neighbours add 22 % of the second mode, 45 ms late. The core is drawn along the displaced curve; the glow widens by `1.1 * envelope` and keeps its energy (`fogW / fogWs`).
- 2 Haze-pocket scatter beads: four nodes per string, one per quarter, jittered inside the quarter so a pixel needs only its own; lit by `pockets()` (domain-warped sine field, drift `t * rate + k * bass`); white-hot core, soft halo in the beam tint, thin R / G / B ring, short cross spikes. Not a ghost chain.
- 3 Bass billow: the fog read is advected (four exact loads, manual bilinear) along a rising, curling field: `(0.012 + 0.18 * bass)` screen heights per second at 60 fps (no delta time uploaded), and bass blooms the haze inside the pockets.

## Performance, and what changed during the work
A first cut ran 363 ms per frame against HEAD's 30 (384 px, SwiftShader): a four-iteration bead loop with PCG-hash noise. Fixes: early-out in `stringWave`, one node per string instead of a loop, sine-field pockets instead of hash noise. Final: 15 -> 50 ms at 256 px, 30 -> ~110 ms at 384 px (about 3.3x on a CPU rasterizer; HEAD is a very cheap shader, and the cost is loop iterations and 15 texel loads, which a GPU does not mind). A first billow (0.04 + 0.5 bass, swirl 0.9) smeared the whole harp upward and sideways at moderate audio, and the beads read as target rings; both retuned.

## Proof (SwiftShader, 384 px, 90 frames to t = 6, defaults)
Silent-ish audio (0.3, 0.25, 0.2): 32.9 % of pixels move > 0.02, 12.0 % > 0.1, meanL 0.211 -> 0.221 (beads, a faint rise of the haze). A click 0.1 / 0.3 / 0.7 s old shows the cores bending into arcs under blurred spindles, the neighbours rippling. Pointer sweeping 0.30 -> 0.55 across the strings: the strings it has cut ring, the others do not. **Face guard exactness** (Face Radius 0.6, strum running): max |new - HEAD| over 27,022 pixels inside the ellipse = 0.0. nan 0, no validation error, T0 = 600 meanL 0.223 vs 0.221, SRC=img nan 0. Sliders 0 -> max, % moved > 0.02 at 192 px: Strings 47.8, Haze 53.4, Strum 4.6 (4.7 at HEAD: Strum mostly acts on hits), Face Radius 46.3.

## Limits
String vibration is drawn at 3-12 Hz, a readable stand-in, not audio rate. The pointer pluck needs the pointer to move between frames; a stationary pointer on a beam does nothing. Eleven texels on row 0 carry no fog.
