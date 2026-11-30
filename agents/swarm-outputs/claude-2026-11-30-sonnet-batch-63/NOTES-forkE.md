# NOTES — fork E (gen-auroral-ferrofluid-monolith, gen-biomechanical-neural-mycelium)

Harness: `agents/mr_wide.mjs`, `agents/mr_ab.mjs`, `agents/mr_ab_coord.mjs`, SwiftShader, shared box (load 4–42).
Both shaders are stateless (C unread), so renders are single frames. Pictures judged flipped to app orientation.
Scratch `<S>/e/`: `g5_sheet.png` / `m3_sheet.png` (HEAD | NEW), `g5_crop.png`, `m3_crop.png`,
`myc_extremes.png`, `verify.py`. No real-GPU visual QA.

## gen-auroral-ferrofluid-monolith

**Kept:** SDF + 2026-11-28 march/normal rescue, glyph/chaos response, mouse pole, all four slider roles, aurora volume
(all ideas), corona, mirrored aurora (now a `mirrorSky()` function, same math), flux-line glyphs, ACES + HEAD gamma,
alpha, depth, saved params. **A packing:** ACES display RGBA, C unread (unchanged).

**Rescue (proved on HEAD):** substorm breakup phase was `time * (6 + 5*bass)`. Bass 0.30 → 0.31 moved HEAD 4.2 % of
pixels at t=4 but 24.8 % at t=600 (6.9 % > 8/255, mean abs .0050); NEW 0.0 % at both (mean abs .000036). Rate is now
6.0 and bass brightens the bands (`1 + 1.2*bass`). At silence the output is identical to HEAD (ideas off: max abs
6e-6); at bass 0.3 the rescue alone changes 9.9 % of pixels (band positions/brightness).

**Ideas**
- Idea 10 flux-chain droplets: 7 prolate beads + 7 satellites on dipole loops r = L sin²θ (axis of the flux glyphs,
  twisted field frame), analytic ellipsoids after the march. Dark liquid metal with the pillar's two lights, a
  noise-trembled skin and a soft mirrored aurora; silhouette coverage = gap-to-ellipsoid over the pixel footprint;
  veiled by the share of aurora in front (squared); count for depth and alpha. The dipole is held within 1.4 of the
  axis (`dropAnchor`) and radius shrinks near the lens. Alone: 1.0–1.7 % px at 256x144 (small, local).
- Idea 11 capillary ripples: pinch-off and re-entry of each loop launch a dispersive packet over the liquid (normal
  tilt, darker troughs, modest lip, faintly carried through the veil; no added light). Alone: 5–21 % px (3–13 %
  > 8/255) at 256x144.

**Review round (coordinator: droplets read as pasted glass marbles, young ring as a white arc):** removed the rim
term and rainbow curtain stripes from the bead material, added the coverage AA, scene lights and skin tremble; removed
the additive white ring glint, ramped young packets in over 1.1 s, made the ripple trough-weighted shading. 9 → 7
loops for cost. 512x288 / 3–4x crops (`g5_sheet.png`, `g5_crop.png`, `rip_off1.png` / `rip_on1.png`, `g6_sheet.png`):
no pale outline, no stripes, no white arc seen.

**Card change:** the carded Rosensweig hex lattice was built, rendered and removed (it hid the flux-line glyphs and did
not read as a lattice under the aurora). Capillary rings replaced it; see BRIEFS.

**Default look:** 6–23 % px > 2/255 (256x144; low end t=23 with loops behind the veil), 22–40 % at 512x288;
meanL within .005 of HEAD.
**Sliders** min→max % px (256x144): 56 / 76 / 67 / 33 (HEAD at 384x224: 57 / 79 / 69 / 33).
**Extremes:** held pointer + loud audio, far-corner pointer positions, all sliders 0, t=3600: NaN 0, no validation
errors. All sliders 0: beads render matte like the pillar; the ripples are hard to pick out there.
**Cost** vs HEAD (min / p25 / paired-median; HEAD-copy control in brackets): default, quiet box (load 2–5)
1.22 / 1.24 / 1.22 (0.94 / 1.09 / 1.10) and 1.15 / 1.11 / 1.14 (0.95 / 1.01 / 1.01); held + loud
1.02 / 1.13 / 1.08 (0.95 / 0.96 / 0.95). ≈ **1.15×**. The first review rework with 9 loops read up to 1.35 min
under load, hence 7.

## gen-biomechanical-neural-mycelium

**Kept:** lattice, camera/twist, hyphal jitter, packets, synapse firing, bridges + tip growth, septa, streaming, sine
distortion, march (0.7, 110 steps), four slider roles, ACES, alpha, depth, 2026-11-28 pointer rescue, saved params.
**A packing:** ACES display RGBA, C unread (unchanged). **Rescue:** none. The held-pointer domain pull moved verbatim
into `pulled()` so the hit shading addresses the same cell as the march. With both ideas off the output equals HEAD
exactly (silent and audio .3, pointer up).

**Ideas** (hit shading only; nothing added to `mapScene` work)
- Idea 8 calcium relay wave: every 4 wave-seconds a node ahead of the camera fires and neighbours follow one lattice
  hop at a time (Manhattan distance + per-cell delay), cyan-white front cooling to violet, filling soma and strand
  stubs, saturating blend (never additive). Clock follows Pulse Speed; off at 0. Alone: 14–26 % px at 384x224.
- Idea 9 bio-metal ferrule collars: two ridged steel rings with copper seats and a gap where a strand meets a node,
  sized with the cell, ridges flattened with distance. Alone: 12–13 % px.

**Default look:** 23–32 % px > 2/255; meanL .152 → .158.
**Sliders** min→max % px: 100 / 57 / 92 / 87 (HEAD 100 / 50 / 91 / 87; measured before the last collar size/colour
tweak). NaN 0 including held + loud, corners, all sliders 0, t=3600.
**Cost** vs HEAD (min / p25 / paired; control): 1.07 / 0.95 / 1.13 (0.98 / 1.00 / 1.07) quiet box; held + loud
1.18 / 1.06 / 1.09 (1.04 / 1.05 / 0.98); one run under load ~40 read 1.41 / 1.26 / 1.29 (1.10 / 0.98 / 1.10).
≈ **1.05–1.1×** (on top of batch-58's ≈1.28× over its own base).

## Gates (both)
precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer 0 new. JSON: only `description` appended; params
byte-exact; features unchanged. `reports/*` churn left for the coordinator.

## Open calls / unverified
1. Ferrofluid ripples are subtle in stills against the speckled surface (clear in an on-minus-off difference);
   motion not watched.
2. Droplets are still free-floating glossy beads and could read as separate objects; they are not mirrored in the
   column and cast no shadow. Where much aurora lies in front they fade to ghosts. With the pointer far out they stay
   by the pillar while the flux glyphs follow the true pole.
3. Mycelium collars read as bold stripes on near strands at Network Density 1.
4. HEAD behaviour not changed: ferrofluid surface speckle, mycelium thin-strand break-up and unshaded exhausted rays.
