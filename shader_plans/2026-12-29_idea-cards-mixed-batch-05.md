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
