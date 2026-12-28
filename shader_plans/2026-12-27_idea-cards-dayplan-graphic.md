# Idea Cards: further pass on four graphic shaders of the Dec 12 day plan

Date: 2026-12-27. Written after reading and rendering `main` at d288206, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. No file in common with the other batches of today.

- `gen-hyper-labyrinth`
- `gen-art-deco-sky` (its sibling `gen-art-deco-sky-prismatic` is not touched)
- `gen-cyber-terminal`
- `gen-echo-dunes`

## Shared constraints

- **Params:** `zoom_params` is one `vec4`, the engine has no fifth lane, and all four are in use in every
  file. An appended param could not reach the shader, so none is added. Saved params stay byte-exact.
- **Default look:** as in the other later passes, the stand-in for "a new param that defaults to zero" is an
  input that is zero in a still preset: an audio band, a held pointer or a click. In silence, with nothing
  held and no click, colour, alpha, depth and A must equal `main` at any slider setting. With music a saved
  preset does look richer than on `main`; no slider turns that off.
- **State:** none added. Everything that travels is a pure function of time or of click age. A keeps its
  packing. No new `extraBuffer` use (the engine clears it every frame).
- **Time:** no audio, slider or pointer value multiplies absolute time.
- **Tone:** new light is clamped before the ACES curve. Alpha keeps its meaning.
- **Pointer and clicks:** new reads use `genPointerUv()` / `genRippleUv()`.
- **Formulae:** every idea comes from the subject. No §12 row is claimed.

`main` renders (640x360: silent, music, held, click): four intact pictures, no non-finite output.

## Cards

```
SHADER: gen-hyper-labyrinth
HEAD RENDER: pale ice corridors with magenta and cyan vein cells in thin glass rims, soft neon haze
IDENTITY: a neon maze that is visibly a slice through a turning 4D gyroid
KEEP VERBATIM: maze midline, W-slice tint, cul-de-sac chambers, floor treads, W-modulated thickness,
  corridor AO, vein-cell rims, advance / recede sheen, camera basis / noclip / click-front rescues, orbit,
  held swirl, click fronts, params Labyrinth Scale / Morph Speed / Neon Glow / Wall Thickness
INTERROGATION: what does a worn floor do that a wall does not? It takes a polish. What hangs in a dead end?
  Dust, because no air moves there. How many mazes are in the picture? Two: a gyroid wall separates two
  corridor systems that never meet, and nothing in the picture says so.
ADD:
  1. Polished treads (mids) - floor faces mirror the neon rims of the walls above them. One short reflected
     march; the worn stripes between the treads hold the reflection, the treads break it
  2. Dead-end dust (treble) - motes hang in the air pockets where the gyroid gradient vanishes, amber near
     the pocket's middle. They sit in the 3D corridor, so they pass behind walls and slide with the orbit
  3. Corridor pulse (click) - light starts in the corridor under the click and floods only that one of the
     two corridor systems. Walls that face the other system stay dark, and the front is late round corners
FORBID: more screen-space rings, a ground plane, glow added to the void
A PACKING: unchanged, persisted neon RGB + alpha. The pulse is neon and leaves the usual afterglow; the
  reflection and the dust are display only
```

```
SHADER: gen-art-deco-sky
HEAD RENDER: tower in fogged cream and gold, lit casements, sunburst fan on the band, blue lacquer sky tiles
IDENTITY: an endless ride up a gold and black deco tower under a stepped sunburst sky
KEEP VERBATIM: setbacks, casement mullions, zenith sunburst, elevator cabs, fan-vault lacquer tiles, minor
  rays and chevron tips, engraved fan relief, searchlight, click halos, 240-unit ascent wrap, params City
  Density / Ascent Speed / Gold Glow / Fog Density
INTERROGATION: how do real setback towers show their steps at night? Cove light hidden behind each cornice,
  washing the wall. What does a deco poster put across a sunburst? A flat bank of scalloped cloud. What does
  a lift do that these never do? It stops when called.
ADD:
  1. Lit cornices (mids) - a warm tube runs along the edge of every setback and washes the wall below it.
     The tiers light one after another up the tower
  2. Scalloped cloud bank (bass; hold) - three overlapping rows of flat scallops drift round the sky in front
     of the sunburst, each with a thin gold rim. The rays go behind it. A held searchlight shows it too
  3. Cab stops at a floor (click) - the cab on the face you were looking at when you clicked halts at the
     next floor, its doors part and light spills on the landing, then it catches up with its old schedule
FORBID: realistic volumetric cloud, more rays, rain, a second tower
RESCUES (not ideas):
  - the searchlight and the click halos compare the raw pointer with storage uv, so they appear at the
    vertically mirrored spot. Both go through genPointerUv() / genRippleUv(). Nothing changes at rest
A PACKING: unchanged, pre-ACES history RGB, coverage in alpha
```

