# NOTES — fork D (neon-edge-glow, luma-topography)

Cards and the §12.1 answers: `BRIEFS-forkD.md`. Scratch (renders, variants, diff script): `/tmp/claude-0/s/907437674025/scratchpad/d/`.
All renders: `agents/mr_wide.mjs`, 384x224, thumbnail scene, JSON default params, mouse (0.5, 0.5) up, audio 0.3/0.2/0.1, 8 frames to
t=4 unless stated. "moved" = % of rgb-panel pixels with max channel difference > 3/255 against the comparison named; PNGs are linear
(the app presents them brighter). SwiftShader only: no real-GPU visual QA is claimed.

## luma-topography (3rd pass; Upgraded 2026-05-17, 2026-11-21, 2026-12-06)

KEPT VERBATIM: forward-difference normal, depth-aware lamp height, Blinn-Phong diffuse + spec, `1/(1+5d)` attenuation, warm lamp
colour, click fill-light flashes, elevation contours (intermediate), valley shade, ACES, alpha formula, the four param roles.
A PACKING: ACES display RGBA (unchanged). Params untouched; no new params.

RESCUE R1 — inert spring (not an idea, not counted). `extraBuffer[133..138]` held the spring state; `writeExtraBuffer` zeroes all 256
floats every frame, so every frame took the "init" path: `sPos = mousePos`, `sVel = 0`, `accel = 0`, and every other thread used
`lightUV = mousePos` anyway. The lamp was always the raw pointer. Proof: the file with the block removed and `lightUV = mousePos`
renders **0.00 % moved, meanAbs 0.00** against HEAD at the default pointer and along a moving/pressed path
(`MPATH=[[0.2,0.7,0],[0.8,0.3,1]]`), rgb and alpha. A stateless spring is impossible (needs pointer history; A is display colour with a
semantic alpha). The header `Ideas:` keeps the words "spring-weighted light" and carries a REPAIR clause saying it never ran.

