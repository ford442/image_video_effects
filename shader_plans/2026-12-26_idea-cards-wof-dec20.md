# Idea Cards: second pass on the five Dec 20 Weeks on Fire hybrids

Date: 2026-12-26. Written before any WGSL edit. Zero overlap with the Christmas batches.
Contract: `docs/SHADER_UPGRADE_BATCH.md`. Helpers: `docs/WOF_HELPERS.md`.

Rules for all five:

- All four `zoom_params` are in use in every file, so there is no free slot for a new slider and
  nothing is appended. Saved params stay byte-exact. New ideas ride on inputs that are zero in a
  still preset (audio, held pointer, clicks, the drop) or stay small beside the HEAD picture.
- No `extraBuffer` writes. The engine rewrites it every frame, so state there does not survive.
- These files work in `scr`, a screen space with y = 0 at the top both with footage and without.
  The pointer and ripple uniforms are already in that space, so they are compared with `scr`
  directly. `genPointerUv` / `genRippleUv` return generator storage uv, which would mirror the
  pointer whenever footage is bound.

HEAD renders (384 px, SwiftShader, defaults; quiet / footage / audio / hold / drop / click) all came
back finite and valid. What they show is noted per card.

```
SHADER: gen-wof-neon-rain-porch-puddle
HEAD RENDER: back of the house with lamp and window, two thin beams, a dim puddle whose rings glint cyan and magenta; rain streaks are vertical and nearly invisible
IDENTITY: rain rings from a real wave equation in a patio puddle that mirrors a sodium porch lamp and two neon lasers
KEEP VERBATIM: wave PDE and its constants, raindrop cells, held wake and click splash, mirror puddle and smear, glints, wet patches, vertical rain streaks, glare envelope, face guard, stand-in backyard, params Rain / Neon / Puddle / Face Radius
RESCUES:
  - bass multiplied absolute time in the drop clock (t * rate * (1 + bass)), so every drop re-rolled whenever the bass moved, worse with uptime. The clock is now constant and bass opens a second set of drops. Silent picture unchanged
ADD:
  1. Oil-slick fringe: a skin of car oil gathers along the puddle's shoreline; its film thins toward open water and is stretched by the ripples, and it only shows colour where it has lamp, beam or sky to reflect. (Thin-film is a saturated formula; it is used here because a petrol rainbow on a wet patio is the subject)
  2. Wind-driven laser rain: a second, slanted sheet of rain that leans with slow gusts and is dark until it crosses a beam, where each streak flashes that beam's cyan or magenta
  3. Boot-wake: dragging the held pointer pushes a bow wave with two shoulder crests, scaled by drag speed, into the same wave equation, so the V spreads and reflects by itself
  4. Lightning on the drop: one forked bolt with a slow afterglow, mirrored in the puddle through the ripples; a click calls it down over the click
FORBID: rainbow over the whole puddle, rapid flash trains, a second fluid
A PACKING: unchanged
```

```
SHADER: gen-wof-suburban-fence-laser-web
HEAD RENDER: cyan and magenta fans over a roofline, with pickets drawn in green and white burn-in; the web goes straight, thick and white on the drop
IDENTITY: slack party-laser fans from three emitters burning the fence outline into phosphor, snapping taut on the drop
KEEP VERBATIM: three fans and their waver, burn deposit and blur, green afterglow, click cross-web, taut flare, steered node, emitter heads, face guard, stand-in suburb, params Web / Burn / Emitter / Face Radius
RESCUES:
  - mids multiplied absolute time in the sweep (t * rate * (1 + mids)), so the fans jumped with every mids change, worse with uptime. Mids now push the sweep by a bounded phase. Silent picture unchanged
ADD:
  1. Ionised arc nodes: the exact crossing of each cyan and magenta strand is solved, waver included, and the air there breaks down into a small spitting star of jagged arcs; treble and the drop feed it
  2. Porch moths: a few moths circle the steered node, flapping; they block the beams behind them and their wing edges light up in the beam colour as they pass through
  3. Focus pinch: while the pointer is held, both side fans bend to converge on it and the strands narrow and brighten into a hot waist; it eases in and out on the steer state HEAD already keeps
  4. High-voltage snap: on the drop a Jacob's ladder climbs each fan, a jagged arc strung strand to strand that runs outward once and burns into the fence where it crosses
FORBID: full-screen lightning, extra emitters, new burn colours
A PACKING: unchanged
```

```
SHADER: gen-wof-amp-feedback-halos
HEAD RENDER: guitarist, amp and wedge wrapped in amber, magenta and cyan contour rings; pointer howl rings; click burst
IDENTITY: standing-wave feedback halos hanging round every Sobel silhouette, one mode per audio band
KEEP VERBATIM: nearest-edge seed field, three modes and clocks, spring and echo, surge arc, howl node, click burst, parked face guard, club stage, params Feedback / Hum / Edge Gate / Face Radius
ADD:
  1. Tube overdrive: on bass peaks the bass mode clips the way a valve does, unevenly, so its rings square off and grow a second-harmonic ring between them, while an amber glow fills the valleys. Zero below the peak threshold
  2. Interference pearls: two stage monitors at the lip of the stage drive the same rings; where their waves arrive in step a ring swells into a bead and where they oppose it thins, so halos break into pearls along fixed hyperbolas
  3. Acoustic sweet spot: holding the pointer, or the last few seconds after a click, places a spot where the three modes lock in phase; rings inside stand bright and still, with a quiet null round the edge
  4. Cabinet thump: the drop kicks one pressure ring out of the amp cabinet; it bends the picture as it passes and carries a thin amber lip
FORBID: more click rings, colour cycling, blur over the cast
A PACKING: unchanged (seed index, spring, velocity, echo; rgba32float)
```

