# NOTES — fork A (conv-structure-tensor-flow, spec-cooperative-edge-linking)

All renders/timings SwiftShader. No real-GPU visual QA. Timings taken at load average 15–25.

## conv-structure-tensor-flow
- Idea 3 brush-fibre noise LIC (`fibreNoise`, `licTap`, apply block): 3 px cells, same taps/weights, contrast-equalised by
  sqrt(arm), gated by boosted coherency and gradient energy (`orientAt` now also returns the trace); phase rides Flow Speed.
- Idea 4 flow-aligned DoG ink: 6 taps along `o.xy`, sigma 1 vs 1.6, negative lobe, gated by raw coherency.
- Formulae: none new from §12.2 (structure-tensor orientation already in the file).
- Kept verbatim: tensor window, eigenvector, disturb, rotation, arm length, midpoint re-orientation, palette, tint, alpha,
  ACES, A = display RGBA, params.
- Diff vs HEAD at defaults (thumbnail scene 384x224): 62.7 % of pixels (>8/255: 21.1 %). Ideas alone: fibre 62.3 % (19.3 %),
  ink 6.6 % (5.8 %). meanL .364 -> .353, meanA .188 -> .188.
- Cost: p25 1.00–1.12x, paired median 0.86–1.17x vs HEAD (3 runs, HEAD-copy control p25 0.92–1.01).
- Tuning: first pass read as dark scratches / black outlines; fibre and ink strength reduced after viewing crops.
- Rescues: none. Left as HEAD: orientation-hue patches where 8-bit quantisation steps in a smooth sky read as structure;
  mouse vortex is not aspect-corrected.

## spec-cooperative-edge-linking
- Idea 6 Canny hysteresis: weak = ridge pixel (axis NMS + peak prominence) above `thr * mix(0.78, 0.32, LinkRadius)`;
  joins the union; per-root atomic `chainStrong`; kept only on a flagged chain AND with 2 linked neighbours (1 at a tile
  border); drawn at 0.65 presence; terminals only on strong pixels.
- Idea 7 contrast polarity: bright side of each edge lifted, dark side deepened (from the Sobel taps); glow mode lights the
  bright side. REVISION vs brief: the briefed NMS "ridge core" was built, rendered, and dropped — on diagonal edges it
  read as dotted/braided speckle (both axis and directional NMS).
- Rescue R1 data race (HEAD read neighbours' labels while they were written): numpy sim, defaults, 6 passes — lockstep
  order leaves 20.7 % of edge pixels non-converged, sequential 0.1 %; double buffer + pointer jump 0.2 %. SwiftShader runs
  sequentially, so this changes nothing visible here; on a real GPU chain colours/sizes now match the converged result.
  Implemented as one 512-entry array, 10 passes, one barrier per pass; bit-identical to the two-array version.
- Rescue R2: Edge Glow was dead in colour modes 0/1 (HEAD p4 0 and 1 move 0.0 %). Now scales chain colour, exactly 1.0 at
  the 0.5 default: 8.9 % each.
- Rescue R3: Link Radius upper half was dead (HEAD p2=1.0 moves 0.0 %). It now also lowers the weak floor: p2=0 8.0 %,
  p2=1 2.5 %.
- Kept verbatim: gradient, strong threshold, link neighbourhoods and pass count, bridge pixels, size confidence, strobe,
  chain pick, 3 modes, hot-only ACES, A = (gradMag, chainId/256, isEdge, alpha) — isEdge now means "kept edge", nothing in
  this shader reads C.
- Diff vs HEAD at defaults 8.1 % of pixels (all >8/255). Ideas alone: hysteresis 1.8 %, polarity 8.0 %. meanL .340 -> .341,
  meanA .362 -> .365.
- Cost: p25 1.03–1.16x vs HEAD (HEAD-copy control 0.92–1.01). Was 1.2–1.35x before the barrier consolidation.
- Seams: no 16 px blocking seen from hysteresis; linking stays tile-local (HEAD), so a faint run whose strong anchor is in
  the next tile is dropped.

## Open calls
1. Edge linker looks different at a glance: edges read as a lighter/darker two-tone seam, a little paler than HEAD's flat band.
2. On grainy sources the extra links merge chains, so more of a tile shares one hue (id/256 colouring, HEAD formula).
3. Banded specular highlights show recovered ring fragments (they are real steps in the source). Lower Link Radius reduces both.

## Gates
naga-wasm 2/2; wgsl_precommit_gate 2/2; dead sliders 0 new; extrabuffer PASS. Extreme sweep (min/max sliders, held pointer,
ripples, loud/silent audio, t=0, t=600, 512x512, 256x144, glow/colour modes): 0 NaN, 0 validation errors, repeat run
identical, all four sliders move both shaders.
JSON: descriptions appended (both); `x-meta.upgrade.params` added to spec-cooperative-edge-linking; saved params untouched.
