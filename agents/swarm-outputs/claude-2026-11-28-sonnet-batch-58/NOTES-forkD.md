# NOTES — fork D (parallax_depth_layers, soft-vignette-bloom)

Scratch: `<scratch>/d/` (`q_sheet.png`, `q_rim.png`, `f_sheet.png`, `f_crop.png`, `g_sheet.png`, `ev_p.sh`, `tim_p.txt`, `tim_v.txt`, `scene_depth.png`, `mrd.mjs` = `mr_wide.mjs` + env `DEPTHPNG`, `diff.py`). Renders use the thumbnail scene with a hand-made scene-matched depth map (0 = near) unless stated. SwiftShader only; no real-GPU visual QA.

## parallax_depth_layers

ADD (both findable, `// ── Idea n:` comments + header `Ideas:`):
- Idea 7 — multiplane mist cels: 3 panes (depth 0.30/0.55/0.80), depth-tested per slice sample, density = Fog. One drifting bank field per pixel reused by all panes (middle pane takes its complement). Alone (512², t = 4): **76.8 % px > 4/255, 55.7 % > 16/255**, meanL 0.304 → 0.349.
- Idea 8 — head-lamp rim catch: where the map one step toward the pointer lamp is farther (`gO > gC`), the slab's facing rim lights warm; opposite polarity of the contact shadow, reuses its probe (0 extra fetches). Alone: **1.60 % px (1.15 % > 16/255)** at centred lamp, 3.0 % with lamp at (0.15, 0.15) 768×448. Edge-local and subtle (`q_rim.png`).
- REPLACED after review: the back-light wrap (extra probe + colour fetch) kept the file over the cost cap.
- Orientation checked against app depth 0 = near, 1 = far: mist shows where sample depth > pane depth (behind it); rim where lamp-side neighbour is farther; shadow where centre is farther.

RESCUES
- Phase jump: HEAD, 384², 0.8 ms step across w0 = 0.5 (t = 0.5): **12.4 % px > 4/255, 5.8 % > 16/255**. New: **0.54 % / 0.00 %** (next step on the same slope 0.58 % / 0.00 %). Edge/shadow/rim blend over w0 0.42–0.58.
- Stair-stepped silhouettes (point-sampled depth magnified 1–5×): bilinear depth via `textureGather`; edge gradient comes from the same footprint (windowed 6f(1−f)), so HEAD's two extra gradient probes are gone.

KEEP VERBATIM held: slider roles, 5-slice composite, two-phase crossfade, sliceColor taps, rack focus, Beer-Lambert, head shear, contact shadow constants, extraBuffer[10] spin + mouseDown, ACES. Slice 0 now skips its jitter noise (it was multiplied by layer depth 0: identical output).
A PACKING: unchanged display RGBA mirror (C unread). Alpha: HEAD slab alpha, raised by mist × 0.5.
Diff vs HEAD at defaults (512²): scene depth 77.1 % px (58.2 % > 16/255), meanL 0.300 → 0.349, meanA 0.523 → 0.560; stock two-disc depth 69.6 %, 0.332 → 0.369. Fog 0 (rescues + rim only) 3.98 % px. **With no depth map (all 0) output is identical to HEAD** (0.00 %).
Sliders 0→1 (% px > 4/255, 256², t = 4.3; integer t aliases x/y): Parallax 51.4, Layer Density 37.0, DoF 50.1, Fog 100. NaN 0.
Timing (`mr_ab` 384, 50 cycles, 5 rounds, alternating order, load 4–6): **within cap** — ratio to HEAD min 0.94/1.02/1.18/1.00/1.31, p25 1.03/1.09/1.08/1.14/1.08, paired 1.02–1.10. HEAD-copy control min 0.77–1.20, p25 0.84–1.07 (the one 1.31 min sat next to a 1.20 control). Previous version: p25 1.35–1.44.

## soft-vignette-bloom

ADD:
- Idea 4 — highlight-priority vignette (reworked after review): the tight bloom scale accumulates a quadratic knee above luma 0.86, tapered over its 5×5 grid; a near-white ember of at most 0.15 scene-linear is added in the darkened border, fading with distance past the iris edge. Measured in HEAD-black pixels (768×448): **max +0.127 display luma**, 1.9 % of frame. Alone: **7.0 % px (3.1 % > 16/255)** at 512², 4.3 % (1.5 %) at 768×448. Zero at Strength 0.
  - Rejected first version (relaxed the vignette from source luma): hard-edged near-source-brightness cut-outs.
  - Residual: tap spacing shows as faint horizontal striation on the far-corner title embers at 3× zoom (`f_crop.png`).
- Idea 5 — optical-axis ghost chain (§12.2F): 3 mirrored image-based ghosts through the vignette centre, per-channel Cauchy scale, 2 aperture taps per channel (18 taps), flux bright-pass, × Bloom Intensity, added after the vignette. Alone: **7.4 % px (4.9 % > 16/255)**.

RESCUE
- Vignette Strength 0 left pure-black edges (HEAD pixels (2,112), (381,112) = 0,0,0). Superellipse factor fades out below 0.5; ≥ 0.5 unchanged. At strength 0 the frame is bright/washed: that is HEAD's bloom + falloff gain with no vignette.

KEEP VERBATIM held: bloom pyramid, streak, halation, lensFlare, starburst, dirt, bokeh, haze, split tone, CA, grain, ACES, slider roles.
A PACKING: unchanged; alpha rule now also includes ghost light (`max(src α, bloom×vignette×2, ghost)`).
Diff vs HEAD at defaults (512²): 14.3 % px (8.0 % > 16/255), meanL 0.225 → 0.237, meanA 1.0. With both ideas disabled: **0.00 %**.
Sliders 0→1 (256²): Strength 91.6, Radius 53.3, Haze 42.4, Intensity 58.2. NaN 0.
Timing (`mr_ab` 256, 40 cycles, 5 rounds, load 5–10): **within cap** — min 0.89/1.13/1.36/1.19/1.13, p25 1.03/1.10/1.17/1.30/1.16, paired 1.05–1.18. Control min 0.75–1.23.

JSON: descriptions appended (updated for the reworked ideas); `x-meta.upgrade.params` added to soft-vignette-bloom (additive). `params` and `features` unchanged.

Gates (re-run after the fixes): precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass. (Gate runs regenerated `reports/*`; left for coordinator.)

## Open calls
1. Rim catch is subtle (1–3 % of px); gain is the `vec3(0.36, 0.21, 0.07)` term.
2. Mist is the big default-look change (Fog 0.2). Strength = the `1.5` in `paneA`.
3. soft-vignette haze weights `(1 − depth)` = strongest on NEAR pixels under the app's map. Not changed (flip would kill the slider with no depth map).
4. soft-vignette `lensFlare` "ghosts" are three concentric blobs on the light, not ghosts. Left in place.
5. Parallax speed 0/0 still shows a 3× zoom (HEAD crossfade design).
