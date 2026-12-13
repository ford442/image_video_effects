# Notes: gen-ethereal-glass-flora-terrarium re-upgrade (2026-12-13)

Card: `BRIEFS-ethereal-glass-flora-terrarium.md`.

## Kept verbatim
`glassBranch`, the flora and pollen SDFs, the chromatic raymarch and interior march, all six
earlier ideas, fog, persistence, A = ACES display RGBA. The four saved params are byte-exact
(the JSON only gained words in `description`), so old presets load the same.

## Ideas in the diff (no new params: all four slider slots are taken)
- Idea 7, moss substrate bed: `cushion` in the flora loop of `map()`, `mossBump` / `moss` after
  the pollen loop (`mat = 3.0`), the `hitMat > 2.5` shading branch (`pool` under each root,
  sporophyte `capsule` glints), and `mossNormal()`, an analytic normal so a moss hit does not pay
  for the six-call `calcNormal`. Flora Density sets how many roots pool; Nectar Glow sets how
  bright the pools are.
- Idea 8, condensation rivulets: `condensationRivulets()` (36 lanes, about 45 % live, constant
  speed), used where the dome is shaded; it wipes the beads along the trail and adds a sheen and
  a leading bead.
- Idea 9, humid-air pollen bloom: `pollenD` in `MapResult`, `pollenHalo` gathered in the main
  march, added once after it (gold, brighter on treble).

## Rescues in the diff
- R1, pointer well: `mousePos` is now the world point under the pointer on the plane through the
  terrarium centre facing the camera. Proof, with the camera's pointer terms pinned so only the
  well differs (320 px, 4 frames, well on vs well at infinity): HEAD moves 0.4 % / 0.8 % of
  pixels for a pointer at (0.2, 0.3) / (0.8, 0.7), and the change sits on the wrong side
  (centroid x 0.53 / 0.32). After: 6.1 % / 7.3 %, centroid x 0.39 / 0.58 and y 0.47 / 0.54,
  so the stems and pollen now lean toward the pointer.
- R2, mist ring centre compared in screen space (`vec2(uv.x, 1 - uv.y)`).
- R3, mist ring `pow(negative, 2.0)` squared by multiplication.

## Sliders (JSON min to max, 224 px, 8 frames, % of pixels moving more than 2 %)
flora_density 14.1, nectar_glow 10.9, refraction_index 5.9, time_warp 65.9.

## Cost
wgpu on lavapipe (Vulkan on CPU), 256 px, 24 frames, 6 interleaved rounds: median 1.43 x HEAD.
Almost all of it is the moss floor: rays below the horizon used to leave early and now march down
to the turf. Before `mossNormal()` it was 1.9 x. Worth a look on a real GPU.

## Proof limits
Rendered with wgpu on lavapipe (llvmpipe), procedural mode, 512 x 288 at t = 4 and t = 8 with the
pointer held, plus t = 600 with audio and a click, and all params at 0: nan = 0 throughout.
A real-GPU look at full size is still needed.

## Open, not changed
- Time Warp multiplies absolute time in the camera orbit and bob, so moving that slider late in a
  session jumps the camera. A fix needs a stored phase, and A holds display colour with no free
  channel. Left for Noah.
