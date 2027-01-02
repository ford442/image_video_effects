# Idea Cards: mixed batch 09 (Kimi liquid glass, ASCII lens, temporal decay, aerogel HDR)

Date: 2027-01-01. Written after reading and rendering `main` at 088a16b, before any WGSL edit in this repository.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Ideas already named in each header are KEEP VERBATIM.

- `kimi-liquid-glass`
- `ascii-lens`
- `audio-reactive-temporal-decay`
- `aerogel-smoke-hdr`

## Shared constraints

- **Params:** all four `zoom_params` lanes are in use in every file. None added; saved params stay byte-exact.
- **State:** every A packing stays as it is. The engine shares A and C between all slots and never clears them, so C can hold
  another effect's state. Each file marks texel (0,0) with values its own state can never have, and only trusts C when the mark is
  there (`ascii-lens` already does). No `extraBuffer` writes.
- **Time:** no audio or pointer value multiplies absolute time in anything added.
- **Formats:** the engine's default state format is rgba16float (rgba32float is the ultra setting), so both are tested.
- **Rescues** repair defects measured on HEAD. They are listed apart and are not counted as ideas.

## What HEAD renders (software GPU, photo and painted night scene with depth, default params, T=0 and T=600)

| Shader | HEAD picture | Defect measured |
|---|---|---|
| kimi-liquid-glass | the photo with a few small bubbles on it; hardly any glass | with music the swell dies: its speed falls to 22 % of the silent one at T=600, because bass and mids multiply absolute time. After another effect, up to 99 % of pixels still show that effect a second later |
| ascii-lens | a black disc of tiny characters | 64 % of the lens is black on the photo and 99 % on the night scene. The top row and left column blend in the opposite edge of the picture |
| audio-reactive-temporal-decay | washed-out photo; red and blue wedges beside bright things near the edges | the picture is tone mapped twice. The colour fringe of the trail is cut off where its shift is under half a pixel, which draws the wedges. After another effect, up to 92 % of pixels are still wrong a second later |
| aerogel-smoke-hdr | a smooth slug of blue light with a cut-out edge | no depth is written. After another effect, 65 to 100 % of pixels are still wrong a second later |

## Cards

```
SHADER: kimi-liquid-glass
IDENTITY: a clear sheet of liquid glass over the photo, with a slow swell, a dome under the pointer and waves from clicks
KEEP VERBATIM: height / velocity / thickness / coverage solver, Snell refraction, Cauchy dispersion with DISP_K 200, total internal
  reflection, seed bubbles, signed-focus caustic, interference tint, params Glass Thickness / IOR / Depth Weight / Distortion
INTERROGATION: ask a glassmaker what gives away old hand-made glass. Cords: streaks of slightly different glass that never mixed
  in, and make a straight line behind them wander. Ask a painter how to show that a surface is glass at all: draw the window it
  reflects. And press a hand against it: what touches the glass stays clear, what stands behind it swims.
ADD:
  1. Cords - long wavy streaks of another refractive index lie in the sheet, drawn out along one direction and creeping slowly.
     They bend the photo by their own small gradient times the stored thickness
  2. The window - the sheet reflects a tall four-pane window. It is found through the normal the file already has, so the dome
     bends it, ripples shake it and steep flanks lose it
  3. Standing off - the shift of a refracted image is the bend times the gap behind the glass. Near things in the depth map
     touch the sheet and stay put, far things move by the full amount. Without a depth map nothing changes
FORBID: a second wave solver, oil-slick rainbow, frost, click cracks, a change to the dispersion constants
RESCUES:
  a. Bass and mids multiplied absolute time in the swell. Now bounded phase offsets on constant rates
  b. C was taken as this file's sheet whoever wrote it. Texel (0,0) of A now carries a mark (a height no sheet can have)
  c. Depth was read with working-size texel coordinates. Now sampled at uv
A PACKING: raw height, velocity, thickness, coverage; exact 5-tap loads; unchanged, except texel (0,0) = mark; ACES on writeTexture only
```

