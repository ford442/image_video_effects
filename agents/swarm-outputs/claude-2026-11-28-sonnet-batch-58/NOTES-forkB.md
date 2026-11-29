# NOTES — fork B (gen-biomechanical-neural-mycelium, neural-raymarcher-gabor)

Harness: `agents/mr_wide.mjs` / `agents/mr_ab.mjs`, SwiftShader, box shared (load 4–25). Scratch `<scratch>/b/` (`sheet_m.png` HEAD vs NEW at t=4 and t=5.5, `sheet_g.png` HEAD / NEW / each idea off, `sheet_tex.png`). Mycelium sheets are flipped to app orientation. No real-GPU visual QA.

## gen-biomechanical-neural-mycelium

**Kept:** lattice, camera/twist, hyphal jitter, packets, synapse firing, bridge placement (hash > 0.7, anti-diagonal, radius 0.03), septa, sine distortion, march (0.7, 110 steps), 4 slider roles, ACES, alpha, depth, saved params. **A packing:** ACES display RGBA, C unread (unchanged).

**Rescue R1 (proved on HEAD):** pointer pull and synapse point mirrored vertically in the app. Held vs idle, displayed-row change centroid (0 = screen top): HEAD pointer y=0.1 → 0.73, y=0.9 → 0.27; NEW 0.1 → 0.25, 0.9 → 0.72. Idle default picture is not affected by this.

**Ideas:**
- Idea 6 apical tip growth. **Deviation from card:** the one-sided grow-from-origin version (separate apex sphere, flash on the receiving node) cost 1.5–1.8×. Shipped tip-to-tip anastomosis instead: apices leave both nodes, swell (capsule radius +0.05, ×0.3–1 by distance from the lens), meet at the midpoint as a fusion bulb, hold, autolyse back. Amber = shaded hit colour plus a saturating blend toward amber from the march accumulator (never additive, eased off near the lens). 9.1 % px > 2/255 at 768x448 t=4.
- Idea 7 cytoplasmic streaming: stretched grains (vesicles bright, organelles dark) advected along each strand's axis on hit surfaces; faded far away and dimmed near the lens. 10.1 % px at 768x448 t=4. Sub-pixel on far strands by design.
- Plumbing: surface attributes now come from one extra `mapScene` at the hit point (replaces loop-carried `hitAlong` / `hitPacket`).

**Default look change:** 18.8 % px > 2/255, meanL 0.152 → 0.156 (ideas; bridges are now at varying growth stages).
**Sliders** min→max % px: 100 / 51.2 / 91.2 / 88.8 (HEAD 100 / 52.8 / 91.3 / 89.3; measured before the review colour/size edits). NaN 0 at extremes (re-run after review).
**Timing** vs HEAD after review (128 px, load 5–10): min 1.31/1.25/1.23/1.20/1.27/1.30/1.97/1.28, paired-median 1.27/1.35/1.24/1.32/1.29/1.28/1.40/1.15 → ≈ **1.28×**, at the cap and noisy (coordinator read 1.14–1.15 on the pre-review file). The lens-size term shows no measurable cost. The march accumulator for the apex halo is ≈ 0.1 (removable if a quiet-box run exceeds 1.3×).

## neural-raymarcher-gabor

**Kept:** march/chroma/fog/rim, bank orientations + pointer/camera rotation, freq, sigma/gain on mouse, Ideas 1–4, activationVis blend, ACES, alpha, depth, saved params. **A packing:** A unused, C never read (unchanged). **Rescue:** none.

**Ideas (both scaled by Activation Visualization, so p2 = 0 is pixel-identical to HEAD: measured max diff 0):**
- Idea 5 contour spike trains: only the dominant orientation conducts; the contour is parameterised by x (flatter than 45°) or y (steeper) from the energy doubled-angle vector, so directions never cross. Short dashes, energy- and coherence-gated, one muted palette hue per orientation, mix ≤ 0.75 (no additive white). Phase is in screen pixels (not pointer-anchored). 2.4 % px at 768x448 t=4.
- Idea 6 junction somata: coherence low AND energy high → warm (dimmer) cell body at line ends, corners, blobs. 1.7 % px (point-like by design). §12.2A Structure-tensor orientation row, applied to the Gabor energies (also gates Idea 5).
- Review history: v1 thresholds (0.06..0.5) painted a full-frame bar grid (bank energies run 0..18); v2 (four channels at once, near-white additive) read as white zigzag scribbles; v3 used the live pal0..pal135 tint and sparkled rainbow because those cycle with raw energy. Current version is v4.

**Default look change:** 3.9 % px > 2/255 at 768x448, meanL 0.317 → 0.321. Flat source and Activation = 0: pixel-identical to HEAD (re-measured after review).
**Sliders** min→max % px: 11.6 / 100 / 100 / 99.0 (HEAD 12.2 / 100 / 100 / 99.2; measured before the review edits). NaN 0 at extremes (re-run after review).
**Timing** (192 px, after review, 2 rounds): min 1.00 / 1.06, p25 0.95 / 1.27, paired 0.96 / 1.11 → ≈ **1.0–1.1×**.

## Gates (both files)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer 0 new. JSON: description appended only; params byte-exact; features unchanged. `reports/*` churn from the gates left for the coordinator.

## Open calls / unverified
1. Gabor: both ideas now cover little area (2.4 % / 1.7 %); the subtlety is the price of removing the glitch look. A dash can jump axis where a contour crosses 45° (or as the pointer rotates the bank).
2. Gabor: fog polarity and the layer-zoom sawtooth pop from batch-53 are still open; `atan2(mouse - 0.5)` makes the bank rotation jump when the pointer crosses the left half-line (HEAD, not changed).
3. Gabor Network Depth (p1) is weak (≈12 % px), as at HEAD.
4. Mycelium: thin-strand break-up (sine distortion vs 0.02 radius) and 3–10 % unshaded exhausted rays are HEAD behaviour, not changed. Amber tips are deliberately restrained at range.
5. Only synthetic photo / grating sources used for the image file.
