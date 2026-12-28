# Idea Cards: further pass on four nature shaders from the Dec 12 day plan

Date: 2026-12-27. Written after reading and rendering `main` at d288206, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. All four were last upgraded on 2026-12-13.

- `gen-aurora-borealis-synthesis`
- `gen-alien-flora` (`gen-alien-flora-ecosystem` is a different file and is not touched)
- `gen-bioluminescent-abyss`
- `gen-stardust-nebula`

Zero overlap with the other batches.

## Shared constraints

- **Params:** `zoom_params` is one `vec4`, the engine has no fifth lane, and all four are in use in every
  file. An appended param could not reach the shader, so none is added. Saved params stay byte-exact.
- **Default look:** the stand-in for "a new param that defaults to zero" is an input that is zero in a still
  preset: music or a click. In silence and with no click, colour, alpha, depth and A must be byte-identical
  to `main`. With music a saved preset does look richer than on `main`; no slider turns that off.
- **The music gate is stateless.** Two of the four A packings have no room for a stored envelope, so each
  file uses `1 - exp(-k * loudness)`: zero in silence, nearly flat once music plays, so an idea stays in
  rather than flickering with the beat.
- **State:** none added. No `extraBuffer` writes (the engine clears it every frame), no `dataTextureB`.
- **Time:** no audio, slider or pointer value multiplies absolute time.
- **Tone:** new light is clamped before the ACES curve.
- **Pointer and clicks:** new reads use `genPointerUv()` / `genRippleUv()`.

## What `main` looks like (SwiftShader, defaults, with music)

- Aurora: S-shaped green curtains with violet and red folds over the whole frame, a few stars in the gaps.
- Flora: pale caps on pink stems over a green ground with cyan veins and spore prints.
- Abyss: dark tubes with magenta crowns, blue pulses, blurred snow; a vent and its orange mat far off.
- Nebula: very bright, nearly white, with cyan and rose patches; the pillar is a faint grey column.

No non-finite pixels and nothing blank, so no rescue is made.

**Seen and left alone:** flora and abyss negate `uv.y`, which puts their sky at storage row 0. The app shows row 0
at the bottom of the screen in Generative mode, so the ground hangs overhead there (already noted on
2026-12-13). The brief says to keep the ground as it is, and turning it over would change the whole default
picture. Every new idea is built in world space (up is world +y), so it stays right whichever way that call goes.

## Cards

```
SHADER: gen-aurora-borealis-synthesis
IDENTITY: folded green, red and violet curtains climbing over the whole sky
KEEP VERBATIM: altitude emission layers, sheared pleats, click substorm arcs, lower-border rim, pulsating
  columns, flaming fronts, fold-edge brightening, starlight in the gaps, the 2026-12-13 pointer rescue,
  params Intensity / Speed / Scale / Mouse Influence
ADD:
  1. Proton arc (mids) - a second, quieter aurora stands above the curtains. Protons swap charge on the
     way down and spread sideways, so their arc is wide, smooth and has no rays: one shallow bow in the
     hydrogen colours, rose H-alpha over blue H-beta, behind the green
  2. Drifting pleat (bass) - a single pleat works loose and slides slowly along the curtain from one side
     of the sky to the other. The folds in front of it are pushed together, the ones behind it open
  3. Substorm afterglow (click) - when the arc has climbed away, the sky it crossed does not go dark. A
     diffuse green patch is left, breaks into slow blinking patches, and fades over about ten seconds
FORBID: a second set of rays, rainbow bands, a pointer halo, any ring round the click
A PACKING: unchanged. Linear aurora-glow layer plus coverage alpha. The new light is aurora, so it is in
  the glow layer and adds a little coverage; the base image and the stars stay out
```

```
SHADER: gen-alien-flora
IDENTITY: a bioluminescent mushroom forest on a rolling, veined ground
KEEP VERBATIM: gill ridges, spore motes, margin light, mycelial veins and pulses, spore print, the
  audio-phase rescue, the ground orientation, subsurface, fog, organic alpha, params Vegetation Density /
  Sway Speed / Glow Intensity / Color Shift
ADD:
  1. Dew on the margin (mids, treble) - a string of beads hangs along each cap's edge, of uneven size.
     Each is a small lens: the cap's colour upside down inside it, dark at the top, a point of light at
     the bottom. Treble glints on a few of them
  2. Young shoots (bass, mids) - between four grown stems a pale shoot comes up, still curled, with a
     closed button for a cap. Each one keeps its own slow time: up, stand, sink back
  3. Settling spores (music; click) - grains fall from the gills, straight down, and land on the spoke of
     the print that lies under their own gill, which lights up for a moment and dims into the dust. A
     click taps the plant under the pointer and shakes a thick shower out of it
FORBID: new ground patterns, recolouring the caps, shoots in every cell, any change to the older motes
A PACKING: unchanged. Linear history RGB plus organic alpha
```

