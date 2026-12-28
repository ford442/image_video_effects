# Idea Cards: further pass on four Dec 12 day-plan generative shaders

Written 2026-12-28 after reading all seven pass files and rendering `main` at d2882062, before any
WGSL edit. Contract: `docs/SHADER_UPGRADE_BATCH.md`. All four were last upgraded on 2026-12-13.

- `gen-lenia-2` (graph: `gen-lenia-2-step` x2 -> shade)
- `gen-cosmic-slime-mold` (graph: `gen-cosmic-slime-mold-chemo` x2 -> render)
- `gen-quantum-mycelium` (graph: march -> `gen-quantum-mycelium-lens`)
- `gen-cosmic-web-filament` (single pass)

Zero overlap with the other batches.

## Shared constraints

- **Params:** `zoom_params` is one `vec4`, the engine has no fifth lane, and all four are in use in
  every file. An appended param could not reach the shader, so none is added. Saved params stay byte-exact.
- **Default look:** the stand-in for "a new param that defaults to zero" is an input that is zero in a
  still preset. Every idea is driven by an audio band, a held pointer or a click. With silence, a
  pointer at rest and no click, colour, alpha and depth must be byte-identical to `main`. With music
  playing a saved preset does look richer than on `main`; no slider turns that off.
- **State:** none is added. Lenia's A is full (four species masses), the slime mould's A is HDR history
  plus the chemoattractant, the mycelium's A is a G-buffer rewritten every frame. Every idea is a
  function of the current frame's inputs. The memory tag cell A(0,0) of the slime mould is not touched.
  No `extraBuffer` writes.
- **Simulation:** Lenia's step pass is not edited. The slime mould's chemoattractant changes in one
  case only, the click-dropped flake (card 3), because a flake that attracted nothing would be a decal.
- **Graphs:** unchanged, and each companion pass file stays.
- **Pointer and clicks:** `genPointerUv()` / `genRippleUv()` wherever a file's pointer code is touched.
- **Time:** no audio, slider or pointer value multiplies absolute time. No full-frame flashes.
- **Tone:** new light is clamped before the ACES curve. Alpha keeps its meaning.

HEAD renders (SwiftShader, 320x192, default params): all four intact, no non-finite pixels, no rescue
needed. Lenia: seed squares that round off into ringed blobs of four colours on black agar. Slime
mould: pale pink haze with thin neon veins and a wide white swirl. Mycelium: thick banded cords in
pink and tan with cyan signal light in the gaps. Cosmic web: white-violet strands round dark cells,
blue nodes, a ring of lensing round the pointer.

## Cards

```
SHADER: gen-lenia-2
IDENTITY: four coloured Lenia species growing, drifting and competing on dark agar, shaded like a
  stained slide
KEEP VERBATIM: the whole step pass (shell kernels, spore rain, pointer feed, click inoculation); in the
  shade pass the growth-field membranes, gel relief, cytoplasm cores, competition furrows, contour
  etching, halo, chromatic dispersion; params Global Growth / Kernel Radius / Evolution Speed /
  Cross-Species Mix; A untouched by the shade pass
INTERROGATION: what does a real mixed culture plate show that this one does not? The line where two
  colonies meet, the mark the loop left, the drop of broth, and the dust a spore leaves round itself.
ADD:
  1. Pressed membranes (mids) - where two species lean on each other with equal mass, their two walls
     flatten into one pale line in the blend of both colours. The line is found from the mass
     difference and its own gradient, so it keeps one width on steep and shallow flanks. The furrow
     that is already there darkens the overlap; this is the bright seam along its middle
  2. Spore prints (treble) - the shade pass works out, from the step pass's own rule, which cells of
     agar the spore rain is landing on in this 6 s epoch. Round each one it draws the print a spore
     drop leaves: fine dusty rings that widen and thin out over the epoch, only on bare agar
  3. Loop scratch (click) - a click inoculates one species. The wire loop leaves its mark: a short
     curved scrape in the agar in that species' colour, with a raised lip, that heals over a few seconds
  4. Broth drop (hold) - the held pointer feeds. The feed is a drop of broth standing on the agar: a
     thin bright meniscus at the feeding radius, and inside it the gel relief catches more light
FORBID: touching the step pass, a glow over every creature, more click rings, a new palette
A PACKING: unchanged (raw species masses, written by the step pass only)
```

```
SHADER: gen-cosmic-slime-mold
IDENTITY: neon slime-mould veins behind a fanned front, hunting glowing oat flakes across a dark sky
KEEP VERBATIM: chemotactic steering, Tero tube reinforcement, the four oat-flake pellets and their 24 s
  cycle, growth memory in A(0,0).a, fan front, mucus ageing, feeder, click ring, the chemo pass's blur /
  decay / deposits, params Intensity / Speed / Scale / Color Shift
INTERROGATION: what happens to a vein when the plasmodium gives it up, and what is left round an oat
  flake after it has been fed on?
ADD:
  1. Retreating veins (bass) - each vein network ends its growth cycle by vanishing at once. Now the
     network that was just given up stays for the first part of the next cycle as a pale thread that
     thins, breaks into beads and only then goes, the way an abandoned Physarum tube drains
  2. Crumbs (mids) - every flake sheds a few crumbs beside it. Each crumb is its own small fleck with
     its own size and angle; they are eaten in turn as the field round the flake saturates, the nearest
     first, and they leave with the flake when it moves on
  3. Dropped flake (click) - a click drops one more oat flake where it lands. It stays about 20 s, feeds
     the chemoattractant the whole time (chemo pass) so veins bend to it and thicken, is eaten down like
     the others, and does not move or reseed the four cycling flakes
FORBID: reusing or moving the memory tag cell, changing the four flakes' layout, a second click ring,
  new light in the stored history
A PACKING: unchanged. Ideas 1 and 2 and the dropped flake's picture are added to the display after the
  history mix, so A.rgb is the same as on `main`; idea 3 adds a deposit to A.a through the chemo pass
```