```
SHADER: ascii-lens
IDENTITY: a round lens at the cursor that shows the picture as ASCII characters
KEEP VERBATIM: the glyph tiers (blank . - + @ #) and their thresholds, cell-mean luma, Bayer tier dither, edge-directed strokes,
  per-cell FFT flicker, click scrambles and RGB split, bass radius breath, cursor glide, params Lens Radius / Character Density /
  Glyph Line Width / Brightness Threshold Bias
INTERROGATION: it is called a lens and has no optics. Ask anyone reading a printout through a loupe: the letters in the middle
  are bigger. Ask a 1970s line-printer artist how to get greys out of one typeface: strike the same spot twice. Ask an ANSI
  artist why their pictures are not mostly black: every cell has two colours, the character and the paper behind it.
ADD:
  1. Loupe - the lens magnifies. Characters and picture are larger in the middle and run back to normal size at the rim, so
     the picture still joins up there
  2. Double strike - a cell in the brighter half of its tier is struck a second time, a little off: a dot becomes a colon, a
     minus an equals sign, a plus an asterisk, a single stroke a double one. Twice the tones from the same characters
  3. Paper colour - each cell has a dim background in the colour of its darkest part, as on an ANSI terminal. Strongest, relative to
     the picture, where the picture is dark, so a dark scene no longer turns into a black disc
FORBID: falling code, CRT scanlines, green phosphor tint, a full font
RESCUES:
  a. uv was the texel corner, which mixed the opposite edge into the first row and column. Now the texel centre
  b. The scramble seed held the click's place in the list, so it re-rolled when an older click was dropped. Now its time only
A PACKING: display RGBA; texel (0,0) = glide state; unchanged
```

```
SHADER: audio-reactive-temporal-decay
IDENTITY: a graded, cinematic echo of the picture whose trails fade at a rate set by a band of the music
KEEP VERBATIM: decay and its audio drive, the bin range, spectral persistence per channel, bass push, fringe on the trails, row bright-pass
  streaks, bloom, spectral overlay, grain, scanlines, vignette, grade, params Decay / Audio Drive / Bin Lo / Bin Hi
INTERROGATION: ask a sound engineer what is missing from a control that has one time constant. Attack and release. Ask what a phosphor
  does: it lights at once and fades slowly, and darkness leaves no trail. Ask what a tungsten filament does when it is switched
  off: it goes amber, then red. And ask Harold Edgerton how to make a smear into a picture: fire the flash on the beat.
ADD:
  1. Attack and release - light arrives in the trail several times faster than it leaves. Bright things are sharp with a tail
     behind them, and dark things stop dragging a shadow. Decay keeps its meaning: it is the release
  2. Beat prints - on a bass onset, light that has just arrived is stored overexposed, so it outlives the smear around it. A moving light
     leaves one print per beat. A still picture has no new light, so it does not flash
  3. Cooling trails - what is left of a trail cools as it dims: blue goes first, then green. Only the part of the trail that is
     brighter than the live picture is coloured, and only on screen
FORBID: a second zoom or rotation in the loop, oil-slick colours, pointer control, a full-frame flash on the beat
RESCUES:
  a. The picture was tone mapped twice. Now once. THIS CHANGES THE DEFAULT PICTURE: deeper mid-tones
  b. The fringe and the push were cut to whole pixels, so shifts under half a pixel did nothing and drew wedges. Now four exact loads
     per channel, weighted by hand
  c. C was taken as this file's trail whoever wrote it. Texel (0,0) of A now carries a mark (negative light). It also holds the
     slow bass level and the print's strength, which idea 2 needs
  d. Grain could push black below zero, and pow() of that is undefined
A PACKING: linear trail RGBA before the grade, alpha floor 0.004, exact loads; unchanged, except texel (0,0) = mark, bass level, print
```

```
SHADER: aerogel-smoke-hdr
IDENTITY: a glowing blue plume of weightless silica smoke over the photo, lit from behind by a drifting lamp, with HDR bloom
KEEP VERBATIM: density / energy / velocity transport, pointer, autopilot and click brushes, chromatic extinction, lamp phase
  functions, energy-conserving bloom, params Density / Blue Scatter / Light Intensity / HDR Bloom
INTERROGATION: ask a particle physicist what aerogel is for. It is in their detectors because a fast particle outruns light in it,
  and the blue cone of light it drags along lands as a ring. Ask a street photographer about a lamp in mist: a white aureole
  with a brown edge, then faint coloured rings. And ask why this plume looks cut out with scissors: real smoke frays into threads.
ADD:
  1. Wisps - the thickness the light crosses is combed into threads that stream along the stored velocity, and a thin edge
     frays into them instead of ending in a line
  2. Cherenkov rings - now and then, and on every click, a particle crosses and a thin blue-violet ring flashes in the smoke and
     fades. It lights only where there is smoke
  3. Lamp corona - where the smoke passes in front of the lamp it shows the lamp's diffraction corona: pale aureole, brown edge,
     one or two faint rings
FORBID: the sibling's ideas of 2026-12-29 (lamp-side shading, milky haze, Stardust tracks), its vorticity confinement and updraft,
  a pressure solver, lens flare ghosts
RESCUES:
  a. C was taken as this file's smoke whoever wrote it. Texel (0,0) of A now carries a mark (a density no smoke can have)
  b. writeDepthTexture was never written. The scene depth is now passed on
A PACKING: raw density, energy, velocity; exact clamped loads; unchanged, except texel (0,0) = mark; ACES on writeTexture only
```

No idea had code when these cards were logged. Anything that turned out differently is listed under Results.
