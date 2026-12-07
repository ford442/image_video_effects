# BRIEFS — fork f10 (opus/cload-sweep-2)

## temporal-frequency-decomposition
FRAME GRAPH: single pass (standalone definition, `requiresHistoryRing`; not in multipassRegistry, no graph). A = writeTexture =
display RGBA: rgb = source·BaseBlend + ACES(glow), alpha = clamp(energy·2.5 + BaseBlend·0.3 + bass·0.2). The history ring
(binding 13) holds the FRAME'S FINAL OUTPUT (src/renderer/webgpu/frame.ts copies blitReadTex into the ring after the slots), so
with one slot C == ring age-1. Depth = source depth pass-through. HEAD never reads C.
IDENTITY: an 8-frame Hann/DFT "Fourier microscope" — still pixels dark-cancel, pixels oscillating at the tuned rate glow in a
phase-coloured, purity-gated glow over the dimmed photo.
KEEP VERBATIM: all 7 header ideas (Hann DFT, phase hue, DC detrend, Parseval purity, per-channel tint, 2nd harmonic,
zero-crossing tick), lens, pings, FFT voices, drive ceiling, params, A packing.
ADD:
 8. Analyser peak-hold (THE READ) — a spectrum analyser's display holds a tone's level after it stops and lets it fall
    slowly (peak-hold / phosphor decay). C.a carries last frame's energy (HEAD's alpha recipe, decoded exactly with this frame's
    BaseBlend/bass); heldE = prevE·0.92, E = max(energy, heldE) drives the glow and is written back into alpha → geometric fall.
    Validity: C.a ≥ 0.995 (foreign opaque picture / clamp) or ≤ base terms (zero C) → no hold; a lead cap (heldE ≤ energy + 0.08)
    stops a foreign alpha from painting a big glow; the held glow keeps this frame's hue/tone (no picture colours from C, so
    nothing of the photo is ghosted). Loop: the decaying held glow re-enters the ring as a monotone trend, which the DC-detrended,
    purity-gated DFT mostly rejects (gain ≪ 0.92) → bounded.
 9. Isochrone contours — optical mapping of cardiac waves draws isochrones: lines of equal oscillation phase. Thin lines where
    the DFT phase crosses multiples of 1/8 cycle (skipping the existing ±1/4 zero-crossing tick), only on clean tones
    (glowTone) with energy, so a travelling wave shows its wavefronts marching across the frame. Darken-mix in display space.
FORBID: full-frame trails, picture ghosts from C, new springs/ripples, palette swaps.
§12 admission: 8 = §12.9 I-adjacent (held envelope in history; the "Envelope in history" K row in a channel HEAD already uses for
energy); 9 = domain-native (optical mapping isochrones). No saturated rows.
RESCUES: none planned (HEAD harness render: with the 1-layer dummy ring the DFT is 0 → base only; private harness adds an 8-layer
ring fed from writeTexture + a flickering source patch).

## conv-structure-tensor-flow
FRAME GRAPH: single pass (standalone image definition; spectral-flow-structure only cites it as a code-chunk source). A =
writeTexture = ACES display RGBA (orientation palette × LIC, photo mix, fibres, DoG ink), alpha = LIC·coherency coverage.
Depth pass-through. HEAD never reads C. The picture animates every frame (flow rotation time·0.2·Flow Speed, fibre phase).
IDENTITY: structure-tensor orientation hue + LIC streaks + brush fibres + DoG ink on the photo.
KEEP VERBATIM: all 6 header ideas, tensor/eigen/LIC code, params roles, A packing.
ADD:
 7. IBFV dye advection (THE READ) — van Wijk's Image-Based Flow Visualization, the temporal partner of LIC: last frame's image
    is advected along the (animated) flow and blended with the fresh frame, so streaks are carried and lengthen along the
    flow over time. C read at uv − animatedDir·1.5 px (clamped, exact textureLoad), display space; blended with
    k = 0.45·coherency gate × similarity gate (|ΔL| < 0.08..0.25 → only history close to the current picture is accepted:
    zero C, a foreign picture or a hard change are rejected → no ghost/fade-in; ink edges cannot be dragged far).
 8. Shi–Tomasi corner pins — the minor eigenvalue λ2 = trace·(1−c)/2 marks corners where the flow has no direction; light them
    as small warm-white pins (no extra taps: trace and coherency are already computed).
FORBID: generic full-frame mix, spring cursor, palette swaps.
§12 admission: 7 = §12.9 I (one-step advection of history along the field; LIC/flow-native), 8 = §12.2A tensor-native (not
saturated).
RESCUES: none planned.
