# BRIEFS — 2026-12-21 re-upgrade batch 4 (3 shaders)

IDs: `gen-ritual-sand-mandala`, `gen-tree-box-houses`, `gen-girih-mirror-halls`.
Second pass on the last three single-pass Dec 13 Christmas / Weeks on Fire shaders. Cards written
before any WGSL edit.

All three files already use all four `zoom_params` slots, so no param is appended. Every idea
is driven by audio, the held pointer or a click, and is exactly zero in silence with the button
up and no click: the default frame and every saved preset stay as they are. No `extraBuffer`
write is added (the engine zeroes it every frame, §3b).

HEAD renders (256 px, JSON defaults, silence): mandala pours rings of coloured dashes on a dark
cloth and holds them; tree boxes shows a 4 × 4 wall of snowy dioramas with lit windows; girih
shows a silver-and-wood corridor converging on a warm doorway. `nan` = 0 in all three at t = 2
and `T0=600`. No rescue needed.

---

```
SHADER: gen-ritual-sand-mandala
IDENTITY: coloured sand poured grain by grain into a radially folded mandala, held,
          then swept clean by a brush that travels round the circle.
KEEP VERBATIM: fold (nfold, sector, fang); the ring / grain lattice and its hash gate;
          the 14 s pour clock with the bounded Build offset; hold; angular sweep and
          its brush glow (bass); airborne grains; source-tint / candle-gold Palette;
          held pointer moves the centre; four params and their roles.
ADD (3 native ideas):
  1. Gold-leaf glints — real mandala sand is crushed stone, and the yellow is often
     gilded. Deposited grains get small facets that catch the candle and flash as a
     slow light direction turns. Treble sets how many flash, warm grains flash gold
     and the others a paler mica. Display only, never stored.
  2. Chak-pur rasp — the sand leaves a ridged metal funnel that the monk rasps, and
     the vibration is what releases the grains. While the pointer is held (the
     centre already follows it) the funnel scatters fine loose grains out from the
     stylus between the lattice grains, in every folded sector, thinning with
     radius. Bass rasps harder. These grains are deposited into the store, so they
     stay until the sweep takes them.
  3. Folded tap ripple — a click taps the board. The tap point is folded into the
     sector like everything else, so a ring leaves every mirrored image of it at
     once. Where a ring passes, the grains hop a pixel or two outward and catch the
     light. Last three clicks, each under 2.5 s. Display only.
FORBID on this file: rainbow / thin-film palettes, a screen-space shockwave that
          ignores the fold, moving the pour clock with audio, extraBuffer state.
A PACKING: existing — pre-ACES rgb sand colour, a coverage. Unchanged. Idea 2 writes
          into it with the rule the lattice grains already use.
RESCUES: none found on HEAD.
```

```
SHADER: gen-tree-box-houses
IDENTITY: a wall of wooden shadow boxes at night, each a diorama with a tree and a
          little house with warm windows, seen in perspective from the pointer.
KEEP VERBATIM: box grid; frame wood, bevel and string lights; the eye-at-pointer ray
          into each box; back wall, floor, side walls; tree, canopy, snow caps,
          fairy lights; house, ladder, chimney puff; season drifters; click flash on
          the clicked box; bass sway, mids hearth flicker, treble twinkle; four
          params and their roles.
ADD (3 native ideas):
  1. Hearth spill on the foliage — the windows are the only warm light in the box,
     but the tree next to them stays unlit. When the hearth flares (mids, or the
     click flash) the canopy and trunk take a warm rim on the side that faces the
     window, falling off with distance from it, broken up by the leaf texture.
  2. Stirred motes — the snow, petals, leaves and fireflies drift straight down
     whatever the pointer does. While the pointer is held, the motes in the box
     under it are wound round the pointer in an eddy, and the ones close to it
     catch the window light.
  3. Lantern pulse to the neighbours — a click already lights one house. The warmth
     now passes along the wall: each neighbouring box answers a moment later and
     dimmer, out to three boxes away. Its windows and fairy lights lift, the
     string bulbs on its frame brighten and the frame wood takes a warm wash.
     Neighbours do not shake or puff: that stays with the clicked box.
FORBID on this file: full-frame ripple distortion, palette shifts, anything that
          changes the box geometry or the silhouettes, extraBuffer state.
A PACKING: existing — display RGBA, not read back. Unchanged.
RESCUES: none found on HEAD.
```

```
SHADER: gen-girih-mirror-halls
IDENTITY: a one-point corridor tiled with five-direction girih straps of dark wood
          over small mirror shards, receding to a warm doorway.
KEEP VERBATIM: corridor projection and side-wall fold; the five π/5 strap families
          and Strap width; shard grid, cracks and per-shard jitter; candle / silver
          glass and the source crop per shard; spark and crossing glints (treble);
          doorway glow (bass); vignette; held pointer moves the doorway; four params
          and their roles.
ADD (3 native ideas):
  1. Seam dispersion — where a strap meets the glass the mirror edge is bevelled,
     and a bevel splits light. The red, green and blue bands of each seam sit at
     slightly different distances from the strap, so a lit seam shows a thin
     stained-glass fringe. It needs light to show: treble lets the doorway rake the
     seams that face it, and ideas 2 light it directly.
  2. Hand lantern — the held pointer already moves the doorway. It is now also a
     light carried into the hall: seams whose bevel faces the pointer light up
     around it. A click throws a flash down the hall: a front that travels out from
     the click and lights every seam it crosses. Last four clicks, under 3 s each.
  3. Brass inlay — girih woodwork carries a metal line down the middle of the
     strap. Mids run a shimmer along that line, each strap family out of step with
     the next, and the mirror shards between the straps pick up a brass glance of
     it, stronger with Mirror.
FORBID on this file: bending the corridor or the tiling with audio, rainbow fill on
          the glass, screen-space shockwave distortion, extraBuffer state.
A PACKING: existing — pre-ACES display RGBA, not read back. Unchanged.
RESCUES: none found on HEAD.
```
