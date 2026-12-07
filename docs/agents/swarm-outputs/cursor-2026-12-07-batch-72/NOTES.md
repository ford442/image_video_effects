# cursor/batch-72 — notes (2026-12-07)

SwiftShader only (`scripts/shader-minirender.mjs`, `SRC=img`). Not real-GPU QA. Branch `cursor/batch-72`, cut from `main` at `acb0cb29`. Saved `params` (ids, names, defaults, min, max, step) are unchanged. Naga precommit passed on all ten. Dead-slider audit on these ten stems: 0 new (that audit only checks the uniform is read). The catalog-wide audit files were restored after the `--files` run.

The results below describe the batch before merging main. The merged hybrid-sdf-plasma and astral-kaleidoscope-julia retain main's C reads and temporal state in A; the merged results need fresh visual QA.

The request grouped five files as ACES and five as plasma. ACES and plasma are the floor. Each file also gained two ideas named in `BRIEFS.md`. No saturated §12.2 row was added.

## ACES group

Display ACES was already on nebulous-dream (`writeTexture` only; A stays pre-ACES) and on alucinate (fitted `acesDisplay`; A stays the reaction field). It was not added to the other three:

- fluid-grid-rgba-fluid stays a clamped photo grade. A stays `(vel, pressure, density)`.
- hybrid-sdf-plasma stays display-referred so the posterized black is not lifted. The display colour is now also stored in A. C is still unread.
- spectrogram-displace-pass1 does not tone-map. `writeTexture` is still the source photo. Pass 2 already ACES the composite. A stays `(spectroColor, magnitude)`.

### nebulous-dream
Bok globules in the dust lane, and a warm proplyd tadpole inside each HII sphere. Trunks and the bipolar jet are unchanged.
- Still frame vs HEAD, 80², 6 frames: about 19% of pixels, meanL 0.556 → 0.583, nan 0. The candy clouds and the dark spheres are still the picture. frameMs 51 vs HEAD 33.
- Sliders, 64², min vs max: Cloud Scale 99%, Flow Speed 97%, Color Speed 89%, Persistence 100%.
- T0=600: nan 0, meanL 0.562.

### fluid-grid-rgba-fluid
Glaze crazing (a pixel-wide hairline per tile; dye wicks in) and a capillary bead in the grout.
- Still frame vs HEAD, 80²: about 79% of pixels. At this size a cell is only a couple of pixels, so a one-pixel crack covers most of the tile. meanL 0.260 → 0.278, nan 0. The grid and the photo are still the picture. frameMs 31 vs HEAD 45.
- Grid Size moves 88%. Viscosity, Dye Intensity, and Decay Rate move 0% on a still tank. That is the pre-existing `viscosity * 0.001` and the lack of injected dye. They are still read. Not retuned.

### spectrogram-displace-pass1
Vowel formants on the log axis, and a skirt from last frame's neighbour rows (excess only, so peak-hold cannot climb).
- The solo `writeTexture` PNG matches HEAD (0% of pixels). That is the photo copy.
- A field viz (same shader, `writeTexture` set to `spectroColor` for the proof only, not committed) moves about 74% of pixels. Magnitude mean 0.164 → 0.207. nan 0.
- Time Window 53%, Color Scheme 100%. Freq Range and Magnification match at JSON 0 and 1 because values under 0.01 are rewritten to the default. Magnification 0.2 vs 0.85 moves 100% of the field.

### hybrid-sdf-plasma
Hickeys knock ink back to the plate. Fountain streaks lighten ink along the feed.
- Still frame vs HEAD, 80²: about 31% of pixels, meanL 0.224 → 0.305, nan 0. Still a halftone of the test picture. Vertical damp bands are visible. frameMs 23 vs HEAD 18.
- All four sliders move 72–96% min vs max. The saved names are still the old plasma names; the roles are still dot size, edge, posterize, ink density.

