# Notes: Christmas + Weeks on Fire second pass (2026-12-20)

Cards: `BRIEFS.md` (written before any WGSL edit). There are 14 ideas across 4 files and no rescues. Saved params are byte-exact in all four JSONs (checked by parsing before and after); the JSONs only gained words in `description`. There are no new params: the uniform has only `zoom_params.xyzw`, all four are saved, and `extra_params` has no engine wiring. Every idea rides an existing slider, audio, the pointer or existing state.

## Ideas in the diff

### gen-snowglobe-refraction
- 1 Chromatic Fresnel rim dispersion. The `disp` term gains `0.12·pRefract·(1−nz)²`, and a `spectral()` band sits inside the rim (red outermost), brightest facing the lamp. Refraction 0 removes both.
- 2 Lens caustic: a `// Idea 2` block on the table, using the ball-lens focal length `f = nR/(2(n−1))` from Refraction. It has a red-outside chromatic ring, and E sloshes it (offset, blur, 5 lobes). The plinth occludes it.
- 3 Spindrift: a `// Idea 3` block over the drift crest, driven by treble/mids/E. Mids also erode `hNew`.
- 4 Drag-handed vortex: `spin` comes from the cross product of the pointer's offset and the drag velocity, smoothed and stored as `spin + 2` in A(2,0).r (0 = unset → +1 = HEAD direction). `swirl += E·dt·2.6·spin`.
- A packing: HEAD's, plus A(2,0).r. Row 0 never carried drift reads (`rowY = max(y, 1)`), so the texel was free.

### gen-gingerbread-sdf-village
- 1 Chimney smoke: `chimneyTop()` inverts `lotAt`'s frame for the existing chimney box. There is one plume per built lot: the ray's closest approach to a wind-leaning axis, with curl offset, puffs and wisps, occluded by `sceneT`, and hazed like the scene. Scales with Window Glow.
- 2 Frosted windows: fern-ragged edge frost plus a flickering candle Gaussian low in the pane, its σ widened by frost. Muntins and `flick` are kept.
- 3 Parallax snow: six planes (two far planes added with the same formulae). The shift is `1.6·az·(1 − 9/D)` with a nominal radius (no slider times time). The occlusion test is kept.
- 4 Audio twinkle: `glintMask` on roof frost (not sprinkles) and wall icing, moon-weighted, amplitude `0.5 + 3·treble`, constant rate. `ringPulse` is a bass wave rolling outward ring by ring, applied to window emission and window spill.

### gen-laser-snake-edge-crawl
- 1 Phosphor trails: a non-advected afterglow in A.b (τ 2.6 s, 4-tap bleed), drawn teal where the live snake is not, scaled by Spill & Beams. Multiplied by the face guard.
- 2 Coil forks: two strands at ±A·sin(arc·0.2 + 7t) across the edge normal, sampling the field, in the counter colour of the sampled id. Gated by max(bass-onset env, 0.55·drop) and by near-edge gradient.
- 3 Beam lock-on (guard off): held pointer, or the newest click for its drop. The samples run outward from the target through the pixel, so each beam is an exact snake→target ray. There is a reticle at the target.
- The `_wof.wgsl` guard (default off), drop envelope, rear and fan beams, and the backyard fallback are untouched.

### gen-wof-porchlight-laser-duel
- 1 Motes and moths: dust in slow Lissajous loops inside 26-per-height cells, lit by `rays` and lamp falloff; three moths on wobbling orbits with wing-beat glints. Porch side × lamp power (stutters with the volley).
- 2 Interference + sparks: `cos(pathDiff·k_rgb)` fringes with `pathDiff = |x−lamp| − |x−rig|` (hyperbolas), amplitude ∝ √(lasers·porch), in the seam band. Sparks in seam space spit out on both sides in falling arcs, denser on the volley.
- 3 Aimed volley parry: the fan blends toward the aim (a click for its volley, the held pointer when the guard is off). A parry flare sits at the aim, or on the front if the aim is past it; a click's ring expands.
- Found while testing: SwiftShader returns π for `atan2(-0.0, +x)`. The aim angle therefore uses `atan2(y, x) − π`, wrapped, so it never depends on the sign of a zero.

## Proof (SwiftShader minirender, 256 px, 30 frames to t = 3, default params; T0 = 600 runs at default and max sliders with audio 1/1/1 and a click)

| render | HEAD meanL | new meanL | px moved (>3/255) |
|---|---|---|---|
| snowglobe gen | 0.207 | 0.211 | 7.1 % |
| snowglobe img | 0.293 | 0.296 | 7.4 % |
| gingerbread t=3 | 0.402 | 0.402 | 4.2 % |
| gingerbread T0=600 | 0.442 | 0.443 | 3.9 % |
| laser snake gen | 0.094 | 0.097 | 6.8 % |
| laser snake img | 0.412 | 0.413 | 1.9 % |
| porchlight duel gen | 0.115 | 0.121 | 9.8 % |
| porchlight duel img | 0.493 | 0.497 | 9.3 % |

nan 0 and verr null in every run, including T0 = 600 and max sliders. The ideas that are event-driven (shake, drag, audio, click, hold) were checked with MPATH, RIPPLES and audio runs, and each was seen in the PNGs.

Gates: naga-wasm 4/4 valid; `wgsl_precommit_gate` 4/4; `audit:extrabuffer` pass (no extraBuffer use added); `audit:dead-sliders` 0 new; `verify:shaders:fix` all 11 gates pass; the ledger records a late baseline for the Dec 13 versions, then the upgrade.

## Limits
These are SwiftShader stills at 256–512 px. The motion (smoke curl, phosphor fade, coil braid, moth flight) and the real-GPU look are not checked, and thumbnails are stale. Spindrift is subtle against the village's own snow at low resolution.
