# NOTES — 2026-12-21 re-upgrade batch 4

Render proof: `scripts/shader-minirender.mjs`, 256 px, 12 frames, t = 2.0 and `T0=600`, JSON
default params (mandala also 60 frames to t = 8, so the pour is under way). For each file the
default frame (silence, button up, no click) was dumped with `RAW=` on HEAD and on the edit and
compared with `cmp`: **byte-identical** in every case. No param was appended: all four
`zoom_params` slots were already in use in all three files.

## gen-ritual-sand-mandala
- Kept verbatim: fold, ring / grain lattice and its gate, 14 s pour clock, hold, angular sweep
  and brush glow, airborne grains, Palette, held pointer moves the centre.
- Ideas in the diff:
  1. Gold-leaf glints — `// Gold-leaf glints` block (`facetCell`, `align`, `gilt`, `facetOn`).
  2. Chak-pur rasp — `// Chak-pur rasp` block (`dustCell`, `raspGate`, `dustHue`) and the third
     branch of the deposit chain.
  3. Folded tap ripple — `// Tap ripple` loop (last three clicks, flipped to storage space, tap
     point folded with `sector`), `shown` hop read, highlight on `col`.
- Seen: treble 0.9 puts small bright specks on the grains, gold on the warm rings; holding with
  bass 0.6 fills the gaps between the rings with fine coloured dust that thins outward; a click
  at (0.62, 0.4) shows soft rings at every folded image of the tap.
- Packing unchanged (pre-ACES rgb, coverage). The rasp grains use the lattice grains' own
  deposit rule, and the sweep clears them. Glints and tap rings are display only.
- The rasp gate re-rolls 20 times a second, but it only decides where a grain lands. Landed
  grains persist, so nothing strobes.
- HEAD default meanL 0.131 (t = 8) → 0.131.

## gen-tree-box-houses
- Kept verbatim: grid, frame, string lights, eye-at-pointer ray, back wall / floor / sides,
  tree, canopy, snow, fairy lights, house, ladder, chimney puff, drifters, click flash, audio.
- Ideas in the diff:
  1. Hearth spill — `// Hearth spill` block in `diorama` (`flare`, `rim`, `turned`, `trunkLit`).
  2. Stirred motes — `// Stirred motes` block in `main` (`held`, `stir`, `qStir`) and the glow
     line after the drifters.
  3. Lantern pulse — `lantern` in the click loop, `lightsIn`, the two frame glow lines and the
     warm wash inside the box.
- Seen: mids 0.9 puts a warm rim on the canopy beside the window, and lights the leaves round a
  house up in the branches from inside; holding in a box winds its snow into curved streaks
  round the pointer; 0.7 s after a click the boxes around the clicked one have brighter
  windows, string bulbs and frame wood.
- The eddy has no state: it is a twist of the drifter lookup, so it appears when the button
  goes down and goes when it comes up. With the button up the lookup is the untouched `qp`.
- Packing unchanged (display RGBA, not read back). HEAD default meanL 0.094 → 0.094.

## gen-girih-mirror-halls
- Kept verbatim: corridor projection, side-wall fold, five strap families, shard grid, cracks,
  glass and source crops, spark / crossing glints, doorway glow, vignette, held pointer moves
  the doorway.
- Ideas in the diff:
  1. Seam dispersion — `sw` / `band` / `bevel` inside the strap loop, `prism` and `seamLight`.
  2. Hand lantern — `handLight` / `handDir`, the `// Flash` loop (last four clicks), the
     `seamHand` and `seamAll` terms.
  3. Brass inlay — `core` / `inlay` inside the strap loop, the `// Brass shimmer` block with the
     shard `glance`.
- Seen: treble 0.8 with the pointer held shows red-to-violet fringes along the strap edges near
  the pointer and toward the doorway; mids 0.7 turns the strap centre lines bright gold; a
  click sends a band of lit seams outward.
- The pointer and clicks are compared with `screen`, the same space the existing doorway drag
  uses, so no new orientation was introduced.
- Seam and inlay detail fades with `nearFade` where tiles are smaller than a pixel. The
  existing aliasing near the horizon line is HEAD's and was left alone.
- Packing unchanged (pre-ACES display RGBA, not read back); now stated in the header.
- HEAD default meanL 0.351 → 0.351.

## Not done
- `scripts/pointer-orientation-probe.mjs` could not run here: the repo's Playwright wants a
  browser build this VM does not have. Renders were made with the same minirender core through
  the preinstalled Playwright. Held and click positions landed where expected in them.
- Real-GPU visual QA at full size and frame rate: external.
- Thumbnails: marked stale by `upgrades:record`, refreshed on a GPU machine.