```
SHADER: gen-cyber-terminal
HEAD RENDER: green segment-glyph rain in a curved tube, pale window glare upper left, prompt line, hum bar
IDENTITY: a CRT terminal showing glyph rain behind curved glass
KEEP VERBATIM: 3x5 segment font, white-hot leaders, column gaps, restart flash, barrel scanlines, corner
  misconvergence, shell prompt and cursor, vignette and window reflection, hum bar and tear, Dec 13 phase
  rescue, params Grid Density / Glyph Sharpness / Character Brightness / Scanline Bloom
INTERROGATION: what does a tube remember? The text that stood still on it. What does glass do with the one
  thing that blinks? It carries a second, smeared copy. What fails first when the supply sags? The
  horizontal oscillator.
ADD:
  1. Burn-in (mids; click) - now and then a column drops out. Its last glyphs stay on the dead phosphor,
     a little fat and going from green to ochre, until the rain comes back. A click drops the column under it
  2. Cursor in the glass (treble) - each blink of the cursor is caught in the window reflection as a flat
     streak that widens and dies while the cursor is off. It moves as the prompt types
  3. Hold slip (bass hit; click) - the lines below a break lose horizontal hold: they jump sideways, wrap
     round the tube with the dark blanking bar in view, and lean back into place further down
FORBID: RGB-split glitch blocks, full-frame flashes, a new font, more bars
A PACKING: unchanged, raw HDR display RGBA history
```

```
SHADER: gen-echo-dunes
HEAD RENDER: cream dune ridges with thin wind lines over a violet and orange sky, pale echo rings at the pointer
IDENTITY: wind-carved ridges with sound rings running over them
KEEP VERBATIM: slipface shade, wind streaks, saltation, avalanche tongues, stoss ripples, cornice, skyline,
  sky-lit shadows, spindrift, echo returns, Dec 13 pointer and phase rescues, params Dune Scale / Wind
  Speed / Mirage / Echo Rings
INTERROGATION: who made the sound? Someone walked here. What in sand is brighter than sand? A mica face that
  happens to point at you. Where is the echo in Echo Dunes? The rings run out and never come back.
ADD:
  1. Footprints (click; mids) - a line of prints walks up the windward face from the click, left and right,
     each pressed in with a lit far rim. The wind fills the oldest first, sooner with more wind. They ride
     the dune. Music sends a walker of its own
  2. Mica glints (treble) - single grains on sunlit crests flash as the face turns past the right angle.
     Points with short rays, none in shade or on the slipface
  3. Skyline echo (click; bass, hold) - the rings bounce off the distant skyline and come back from its
     mirror image, fainter, softer and warmer. A click's echo is heard only after the ring has got there
FORBID: more rings from the pointer itself, dust storms, a sun disc
A PACKING: unchanged, raw HDR display RGBA history. extraBuffer[133] stays as `main` has it
```

## Open call (not changed here)

In Generative input storage row 0 is shown at the bottom. Three of these files are drawn for row 0 at the top,
so on screen the art deco tower hangs down, the dunes sit above their sky and the terminal's rain rises.
The labyrinth has no clear up. Turning them over would change every saved picture, so it is left to you.

## As built

All twelve ideas are in the files; grep "Idea (2026-12-27)" and the "Ideas (2026-12-27)" header line.

| Shader | Where each idea lives |
|---|---|
| labyrinth | 1 `mirroredVeins` and the `mirrorGate` block; 2 `deadEndDust`; 3 `traceClick` (once per 16x16 tile, shared memory) and `corridorPulse` |
| art deco | 1 the `cornice` block; 2 `cloudBank`; 3 `cabCall` and the door block after the cab |
| terminal | 1 `darkColumn` and the `burn` block; 2 the `glassGate` block; 3 `holdSlip` and the `blank` bar |
| dunes | 1 `footprints` and the `walkGate` block; 2 the `glintGate` block; 3 the `returned` block |

- **Default look:** in silence, with nothing held and no recent click, colour, alpha, depth and A are bit-identical to `main` in 15
  setups per shader: defaults at start times 0 / 600 / 6000 s, all sliders at min and at max, each slider alone
  at both ends, a moved pointer, `rgba16float` state, an old click. After music and a click followed by quiet
  each returns to the same picture (terminal: a trace of 4e-25 is left in its decaying trail).
- **Limits:** audio at 3.0, 50 clicks and a held pointer, three slider sets, t = 0 and 600: no non-finite
  value. The largest frame-to-frame step in mean luma with a 2 Hz kick is within 10 % of `main` in all four.
- **Rescue proof:** the pointer probe reads art deco clicks as mirrored on `main` and correct here.

Moved from the cards:

- **Cab:** the card had the cab stop at the next floor on its own way. At the default ascent it had usually left the
  picture by then, or no cab was in view at all. The nearest cab now rides express to the floor coming into
  view, stands with its doors open, and rides back to its schedule.
- **Corridor pulse:** added light drowned in the pale haze, so the pulse takes over the hue of the veins (amber)
  and the other corridor system dims while it runs.
- **Dunes:** the sand is above what the tone curve can show, so prints, returning rings and the ground round a
  glint darken the sand; light alone could not be seen.

**Cost** on SwiftShader, 384x216, ms per frame, `main` -> edit:

| Shader | At rest | Music | Music + hold + click |
|---|---|---|---|
| gen-hyper-labyrinth | 21 -> 52 (2.5x) | 22 -> 47 (2.2x) | 22 -> 58 (2.7x) |
| gen-art-deco-sky | 48 -> 51 (1.05x) | 48 -> 53 (1.1x) | 49 -> 54 (1.1x) |
| gen-cyber-terminal | 14 -> 19 (1.4x) | 14 -> 19 (1.3x) | 13 -> 19 (1.4x) |
| gen-echo-dunes | 10 -> 21 (2.1x) | 11 -> 20 (1.8x) | 11 -> 21 (1.9x) |

In the labyrinth more than half of the extra time at rest is the workgroup barrier, which a software renderer pays for and a
GPU hardly does. **Open:** real-GPU frame time and look were not measured; the labyrinth is the one to check.
