# Idea Cards: later pass on four field and surface shaders of the Dec 14 batch

Date: 2026-12-27. Written after reading and rendering `main` at f0f36a0, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. No file in common with the other batches of today
(#1974 Weeks on Fire hybrids, #1975 Christmas shaders); no other pull request is open.

- `gen-magnetic-dipole-field`
- `gen-magnetic-field-lines`
- `gen-minimal-surface-soap-iridescence`
- `gen-torus-knot-rainbow`

## Shared constraints

- **Params:** the engine sends one `zoom_params` vec4 and all four lanes are in use in every file, so an
  appended param could not reach the shader. None is added. Saved params stay byte-exact.
- **Default look:** what stands in for "a new param that defaults to zero" is an input that is zero in a
  still preset: an audio band, a held pointer or a click. In silence, with nothing held and no click,
  colour, alpha and depth must equal `main`, at any slider setting. With music a saved preset does look
  richer than on `main`; no slider turns that off.
- **State:** none added. Three of the ideas travel, and all are pure functions of time or of click age.
  No `extraBuffer` writes, no `dataTextureB`; A keeps its packing.
- **Time:** no audio, slider or pointer value multiplies absolute time.
- **Tone:** new light goes in before the existing ACES curve, on emission that is clamped first.
- **Pointer and clicks:** new reads use `genPointerUv()` / `genRippleUv()`.
- **Formulae:** every idea comes from the subject. No §12 row is claimed.

`main` renders (640x360: silent, music, held, click): four intact pictures, no non-finite output.

## Cards

```
SHADER: gen-magnetic-dipole-field
IDENTITY: a planet in glowing dipole field lines, belts at its waist, the solar wind's curved front to
  the right
KEEP VERBATIM: Lorentz helices, mirror bounce and loss cone, auroral curtains, Van Allen belts,
  magnetopause and bow shock, filing clumps, magnetic null, plasmasphere, ring current, substorm front,
  display-space trail, pointer flip, params Field Strength / Particle Speed / Line Density / Color Shift
INTERROGATION: what does a gust of solar wind do? It dents the nose, and the dent runs down both flanks.
  What falls where the lines are open? Polar rain. How does a field line carry a shove to the ground?
  As a twist (an Alfven wave).
ADD:
  1. Compression pulse (click; bass) - a dent starts at the subsolar nose of the magnetopause and runs
     down both flanks. The curve itself moves in and springs back, bright where the dent is, and the bow
     shock follows it a little later and shallower
  2. Polar rain (treble) - fine pale streaks fall along the open lines over both poles, each in its own
     flux tube, and end in a weak glow on the polar cap
  3. Twisting line (mids; hold) - on one closed line each side, a packet of twist leaves one foot, winds
     the line into two strands that pass over and under each other, and lands at the other foot
FORBID: a second planet, more rings or shockwaves, drops over the whole frame
A PACKING: as main (ACES trail layer; the ideas are overlays, so they never smear)
```

```
SHADER: gen-magnetic-field-lines
IDENTITY: iron filings combed by an orbiting dipole and the pointer's own magnet, with white field loops
KEEP VERBATIM: filing LIC, reconnection X-point, cyclotron helices, mirror pile-up, current sheet, polar
  cusp, tearing islands and their bounds, moment barb, CME click fronts, aux source under the pointer,
  params Field Strength / Particle Speed / Number of Dipoles / Trail Length
INTERROGATION: main's X-point ends after a short straight arm. Where do the arms really go? Along field
  lines, all the way to a magnet or off the plate. What happens to a sheet that is pulled too long? It
  pinches off a closed blob. What does a filing pattern hide? How strong the field is.
ADD:
  1. Separator lines (hold; bass) - the null is found by Newton steps and the four field lines that leave
     it are traced, so the X continues as curves that divide the magnets' territories. Beads of light
     run out along them. Traced once per 16x16 tile in shared memory, not once per pixel
  2. Plasmoid (click; bass) - the current sheet necks, and a closed blob with nested loops and a hot core
     breaks off and speeds away along the sheet, thinning as it goes
  3. Strength in the filings (mids) - the chains take their colour from log|B|: indigo where the field
     is weak, through cyan, to gold at the poles, and faint contour bands walk outward through the gaps
FORBID: more dipoles, more rings, recolouring at rest
RESCUES (not ideas):
  - dipoleField() is 0/0 at the source centre. With the pointer on a pixel corner (0.5, 0.5 on any even
    size) that pixel is NaN and shows black. Guard the divisor. One pixel changes, nothing else
A PACKING: ACES display RGBA, as main
```

```
SHADER: gen-minimal-surface-soap-iridescence
IDENTITY: a pale soap film between two wires, draining, with bands of interference colour
KEEP VERBATIM: Bonnet morph, drainage and Marangoni plumes, black film, Culick rupture and rim beads,
  surfactant web, Airy interference, fold caustics, wires, Gibbs meniscus, dimple, grading, params
  Bonnet Rotation / Surface Tension / Y Rotation / Caustic Glow
INTERROGATION: what does a draining film do at its lowest point? Drip. What do you see when you blow on a
  film? The colours wind up. What joins a film to a wire? Not a line but a fat, dark-sided channel. The
  picture is close to white, so new structure has to absorb and refract, not add light.
ADD:
  1. Pinch-off drops (click; bass) - a bead hangs from the lowest point of a ruptured hole's rim, draws
     out a neck, pinches off and falls with one small satellite. Bass makes small ones swell and fall
     from the lower wire. Each is a lens: dark edge, bright spot
  2. Stirred swirl (hold) - round the held pointer the thickness winds into a slow two-armed spiral, and
     its interference orders show as coloured arms, dense in the middle and loose outside
  3. Plateau borders (mids) - the film swells into a wide channel along both wires, its width uneven where
     plumes feed it: grey refracting sides, a bright line down the middle, and tight colour fringes
     where it thins into the film
FORBID: bubbles, foam cells, rainbow over the whole film
A PACKING: ACES display RGBA, as main
```

```
SHADER: gen-torus-knot-rainbow
IDENTITY: a pastel glass torus knot turning over a saturated, warped colour field
KEEP VERBATIM: capsule tube and its pinches, Kelvin waves, braid flares, flux core, over/under breaks,
  Cauchy bands, carrier torus and core ring, helical ribbon, Julia field, display-space trails, params
  Spin Speed / P Winds / Q Winds / Tube Smoothness
INTERROGATION: main draws the donut and the knot, but nothing says one is above the other. What would? A
  shadow. The ribbon is an edge in glass: what runs along a glass edge? A glint. Where two glass tubes
  nearly touch, what do they do? Light each other.
ADD:
  1. Shadow on the donut (bass; hold) - the strands on the near side cast a shadow on the carrier's plane,
     found by projecting them along the light, sharper where a strand is close and softer where it
     stands off. A held pointer carries the lamp
  2. Ribbon glint (click; treble) - a comet of light runs along the ribbon edge. Treble lights the one that
     is always circling; a click starts a pair that run apart from the strand nearest the click
  3. Contact glow (mids) - at each crossing the two strands warm where they face each other, more the
     closer they pass in depth. The break in the under-strand stays dark
FORBID: a floor, a second knot, new halos in the void
A PACKING: ACES display RGBA, as main
```

## Outcome (added after the edits)

All 12 ideas are in the WGSL, each under a comment that names it. A packing is unchanged in all four files.

**At rest** (silence, nothing held, no click) colour, alpha and depth match `main`: 11 configurations per
shader (default and extreme sliders, start times 0 to 6000 s, wide, tall and square, with input depth,
after an old click). Three shaders are bit-identical; the field lines differ by at most 4e-7 in two of
the 11. With the pointer exactly on a pixel corner, the one black pixel of the rescue is gone.

**Departures from the cards**

- Field lines, idea 1: this field is not divergence-free, so most of its nulls are plain sinks or
  sources, not X-points. A saddle is preferred when there is one; otherwise the lines leave along the
  null's own two axes. They fade while two nulls are equally good candidates.
- Torus knot, idea 3: strands that only run alongside each other are excluded, or half the knot glowed.

**Cost** on SwiftShader, 320x180, ms per frame, `main` → edit:

| Shader | At rest | Music | Music + hold + click |
|---|---|---|---|
| gen-magnetic-dipole-field | 20 → 22 (1.1x) | 23 → 26 (1.1x) | 22 → 28 (1.3x) |
| gen-magnetic-field-lines | 60 → 126 (2.1x) | 60 → 133 (2.2x) | 59 → 141 (2.4x) |
| gen-minimal-surface-soap-iridescence | 7 → 12 (1.7x) | 8 → 14 (1.8x) | 8 → 14 (1.7x) |
| gen-torus-knot-rainbow | 88 → 107 (1.2x) | 84 → 122 (1.5x) | 95 → 135 (1.4x) |

Repeat runs vary by about 20 %. The rest column is nearly as high as the others although every new block
is behind an `if` that is false there, so the software renderer seems to pay for branches that a GPU can
skip. **Open:** real-GPU frame time was not measured, and the field lines shader is the one to check.