```
SHADER: gen-quantum-mycelium
IDENTITY: a flight through thick septate hyphae that carry cyan signal pulses, seen through a
  microscope
KEEP VERBATIM: septate rings, fusion bridges, streaming granules, wound rim, clamp hooks, compartment
  pulse, apical vesicles, sheath, subapical branches, Woronin bodies; in the lens pass the focus pull,
  depth-aware bloom and crevice occlusion; params Network Density / Growth Chaos / Pulse Speed /
  Edge Softness; G-buffer packing
INTERROGATION: what does a mycologist see on living hyphae under the lens? Guttation droplets, the
  pore in each septum, and the dust on the slide.
ADD:
  1. Guttation beads (mids) - living hyphae sweat. Clear droplets swell on the flank of the near
     threads, one per septum on the side away from the clamp hook. Each is a real bump in the distance
     field, shaded as water: a hard glint, a bright rim, and the flesh colour gathered at its far edge
  2. Pore charge (bass) - the pulse fills one compartment and steps to the next. Before each step the
     signal now piles up against the septum ahead: the lit compartment brightens toward that wall, the
     pore glows, and at the step a short spark crosses into the next compartment
  3. Dust motes (treble, lens pass only) - specks on the slide, far out of the focal plane, so each is a
     soft disc with a bright edge. They drift slowly, sit in front of everything, and take their light
     from the picture behind them, so they show against the cyan signal and vanish over dark
FORBID: display colour in A, a mote layer in the march pass, changing the pulse rate, lens flares
A PACKING: unchanged (HDR rgb pre-ACES, depth t/maxT, 1 = miss)
```

```
SHADER: gen-cosmic-web-filament
IDENTITY: the cosmic web in fast evolution: bright strands round dark voids, blue cluster nodes, a void
  well under the pointer
KEEP VERBATIM: walls, galaxy beads, weak-lensing shear, CMB backdrop and SZ shadows, cluster nodes,
  cold-stream infall, Doppler tint, sub-void tendrils, the 2026-11-30 void-mask rescue and its
  `resolved` fade, click shocks, params Warp Strength / Filament Density / Evolution Speed / Void Pull
INTERROGATION: the streams already run into the nodes. What happens where they arrive, and what do
  the nodes do with the gas?
ADD:
  1. Accretion shock (bass) - a cold stream does not sink quietly into a cluster. Where each strand
     crosses the edge of the node's hot halo a thin arc lights up, and it flares each time one of the
     existing infall knots arrives at it
  2. Satellite galaxies (treble) - faint dwarf galaxies in the sheet just off each strand: small round
     points, some blue, some red, never on the strand itself and never in the open void
  3. Infall pile-up (mids) - every node has its own slow cycle. As gas piles in, its halo brightens and
     its core whitens over about twenty seconds, then it relaxes. The cycle comes from the three cells
     that meet at the node, taken together, so it has no seam across the strands
FORBID: a new lattice for the strands, rings round every node, a flash over the frame, touching the
  void mask
A PACKING: unchanged (ACES display RGBA)
```

## As built

All thirteen ideas are in the files.

| Shader | Where each idea lives |
|---|---|
| lenia (shade pass) | 1 the `near5` / `seam` pair loop; 2 `stepHash21` and the `print` loop; 3 the `groove` / `lip` loop over clicks; 4 the `meniscus` / `wet` block |
| slime mould | 1 `thread` / `beads` in the vein loop; 2 the `fleck` loop in the pellet loop; 3 the `drop` deposit in the chemo pass and the dropped-flake loop in the render pass |
| mycelium | 1 `g_dewP` in `map` and the bead shading block; 2 the `charge` / `pile` / `pore` / `spark` block; 3 `moteHash` and the `mote` loop in the lens pass |
| cosmic web | 1 `shockRim` / `wake`; 2 `satellite`; 3 `g_nodeSeed` / `g_nodeSure` in `voronoiNodes3D` and the `pile` block |

- **Default look:** in silence, with no hold and no click, colour, stored state and depth are
  byte-identical to `main` for all four graphs: default sliders at start times 3 s and 600 s, and a
  second slider setting at 97 s with the pointer hovering elsewhere.
- **State with music:** Lenia's masses and the slime mould's history and chemoattractant are
  byte-identical to `main` while music plays. Only a click changes the slime mould's field (card 3).
  The mycelium's G-buffer and the cosmic web's display history take the new light, as they take every
  other layer.
- **Moved from the cards:**
  - Guttation beads are not a bump in the distance field. A sphere at a fixed place in the folded
    frame was buried in the blended wall on some threads and cut into slabs on others. The beads are
    laid out on the wall itself in axis-angle cells and shaded as water (glint, gathered light,
    contact shadow).
  - Pressed membranes read each species' mass averaged over the relief taps, so two colonies that touch
    without mixing still get a seam.
  - The accretion shock follows the contour where the infall lane begins. Where a strand runs along
    that contour the shock is a longer line, not a short arc.
- **Weak spots a real GPU should look at:** the pore charge is subtle at the default Pulse Speed (the
  pulse steps about five times a second, so the pile-up is brief), and the beads are a few pixels wide
  below 720p.
- **Tools:** SwiftShader renders through a small graph runner (each pass, then the A -> C copy), since
  `shader:render` runs one pass. naga-wasm: 7 of 7 pass files valid. `verify:shaders`: 11 of 11 gates.
  `test:ci`: passes. No real GPU has been used.
- Not recorded in `reports/shader-upgrade-ledger.json` and no thumbnail refreshed: both are left to the
  maintainers' tooling.
