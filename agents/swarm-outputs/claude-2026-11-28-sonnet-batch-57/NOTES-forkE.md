# NOTES — fork E (monument, tortoise)

## Orientation (coordinator correction, confirmed in code)
`src/renderer/ShaderTemplates.ts`: `GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`, so storage row 0 is the
screen BOTTOM. `mr*.mjs` shows rows unflipped: judge gen-* harness PNGs flipped vertically.
**Both HEAD files were upside down in the app**, from earlier harness-based "rescues"
(909a624e added `uv.y = -uv.y` to the monument; e765a123 negated the tortoise `rd` y).
- Monument: removed `uv.y = -uv.y`. Mouse y (pointer top = camera high) was already right.
- Tortoise: `-uv.y` -> `uv.y`; ripple centre now `1 - rp.y` (HEAD rings were mirrored in the app).
  Pointer twist `(zoom_config.yz-0.5)*(2,-2)` already maps screen top to world up: kept.

## gen-brutalist-monument
Ideas (formula rows §12.2F, owned by E):
- 7 Henyey-Greenstein sun haze (g = 0.62) around the Sun Angle.
- 8 Rayleigh aerial perspective: per-channel extinction (0.76, 1.0, 1.4), alpha follows transmit.g.
- 9 Occupied bays: hashed lit windows on the slot core wall with soffit spill (domain-native).
KEEP VERBATIM: pillar/ground/octahedron SDFs and layout, floor-reveal slots, board lines, tie holes,
drip stains, pour joints, aggregate pop-out, step AO, slider roles, mouse orbit/height.
A packing unchanged: pre-ACES display RGBA; ACES on writeTexture.
Rescues (proof on HEAD: `<scratch>/e/bm_head_sheet.png`):
- Upside down in the app (above).
- Near black: constant sky (0.05,0.05,0.06), ambient 0.02, camera looking down at bare floor.
  Now eye-level framing, lit sky from Sun Angle, sky/bounce ambient.
- Black wedges/hatching on pillars: ray tunnelled into neighbour cells. Direction-aware cell-edge bound,
  with the flat floor met exactly along the ray (map() now also returns the floor-free distance).
- Phantom sheet on a roof ending inside a reveal slot (appears once framed): roof height snap <= 0.3.
- `time * (0.1 + mids*0.5)` teleported the orbit on mids changes: now `time*0.1 + mids*0.12`.
- Board-line / aggregate moire: footprint fade.
Default picture changes completely (intended).

## gen-prismatic-cyber-chrono-void-tortoise
Ideas (domain-native, no §12.2 rows):
- 7 Amber eyes with a nictitating blink (period 1/0.21 s).
- 8 Shear-lit dinoflagellate wake: 4 flippers x 4 puffs, brightness = stroke speed^2 at birth,
  occluded by the body; four flippers evaluated as vec4 lanes.
KEEP VERBATIM: anatomy, KIFS shell, bubbles, growth annuli, mottling, sutures, clock sweep, plankton
lanes, motes, ripple rings, slider roles, mouse orbit/twist/lean.
A packing unchanged: ACES display RGBA.
Rescues:
- Upside down in the app + mirrored click rings (above).
- Flippers/belly cut off in every pose (`tt_head_sheet.png`): tilt `-0.27`.
- Static patches on scutes (`tt_head_crop.png`): hex id was `p - gv`, differing per pixel in the last
  bits and feeding a chaotic hash. Snapped to the lattice index.
Left alone (HEAD behaviour, not touched): the abyss gradient is darker at screen top than bottom.

## Deviation from BRIEFS-forkE.md
The briefs blamed the tortoise speckle on the flesh/shell material pick. Wrong: debug views showed
geometry/normals/shadow smooth; the cause was the scute id. No material blend was added. Monument
rescues in the build also include the march bound, exact floor step, roof snap and distance hit threshold.

## Verification (SwiftShader only, no visual-QA claim)
384x224, 30 frames, t=4, defaults, mouse .5,.5, audio .3,.2,.1; px = max channel delta > 8/255:
- monument: meanL 0.091 -> 0.376, 100 % px differ.
- tortoise: meanL 0.159 -> 0.153, 37.6 % px differ (animal + wake; background identical).
Timing (mr_ab 256, 32-48 cycles, loaded box, load 4-11, ratios swing +/-0.2):
- monument p25 1.16-1.56 (median 1.32), paired-median 1.24-1.43 (median 1.30): AT the cap.
  map() calls per pixel counted: HEAD 33.3, NEW 28.5, so the SwiftShader excess is not march length.
  Spare trim if needed: hit threshold 0.35 -> 0.5 and AO 5 -> 4 taps (not applied; AO is HEAD's idea;
  AO change alone moved under 0.01 % px by > 8/255; threshold at 0.6 moved 2-3 % px on slot edges).
- tortoise p25 1.03-1.17, paired-median 1.10-1.14.
Swept in app orientation: `<scratch>/e/bm_app_final.png`, `tt_app_sheet.png`; blink `tn_eyes2.png`.
No NaN in any run. Gates: precommit, naga-wasm, dead sliders, extrabuffer all pass.
Not verified: real GPU, real app run.
