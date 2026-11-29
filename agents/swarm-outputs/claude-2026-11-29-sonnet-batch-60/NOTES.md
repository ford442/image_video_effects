# sonnet/batch-60 — NOTES (forks A–E concatenated)

---

# NOTES — fork A (gen-cyber-organic-void-mycelium-pulsar, gen-radiant-quantum-crystalline-forge)

SwiftShader only. No real-GPU visual QA. Scratch: `<scratch>/a/`. Briefs: `BRIEFS-forkA.md`.
Measurements: see the block at the end.

## gen-cyber-organic-void-mycelium-pulsar
Kept verbatim: cell repetition, twist, three tubes + node + anastomosis + root fans + sine displacement, `sporePulse`,
electroplaque rings (now brighter in a firing cell), obsidian + Fresnel sheen, Rayleigh fog, camera path, march, 4 slider
roles, ACES, depth, saved params. A packing: ACES display RGBA, C unread.

Added
- Idea 5, pulsar dipole beams (`dipoleAxis`, closest-approach block in the march, surface band): two-sided tilted beam per
  junction, kept inside its own cell, counted only once the march has reached it (an earlier "hide after the loop" version
  punched black shards into near beams). Spore Glow scales them, bass brightens.
- Idea 6, action-potential wavefront (`actionPotential`): a plane wave fires cells in order; drives node glow, beads, rings,
  beams and a faint electric sheen.
Rescues (change the default picture)
- Node bioluminescence + spore bloom were dead: `mat == 2` on 0.00 % of pixels (t = 4 / 9 / 17). Now weighted by distance to
  the node sphere, veined, at far lower gain than HEAD's never-run constants (HEAD's would flood the frame), eased off when
  the camera skims a junction.
- Rays that ran out of steps (5.4–5.8 % px) were lit with AO = 1; now AO = 0.

JSON: description sentence; features `mouse-driven`, `upgraded-rgba`; `x-meta.upgrade.params` added. `params` identical.

Open (not touched)
- Hard seam planes / cut tubes where the twisted cell contents do not match across repetition walls (visible as a vertical
  line + spokes). Fixing it changes what Twist does.
- `-u_vec * uv.y` presents the lattice upside down in Generative mode, held-pointer pitch with it (same class as magmatic /
  abyssal; user call).
- At Density 3 the camera skims through junctions and most of the frame is one blurry surface (HEAD too).
- Beam shafts can show a few small gaps where one march step jumps across a beam.

## gen-radiant-quantum-crystalline-forge
Kept verbatim: fold loop, twist offsets, march, camera dolly, fog + seam fog, twin parity/tint/flash, cleavage glints,
strike front, 4 slider roles, alpha base terms, depth, saved params. A packing: ACES display RGBA, C unread.

Added
- Idea 7, hammer spall (`spall`, §12.2E golden-angle layout): 20 flakes per blow on a golden-angle fan, straight flight,
  needle streaks cooling down the existing blackbody ramp, hidden behind the mass, add coverage alpha.
- Idea 8, cavity incandescence + quenched arrises (§12.2E SDF curvature): Laplacian from the six `calcNormal` taps (spacing
  0.001 → 0.008, no extra `map` calls); pits glow, convex tips catch a cold rim.
Rescues (loud default change)
- Weld seams covered the body: seam min over six fold levels ≈ 0 (median 0.027), weld > 0.5 on 77–84 % of hit px → cream
  blob. Now only the three coarse levels weld (factor 18 → 24); twin tint, glints, flash are visible again.
- Pointer well mirrored vertically in Generative present (HEAD: pointer y 0.15 changed displayed rows ~0.63, 0.85 → ~0.34).
- Chroma > ~2.2 gave negative colour into ACES (4 % px, min −0.22 at p2 = 5, t = 9) → clamped.

JSON: description sentence. `params`, features, x-meta untouched.

Open
- Sparks read clearly against the void, less over the bright body; they are absent in the last ~30 % of each 4.5 s blow.
- The strike point is not guaranteed to lie on the surface (HEAD `strikeSetup`), so a burst can start just off the mass.
- The always-on pointer well leaves a ring at frame centre at defaults (HEAD behaviour).

