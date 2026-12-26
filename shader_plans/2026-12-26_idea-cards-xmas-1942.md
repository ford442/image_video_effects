# Idea Cards — second pass on the four Christmas generatives of ford442/image_video_effects#1942

Date: 2026-12-26. Written before any WGSL edit. Zero overlap with the parallel WoF batch.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. All four `zoom_params` lanes are in use in every file and
the renderer has no fifth, so no param is appended and the saved ones stay byte-exact. No
`extraBuffer` writes (the engine clears it every frame). New state lives in row 0 of A → C, in
texels or channels that HEAD leaves at zero. Pointer and clicks stay on `genPointerUv` / `genRippleUv`.

HEAD renders (SwiftShader, 512², default params, audio .5/.3/.3): all four healthy, no NaN, no
rescue needed.

```
SHADER: gen-carol-belfry-chimes
IDENTITY: five bronze bells swing in snowy stone arches before a full moon, and every strike sends concentric bronze rings through the air
KEEP VERBATIM: the bell + clapper pendulums and their strike test, the wave field and ridge drawing, marched moon shafts, stone / wreath / village / lantern, click peal wave and two answering rounds, held grab, params Swing / Resonance / Moon Shafts / Snowfall
ADD:
  1. Frost shed from the rims — each strike shakes powder off the lip; it rolls up into a pair of counter-turning eddies that drift down and thin out, silver in the moon shafts and warm by the lantern
  2. Sanctuary glow — candlelight from the church below rises through a row of small lancets and lies as soft pointed pools on the lowest courses of stone, catching the undersides of the blocks; mids and a loud peal lift it
  3. A hand on the bronze — brushing the pointer over a bell damps its swing, and the hum gives way to overtones: fine meridians that run round the metal from the place touched and die in about a second
  4. Carillon ladder — when a click's peal reaches a bell, and at each answering round, light climbs its moulding wires from lip to crown, one wire per partial; bass, mids and treble weigh the low, middle and high ones
FORBID: new click shockwaves (the peal wave exists), re-posing the bells, bloom over the frame
A PACKING: unchanged from row 1 up; row 0 texels 12..21 = two frost puffs per bell (age, strength, side, bell angle at the strike), 22..26 = (overtone energy, place touched round the bell, place touched down the bell, 0)
```

```
SHADER: gen-velvet-ribbon-gift-loom
IDENTITY: crimson velvet, emerald silk and gold lame ribbons in true three-strand plaits over a woven bed, stitched in gold
KEEP VERBATIM: vrRibbon plait geometry and over/under, the bed, soft shadows, each cloth's own light, brushed nap memory, stitches / selvedge / snowflakes, pointer lift + flutter, click tension wave, params Braid Sway / Silk Sheen / Gold Thread / Loom Depth
ADD:
  1. Crushed panne — the velvet pile lies in small pressed patches, each with its own fibre angle; a patch flares only when its fibres stand square to the light, so patches turn over from garnet to rose as the key light wanders
  2. Lurex weft — sparse flat gold foil threads run across the emerald silk; the foil is twisted, so each thread shows a few short dashes of light, and the dashes slide along it as the key light sweeps
  3. Snagged into a bow — holding the pointer on a ribbon gathers it: the cloth pinches to a pleated knot with a full loop on either side; letting go sends a pluck running out both ways along that ribbon
  4. Running stitches — treble sends a chain of sparks from stitch to stitch down the edges, opposite ways on the two sides; silent means still
FORBID: recolouring the ribbons, glitter over the whole frame, a second click wave
A PACKING: unchanged; row 0 texel 3 + i .w (zero at HEAD) = snag of ribbon i: 0..1 how tightly it is gathered, below 0 = minus the seconds since it was let go
```

```
SHADER: gen-frosted-cranberry-glass
IDENTITY: the picture (or a filament lantern in snow) seen through Victorian cranberry glass engraved with ferns, holly and a clear medallion, a candle circling behind
KEEP VERBATIM: absorption colour, ribs / waves / large seeds, cgEtch engraving and frost blur, light soaked into A, candle orbit, caustics, chime front, lantern fallback and source probe, both storage orientations, params Ruby Depth / Etching / Candle Glow / Refraction
ADD:
  1. Seeds in the depth — strings of fine bubbles hang at two depths inside the wall; they slide against the engraving as the candle moves, and each is a tiny lens with a crescent on the side away from the flame
  2. Prism fringes — a deep cut edge splits the candle: a thin spectrum, amber next to the cut and violet outside it, falls on the side away from the flame and swings round as the candle orbits
  3. Guttering flame — drag the candle quickly and it leans back from the draught, sinks to a blue root and gutters, then springs upright with a brief flare; its warmth in the glass follows
  4. Goblet ring — a click makes the medallion sing like a wetted rim: four, six and eight antinodes stand round the oval, weighed by bass, mids and treble, bending the view and lighting the cut lines until the note dies
FORBID: rainbow wash, extra shock rings, neon edges, new ornament
A PACKING: unchanged from row 1 up; row 0 texel 3 (zero at HEAD) = (flame lean, lean speed, draught 0..1, flare 0..1)
```

```
SHADER: gen-polar-lantern-snowtrain
IDENTITY: a brass-trimmed steam train with golden windows crosses a timber trestle at night, its headlamp marched through curl-carried steam, among moonlit peaks and snow
KEEP VERBATIM: one distance driving everything, steam solver, marched beam, locomotive / tender / carriages, trestle and valley, aurora, whistle jet and note rings, held lamp, params Speed / Headlamp / Steam / Snowfall
ADD:
  1. Beat embers — each bass hit knocks a handful of sparks from the wheels and ash pan; they fall under the deck as short streaks, swept back by the wind, pass behind the front timbers and light them for a moment
  2. Window light on the snow — every carriage window lays a golden pool on the snowbanks below, slanted and stretched by the grazing angle; the pools ride with the train while the drifts run through them and break them up
  3. Diamond dust — ice crystals in the headlamp glint one at a time as their faces line up with the beam, so turning the lamp lights different ones; and they bend its light into a short piece of ice halo across the beam, red inside and blue outside
  4. Whistle pressure burst — a click's blast sends out a pressure front that shoves the steam and the falling snow aside as it passes, with a pale shell of vapour condensing behind it near the dome
FORBID: explosions, lens-flare stacks, changing the train's pace, new smoke system
A PACKING: unchanged from row 1 up; row 0 texel 4 .w (zero at HEAD) = slow bass level, texels 5..7 = the last three bursts (age, strength, seed, wind at the time)
```
