# NOTES — fork C (crystal-mosaic, tesseract-fold)

SwiftShader only (`agents/mr_forkc.mjs` = mr_wide with depth inverted to 0 = near; 384x224, t = 4, defaults,
audio .3/.2/.1 unless said). "px" = % pixels differing > 2/255. No real-GPU visual QA. Scratch `<scratch>/c/`.

## crystal-mosaic
Kept verbatim: grid + u=v crease, lead came, chamfer refraction/dispersion, chamfer-face lamp, per-tile rotation and
tint jitter, caustics/Fresnel/rim/SSS/sparkle/depth shift, ACES, four param roles, depth write.
A packing: ACES display RGBA, C unread (unchanged). Rescue: none.
Added (after the coordinator review round; the first version is described under "Review round")
- Idea 6, tilted setting bed + gold-leaf smalti: per-tile slope (from the existing tile hashes), whole-face lamp
  shading (clamped 0.7..1.18) and a cos^64 flash, damped on already bright pieces; ~16 % of pieces warm to gold leaf
  only inside the lamp's reach (none unlit). Strength m·(2−m) of Mouse Influence × the 0.55 reach. 20.9 px alone.
- Idea 7, andamento cuts: a tessera straddling a sharp colour edge of the shown picture is split along it by a joint in
  the came's own tone (`max(came, 0.92·joint)`, no double darkening). Per pixel: two forward `textureLoad` colour
  steps from the G sample the tile already takes; threshold smoothstep(.18, .32), so soft gradients open nothing.
  4.7 px alone (4.4 px > 8/255).
Review round (v1 rejected): v1 turned each tile's cut outline from a 3-tap per-tile gradient. It left near-black
corner holes (worst on the soft sun), neighbours tipped inconsistently, and gold made orange blotches far from the
lamp. Point taps on a hard edge only give coarse, unstable angles, so the rotation was **dropped**, not retuned: the
joint now follows the contour exactly and no tile moves. Gold tint and the max-slider white patch were fixed by the
lamp gating, the clamp and the lower flash.
Pure saving: output alpha reuses the G sample's `.a` instead of a fourth bilinear sample (identical on opaque input;
on a source with varying alpha it differs by the chamfer offset, weight 0.05).
Ideas off = HEAD: 0.0 px. HEAD → new: 24.7 px (9.2 px > 8/255; t=4 and t=17), meanL .411 → .402.
Sliders min→max px: 97.2 / 38.8 / 33.8 / 38.1 (HEAD 96.8 / 38.6 / 33.9 / 35.3). NaN 0 at extremes.
Timing (mr_ab 256, 4 rounds, load 15-17, noisy; HEAD-copy control min 0.87-1.03): min 0.89/1.11/1.05/1.04,
paired-median 1.13/1.27/1.42/1.40 against control 1.15/1.05/1.42/1.17 → about 1.1-1.2×.

## tesseract-fold
Kept verbatim: XW/YW rotation + divide, drift, kaleido, 3-step abs fold, crease came + bevel, fold-count thickness,
grid lead, inner wave, diffraction, neon glow, click shells, held shear, vignette, ACES + gamma, four param roles,
depth write. A packing: display RGBA (post-ACES, gamma), no history (unchanged).
Added
- Idea 4, far cell: `pTilt` divided with the opposite w (x1.65), same drift, kaleido and fold matrices, own crease
  trap; thin coloured lattice behind the near panes, dimmed by fold count, hidden behind near cames. 12.4 px alone.
- Idea 5, soldered joints: dull domed bead on every crossing of the square lead grid, plus a bead from a second trap
  (distance to the fold-crease crossing); shrinks when Projection Scale magnifies, dim in dark panes. 4.6 px alone.
  Deviation from card: fold crossings alone moved 0.3 px (invisible), so the grid crossings were added.
Rescues (both proved on HEAD, see BRIEFS)
- R1 octave seams: fractional LOD, a fading octave goes to its mean 0.5. Ideas-off vs HEAD: 0.0 px at defaults;
  44.5 px at (.5,0,.2,.8) pointer (.2,.6) t=7; 11.2 px at default sliders with the pointer in the top-left corner.
- R2 early-exit removed: HEAD drew the raw photo (alpha 1) outside a hard circle when Edge Glow and Face Opacity
  were both < .02. That slider corner is now effect everywhere, and no longer gets the early-exit saving.
Default view (pointer centred): changed only by the ideas, 16.4 px (t=4) / 14.8 px (t=17), meanL .324 → .332,
meanA .276 → .295.
Sliders min→max px: 100 / 99.9 / 100 / 95.9 (HEAD 100 / 99.9 / 100 / 98.7). NaN 0 at extremes.
Timing (mr_ab 256, 3 rounds, load ~13, control 0.88-1.14): min 1.13/0.92/1.23, p25 1.15/1.22/1.13, paired-median
1.12/1.20/1.24 → about 1.15-1.2×.

## Formula rows
No new §12.2 row (tesseract's orbit-trap row is HEAD's; joints and far cell reuse that loop). All ideas domain-native.

## Open / unverified
- Andamento joints are quiet and thin; on very noisy sources (synthetic ±0.07 noise) isolated speckles open dot
  joints. Not checked on moving video.
- Gold pieces are now visible only near the pointer: the effect is subtle at defaults.
- Mosaic tile rotation is still done in uv space (slight skew on wide frames, HEAD behaviour).
- Tesseract solder beads are subtle on purpose after two toning rounds (bright version read as pearls).

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2/2), extraBuffer audit pass (neither file uses it).
JSON: one description sentence appended on each; params / features / x-meta untouched.
