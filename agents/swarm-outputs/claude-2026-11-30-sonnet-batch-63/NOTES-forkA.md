# NOTES — fork A (gen-sentient-aether-plasma-nebula-moth, parallax_depth_layers)

SwiftShader only; no real-GPU visual QA. Scratch: `<S>/a/` (`mn_sheet.png`, `mn_big_flip.png`, `mn_crop.png`, `pf_sheet.png`,
`pf_sd.png`, `moth_eval.py`, `par_eval.py`, `scene_depth.png` = batch-58's 0 = near map for the thumbnail scene). Private
harness: `agents/mr_wide_forkA.mjs` (= `mr_wide.mjs` + env `DEPTHPNG`).

## gen-sentient-aether-plasma-nebula-moth

KEEP VERBATIM held: SDFs (body, wing, antenna radii and sway), billow, venation, eyespots, cilia, flap wake, hemolymph bead,
rami paint, camera position and orbit, four slider roles.

RESCUES (loud: the default picture changes)
- R1 upside down in Generative mode. Removed `uv.y = -uv.y`. Proof: HEAD with only that line removed equals HEAD mirrored
  vertically (0.000 % px > 4/255, one-row offset). Head and antennae are now at the top, and the pointer's y offset is upright.
- R2 antennae were hidden under the thorax (HEAD rotated the sample point, swinging both shafts together below the body).
  Removing them from HEAD moved 0.08 % of px. They now leave the head forward, up and apart (same radii, length ~ same, sway kept).
- R3 batch-60 pectinate rami never rendered: removing the paint term from HEAD changed 0.000 % px (checked at t = 4, 4.03, 17,
  31.7 and two pitches). Two causes: R2, and `g_rami` was read after the `map(p + l*0.2)` subsurface probe overwrote it.
- Rescues alone vs HEAD (512×288): 38–42 % px > 4/255 (almost all the mirror).

ADD (`// ── Idea n:` comments, header `Ideas:`; figures = px > 4/255 / > 16/255 moved by that idea alone, 512×288, t = 4)
- Idea 7 hyaline forewing windows: 0.88 % / 0.86 % (the moth covers a small part of the frame). Alpha falls to 0.84 inside.
- Idea 8 storm decay vertices: 3.54 % / 1.41 %. Storm Intensity 0→2 now moves 22.2 % of px (HEAD 0.17 %); 0 draws no tracks.
- Idea 9 tergite abdomen + thoracic pile (body only, antennae excluded): 1.22 % / 0.85 %.
- Formulae: none from §12.2.

A PACKING: unchanged, ACES display RGBA (C unread).
Diff vs HEAD at defaults: 42 % px (22 % > 16/255), mostly R1. meanL 0.089 → 0.091 (t = 4), 0.082 → 0.085 (t = 17); meanA
0.832 → 0.833.
Sliders min→max (% px > 4/255): Flutter 38.6, Storm 22.2, Glow 91.3, Rift 28.5. NaN 0 (loud/quiet audio, four pointer
positions, t = 3611, all-min, all-max).
Timing (`mr_ab` 256, 14 cycles, 4 rounds, load 18–37): paired median 0.97 / 1.10 / 1.22 / 1.17 vs HEAD-copy control 0.87 /
1.06 / 1.14 / 1.14 → about 1.05× HEAD.

## parallax_depth_layers

KEEP VERBATIM held: all 8 earlier ideas and both rescues, slider roles, composite, crossfade, ACES, A mirror, FFT spin.

ADD (final state)
- Idea 9 ripple glass under the top level: slices 1–4 are sampled through a creeping ridged sheet (offset 0.0085 uv in x, 45 %
  of that in y, ~29 px ridge spacing at 288 rows); slice 0 is steady. Three sines per pixel, no extra taps, independent of
  Fog. Alone (512×288, t = 4.3): 4.22 % / 0.56 % scene depth, 5.25 % / 0.88 % stock px > 4/255 / > 16/255. It reads on
  contours (wavy card edges, ridge lines); flat gradients do not change in a still. A ridge brightness term moved nothing
  past 4/255 and was dropped.
- Idea 10 cut-card side walls on the two front cels: lit core + shaded backing on the vanishing-point side of each near
  silhouette. Alone: 2.85 % / 1.85 % scene, 2.24 % / 1.62 % stock.
- REMOVED prototypes for idea 9: head-lamp mist shafts (14 gathers, generic warm blob); lamp-lit pane dust (read as a dot
  overlay; coordinator timed the file at 1.31–1.45× HEAD, later 1.25–1.35×, dust off 0.94–1.15×, ~0.3 % px).

RESCUES: none new.
Both ideas disabled: 0.00 % vs HEAD (rgb and alpha), also at Fog 0. With no depth map: ≤ 0.006 diff (slice 0 carries almost
all the weight).
A PACKING: unchanged display RGBA mirror.
Diff vs HEAD at defaults: 5.91 % / 2.09 % scene depth, 6.04 % / 2.12 % stock; mean luma and alpha unchanged.
Sliders 0→1 (% px > 4/255): Parallax 52.0, Layer Density 40.3, DoF 33.0, Fog 100. NaN 0 (loud, held, corner pointer,
t = 3611, all-min, all-max, portrait, 1280×720).
Continuity (dt 0.0008): midpoint HEAD 0.36 % / new 0.28 % px > 4/255; reset t = 2.0 0.01 % both; 0.00 % > 16/255.
Timing (`mr_ab_coord`, 256, 40 cycles, T0 = 9, SRC=img, 5 rounds, load 2–5): paired median 1.25 / 1.11 / 1.12 / 1.00 / 1.04
(middle 1.11), min ratio 1.20 / 1.14 / 1.07 / 1.07 / 1.00; HEAD-copy control paired 1.05 / 1.00 / 1.06 / 1.04 / 1.02.

JSON: one sentence appended to each description; `params`, `features`, `x-meta` byte-exact.
Gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass.

## Open calls
1. Moth orientation flip is the loud change. It also changes how it looks in a non-generative (image) input mode slot, where
   storage row 0 is at the top.
2. Moth pointer: the x offset stays mirrored and the camera still flips when the pitch passes overhead (pointer low on the
   screen). Both are HEAD behaviour, not changed.
3. Moth Time Rift near 1.0 tears the wings with black patches (HEAD). Not changed.
4. Parallax: the ripple glass is an always-on change to the background (no slider); amplitude is the `0.0085` in
   `glassBend`. Moving shimmer was not judged in the live app.

## Review round (coordinator: dust and storm tracks read as pasted-on overlays) — supersedes the idea 8 / idea 9 figures above

- Moth idea 8, rewritten: two drifting showers gate which cells fire (read at each event's birth, so no mid-life popping); two
  turned grids; three event types (short heavy alpha stub, long curling beta, decay with 2–3 unequal daughters); varied
  length, bend, opening angle, rate and brightness; ends taper; vapour widens and fades with age; mostly white-blue with a
  faint tint on daughters. Sparser by default. Alone: 1.95 % / 0.90 % (t = 4), 1.34 % / 0.62 % (t = 17) px > 4/255 / > 16/255.
  Storm Intensity 0→2 moves 3.9 % (t = 4), 4.5 % (t = 17) (HEAD 0.17 %; the first version's 22 % was the even confetti).
  Storm 0 = identical to idea-off. Timing (`mr_ab` 256, 4 rounds, load 7–10): paired median 1.10 / 1.03 / 1.12 / 1.12 vs
  control 0.99 / 1.01 / 1.02 / 1.02 → about 1.1×. NaN 0 (t = 3611, all-max).
- Parallax idea 9: dust rewritten here, then removed on re-timing; the parallax section above gives the final state.
- Final gates: precommit 2/2, naga-wasm 2/2, dead sliders 0 new, extraBuffer audit pass.

## Coordinator tune (after the fork's last report)
- parallax ripple glass: the 62 rad / 0.0085 bend tore the synthetic scene's ring edges into ragged double lines. Now
  `ridge = uv.y*30 + 1.4*sin(uv.x*5 + 0.23t) - t`, bend `(sin(ridge), 0.3*sin(0.57*ridge + 8*uv.x)) * 0.0065`.
  Glass alone moves 3.23% of pixels >4/255 (0.84% >16/255) at 768x432, t=9, thumbnail scene. Precommit + naga-wasm pass.
