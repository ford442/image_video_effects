# BRIEFS — chunk 8, fork f9 (cyber-halftone-scanner, biomimetic-scales)

## Frame graph (both files)
- Standalone single-pass image effects. Not in `src/renderer/multipassRegistry.ts`; no `nextShader`/`prevShader` naming either id
  (`grep -rn <id> shader_definitions src/renderer/multipassRegistry.ts`: only their own id/url). No history-ring reads.
- C = previous frame's A in the same slot; nothing else reads A.

### cyber-halftone-scanner (band (-141,-140], tag -140.5)
- HEAD A: ACES display RGBA (same as writeTexture). Alpha = semantic coverage blend. Depth = pass-through of readDepthTexture.
- NEW A: pure STATE — r = held beam excitation (scanLive + glitch + burst, raw), g = frame clock (time mod 8 s), b = 0,
  a = -140.5 (tag). writeTexture keeps HEAD's display colour + semantic alpha; depth unchanged.

### biomimetic-scales (band (-142,-141], tag -141.5)
- HEAD A: raw lighting terms (diff, spec, 1, alpha) — written but never read (C was unused). Alpha = semantic; depth = sampled
  depth + spec lift.
- NEW A: pure STATE — r = held lift force (per texel = per scale, since every texel of a scale computes the same force),
  g = held push angle (atan2/2π + 0.5), b = frame clock, a = -141.5 in-scale / -141.25 gap (both inside the band).
  writeTexture alpha/depth unchanged.

## Idea Cards (§2)

### cyber-halftone-scanner
1. **Idea 5 — latent drum charge (C read).** A drum/scan-head photoconductor keeps its charge for a moment after the beam
   passes: the held beam excitation E = max(now, E_prev·exp(-dt/0.35 s)) leaves a cyan phosphor wake on the inked dots behind
   the sweep, and the hard-dot binarisation lingers in that wake. Only the deficit (held − now) draws, after ACES; history is
   accepted only when tag ∈ (-141,-140] and 0 < dt ≤ 0.5 s. Subject-native: scanner beam persistence. Formula family: dwell /
   real-time decay (not saturated).
2. **Idea 6 — dot gain (Murray–Davies / Yule–Nielsen spread).** Ink spreads into paper fibres, so mid-tone dots print larger
   than their nominal area: threshold += g·t·(1−t) (peaks at 50 % dot, zero at paper and solid). Halftone-native
   (`halftone-screens` family, 16 files — not saturated). Gentle (g = 0.12).

### biomimetic-scales
1. **Idea 3 — erector-muscle settle (C read).** Scales the pointer lifted do not drop instantly: each scale's lift force is held
   and relaxes with τ 0.45 s (real time), keeping its last push direction, so a moving pointer leaves a wake of raised scales
   settling back — like a pangolin/fish ruffling and smoothing. State read per texel (per-scale value), validity: tag band +
   dt ≤ 0.5 s. Drives the normal tilt (state, not colour; no colour re-use → nothing can smear).
2. **Idea 4 — lateral-line pores.** A fish's lateral line is one row of scales each pierced by a canal pore: a small dark pore
   with a lit lip at the centre of every scale on one row near mid-body (row = floor(0.55·density)). Native, cheap, not in the
   idea-usage table.

## §12.1 answers
- Native? Both reads hold a subject quantity (beam charge, muscle lift) — not colour. No generic mix(cur, prev).
- Static frame: halftone wake only exists behind a moving beam (the beam always moves at Scan Speed > 0; at Scan Speed 0 the
  held = now → deficit 0). Scales: held = now without pointer motion → 0 px moved on a still photo.
- Zero C / foreign C: tag test rejects anything outside the band; first frame = HEAD + other idea only.
- Runaway: max(now, held·exp(−dt/τ)), τ < 0.5 s, all values clamped to [0,1] — bounded.

## Formula admission
`npm run -s upgrades:idea-usage`: thin-film (35) and fresnel (49) are SATURATED — avoided. dwell (14), halftone-screens (16):
not saturated. Lateral-line pores / drum charge: new, domain-native.