## Measurements (final code, 512x288, defaults, audio .3/.2/.1; "px" = % pixels > 2/255 rgb)
Pulsar: HEAD→NEW 64 % / 59 % px (t = 4 / 17), meanL .115→.136, .120→.144, meanA .702→.707. Rescue-only 23 / 25 % px
(meanL .109 / .113). Idea 5 alone 19 / 30 % px; idea 6 alone 53 / 40 % px. Sliders min→max 100 / 61.6 / 90 / 100 % px
(HEAD 100 / 41.1 / 88 / 100). NaN 0 at extremes.
Forge: HEAD→NEW 69 / 31 / 37 % px (t = 5.6 / 9 / 17; body covers 66 / 31 / 36 %), meanL .574→.414, .284→.217,
.334→.260, meanA ≈ unchanged. Rescue-only 66 / 31 / 36 %. Idea 8 alone 7.8 / 4.0 / 4.7 % of frame (veins, ~12 % of body).
Idea 7 alone 2.7 / 6.6 / 1.5 / 0.1 % px at blow phase .06 / .23 / .50 / .69. Normal spacing change alone ≈ 8 % px.
Pointer: new displayed change centroid 0.34 for pointer y .15 and 0.63 for .85. Sliders 64 / 30.7 / 29.3 / 30 % px
(HEAD 64 / 30.6 / 29.3 / 30). NaN 0 at extremes.
Timing (`agents/mr_ab_forkA.mjs`, 256², min / p25 / paired-median, HEAD-copy control)
- pulsar 1.17 / 1.28 / 1.30 (control 1.00 / 1.01 / 0.99), load ~7–10 → **≈1.28×, at the cap**. First version 1.33–1.43;
  rescue alone 1.02; a half-rate beam loop was slower (1.34–1.41) and was dropped.
- forge near view (t from 3.8) 0.93 / 1.07 / 1.07 (control 0.96 / 1.01 / 0.97); far view (t from 9.5) 1.06 / 0.99 / 1.05.
Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer 0 new.

## Coordinator trim (2026-11-29, forge, idea 7)
Quiet-box re-time put the forge at 1.4-1.5x (variant timing: all of it in `spall`; with sparks off 0.99-1.08x). Trimmed:
30 → 20 flakes, one-sphere early-out per ray, trig replaced by golden-angle vector rotation, `age` test before
`normalize`, Gaussian tail cut at ~3 widths. After the trim: min 1.13-1.29x, p25 1.13-1.27x, paired median 1.17-1.37x
(HEAD-copy control 0.91-1.05x). Flake count in the text above is superseded by this block. Sparks re-checked visually.

---

# NOTES — fork B (gen-magnetic-storm, tornado-vortex)

SwiftShader only. No real-GPU visual QA. "px" = % pixels differing > 2/255 in rgb at 384x224, defaults,
audio .3/.2/.1. Gen outputs judged flipped vertically. Scratch `<scratch>/b/` (`s_ab.png`, `s_surge.png`,
`pt.png`, `final.png`, `final2.png`, `t_head_sweep.png`).

## gen-magnetic-storm
**Kept verbatim:** curl + dipole field, band_coord line drawing, ideas 1–6, click shock fronts, colours,
vignette, four param roles, alpha formula, depth. **A packing:** ACES display RGBA, C unread.
**Added**
- Idea 7 Shue magnetopause: boundary facing screen-left, stand-off `mix(1.16,0.86,power) - bass*0.07`, KH billows,
  field lines dimmed outside, current sheet, streaming sheath, bow shock. Alone moves 23.1 / 24.6 % px (t = 4 / 11).
- Idea 8 substorm breakup surge on the existing oval (rate from Flow Speed; onset env, poleward bulge, curls, violet
  border). Alone moves 5.6 / 5.1 % px. Cyclic: strength varies with time (weak near the end of each ~9 s cycle).
**Rescues (proved on HEAD)**
- Pointer + click y mirrored: pointer (.25,.15) put the HEAD pole at the bottom-left; now top-left.
- atan2 seam: hard horizontal step left of the pole (oval fold/ray noise). Now periodic angular noise; plus
  `atan2(y+1e-5, x)` removes a one-row line on the pole row seen on SwiftShader.