```
SHADER: gen-wof-backyard-fog-beams
HEAD RENDER: cyan and magenta cones crossing a pale key beam over a yard with two dim figures; fog itself is smooth with no fine detail; figures barely separate from the sky
IDENTITY: three moving-head cones raymarched through backyard fog, with silhouettes throwing shadow wedges
KEEP VERBATIM: cone and shadow march, curl-advected fog, three scatter memories, lock and strobe on the drop, flare, held pin beam, face guard, stand-in yard, params Fog Density / Beam Power / Shadow Depth / Face Radius
ADD:
  1. Tyndall motes: fine dust hangs in the air and is invisible until a cone crosses it, where each mote glints in that cone's colour; shadow wedges stay dark because the motes use the shadowed beam
  2. Porch back-rim: the sodium porch light catches the lamp-facing side of every silhouette, a warm edge against the cold beams, falling off with distance from the lamp
  3. Dual-head cross-sweep: while the pointer is held the two fence heads leave their idle sweep and scissor across the held point; eased in and out
  4. Shutter lock: when the drop locks the heads they split into gobo prongs at the lock point and throw one star there, pulsing slowly under 3 Hz, while shadow wedges print harder
OPEN CALL: HEAD strobes all three beams at 12 Hz for about a second on each drop. That is HEAD's drop envelope, so it is kept, and nothing new is tied to that rate
FORBID: brighter strobe, dust over the whole frame, extra heads
A PACKING: unchanged per texel; texel (0,0) becomes (hold ease, 0, 0, 0) and is skipped by the fog advection
```

```
SHADER: gen-wof-vhs-laser-burnin
HEAD RENDER: two laser fans leaving striped burn trails on a purple tape picture; the drop bar whites out most of the tube as it passes
IDENTITY: stage lasers scorching persistent phosphor afterimages into a worn CRT playing a worn tape
KEEP VERBATIM: burn and heat update, cooling colours, chroma bleed, tracking band, sync snap, wand, overload bar, scanlines and snow, face guard, stand-in singer, params Burn Persistence / Laser Power / Tape Wear / Face Radius
RESCUES:
  - the face guard was evaluated on the torn raster and returned the torn source, so a guarded face still jittered. It now uses the undisturbed screen position. No change while Face Radius is 0
ADD:
  1. Shadow-mask micro-phosphor: where a trail is hot the light resolves into red, green and blue phosphor slots laid on curved glass, with a little halation from its neighbours; cold picture areas are untouched
  2. Head dropouts: snare and treble hits knock oxide off the tape, short white dashes with a decaying tail on random rows, never the whole frame. Zero when silent, scaled by Tape Wear
  3. Degauss ring: a click fires the degauss coil at the pointer: a wobbling ring swells out, bending the raster and rotating the colour purity inside it, and rings down in about a second and a half
  4. Phosphor overload sweep: on the drop one front runs down the tube behind which the footage is left as its own green afterimage, brightest at the front and draining away
FORBID: barrel-distorting the footage, full-frame static, more white on the drop
A PACKING: unchanged
```

## Outcome (added after the edits)

All ideas above are in the WGSL, each under a comment that names it. SwiftShader renders at 384 px, HEAD
against the edit, default params, no audio, pointer idle, 4 s:

| Shader | Pixels moved > 2 % | Mean luma | Frame ms (software, HEAD → edit) |
|---|---|---|---|
| gen-wof-neon-rain-porch-puddle | 6.3 % | 0.078 → 0.081 | 41 → 62 |
| gen-wof-suburban-fence-laser-web | 0.6 % | 0.057 → 0.058 | 47 → 90 |
| gen-wof-amp-feedback-halos | 9.2 % | 0.198 → 0.198 | 146 → 152 |
| gen-wof-backyard-fog-beams | 5.8 % | 0.104 → 0.112 | 187 → 216 |
| gen-wof-vhs-laser-burnin | 3.8 % | 0.302 → 0.300 | 25 → 37 |

- With Face Radius on, over footage, audio and a click, every pixel inside the ellipse equals the source exactly in all five.
- On the VHS drop, old burn dims behind the sweep, so that beat is darker than HEAD (mean luma 0.567 → 0.462 half a second in).
- `pointer-orientation-probe.mjs` reports "inconclusive" for ripples on the puddle and the pointer on the
  fence. Those are the bolt (it spans the frame and is mirrored in the puddle) and the focus pinch (it moves
  both fans). With either one switched off the probe reads "correct".
- Real-GPU visual QA and thumbnails are still to do. The upgrade ledger was left alone on purpose.
