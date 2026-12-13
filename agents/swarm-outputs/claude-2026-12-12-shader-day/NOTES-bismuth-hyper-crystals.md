# Notes: gen-bismuth-hyper-crystals re-upgrade (2026-12-13)

Card: `BRIEFS-bismuth-hyper-crystals.md` (committed before the WGSL edit). The file's
earlier ideas are numbered 1 to 7, so this pass adds Ideas 8 to 10.

## Kept verbatim
Fold loop and fractional growth, staircase term, nucleation seed, lineage colour, twinning
seams, Bragg flashes, oxide film, molten front, near-miss rim, camera, bounding-sphere
entry, temporal blend, A packing, all four saved params (byte-exact; JSON only gained
words in `description`).

## Ideas in the diff
- Idea 8, hopper hollowing: `steppedBox` adds `gHopper * pit`, a two-step recess that is
  deepest at each face centre (`mid` = in-face extent). `gHopper = 0.035 + 0.065 * growth`.
  The pit raises the SDF's slope by at most about 5 x gHopper, so the march step is
  `0.9 / (1 + 5 * gHopper)`; the fake AO normalises the step count back to HEAD's 0.9
  step so the crystal is not darkened by the extra steps.
- Idea 9, faceted specular: `nF = getNormal(p, max(0.06, dO * 0.004))`; mirror lobe with
  exponent `max(Specular * 400, 8)`, tinted 65 % by the film colour; Schlick sheen in the
  film's complementary phase.
- Idea 10, terrace-lip glints: `lip = |n - nF|`, a warm lobe on the fine normal.
- Emissive clamp (16) before ACES on the hit colour.

## Sliders
Complexity, ColorShift, GrowthSpeed and Specular keep their roles. Hopper depth follows
GrowthSpeed's cycle; facet sharpness follows Specular. No new params (four uniform slots,
all used).

## Proof
- naga-wasm: valid. wgsl_precommit_gate: pass. dead sliders: pass.
- No SwiftShader render: this cloud session has no Playwright browser and cannot download
  one. Watch on a real GPU for speckle on the hopper pits; if it shows, raise HOPPER_LIP.

## Open, not changed
- `growthPhase = time * GrowthSpeed * 0.1`, so moving GrowthSpeed jumps rotation and growth.
- Screen y uses `0.5 - uv.y` while 3b says the generator stage shows row 0 at the bottom.