- Treble "sparkle" rendered as a diagonal hatch; now sparse per-pixel twinkle.
- Side effect of the periodic noise: the oval's fold shape differs from HEAD; fold fbm trimmed 5→3 octaves (+mean).
**Numbers:** HEAD→new 40.0 / 42.5 % px, meanL .350→.344, .330→.323. Sliders p1..p4 min→max: 91.2 / 94.1 / 76.4 / 94.5 %
(HEAD 93.3 / 95.5 / 77.9 / 95.4; measured before the final optimisation). NaN 0 incl. all-0 / all-1, held, ripples, t=300.
**Cost:** 256², two 24-cycle rounds: min 1.28 / 1.15, p25 1.26 / 1.08, paired 1.13 / 1.19 (HEAD-copy control
0.98–1.13) → about 1.15x.

## tornado-vortex
**Kept:** Rankine circulation constant, radial inflow / updraft (inflow formula kept; particle lift simplified to
`0.2*intensity*dh`), funnel width profile, ideas 1–2, golden-angle debris layout/count, OkLab funnel mix, SSS,
satellite vortices, lightning + blackbody, fog, probe, tone-map stack, param roles. **A packing:** ACES display RGBA.
**Rescues (proved on HEAD — LOUD default change, see sheet `t_head_sweep.png`: HEAD showed a ring, dots and a white blob)**
- R1 Rankine `select` swapped (linear outside the core, singular inside).
- R2 funnel was a screen-centred ring: now side view (radius = |x - axis|, height = row; `(uv.y+0.5)` → height).
  Ground dust could never be non-zero; revived as a smooth skirt (not the HEAD per-pixel hash strobe), amount also
  rides Debris.
- R3 debris moved per pixel; each particle now placed from its own height/radius, drawn streaked and larger
  (Debris slider was 0.0 % px, now 7.0 %).
- R4 `plasmaBuffer[1..2]` never written → upper FFT bins `extraBuffer[69..125]` (read-only). `binSum` removed from the
  flash clock multiplier (it would jump the clock with audio).
- R5 alpha .003 → .054 mean (coverage of wall/shell/ropes/debris/dust); Intensity 0 no longer blank (faint cone).
- R6 pointer + click y mirrored. Probe brightness now from wind speed at the probe (dark in the eye, so the idle
  centre pointer draws nothing).
- R7 spiral / satellite phases no longer `time * vTheta(r)`.
**Added**
- Idea 3 hollow-shell optics (limb-brightened optical depth; near-wall turbulent streaks on one slant, noise-warped
  spacing/width, ragged wall; soft dim far-wall billows drifting the opposite way): 11.3 % px (t=4).
  Review round: the first version (two crossing sine band sets) read as a regular argyle net. Replaced with
  anisotropic value noise; opacity now follows the streaks; limb angle eased (`asin` clamped ±0.94) to remove a
  dashed aliasing line. Checked at 768x448 flipped, t = 4 / 9 / 17 / 301 (max sliders, loud audio) plus 3x+ crops:
  no lattice visible. The only crossing lines are the Idea 4 ropes against the shell slant in the lower third.
- Idea 4 three suction-vortex ropes in the lower half: 2.7 / 2.8 % px of the whole frame.
**Numbers:** HEAD→new 19.8 % px, meanL .067→.095, meanA .003→.053. Sliders min→max: Intensity 21.6, Spin 16.9,
Debris 7.0 (HEAD 6.8 / 0.9 / 0.0); Lightning is a random strobe (0 % on non-flash frames at HEAD and new); with the
flash value forced to 0.9 it moves 21.0 % px. NaN 0 incl. extremes, held, ripples, t=300.
**Cost:** first build ~1.5x; after gating (OkLab mixes, noise, skirt, ropes, debris box, cheaper particle loop) and
the review rework, six rounds (256² and 192²), load 7–13, noisy: p25 1.30 / 0.82 / 1.31 / 0.98 / 1.23 / 1.04, paired
median 0.86–1.06, min 0.70–1.58 (control min 0.67–1.10) → about 1.0–1.3x.

## Formula rows used
None from §12.2; all domain-native.

## Open calls
1. Tornado default is a different picture (a funnel instead of a ring). The law's "same picture" cannot hold: HEAD never
   drew a tornado. Please confirm.
2. Tornado lightning is still HEAD's screen-centred radial flash with a pinwheel centre; at high Lightning + loud treble
   it covers the middle of the funnel.
3. Both files (and HEAD) multiply absolute time by audio-modulated rates (storm `t*flow_speed`; tornado flash clock
   `time*treble*8`): live audio can make phases jump after long runs. Left alone in storm; tornado debris clock fixed.
