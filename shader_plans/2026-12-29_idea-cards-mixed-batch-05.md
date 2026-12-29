# Idea Cards: mixed batch 05 (watercolor, aerogel, aurora, volumetric fog)

Date: 2026-12-29. Written after reading and rendering `main` at 40da65c9, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `alpha-watercolor-wetness`
- `aerogel-smoke`
- `aurora_borealis`
- `atmos_volumetric_fog`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** no packing change. Anything that persists uses the fields A already holds.
- **Time:** no audio or pointer value multiplies absolute time in anything added.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (SwiftShader, thumbnail test scene with depth; fog also over black, as the generator stage runs it)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| alpha-watercolor-wetness | photo on toothed paper, a coloured stroke under the pointer | every click leaves a black disc, every stroke a black rim; pigment runs up the page; the salt bloom moves 0.0 % of pixels |
| aerogel-smoke | soft blue smoke over the photo, white at the pointer | none in the picture; the smoke has no lit or shaded side |
| aurora_borealis | glowing sine lines with a soft haze | at T=600 a mids change of 0.02 moves 50 % of pixels |
| atmos_volumetric_fog | an even grey bank, lamp cone near the pointer | lamp is mirrored top to bottom (probe: `mirrored`); with the pointer low on screen three of four sliders move 0.0 % |

## Cards

```
SHADER: alpha-watercolor-wetness
IDENTITY: the photo printed on toothed watercolour paper, painted over with wet pigment that bleeds and dries
KEEP VERBATIM: water / pigment state, drying, tooth-scaled diffusion, pointer brush and its hue, click drops, cockling
  warp, salt bloom, glaze transmission, grain relief, mids backrun tint, bass haze, params Drying Rate / Pigment Deposit /
  Water Capacity / Flow Strength
INTERROGATION: ask a watercolourist what wet paper does. The wash creeps into the dry paper along the fibres, it dries with
  a hard dark outline, and a drop of clean water in a damp wash blooms into a cauliflower.
ADD:
  1. Wicking - water crosses into drier paper, fast along fibres and slowly between them, and takes its pigment along. The
     rate depends on how wet the paper is, so the front stays sharp and grows feathered fingers instead of blurring
  2. Tide line - pigment piles up at the rim of a wash and dries as a hard dark outline. Read from the edge of the stored
     pigment, so it strengthens as the water leaves and stays once the paper is dry
  3. Cauliflower - a click drops clean water. In a damp wash it shoves the pigment outward to a crinkled front, which then
     dries with its own tide line. On dry paper it only wets the paper
FORBID: a fluid solver, neon ink, display history in A
RESCUES:
  a. Pigment (0,0,0) means none, but was painted as black. Water without pigment now shows wet paper
  b. Pigment flowed from dry to wet and the gravity term pointed up the page. Both reversed; one hop is now capped, since a
     sharp edge used to fetch pigment from a quarter of the frame away
  c. Pigment kept diffusing on dry paper, so nothing ever set. It now locks when dry, as the description says
  d. The salt bloom threshold is above anything the drying rate can reach. Now relative to the drying rate
  e. Treble granulation re-rolled its noise every frame. Now fixed in the paper
  f. Photo sampled half a texel off; depth read with working-size texel coordinates; brush and drops not aspect corrected
A PACKING: raw pigment.rgb + water.a, exact clamped C loads; unchanged
```

```
SHADER: aerogel-smoke
IDENTITY: weightless blue "frozen smoke" drifting over the photo, lit by the pointer
KEEP VERBATIM: transport of density / energy / velocity, sub-pixel exact-load advection, vorticity confinement, held plume,
  click plumes, Rayleigh and Henyey-Greenstein light, dichroic extinction, params Density / Blue Scatter / Light
  Intensity / Background Visibility
INTERROGATION: ask someone who handles aerogel. A thick block goes milky and things behind it lose their edges, light
  enters on one side and dies out toward the other, and it was flown on Stardust to catch comet dust, which left tracks
  shaped like carrots.
ADD:
  1. Lamp-side shading - a short walk from each pixel toward the pointer adds up the stored density in between, so thick
     smoke has a lit face and a shaded one. (Beer-Lambert is saturated in 12.8. This is not extinction of the photo, which
     the file has, but the light's own path, which it lacks.)
  2. Milky haze - forward scatter blurs the photo in proportion to the smoke in front of it. Clear air stays sharp
  3. Stardust tracks - now and then, and on every click, a grain flies in and stops: a hollow wide at the entry, tapering to
     a bright grain at the tip, walls packed denser. It is cut into the stored density, so the smoke's own flow heals it
FORBID: fire, particles, neon, a pressure solver
RESCUES:
  a. Depth was read with working-size texel coordinates; now sampled at uv
A PACKING: raw [density, scattering energy, velocity.x, velocity.y], exact clamped C loads; unchanged
```

