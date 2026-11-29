# BRIEFS — fork D (parallax_depth_layers, soft-vignette-bloom)

Written before any WGSL edit. Scratch: `<scratch>/d/`.

Depth convention (checked in `src/services/depthEstimation/types.ts` `normalizeDepthMap`: `1 - (v-min)/range` over disparity): **app depth 0 = near, 1 = far**. `parallax_depth_layers` is already consistent with it. Harness note: for these two files I also render with a scene-matched depth map (`<scratch>/d/scene_depth.png`, harness copy `mrd.mjs`, env `DEPTHPNG`), because the stock two-disc synthetic depth hides silhouette behaviour.

## parallax_depth_layers

IDENTITY: the photo re-built as five depth slices that dolly-zoom around the cursor, with occlusion, rack focus, aerial haze, head-parallax and a lamp shadow.
KEEP VERBATIM: slider roles (near speed / far speed / aperture / fog), 5-slice front-to-back composite, two-phase sin² dolly crossfade, sliceColor defocus gather, rack focus at pointer, Beer-Lambert sigma, head shear, contact shadow, edge glow, extraBuffer[10] spin drive + mouseDown, alpha, A mirror, display ACES.

§12.1 interrogation
1. Real device: Disney/Fleischer multiplane camera + 2.5D compositing (rotoscoped depth mattes).
2. What does that process do that the shader does not? Mist/fog painted on its own glass pane between art planes (Bambi forest mist); in compositing, background light "wraps" over a foreground matte edge.
3. What state/structure already exists to hang it on? Per-slice `flowUV` (shear + noise), per-slice depth sample and zoom, the Fog slider, the slice depth probes.
6. Failure/signature of the device: mist panes drift at their own rate and are hidden behind nearer art; a hard matte with no wrap reads as cut-out.

ADD
  7. **Multiplane mist cels** — three drifting fog panes between the slices (depths 0.30 / 0.55 / 0.80), each depth-tested against the slice's own depth sample so nearer slabs hide it, attached to the slice's flowUV (so head shear moves it), density = Fog slider. Not a new slider, no extra fetch (one value-noise per pane).
  8. **Silhouette light wrap** — pixels on a nearer slab next to a brighter farther one pick up that background colour along the rim (screen-only, `max(far - near, 0)`).
Formula admission: neither is a §12.2 row (Beer-Lambert already on file; no row claimed).

RESCUES to prove / do
  a. Dominant-phase pop: edge glow + contact shadow read `uvD` = `select(uvB, uvA, w0 >= 0.5)` → they jump between zoom phases. HEAD proof (384², fog default, 0.8 ms step across w0 = 0.5 at t = 0.5): **12.4 % of px > 4/255, 5.8 % > 16/255**; control step of equal size 0.78 % / 0.10 %. Fix: blend both phases' edge terms in a window around w0 = 0.5.
  b. Depth is point-sampled while magnified 1–5×, so silhouettes / glow lines stair-step in zoom-sized blocks (visible as stacked jagged wires on the ridge in the HEAD render). Fix: bilinear depth via one `textureGather` per probe (same probe count).
Open (not changing): ACES-on-photo brightening (batch-53 open call); speed 0/0 still shows a 3× zoom (crossfade design).
A PACKING: display RGBA mirror (C unread). Unchanged.

## soft-vignette-bloom

IDENTITY: a photo through a cinematic lens — soft superellipse vignette that follows the cursor, bloom pyramid, streaks, flare, starburst, halation, dirt, rack-focus bokeh.
KEEP VERBATIM: bloom 3×(5×5) pyramid, streak, halation ring, lensFlare/starburst calls, dirt, bokeh DoF, superellipse shape and default falloff, haze, split tone, CA, grain, ACES, alpha rule, depth passthrough, slider roles/defaults.

§12.1 interrogation
1. Real device: a fast photographic lens + raw-converter vignette.
2. What does it do that the shader does not? Internal reflections form a ghost chain mirrored through the optical centre, imaging the actual bright sources; raw converters offer "highlight priority" vignetting, where clipped sources survive the darkened border.
3. Existing structure: `vignette` factor, `vignetteCenter` (optical axis), `bloomEnergy`, halation `selfHot`, Bloom Intensity slider.
6. Signature failures: ghosts sit over dark areas and split into colour fringes (dispersion of the glass).

ADD
  4. **Highlight-priority vignette** — where the pixel or its bloom is near clipping, the vignette is relaxed toward 1, so lamps / sky / specular bars glow through the dark border instead of being multiplied to black.
  5. **Optical-axis ghost chain** (§12.2F lens-flare ghosts, row owned by D) — three image-based ghosts `g = c + (c − uv)·sᵢ` of the real highlights, c = the vignette centre, per-channel Cauchy scale, added after the vignette (internal reflections are not mechanically vignetted). Gated by Bloom Intensity.

RESCUE
  - Vignette Strength 0 still crushes the frame edges to pure black (HEAD 384×224: pixels (2,112) and (381,112) = 0,0,0). Fix: below 0.5 fade the superellipse factor toward 1; **≥ 0.5 is arithmetically identical** (default untouched).
Report only (not changed):
  - `lensFlare` "ghosts" are three concentric blobs on the light (|uv − (L + k·d)| = |1−k|·|d|); left as is (it reads as the flare core), the real ghost chain is idea 5.
  - Haze weights `(1 − depth)`, i.e. strongest on NEAR pixels under the app's 0 = near map. Flipping it would make the slider dead with no depth map; user call.
A PACKING: rgb graded display, a = max(src α, bloom × vignette). Unchanged (C unread).

## Revisions after coordinator review (2026-11-29)
- parallax idea 8: silhouette light wrap → **head-lamp rim catch** (lamp-facing rim of a nearer slab lights warm; reuses the contact-shadow probe). Reason: cost cap. Not a §12.2 row.
- parallax idea 7: one bank field per pixel reused by the three panes (was one noise per pane).
- vignette idea 4: relax-the-vignette-by-source-luma → **capped soft ember** from a quadratic knee above 0.86 over the tight bloom taps. Reason: the first version read as a broken mask.