```
SHADER: gen-bioluminescent-abyss
IDENTITY: swaying tube worms with lit crowns on a dark sea floor, a smoking vent between them
KEEP VERBATIM: plume crown, bacterial mats, click chain reaction, smoker plumes, tip-light pools, marine
  snow, peristaltic pulses, the bass sway rescue, params Worm Density / Current Strength / Glow Intensity /
  Water Clarity
ADD:
  1. Scavenger (mids, treble) - now and then a giant isopod walks through the light under a worm. It is a
     shape against the pool, not a lamp: an oval of overlapping plates on fourteen moving legs, with two
     eyes that throw light back. Out of the pool it cannot be seen
  2. Chimney crust (bass) - an old vent is built, not poured. Pale anhydrite and rust sit on it in
     lumpy ledges, thick and dull at the foot, fresh and white at the mouth, and hot fluid shows
     through hairline cracks
  3. Snow in the plume (bass) - a flake that sinks into the smoke is lit from below by the vent mouth. It
     flares warm for as long as it is inside and goes grey again when it leaves
FORBID: fish, a second light source on the floor, brighter snow in open water, new click effects
A PACKING: unchanged. ACES display RGBA trail
```

```
SHADER: gen-stardust-nebula
IDENTITY: a bright emission nebula with a dust pillar and flare stars
KEEP VERBATIM: Beer-Lambert pillar, ionization rim, flare stars, recombination afterglow, dust reddening,
  single-scattering glow, params Cloud Density / Emission / Star Field / Gas Drift
ADD:
  1. Dark globule (mids) - a Bok globule hangs in front of the pillar: one small, cold, nearly opaque
     cloud with two crumbs beside it. Stars go out behind it, its edge is red before it is black, and
     a tail trails off the side away from the bright gas
  2. Flare shock (treble; click) - each flare sends out a thin shell. It is invisible in clear gas and
     shows only where it runs into dust, as a short bright arc with a darker, swept-up line in front. A
     click lights a flare of its own, and that flare ionizes the gas through the existing law
  3. Rim erosion (bass) - the ionization held in A eats the pillar. Where it is strong beside the rim
     the soft dust is bitten away, slowly, and the hard knots are left standing as small dark fingers
     that point at the light
FORBID: display colour in A, more stars, rings in clear gas, changing the pillar's own extinction
A PACKING: unchanged. r = held ionization, g = b = 0, a = tag and clock. Music changes nothing in A that it
  does not change on `main`; a click adds ionization to r, as the flare stars do
```

## As built

All twelve ideas are in the files, each under a comment that names it.

| Shader | Where each idea lives |
|---|---|
| aurora | 1 `protonArc`; 2 `pleatPull` / `pleatLight` in the march; 3 `substormAfterglow` |
| flora | 1 `dewDistance`; 2 `shootDistance`; 3 `settlingGrain`, `tappedCell` and the `settled` block on the ground |
| abyss | 1 `scavenger`; 2 `chimneyCrust`; 3 `plumeSnow` / `plumeLight` |
| nebula | 1 `globuleDepth`; 2 `flareShocks` / `shockShell` and the click loop; 3 `erodedRim`, fed by `storedIon` |

- **Default look:** in silence with no live click, colour, alpha, depth and A are byte-identical to `main` in ten
  setups per shader: default and extreme sliders, start times 0 / 97 / 600 / 6000 s, a held pointer, an old
  click, a tall frame, an image input and 16-bit state. No non-finite values there or with loud audio.
- **Nebula state:** with music only, A is byte-identical to `main`, so the globule, the shells and the erosion never
  feed back. A click adds ionization to r through the flare halo, as the card says.
- **Clicks:** in flora the click's own camera is rebuilt, so the plant under the pointer is the one that sheds.
  It was checked at six pointer positions.

**Departures from the cards**

- Flora: the new geometry has its own short march after the scene's. Put into `map()`, it shortened the scene's
  steps, and the pale wedges that `main` shows under some caps (overshoot of the flattened cap) vanished the
  moment music began. Now `main`'s march is untouched. The wedges themselves are left alone.
- Abyss: vents stand further away than the marine snow is drawn, so the lit flakes are read from the same lattice
  at the distance where the ray meets smoke.
- Nebula: the shells also show in thin dust sheets away from the pillar, or almost none would be seen. The rim
  fingers are ragged noise, not separate spikes: rows of spikes looked like a zip.

**Cost** on SwiftShader, 512x288, ms per frame, `main` -> edit. No real GPU has been measured.

| Shader | At rest | Music | Music and a click |
|---|---|---|---|
| gen-aurora-borealis-synthesis | 247 -> 258 (1.05x) | 244 -> 256 (1.05x) | 247 -> 267 (1.1x) |
| gen-alien-flora | 81 -> 124 (1.5x) | 81 -> 202 (2.5x) | 83 -> 226 (2.7x) |
| gen-bioluminescent-abyss | 253 -> 266 (1.05x) | 254 -> 263 (1.05x) | 255 -> 270 (1.05x) |
| gen-stardust-nebula | 49 -> 62 (1.3x) | 49 -> 68 (1.4x) | 49 -> 72 (1.5x) |

Flora is the one to check on a real GPU. The rest column is higher than `main` although every new block is behind an
`if` that is false there; the software renderer seems to pay for branches that a GPU can skip.