```
SHADER: aurora_borealis
IDENTITY: bright ribbons waving across the sky over the photo, green above and violet below
KEEP VERBATIM: ribbon paths, colour by height, crest corona, reconnection sparks, proton arc, star occultation, curtain
  modulation, pointer pull, click shock pulses, bass envelope, params Num Ribbons / Flow Speed / Ribbon Width / Glow Intensity
INTERROGATION: ask an aurora photographer what separates a curtain from a glowing line. Tall rays stand on a sharp lower
  edge, dark gaps drift through the glow, and south of it all a row of green pickets sometimes appears.
ADD:
  1. Field-aligned rays - light rises from the lower edge of each ribbon in thin rays of unequal height, green at the foot
     and red at the top, with slow waves of brightness running up them (flaming aurora)
  2. Black aurora - thin dark curls drift through the diffuse glow, where current flows back down. They take light away, so
     the overlapping haze gets structure instead of more white
  3. Picket fence - short, evenly spaced green stripes hang under the southern arc and drift west, over part of its length
FORBID: more ribbons, rainbow palette, lens flares, landscape
RESCUES:
  a. Mids multiplied absolute time, so the ribbons jumped with the music, further the longer the app had run. Constant rate
     plus a bounded offset. Flow Speed still scales time: A has no free channel to accumulate a phase in
  b. The curl noise hashed a continuous coordinate: nothing for most of the frame, a cut in the ribbon where the hash wraps.
     Now smooth noise, so the ribbons wander a little, as the description says
  c. History is stored after ACES and was added before it, so tone mapping compounded. Mixed in display space
A PACKING: ACES display RGB, smoothed bass envelope in alpha, exact C load; unchanged
```

```
SHADER: atmos_volumetric_fog
IDENTITY: a bank of ground fog with a lamp shining down into it
KEEP VERBATIM: height falloff, two-layer fBm breakup, ten-step shaft march with depth occlusion, forward-scatter phase, motes,
  held clearing, luma emission, transmittance, params Fog Density / Light Intensity / Scattering / God Rays
INTERROGATION: ask a forecaster looking at a fog bank from a hill. Its top is a lid, and wind over the lid rolls it into
  breaking waves. Something moving through it leaves a lane that closes slowly. A low sun picks out every lump.
ADD:
  1. Kelvin-Helmholtz billows - the bank gets a top, and the wind shear across it winds that top into a row of rolling
     crests that curl up and relax. Above the lid only thin haze is left
  2. Lanes that close - the clearing round the held pointer, and now a hole punched by each click, is remembered in the
     stored density and filled in from its edges over a second or two instead of snapping shut
  3. Lamp relief - faces of the stored density that turn toward the lamp are brighter, the far sides darker, so the bank
     has volume. Strength follows Light Intensity
FORBID: rain, a rainbow or fogbow (lamp and bow cannot share this view), coloured light
RESCUES:
  a. The lamp was mirrored top to bottom in Generative input. Pointer and clicks now go through `_gen_pointer.wgsl`, and the
     shaft falls from the lamp down into the fog. THIS CHANGES THE DEFAULT PICTURE
  b. Lamp glow and clearing were not aspect corrected, so they were ovals on a wide screen
  c. Mids multiplied absolute time in the drift. Constant rate plus a bounded offset
  d. uv had no half-texel offset
A PACKING: raw (bass envelope, density, interaction, output alpha), exact C load; unchanged
```

## Results (added after the edit)

Where the result differs from the cards, or was found while implementing:

- `aerogel-smoke`, idea 3: the tracks are drawn in the optical density of the current frame, not cut into the stored
  density. Cut into the state, they were pulled into comb-like streaks by the flow. Only the heat of the impact goes into
  the stored energy. So a track fades on its own clock (2.8 s) and the smoke does not heal it.
