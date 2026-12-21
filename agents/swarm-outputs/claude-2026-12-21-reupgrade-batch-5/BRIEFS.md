# BRIEFS — 2026-12-21 re-upgrade batch 5 (Christmas / Weeks on Fire, second pass)

Written before any WGSL edit. Four shaders: `gen-jfa-burn-front` (seed / flood / render),
`gen-wof-black-cat-laser-chase`, `gen-wof-laser-chladni-stage`, `gen-ice-cathedral-caustics`.

Shared constraint: all four `zoom_params` slots are in use in every file, so no param can be
appended. Every idea is therefore driven by an input that is zero in the default frame (audio
band, held pointer, click), and the default frame (silence, button up, no click) must stay
byte-identical to HEAD. No `extraBuffer` state is added (the engine clears it every frame).

```
SHADER: gen-jfa-burn-front
IDENTITY: a jump-flood distance field read as a burn front that eats the picture (or a sheet
  of parchment) outward over each 10 s segment: char behind, ember rim on it, source ahead.
KEEP VERBATIM: seed anchors and kindling grid, the eight-pass flood and its jump schedule,
  reach = segmentPhase x span + bass offset, char / rim / core / coals, cracks, rim sparks,
  face guard, parchment fallback, all four params.
ADD:
  1. Drawn fuse — while the pointer is held, a thin core of the ignition disc is stamped with
     its birth time in the seed id and re-seeds itself from C until the segment ends, so a drag
     leaves a burning line instead of one moving dot; the render shows it as a white-hot,
     sputtering fuse. Native: it is more ignition seeds for the same flood.
  2. Lofted embers (treble) — sparks detach from sites on the hot rim and rise, swaying and
     cooling. Native: the rim sparks HEAD has are pinned to the rim; these leave it.
  3. Preheat curl (mids) — just ahead of the front the unburnt picture shimmers, shrinks back
     from the fire and browns before it chars. Native: it is the band of the same distance
     field one step ahead of the rim.
  4. Coal-vein breath (bass) — ridged veins in the coal bed behind the front flare in waves
     that travel back from the rim. Native: deepens the existing coals / crack layer.
RESCUES: with no picture bound (Generative present, storage row 0 at the bottom) the held
  pointer, the click seeds and the face-guard centre were compared raw with storage uv, so
  they landed vertically mirrored. Flip them in that mode only (BINDING_CONTRACT pointer rule).
FORBID: screen-space shockwaves, palette swaps, any change to the flood pass or the field packing.
A PACKING: unchanged (seed uv, dist², id). Ids >= 2 now mean "fuse, born at id - 2 seconds".
```

```
SHADER: gen-wof-black-cat-laser-chase
IDENTITY: a darting laser dot that leaves persistent red streaks over backyard footage, neon
  scatter on silhouette edges, amber eyeshine, a green porch sweep on the drop.
KEEP VERBATIM: dot state and steer in C(0,0), trail field and its diffusion / decay / cap,
  Sobel edge scatter, eyeshine, click spark bursts, drop sweep and lawn burn, face guard
  (default off), stand-in backyard and cat, all four params.
ADD:
  1. Pounce rake — when the steered dot is whipped fast, three amber claw lines are raked into
     the trail field just behind it, and the eyeshine flares. Native: it is the cat's answer
     to the dot, written into the same trail field.
  2. Prism split on bursts — each click burst is ringed by a halo that splits into a cyan and
     a magenta ring at slightly different radii, with diffraction spokes. Native: the burst
     already scatters the beam into sparks; this is the light it splits off.
  3. Drop bounce (bass) — on a bass-heavy drop the green lawn hit throws bounce light back up:
     it relights the footage's own colours around the hit and puts a green rim on silhouette
     edges nearby. Native: it is the spill of the existing sweep.
FORBID: touching the trail packing, changing the auto dart path, a second dot.
A PACKING: unchanged (rgb = raw trail energy capped at 6; texel (0,0) = dot x, y, steer, 1).
```

```
SHADER: gen-wof-laser-chladni-stage
IDENTITY: three laser fans through stage haze whose beams bead up along the nodal lines of an
  invisible, band-weighted Chladni plate; the drop or a click jumps the figure up a harmonic.
KEEP VERBATIM: clMode / clField and the band weights, smoothed bands and plate centre in C,
  fan geometry, beam gates, cross flares, haze layers, sheet, rim light, drop / click
  harmonic jump and truss aim, face guard (default off), stand-in stage, all four params.
ADD:
  1. Nodal dust (treble) — grains of dust gather on the nodal lines, as sand does on a real
     plate, and glitter where a beam or a beam crossing passes through them.
  2. Plate lean — while the plate is dragged it leans into the drag (the figure rotates) and
     the emitter rig tilts with it, then both settle. Eased in a free state channel.
  3. Overtone ring — a click sends a ring out across the plate from the click point; inside
     the ring the next harmonic's nodal lines show as a pale second figure and the beams bead
     on them too. Native: the click already excites a harmonic; this shows it travelling.
FORBID: new fans, recolouring the fans, replacing the figure.
A PACKING: display RGBA; texel (0,0) = smoothed bands, 1; texel (1,0) = plate centre x, y,
  lean (was 0), 1.
```

```
SHADER: gen-ice-cathedral-caustics
IDENTITY: a raymarched gothic nave of ice lit by a hand lantern, with dispersed caustics on
  the mirror floor and piers and icicle prisms overhead; pulses ring down the ribs.
KEEP VERBATIM: icMap and every SDF, march / normal / shadow, caustic web and its dispersion,
  icicle glints, floor reflection, bell cadence, click toll, bass glow, camera, lantern
  control in C(0,0), all four params.
ADD:
  1. Frost motes (treble, and shaken loose by a toll) — slow falling motes on depth planes in
     the nave, lit by the lantern and brighter where a caustic shaft passes through them.
  2. Rib sub-bounce (lantern carried, mids) — the candle's warmth scatters inside the arched
     ribs: a wrap-lit, flickering warm glow under the ice. Carry is eased in a free channel.
  3. Bell ripple on the floor (click) — a toll sends a slow ripple across the ice floor that
     bends the mirror reflection and glints on its crests.
  4. Organ-chord refraction (bass) — three travelling swells widen the dispersion, so the
     caustic rainbows and icicle spectra spread and close down the nave.
FORBID: changing the geometry, the camera or the palette; screen-space rings.
A PACKING: display RGBA (ACES); texel (0,0) = lantern x, y, carry (was 0), 1.
```
