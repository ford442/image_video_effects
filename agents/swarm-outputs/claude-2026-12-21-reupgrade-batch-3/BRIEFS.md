# BRIEFS — 2026-12-21 re-upgrade batch 3 (3 shaders)

IDs: `gen-solar-prominence-loops`, `gen-silhouette-laser-rim`, `gen-oil-slick-lake-dancers`.
Second pass on three single-pass Dec 13 Weeks on Fire / bridge shaders. Cards written before any WGSL edit.

All three files already use all four `zoom_params` slots, so no param is appended. Every idea
is driven by audio, the held pointer or a click, and is exactly zero in silence with the button
up and no click: the default frame and every saved preset stay as they are.

---

```
SHADER: gen-solar-prominence-loops
IDENTITY: an H-alpha solar limb with magnetic plasma arches that rise, fall and
          collapse in a reconnection with a white knot at each apex.
KEEP VERBATIM: sun disk / corona / limb glow / spicules; the Bezier arch loop, its
          rise-fall clock (time * constant), Snap drop, bass-onset + dropFromClicks
          collapse envelope, apex knot flash; four params and their roles;
          state texel (0,0) = prev bass, hit time, init flag, env.
ADD (3 native ideas):
  1. Two-ribbon flare surge — real flares light a pair of ribbons on the surface at
     the footpoints of the reconnecting arcade, and the ribbons separate as it
     proceeds. Each arch gets a ribbon pair on the limb at its two feet, lit by the
     collapse envelope and by the bass level, drifting apart along the limb as the
     envelope decays.
  2. Pointer magnetic pole — holding already lifts the nearest arch. The held
     pointer now acts as a pole: apexes lean sideways toward it, and a faint fan of
     field lines shows around it, so the lift reads as magnetism, not a handle.
  3. Click X-point — a click already collapses every arch. It now also marks where
     the field broke: a short-lived X-shaped current sheet at the click, and a
     plasmoid ring thrown outward from it.
FORBID on this file: thin-film / rainbow palettes, generic full-frame shockwave
          distortion, extraBuffer state, any new slider meaning.
A PACKING: existing — state in texel (0,0) only, zero elsewhere. Unchanged.
RESCUES: none found on HEAD.
```

```
SHADER: gen-silhouette-laser-rim
IDENTITY: cyan Sobel rim on a portrait (or the porch / fence / cat fallback) with
          three crawling neon beams that charge over 10 s and fire on bass or click.
KEEP VERBATIM: source probe + porch fallback; Sobel taps; rim + spill; three beams,
          crawl, charge / fire via segmentPhase, dropEnvelope + dropFromClicks;
          _wof.wgsl face guard (Face Radius default 0 = off), held pointer parks the
          ellipse; state texel (0,0) = prev bass, hit time, guard centre.
ADD (3 native ideas):
  1. Counter-sweeping two-colour rim chase — the rim is a static cyan line. Two
     chase pulses now run along the edges in opposite diagonals, one cyan-white,
     one magenta, their level set by mids / treble and their phase nudged by bass
     (bounded offset, fixed clock). Where the two meet on an edge it goes white.
  2. Pointer-aimed rim flare — while held, the pointer is a key light: edges near
     it, and facing it (Sobel gradient toward the pointer), flare hot with a short
     anamorphic streak. Inside the face guard it stays off, like every laser.
  3. Click spark ring — a click already fires the beams. It now also sends a thin
     ring out from the click point; where the ring crosses an edge it strikes
     warm sparks off the rim (spatially fixed hash, fading with age — no re-roll).
FORBID on this file: displacing or recolouring the source picture, thin-film
          palettes, lasers inside the guard ellipse, extraBuffer state.
A PACKING: existing — state in texel (0,0) only, zero elsewhere. Unchanged.
RESCUES: none found on HEAD.
```

```
SHADER: gen-oil-slick-lake-dancers
IDENTITY: a dusk lake under a thin-film rainbow oil slick, a line of dancing lady
          silhouettes on the far bank and their broken reflections.
KEEP VERBATIM: dancerSdf / danceLine / aboveWater; lake projection, swell, stone
          rings; oil coverage + thickness field; thinFilm two-beam model; held
          swirl; reflection, tilt light, sun-path glints; four params and roles.
ADD (3 native ideas):
  1. Audio film phase — bass already rolls the thickness. Mids now rotate the
     interference phase itself (the half-wave term), so bands swap toward their
     complementary colours without moving, and treble adds capillary micro-bands:
     a fine thickness ripple that only exists on the film.
  2. Pointer wake — dragging the held pointer across the water leaves a Kelvin
     wake: a V of crests behind the pointer plus transverse waves inside it,
     scaled by pointer speed. It goes into the same height term as the stone rings,
     so it tilts the reflections and drags the film colours with it.
  3. Click sheen wave — the stone's rings are water. The oil answers with its own
     faster front: a concentric sheen that spreads the film outward, raising the
     interference order behind it (Newton-ring colours) and glinting at the front.
FORBID on this file: touching the dancers' choreography or outline, a different
          palette for the film, extraBuffer state, screen-space distortion of the sky.
A PACKING: display RGBA, plus NEW state in texel (0,0): x = pointer x + 2 (the +2
          marks it as initialised), y = pointer y, zw = smoothed pointer velocity on
          the lake plane. HEAD did not read C; the wake needs the previous pointer.
RESCUES: none found on HEAD.
```
