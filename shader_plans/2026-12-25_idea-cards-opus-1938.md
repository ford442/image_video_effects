# Idea Cards — second pass on the four Christmas generatives of ford442/image_video_effects#1938

Date: 2026-12-25. Written before any WGSL edit. Zero overlap with the #1937 batch.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. No saved param changes (all four `zoom_params`
are in use in every file, so nothing is appended); no `extraBuffer` writes; state stays in
row 0 of A → C in pixels HEAD leaves at zero.

```
SHADER: gen-tinsel-mirrorball-caustics
IDENTITY: a gold-and-silver mirrorball with a tinsel fringe turns overhead and sweeps hard-edged tiles of light over the picture / midnight parlour
KEEP VERBATIM: half-vector tile solve (tmThrow/tmTile/tmFacet), gold/silver metal bands, red-blue tile edge split, tinsel hairs and fringe, specular trails in A (rgb 0..4, cover), parlour fallback, source probe, held torch, click star + ring of flying mirrors, bass motor burst, params Spin / Mirror Tiles / Tinsel / Light Trails
ADD:
  1. Rainbow-foil dispersion on grazing tiles — a facet that meets its lamp at a shallow angle no longer just dims: it smears its tile into a full spectral band along the split axis, as cheap foil mirrors do
  2. Crossed-lamp kisses — where a warm tile (lamp A) and a cool tile (lamp B) land on the same patch of wall the overlap burns white with a complementary fringe; bass swells it
  3. Flicked wobble — a quick pointer flick knocks the ball: it swings on its wire and nutates as a damped spring (about 1 Hz, rings down in ~2 s), the wire tilts with it, the fringe lags, and the flick adds spin
FORBID: IQ-palette wash over the whole wall, extraBuffer springs, a new click effect on top of the existing star
A PACKING: unchanged; row 0 pixel 3 (zero at HEAD) = (wobble x, wobble y, wobble speed x, y)
```

```
SHADER: gen-holly-berry-lacquer-wreath
IDENTITY: a wreath of lacquered holly leaves and translucent ruby berries under one warm lamp that follows the pointer, with dew, hoarfrost and snow
KEEP VERBATIM: hwLeafAt blister/vein/curl surface, two-coat gloss + window mirror, berry back-glow and dew lenses, click frost wave → laid frost → thaw → melt gloss (A = laid, spark, ember, melt), held breath, both snow sheets, params Lacquer Gloss / Berry Glow / Frost / Snow
ADD:
  1. Clearcoat micro-crazing — hairline craquelure in the top coat that follows the curved veins; it shows only inside highlights (it breaks the hard gloss and edges it with a thin prismatic line) and spreads where a frost wave has shocked the lacquer
  2. Berry candle caustics — each berry is a ball lens: the lamp it lets in comes out as a ruby cusp on the leaf or the neighbouring berry on its far side, sliding as the lamp moves
  3. Pointer-warmed frost glints — within the lamp's warmth round the pointer, frost crystals sweat into beads that throw small four-point star glints, warm toward the lamp and cold away from it
  4. Three-voice berry chord — the three berries of a sprig answer bass, mids and treble one each, and the pulse chases round the ring
FORBID: neon rim light, re-colouring the leaves, shockwave rings beyond the existing frost wave
A PACKING: unchanged
```

```
SHADER: gen-yule-log-ember-crackle
IDENTITY: a split yule log on a coal bed whose glow is a real cell combustion (heat, fuel, ash) creeping along bark fissures, with thin flames and rising sparks
KEEP VERBATIM: the combustion update (conduct / burn / src / cool), ylWood geometry and cells, flame tongues fed by smoothed glow, pitch sparks, resin pops in row 0, click shower and scar, pointer bellows, A = (heat, fuel, ash, glow), params Heat / Cracks / Sparks / Flames
ADD:
  1. White-ash flake convection — pale ash flakes lift off wherever the wood below is glowing, curl in the convection column and flutter (bright face-on, gone edge-on); they are lit by the fire, not emissive, and the bellows scatter them
  2. Pine-resin gas flames — on a resin pop and on treble transients, short blue-violet gas flames lick out of the open cracks round the pop and jet up from it for under a second
  3. Bellows heat-wave — holding the pointer raises a column of refracting hot air above it: the firebricks behind it shiver and the flame tongues in it bend
  4. Bark-split ember cascade — a click on the wood tears a jagged white-hot split along the grain that cools through orange, feeds heat into the simulation along its length, and spills embers that tumble down onto the bed and die there
FORBID: replacing the cell sim with noise fire, smoke plumes over the whole frame, colour-cycling flames
A PACKING: unchanged
```

```
SHADER: gen-mistletoe-dew-prism
IDENTITY: a forked mistletoe bough swinging from a nail between candlelight and starlight, pearl berries, frosted sage leaves, dewdrop lenses that throw prism fans
KEEP VERBATIM: pendulum bough (row 0 pixel 2), mdLens refraction of the room with per-colour bend, two prism fans per drop, caustic afterglow in A, click-shaken falling dew and regrow, pearls with nacre, frost, params Dew / Prism / Frost / Candle Warmth
ADD:
  1. The drop's own world — each hanging drop also shows what it touches: the leaf or pearl it hangs from appears upside down as a coloured crescent in its base, and a bowed four-pane window catchlight sits on its shoulder
  2. Rainbow rings — past each drop's focus the light closes into a thin spectral ring (red outside, violet inside) that only shows where it lands on a leaf or a pearl, breathing with the treble
  3. Brushed dew — sweeping the pointer over the bough sets nearby drops wobbling in their two-lobe mode and makes the fine dew on the leaves bead up, run together and shimmer; the energy dies away in about a second
  4. Dew-mist burst — a click also throws a cloud of mist droplets that expands, sinks and twinkles in spectral colours, lit warm on the candle side and cold on the star side
FORBID: re-posing the bough, bloom over the whole frame, IQ palettes
A PACKING: unchanged; row 0 pixel 2 .z (zero at HEAD) = brush energy 0..1
```