IDEAS (all cartographic, no §12.2 row):
- 3 Imhof sky-light hillshade: flat `ambient` -> `ambient * skyShade`; four fixed azimuths at 45 deg (NW .4, W .2, N .2, NE .2), each
  normalised so a flat pixel reads exactly 1 (flat = HEAD's ambient), gain 1.6, clamp 0.15..2. `ambient = 0` still means no sky light.
  Alone: **20.5 % moved**, meanAbs 3.9.
- 4 Hypsometric layer tint: stepped by the contour band index, three stops (cool lowland / ochre uplands / pale peaks), 28 % into the
  albedo before lighting, step eased over the last 12 % of a band. Alone: **10.0 % moved**, meanAbs 1.9.
- 5 Index contours: every 5th contour (nearest band edge number % 5 == 0) gets extra ink and width; alpha +0.05 on those lines.
  Alone: **1.95 % moved**, meanAbs 0.24 (quiet on this dark scene: only luma ~0, ~0.48, ~0.95 at 10.5 bands; more lines at other
  Relief Height values).
Together vs HEAD: 33.8 % moved, meanAbs 5.0, meanL .171 -> .165 (a touch darker: NW-lit slopes facing away fall into shadow);
alpha 1.9 % moved, meanA .208 -> .209. Reads as an engraved relief with a cool sky and warm horizon; the silhouette gets a dark
shadow edge.
Sliders min -> max (others at default), % moved: Relief Height 60.2, Light Intensity 87.1, Shininess 97.2, Ambient 99.2.
T0=600 + audio .8/.6/.5 + two click ripples + moving/pressed pointer: nan 0, no artefacts at 2x.
Time (mr_ab, 384, 24 cycles, 3 rounds, HEAD / HEAD-copy / new, paired-median ratio vs HEAD): control 1.07-1.10, new 0.90-1.11, so
~1.0x (noise on a box at load ~45-55; the added work is a handful of ALU ops and the dead extraBuffer block is gone).
Gates: precommit 1/1, naga-wasm 1/1, audit:dead-sliders 0 new, audit:extrabuffer 0 new violations.

OPEN CALLS (luma-topography)
- Depth sign: `pixelPos3D.z = luma*0.2 + depth*0.1` with the comment "near geometry rides higher" is the wrong way round under 0 = near,
  but a missing depth map reads 0, so flipping it moves the no-depth default lamp tilt. Not changed.
- Texel-corner sampling (`uv = gid/res`) makes the normal from corner-averaged differences; texel centres would sharpen the relief.
  Not changed (every pixel would move).
- `IMHOF_GAIN` 1.6 and `LAYER_MIX` 0.28 are one-line knobs at the top of the file if the real-GPU look is too strong or too weak.

## neon-edge-glow (3rd pass; Upgraded 2026-09-11, 2026-11-15, 2026-12-06)

KEPT VERBATIM: 4-tap edgeMag, `neonSpectrum` / `mercurySpectrum` (byte-identical), mains flicker formula, tube core + dark sheath,
striations, ring-gather spill, `sq()` rescue, electrode sputter, chromatic base, haze, bloom ring, alpha formula, the four param roles.
A PACKING: ACES display RGBA (unchanged). Params untouched; no new params.

RESCUE R2 — dead hue zones (not an idea). The sweep `tubeT = fract(neonTint*0.8 + x*2 + t*0.08)` covers 0..1 but `neonSpectrum` is
live only for ~0.17..0.84 (lines at .35/.52/.68): max channel at tubeT .00/.05/.10/.15 = 0.000/0.002/0.011/0.053 and at
.85/.90/.95/1.00 = 0.057/0.021/0.006/0.001, so ~30 % of the sweep emitted nothing (three moving vertical bands at the default, the
dark sheath still dimming the photo there). Render proof on HEAD (edge-rich synthetic source `SRC=tex`, 16 column bins of 24 px):
mean brightness dips to 0.476-0.51 in the dead bins (1-3, 9-12) against a flat ~0.63 for the same shader with the hue forced to
0.45; the new file is back to 0.57-0.68 in those bins. Fix: a magenta line (0.50, 0.04, 0.38) centred on the wrap point,
Gaussian width .13, fills the gap (red > green > blue > magenta > red). Sweep and spectrum unchanged, live columns shift by < 0.05.
A first attempt (ping-pong the whole sweep over 0.22..0.80) moved 93 % of pixels; the bridge moves 33 %.
**The default picture changes loudly**: rescue alone 33.2 % moved, meanAbs 8.3, meanL .498 -> .511 (the spill pool and glow
bands in the old dead columns now take colour); alpha unchanged. Say so in the PR.

IDEAS:
- 3 White-hot tube core (§12.9 M "tube core and halo"; not a saturated row): above edgeMag .16 -> .42 the line + core + glow emission
  desaturates toward a warm white keyed to its brightest channel (energy kept); spill, bloom ring and sputter keep the gas colour.
  Alone: **6.7 % moved**, meanAbs 1.9 at 384x224 (more at 384 than at real size: edges are sharper per pixel).
- 4 Rolling-shutter mains band (domain-native): `1 + 0.30*cos(2*pi*(1.5*uv.y - 0.3*t))` scales line, core, glow, spill, bloom ring,
  sputter and the alpha excitation, never the photo. Spatial and slow (0.3 Hz per row, constant rate), so no full-frame strobe.
  Alone: **26.7 % moved**, meanAbs 3.2; alpha 4.3 % moved (meanA .252 -> .254).
Together vs HEAD: 51.0 % moved, meanAbs 12.0, meanL .498 -> .518 at 384x224; at 960x544 (4 frames) 43.9 % moved, meanAbs 8.8,
meanL .492 -> .506, and the white cores are much subtler there (the "beaded" look at 384 is the 14 px striation band scaled to 3 px).
Sliders min -> max, % moved: Edge Strength 65.5, Glow Radius 28.1, Neon Tint 88.3, Intensity 98.6.
T0=600 + audio .8/.6/.5: nan 0 (HEAD vs new there: 55.9 % moved, same character).
Time (mr_ab, 384, 24 cycles, 3 rounds): paired-median new vs HEAD 0.97 / 1.01 / 0.97, control 1.03 / 1.38 / 1.01: ~1.0x.
Gates: precommit 1/1, naga-wasm 1/1, audit:dead-sliders 0 new, audit:extrabuffer 0 new violations.

OPEN CALLS (neon-edge-glow)
- The shipped "60 Hz mains beat" is `sin^2(60*pi*t)` sampled at the frame rate, so it aliases: ~constant at an exact 60 fps cadence,
  a ~10 Hz beat at 25 fps, a true 60 Hz flicker at 144 Hz, random frame to frame on jittery timestamps. It swings tube pixels by
  +-17..25 % (line .75..1.05, core .55..0.92). It is the previous pass's idea, so I left it; if photosensitivity matters, make it a
  slow beat or lower its amplitude. The new rolling band is the safe form of the same idea.
- `haze = exp(-depth*2)*...*mids` is nearer-is-hazier under 0 = near (<= ~0.1 added, scaled by mids). Not changed.
- Texel-corner `uv`: the spill taps already work around it with integer loads; moving the base `uv` would move every edge. Not changed.
- `HOT_CORE` (0.80) and `SHUTTER_AMP` (0.30) are one-line knobs at the top of the file; the white-hot thresholds (.16 -> .42) were
  set on the sharp-edged fixture and should be checked on a real photo on a GPU.
