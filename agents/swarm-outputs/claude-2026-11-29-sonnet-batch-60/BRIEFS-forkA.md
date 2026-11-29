# BRIEFS — fork A (sonnet/batch-60). Written before any WGSL edit.

## HEAD check (SwiftShader, measured)
Pulsar
- R1 **node bioluminescence is dead**: `mat == 2` (`node_dist < d + 0.1`) is true on 0.00 % of pixels at t = 4 / 9 / 17 (smin with the
  tubes always lowers d by > 0.1 inside the junction). So node emission and the spore bloom never run (`min_dist_to_spore` stays 1000
  on 100 % of pixels) and Spore Glow only drives the beads.
- R2 rays that exhaust the 100 steps (5.4–5.8 % of pixels) keep `steps = 0`, so they are lit with AO = 1.
- Sliders alive: p1 100, p2 41.1, p3 88.0, p4 100 % px. No NaN.
- Open, not touched: hard seam planes / cut tubes from rotating the repeated cell coordinates (Twist = identity; removing it changes
  the whole look); `-u_vec * uv.y` shows the lattice upside down in Generative mode and the held-pointer pitch with it (user call,
  same class as magmatic / abyssal).
Forge
- R3 **weld seams cover the whole body**: seam = min over six fold levels of (plane+edge)/scale has median 0.027 world units, so
  `exp(-18·seam)` is > 0.5 on 77–84 % of hit pixels; the weld term paints the mass cream and buries twin tint / glints / flash.
- R4 pointer well mirrored vertically in the app (influence 0 vs 1: pointer y 0.15 changes displayed rows around 0.63, y 0.85 around 0.34).
- R5 Chromatic Aberration > ~2.2 extrapolates the tint mix below zero (4 % px negative into ACES at p2 = 5, t = 9 → bright).
- Sliders alive: p1 64, p2 30.6, p3 29.3, p4 30 % px.

---

## SHADER: gen-cyber-organic-void-mycelium-pulsar
IDENTITY: a drift through an endless twisted lattice of obsidian hyphae and junction nodes in a violet-blue void, with green spore light.
KEEP VERBATIM: cell repetition, twist, three tubes + node + anastomosis + root fans + sine displacement, sporePulse beads, electroplaque
rings, obsidian + Fresnel sheen, Rayleigh fog, camera path, march, 4 slider roles, ACES, A = ACES display RGBA (C unread).
§12.1: T1 the node is only an SDF sphere with a colour that never shows; T2 a pulsar is a spinning body whose tilted dipole sweeps two
beams — and a fungal network carries electrical spikes from cell to cell; T3 the march already knows each sample's cell, the hit already
knows its distance to the node; T6 C unread, stays unread.
ADD (2):
  5. **Pulsar dipole beams** — every junction node spins a tilted two-sided beam (lighthouse sweep). Seen as shafts in the void
     (closest approach ray ↔ beam segment, kept inside its own cell, hidden behind the hit) and as a bright band where it crosses hyphae.
     Native: it is the "Pulsar" in the name. Bass brightens; Spore Glow scales it.
  6. **Action-potential wavefront** — a plane wave of electrical spikes crosses the lattice cell by cell; the node, its beads and its
     beams fire as the front arrives and recover afterwards. Native: fungal spiking / the existing bead pulses, now ordered across cells.
FORMULA ADMISSION: no §12.2 row claimed. Deletion test: remove both → HEAD lattice; keep only them → light with nothing to sit on.
FORBID: new geometry, springs, click ripples, palette swap.
A PACKING: unchanged.

---

## SHADER: gen-radiant-quantum-crystalline-forge
IDENTITY: a breathing mass of hundreds of small folded crystal beads hanging in a dark violet void, struck periodically by a heat front.
KEEP VERBATIM: fold loop, twist offsets, march, camera dolly, fog + seam fog, twin parity/tint/flash, cleavage glints, strike front,
4 slider roles, ACES, alpha, depth, A = ACES display RGBA (C unread).
§12.1: T1 shading treats the cluster as isolated spheres and ignores the pits between them; T2 a hammer blow on hot work throws spall;
cavities in hot metal radiate like a blackbody while exposed points cool first; T3 `calcNormal` already takes six taps (their sum is the
Laplacian) and `strikeSetup` already has the strike point, phase and fade; T6 C unread, stays unread.
ADD (2):
  7. **Hammer spall** — each blow throws a golden-angle fan of sparks from the strike point; in zero gravity they fly straight, streak
     along their velocity, cool down the blackbody ramp and are hidden behind the mass. §12.2E **golden-angle layout** (row A).
  8. **Cavity incandescence / quenched arrises** — curvature of the SDF at the hit: concave pits between crystals keep forge heat
     (blackbody, hotter after the strike), convex tips cool and catch a hard rim. §12.2E **SDF curvature** (row A), from the taps
     `calcNormal` already takes.
FORBID: new primitives in the SDF, thin-film, palette swap, ripple overlay.
A PACKING: unchanged.