4. Storm Line Density near max is dense moiré (identical at HEAD).
5. Tornado funnel is narrow on 16:9 (HEAD width constants) and runs off the top edge; no cloud base added.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2/2), extraBuffer audit 0 new.
JSON: description sentence appended on both; `mouse-driven` added to tornado features; params / x-meta untouched.

---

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

---

# NOTES — fork D (crystal-illuminator, crystal-refraction)

SwiftShader only (768x448, t = 4, JSON defaults, audio .3/.2/.1 unless said). No real-GPU visual QA.
"px" = % pixels differing > 2/255 in rgb. Scratch: `<scratch>/d/`. Saved `params` untouched.

## crystal-illuminator
Kept verbatim: Voronoi sites/drift and 3x3 search, facet normal + roughness, arris bevel, Snell refraction + slab,
bounce sample, lamp diffuse/spec/attenuation, Beer-Lambert alpha, per-facet click front, four param roles, ACES,
A = display RGBA (C unread).
Added
- Idea 5, pavilion star seen through the crown: 5-7 mains per facet meeting at a culet, looked up along the refracted
  ray; each main shifts TIR, shade and bounce part-way (0.4 x interior weight, ramped over ~2 px at junctions) from the
  whole-cell value; faint junction cuts + lamp glint, weighted to the facet interior and lamp side. Alone 39.4 % px.
- Idea 6, Cauchy dispersion (§12.2F): R/G/B image taps at offsets scaled by n(lambda) (1.5x exaggerated) and a per
  channel critical angle (2.5x); facets/triangles that trap only some wavelengths add that colour. Alone 28.2 % px.
Idea 2 (header): HEAD's whole-cell TIR (same `pav_h` normal, same +-0.05 window) is the base again; only the
per-channel critical angle and the main's partial share differ.
Review round: v1 read as confetti (93.7 % px, photo broken up, hard triangle edges). Per-main lean and parallax
offset roughly halved, TIR blended instead of switched, edges ramped, interior/lamp weighting added.
Rescue: none (sweeps, t = 300, held, ripples: clean at HEAD).
Default: 53.7 % px > 2/255, only 16.7 % > 8/255 (mean abs .0195), meanL .307 -> .311, meanA .372 unchanged.
t=9 / ior=1: 48.8 %, .374 -> .378. All sliders at 1 with loud audio: 49.9 %, .406 -> .411. Photo features (sun,
horizon, swatches, stripes) read about as on HEAD; star visible on inspection, faint by design.
Sliders new (384x224, min->max): 98.9 / 99.7 / 94.5 / 85.1 % (HEAD 97.9 / 99.6 / 93.0 / 82.5). NaN 0 (incl. t=300).
Cost: load 9-12, 384, 6 runs: new / HEAD-copy paired median 1.00-1.34 (middle ~1.1), median-ms ratio ~1.14.

## crystal-refraction
Kept verbatim: wedge facets from Facet Count, radial displacement/falloff, linear R/G/B dispersion, table, facet-centre
highlight, fire + spill, click strike, girdle, alpha function, ACES x0.8, four param roles, A = display RGBA.
Rescue (proof on HEAD): thickness 0 -> 1 moved 0.0 % rgb px (22.8 % alpha only); the present blit writes alpha 1.0, so
the slider was invisible. The file's own absorption vector now tints the transmitted image over
0.8*(thickness - 0.1)*(1 + r), faded out at the girdle; zero at slider 0. Now 28.6 % px 0 -> 1.
**Default look changes:** mean luminance inside the stone .368 -> .321 (-13 %; the rescue is nearly all of it, ideas
alone .364), slight yellow-green body colour.
Added
- Idea 6, brilliant crown cut: straight-edged star facets at the wedge joins, kite on the axis, upper-girdle halves;
  per-facet displacement direction/slope, slow key-light shade, fine meet edges. Alone 21.7 % of frame.
- Idea 7, pavilion arrows: one dark shaft + spear head per main facet, dimmed away by the click strike. Alone 4.3 % of
  frame (about 15 % of the stone), max delta .127 - deliberately tonal.
