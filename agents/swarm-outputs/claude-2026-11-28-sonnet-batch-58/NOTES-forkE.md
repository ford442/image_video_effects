# NOTES — fork E (vhs-chroma-bleed, gen-neon-lotus)

All measurements on SwiftShader; no real-GPU visual QA. Probe renders in `<scratch>/e/`.

## vhs-chroma-bleed

**Rescue.** HEAD per-row `microJitter` was a vertical offset of ±0.5·Noise·(1+treble) UV (±11 % of frame height at the default 0.2), turning the picture into row garbage; Noise 0.2 → 0 changed 67.6 % of pixels. Now ×0.02 (the original 9cebb6af used ×0.02 on its line jitter). **Default picture changes loudly** (HEAD → rescue-only 62.4 % of pixels > 8/255, meanL 0.365 → 0.364). Noise slider scales jitter, grain, head-switch skew and the new flag, bar and dropout strength (Noise 0 = no bar, faint flag, few dropouts).

**Ideas (all in main path, `// ── Idea n` comments; header numbering continues from the five HEAD ideas, whose comments are unchanged):**
1. Top-of-field flagging (§12.2B sync-pulse timing): exponential PLL-recovery skew on the first ~17 tape lines, whole-line (`timeBase`).
2. Rolling mistracking bar (§12.2B sync-pulse timing): band rolls at a rate set by Jitter Amount, saw-tooth tear, FM snow dashes, chroma killed 65 %.
3. Dropout comets + 1H compensator (§12.2B dropout bursts): sparse tape-line segments with exponential tail; picture underneath repeats the line above; bass raises the rate.

**Kept verbatim:** 4 params and roles, colour-under taps, cross-colour, chroma-drop rows, head-switch band, peaking, CA/tracking/scanline/vignette/warmth/roll-off/block/band helpers, ACES, source alpha, depth passthrough, pointer push.
**A packing:** ACES display RGB + source alpha (never read), unchanged. No history, no extraBuffer.

## gen-neon-lotus

**Rescues.**
- Petals were circular arcs (`cos(localTheta·0.5 + phase)` with localTheta only ±π/nP): flat disc with hue wedges. Outline now `base + (tip − base)·sqrt(1 − |lat|)` over the petal's own sector; shared notch radius; hue blends across the notch.
- Pointer lean and click rings were vertically mirrored in Generative present. Ripple at screen (0.25, 0.2): HEAD diff centroid y = 0.68, new 0.32.
- Bead seed taken from the wrapped sector (HEAD split a bead at the atan2 cut).
Flower/pad sizes, whorl scales and all colours unchanged.

**Ideas:**
1. Apex-converging venation (domain-native): veins at constant fraction of local half-width; faded below ~2 px spacing.
2. Cupped petals + Fresnel–Schlick margins (§12.2F): across/along cup normal → side shading + grazing neon rim.
3. Imbricate whorls (domain-native): each upper petal occludes (0.62) and contact-shadows (0.6) what lies beneath, pad included.

**Kept verbatim:** receptacle, beads/Cauchy rims, drop field, pad, nyctinasty, hue wheel, midline vein, edge glow, click rings, ACES, alpha and depth formulas, 4 params.
**A packing:** ACES display RGBA, unchanged.

## Measurements (384x224 lotus, 512x288 VHS; pixels > 8/255; NaN 0 in every render)

| | vhs-chroma-bleed | gen-neon-lotus |
|---|---|---|
| HEAD → new at defaults | 65.2 % (rescue-only 62.4 %) | 5.7 % of frame, 92 % of the central flower disc (rescue-only 4.6 % of frame) |
| meanL HEAD → new | 0.365 → 0.368 | 0.080 → 0.075 |
| idea 1 alone | 2.0 % (t 4), 0.9 % (t 7.3) | 0.9 % frame / 15.9 % disc |
| idea 2 alone | 6.8 % (t 4), 0 % at t 7.3 (bar is off-screen ~13 % of its cycle) | 1.4 % / 23.5 % |
| idea 3 alone | 1.4 % (t 4), 0.5 % (t 7.3) | 4.9 % / 84.7 % |
| slider 0→max, % moved (x,y,z,w) | 32 / 72 / 17 / 24 | 6 / 19 / 8 / 8 |
| SwiftShader cost vs HEAD (load 15-25) | paired-median 1.03-1.09 | paired-median 1.12-1.33 (median 1.28), p25 1.08-1.52 (median 1.17); borderline, re-time on a quiet box |

Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extrabuffer audit PASS (neither file touches extraBuffer).
JSON: description sentence appended on both; features, params, x-meta unchanged.
Lotus pointer/ripple orientation relies on the verified Generative-present Y flip (harness PNGs viewed flipped); not re-checked in the built app.

## Open calls
- Lotus whorl radius scales by layerScale² (HEAD), so whorls 2 and 3 mostly sit under the seed pod and stamens; resizing is a taste change, not made.
- Lotus flower is small against the pad (HEAD sizing), so frame-level pixel % are small although the flower itself changes completely.
- VHS: the "Jitter Amount" slider still only sets drift speed (plus now the bar roll rate); names vs roles are HEAD's.