### alucinate
Activator core on high pattern A, and a bright contour where conformal dilation peaks.
- Still frame vs HEAD, 80²: about 50% of pixels, meanL 0.637 → 0.682, nan 0. Still the marbled remix. frameMs 28 vs HEAD 44.
- All four sliders move above 99%.

## Plasma group

None of these read `plasmaBuffer` before. Audio is a bounded add. Silence adds zero, so it is not part of the HEAD-vs-edit percent below. No `time * audio`.

### astral-kaleidoscope-julia
Mirror catchlight beside the existing bevel, and static dust where the ray grazes the set. Bass adds a second term to the w-slice. Treble brightens the skim. Mids brighten the catchlight.
- Still frame vs HEAD, 80²: about 26% of pixels, meanL 0.328 → 0.379, nan 0. The Julia wedges and the photo misses are still the picture. frameMs 31 vs HEAD 52.
- Audio 0.45, 0.30, 0.20 vs silence: about 28% of pixels.
- All four sliders move 69–97%.

### particle-disperse
Coarse grains at rest darken (repose) and show pore gaps on the existing 3px lattice. Both fade once a grain moves. Bass is a gust along +x. Treble shakes the fines. Both ride Wind Force.
- Still frame vs HEAD, 80², pointer up: about 45% of pixels, meanL 0.410 → 0.352, nan 0. The photo is still the picture, with a grain bed. frameMs 28 vs HEAD 18.
- Audio vs silence: about 97% (the gust blows the bed).
- Wind 38%, Spring 8%, Damping 26%, Radius 90%. The pointer at rest still pushes, which is why spring is not zero.

### mouse-neural-dreamscape
Dendritic twigs off the soma, and a purple tint on the refractory wake. Audio is display-only (bass at the pointer, treble on packets, mids on the Hebbian trace) so it cannot latch through the 0.95 decay.
- Still frame vs HEAD, 80²: about 5% of pixels, meanL 0.353 → 0.359, nan 0. The grid and the pointer cross are still the picture. The twigs are short. frameMs 43 vs HEAD 37.
- Audio vs silence: about 22%.
- Density 7%, Radius 20%, Pulse Speed 1.0% (the packet is a few pixels wide), Synapse Strength 3%.

### ascii-decode
Parity pip on odd glyphs, and a dimmer scan on every other pair of cell rows.
- Rescue: Matrix Speed multiplied absolute time. Default 0.5 keeps `config.x * 3.5`, so the head matches the old default. The slider offsets phase (`(speed - 0.5) * 22`).
- Still frame vs HEAD, 80²: about 8.5% of pixels, meanL 0.110 → 0.112, nan 0. Still the matrix over the photo. T0=600 vs HEAD at the same time: about 8%, same order, so the clock is not drifting.
- Audio vs silence: about 17% (bass lengthens the head, mids lift every lit glyph, treble widens the scramble).
- Grid 25%, Decode Radius 94%, Effect Strength 90%. Matrix Speed min vs max is 0% at 64² because a column is only about 3 cells tall and the head covers it. At 160², speed 0 vs 1 moves about 8%.

### cmyk-halftone-explosion
Yellow dots are short ovals down the sheet when nothing is exploding. C, M, and K stay round. Heavy black gets tack pinholes. Bass adds spread, treble turns the screens a few degrees, mids scale the prism.
- Still frame vs HEAD, 80²: about 12% of pixels, meanL 0.583 → 0.588, nan 0. Still the rosette.
- Audio vs silence: about 89% (the angle term moves the whole screen).
- Density 90%, Spread 92%, Prism 91%. Angle Offset is 0% from 0 to 1 (0° and 180° are the same screen). 0 vs 0.25 moves about 89%.

## Gates
- `python3 scripts/wgsl_precommit_gate.py --files` on the ten: pass. A later four-file recheck also passed. `reports/wgsl_precommit_report.json` was restored so the catalog report was not left truncated.
- Dead-slider audit: 0 new. The rewritten audit report was restored.

## Real-GPU visual QA
External. Thumbnails were not regenerated. `npm run upgrades:record` was not run (the branch is uncommitted, and another batch is in this checkout).