- `atmos_volumetric_fog`: a small glow around the lamp was added, so the lamp can be seen when it hangs above the bank.
- `atmos_volumetric_fog`: a hole punched by a click also piles up a denser rim.

**Default pictures that change:**

- `aurora_borealis`: ribbons sit elsewhere (rescues a and b) and carry rays. 95 % of pixels move.
- `atmos_volumetric_fog`: the bank has a top with clear air above it, and the lamp shines down. 56 % of pixels move.
- `alpha-watercolor-wetness`: strokes have no black rim and clicks leave no black disc. 10 % move with an idle pointer.
- `aerogel-smoke`: same picture with a lit and a shaded side. 15 % move.

Where each idea is: search `(2026-12-29)` in each file.
Kept verbatim: every idea in the earlier headers, all params, all A packings.

### Render evidence (SwiftShader, not a real GPU)

Share of pixels moved by more than 4/255 when one idea is turned off, 384 px, T=600, default params. Watercolour starts
from a damp wash with one clean drop, aerogel and fog have one click:

| Shader | Idea | Pixels | Shader | Idea | Pixels |
|---|---|---|---|---|---|
| watercolor | wicking | 7.2 % | aurora | field-aligned rays | 41.6 % |
| watercolor | tide line | 3.9 % | aurora | black aurora | 11.0 % |
| watercolor | cauliflower | 3.9 % | aurora | picket fence | 3.0 % |
| aerogel | lamp-side shading | 64.1 % | fog | billows | 17.8 % |
| aerogel | milky haze | 6.2 % | fog | lanes that close | 5.0 % |
| aerogel | Stardust tracks | 0.9 % | fog | lamp relief | 23.8 % |

The tracks are small and brief on purpose: one every 3 s at most, plus one per click.

HEAD against the edit:

| | watercolor | aerogel | aurora | fog |
|---|---|---|---|---|
| mids +0.02 at T=600, pixels moved | not in the clock | not in the clock | 50.6 -> 0.5 % | 0.7 -> 0.0 % |
| mean luma at T=600 | 0.335 -> 0.333 | 0.451 -> 0.448 | 0.610 -> 0.647 | 0.073 -> 0.119 |
| largest luma step between frames, beating audio | .0008 -> .0007 | .0028 -> .0025 | .0192 -> .0148 | .0122 -> .0138 |
| frame cost, 192 px, run alone | 5 -> 9 ms | 7 -> 12 ms | 7 -> 12 ms | 11 -> 13 ms |

Pixels moved by each slider from 0 to its maximum, pointer moving:

| | slider 1 | slider 2 | slider 3 | slider 4 |
|---|---|---|---|---|
| watercolor | 4.8 -> 6.1 % | 4.5 -> 7.3 % | 3.4 -> 5.3 % | 3.0 -> 3.4 % |
| aerogel | 76.7 -> 74.5 % | 62.3 -> 60.4 % | 77.5 -> 74.3 % | 60.2 -> 60.6 % |
| aurora | 70.8 -> 73.9 % | 71.8 -> 81.3 % | 93.9 -> 94.8 % | 71.5 -> 80.0 % |
| fog | 71.5 -> 41.3 % | 0.0 -> 18.0 % | 0.0 -> 14.4 % | 0.0 -> 12.8 % |

Fog Density covers less of the frame than before because the air above the bank is now clear.

- Zero non-finite pixels and no validation errors in every run: `npm run shader:render` at T0=0 and T0=600, all params and
  audio at full with nine clicks from T=7200, all params at zero, rgba16float state.
- No strobe: with steady audio, once the first second has filled in, full-frame mean luma moves by at most 0.0003 between
  frames over 300 frames from T=600. With a beating input the steps are the ones in the table.
- **Watercolor, aerogel and aurora cost about 1.6 to 1.8 times HEAD.** Worth watching on slow GPUs.
- Pointer probe on the fog: clicks `correct`, pointer `inconclusive` (HEAD: `mirrored (weak)`, clicks `no local
  response`). The probe looks for a change near the pointer, and in a layered bank the lamp lights the fog below it. In a
  scratch copy with the fog made even and the same pointer code, the pointer also reads `correct`.
- Real-GPU visual QA and thumbnails: external. The upgrade ledger was not touched, by request.