With the additions switched off the file renders identical to HEAD (0.0 % px).
Review history: v1 meet edges were polar-space curves (read as flower petals) and the arrows flat clip-art triangles;
replaced by straight Cartesian facet lines and soft spear heads.
Checked 3 and 13 facets, held pointer off-centre, click at age .25, loud audio, t = 300: NaN 0.
Default (whole frame): 28.3 % px, meanL .368 -> .354, alpha unchanged.
Sliders new: 19.2 / 28.0 / 18.5 / 28.6 % (HEAD 13.0 / 20.2 / 18.3 / 0.0).
Cost: new / HEAD-copy control at 384: paired median .94-1.30, median-ms ratio 1.02-1.15 -> ~1.1.
JSON: `x-meta.upgrade.params` added (was missing).

## Formula rows used
§12.2F Cauchy dispersion (illuminator only). Others domain-native.

## Open calls
- Illuminator star is now faint at defaults; raise `star_w` 0.4 if it should read at a glance.
- Refraction stone is darker by default because Crystal Thickness 0.5 now absorbs.
- Not changed: illuminator Voronoi cells are not aspect-corrected (stretched on wide frames); refraction outside the
  stone is still ACES(0.8x) of the photo with alpha 0 (HEAD behaviour).

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (1+1 defs scanned), extraBuffer audit 0 new.
JSON: description sentence appended on both.

---

# NOTES — fork E (spec-quaternion-julia, temporal-frequency-decomposition)

SwiftShader only. No real-GPU visual QA. "px" = % pixels differing > 2/255 in rgb. Scratch: `<scratch>/e/`.

## spec-quaternion-julia
Kept verbatim: quaternionMul, DE (escape 256, 0.5 r ln r / dr), w0 slice drift, cone soft shadow, IQ palette on trapMin, trap glow, spec / fresnel / step AO, halo, framing, four slider roles (Detail still = iterations + iteration-colour divisor), dither, A = raw HDR colour (no reader), ACES on writeTexture, depth passthrough. Saved params and x-meta identical.

Rescues (all proved on HEAD, 384x224 t=4)
- R1 march overshoot. HEAD accepts hits at negative distance: Zoom 0.4 (default) 457/948 hit px (508 at step <= 1); 0.7: 246/336; 1.0: 0 hit px, the body is gone. Now 0 negative hits; 957 / 565 / 374 hit px. Zoom 0 hit count matches HEAD (2732 vs 2739). Bound 1.65 covers max |c| = 0.955 (R <= 1.60).
- R2 integer step-count hue = rainbow salt-and-pepper wherever HEAD marched correctly. At Zoom 0, mean neighbour colour difference on the body 0.186 -> 0.081. Now `(smoothCount - 5) / detailHue`, probed 0.04 off the surface.
- R3 held drag: HEAD body centroid y = 22 / 202 (of 224) at pointer y .02 / .98, clipped by the frame; now 111 / 111.
- R4 alpha: HEAD corner .23, x+40 .033, x+100 .126 (rises away from body); new corner .00, x+40 .14, x+100 .002.

Ideas
- Idea 3 equipotential shells (§12.2E smooth iteration count): `quaternionJuliaCount` at each background ray's perigee. Alone 3.7 / 3.5 % px (t = 4 / 17).
- Idea 4 five-tap DE AO (§12.2E step-count AO): hit pixels only. Alone 0.77 / 0.84 % px, which is about three quarters of the body's ~1.1 % of the frame.

**Default picture changes LOUDLY** (R1 + R2): HEAD's smooth cyan/yellow "lobes" were the inside-the-set cap. The body is now the real ribbed surface, ringed by shells, darker and more orange / maroon. Whole frame 4.9 / 4.8 % px, meanL .007->.008 / .007->.007, meanA .151->.033 / .152->.031.
Sliders min->max px (HEAD): zoom 23.2 (16.8), morph 6.2 (4.7), colour 8.4 (8.4), detail 1.1 (1.1). NaN 0 at extremes, held drag, loud audio, t = 300.
Cost vs HEAD (256², 60 cycles, load 8-14, noisy): paired-median 1.45 / 1.33 / 1.23 / 1.13 / 1.03 / 1.19 / 1.08, min 1.55 / 1.23 / 1.11 / 1.38 / 1.18 / 1.37 / 1.08, HEAD-copy control 0.85-1.24. Median about 1.2x; march fix alone about 1.1x. Coordinator may re-time on a quieter box.

Open
- Body is still tiny at default Zoom (HEAD framing, not changed; slider direction is "higher = smaller").
- Fine terraces alias as speckle in the grooves (far less than HEAD's).
- Generative orientation untouched.

## temporal-frequency-decomposition (revised after coordinator review)
Kept verbatim: Hann window, DC detrend, ring wrap, phase -> hue, lens (spring code, x1.8, dead zone), click pings, 8 FFT voices, ACES on glow only, photo path (`current * baseBlend`), alpha, depth, four slider roles, A = writeTexture. Saved params and x-meta identical. Rescue: glow drive ceiling (below).

**Idea 5 changed.** The Eulerian magnification is dropped. Review repro at slider .45 confirmed: a pixel at (126,119) stayed lit behind the mover and the trail was longer / dashed (far 148 vs HEAD 92, local-contrast sum 86 vs 35). With idea 5 off both vanish; with idea 4 off they remain. Cause: a signed term added to the photo is re-analysed by the output ring.

Ideas (no §12.2 row)
- Idea 4 Parseval spectral-purity gate: one extra luma accumulator; broadband change glows paler and dimmer (gain 0.4..1). Click pings exempt (ripple frame vs HEAD 2.5 % px, max .021). Alone 11.4-14.0 % px.
- Idea 5 per-channel spectrum tint: `|X|` per R/G/B (computed, only averaged on HEAD) dims the glow channels that carry less of the rhythm, weighted by purity. Every factor <= 1, no cost, nothing added to the ring. Alone 8.7-9.4 % px.

Default (mr_hist 256, frames 33 / 37 / 40): 12.6-15.2 % px vs HEAD, meanL .278->.272, .262->.256, .248->.243.
Other: D=1 ring identical to HEAD; D=4 10.4 % px; NaN 0.
Sliders (min->max px): frequency 4.2 (adjacent steps are larger), brightness 14.4 (HEAD 22.6), hue .17 vs .67 9.0, base 100.
Cost vs HEAD: about 1.05x (timed on the earlier magnification build; the final one only swaps a few ALU ops).

Drive ceiling (rescue): `drive = min(glowBright * voiceBoost, mix(3.0, 1.8, smoothstep(0.3, 0.46, freq)))`. Without it, glow 1 + full audio left pixels lit after the scene froze (HEAD: most of the frame; new without ceiling: up to 24k of 25.6k px at D=4). A flat 4.0 was not enough; 3.0 cleared base 1 but not low base near Nyquist.
Trade-off: at full audio the Glow slider and audio boost saturate above about slider .47. Near Nyquist the saturation point falls to about .28. At the default audio test level the ceiling bites noticeably only near Nyquist at max Glow; the slider .45 default render is unchanged by it (max diff 4e-6).

Stability / trail sweep (agents/mr_sweep_e.mjs, scene frozen at frame 40, read at 80 and 120; 11 slider points 0..1 incl. .35-.6; D=4 and 8; default, max-Glow and held-lens + full-audio settings)
- Lit pixels (>6/255 off base) after motion: 0 in all 132 reads, new. HEAD sticks in many of the same.
- Base grid (full audio, Glow 1, base 0/.3/.5/.8/1, D=4/8, 60 configs): 53 at 0 lit. The other 7 (D=4, base 0 or .3) keep a faint static response (max .06), with the same max and a similar or higher pixel count when nothing ever moved (after-motion is at most 13 px above): the un-scaled current sample against base-scaled history (HEAD design).
- Moving trail vs HEAD (reach, pixel count, local contrast; frames 33 and 37): not above HEAD in 130 of 132; the two exceptions are contrast only (59.7 vs 47.7, 48.9 vs 46.8) at D=4 slider .6, where HEAD's frame is saturated end to end (reach 195 vs 70).
- Review repro (slider .45): pixel (126,119) equals HEAD at frames 33-39; trail shorter than HEAD.
- Frequencies between the swept points and other mouse positions are untested; SwiftShader only.

Open
- **Calmer than HEAD on motion and at high Glow:** the gate removes most of the moving trail (none at slider 0, and with a 4-layer ring at 0-.17) and HEAD's non-decaying self-glow.
- Base Blend 0 ("glow only") is black or near-black (a faint static response shows at D=4): the ring stores this shader's outputs, so with no base it analyses only itself. Needs an engine input ring.

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders 0 new (2/2), extraBuffer audit PASS.
JSON: description sentence appended on both; julia `features` + `audio-reactive`, `upgraded-rgba`.
