# sonnet/batch-63 — Idea Cards (written by each fork before its WGSL edits; replacements noted in place)

---

# BRIEFS — fork A (gen-sentient-aether-plasma-nebula-moth, parallax_depth_layers)

Written before any WGSL edit. Later changes are recorded in `NOTES-forkA.md`.

## SHADER: gen-sentient-aether-plasma-nebula-moth

IDENTITY: a flapping saturniid seen from above in a dark plasma storm — lilac veined wings with eyespots and cilia, cyan body.

KEEP VERBATIM: body ellipsoid, antenna cone radii and sway, wing membrane + billow, venation, eyespots + deimatic flash,
cilia fringe, flap-reversal wake, hemolymph bead, pectinate rami paint, camera position / orbit, four slider roles, A = ACES
display RGBA.

HEAD findings (rescues):
- R1 upside down in Generative mode: `uv.y = -uv.y` puts world up at storage row 0, which the app presents at the BOTTOM
  (head +z lands at the bottom of the screen). Same mistake / fix as batch-57 bismuth and ferrofluid. Pointer world offset
  becomes upright with it.
- R2 antennae hang under the body: `rot2d` applied to the sample point rotates the cone the opposite way, so both shafts
  converge at x≈0 below the thorax. Removing them changes 0.08 % of pixels.
- R3 batch-60 pectinate rami are invisible (0.000 % of pixels): hidden by R2, and `g_rami` is read after the `map(p + l*0.2)`
  subsurface probe has overwritten it.
- Finding (fixed by idea 3, not as a rescue): Quantum Storm Intensity is nearly dead (0→2 moves 0.17 % of pixels).

§12.1 interrogation
- t1 (what does the real device have?): saturniids (Attacus, Rothschildia) have scale-free glassy windows in each forewing;
  the abdomen is segmented into tergites and the thorax carries a dense pile.
- t2 (which primitive is bare?): the body is one smooth cyan ellipsoid.
- t3 (what does the name promise that is not drawn?): "violently decaying quantum-particle storm" — no particle, no decay.
- t6 (which slider has nothing to show?): Storm Intensity.

ADD (continuing the numbering after the existing six):
- Idea 7 — hyaline forewing windows: one triangular scale-less pane per forewing; the storm behind shows through it, ringed
  dark then pale as on the real moth, with a glass sheen; alpha drops toward the open-storm floor inside it.
- Idea 8 — storm decay vertices: cloud-chamber tracks in the storm; each particle flies, then forks into two daughter tracks
  that fade. Density and brightness follow Storm Intensity (0 = none).
- Idea 9 — tergite abdomen and thoracic pile: segment bands with glowing intersegmental membrane on the abdomen, fine streaked
  fur on the thorax.
Formulae: none from §12.2.
FORBID: springs, ripples, a second eyespot system, IQ palette, replacing the wing SDF.
A PACKING: ACES display RGBA (unchanged, C unread).

## SHADER: parallax_depth_layers

IDENTITY: the photo rebuilt as five depth slices that dolly around the cursor, with occlusion, rack focus, haze, mist panes
and a head lamp.

KEEP VERBATIM: all 8 listed ideas and both rescues, slider roles, 5-slice composite, two-phase crossfade, ACES, A mirror,
extraBuffer[10] spin.

§12.1 interrogation
- t1: a multiplane rostrum has side lamps and cut art on glass; light is shadowed by the cels in front of it; each cut card
  has an edge that the lens sees in perspective toward its vanishing point.
- t2: the mist panes are flat tints; the lamp (ideas 6, 8) lights card rims but never the air.
- t3: "layers with parallax" — the slices have no thickness.
- t6: Fog changes only a flat haze and flat mist.

ADD:
- Idea 9 — ripple glass under the top level (final; replaces two rejected prototypes: lamp shafts, then pane dust): a creeping
  sheet of ridged glass bends the sample position of every cel below the nearest one, in screen space (before the dolly
  divide). Three sines per pixel, no extra taps. No slider; independent of Fog.
- Idea 10 — cut-card side walls: beside each near silhouette, on the side facing the dolly's vanishing point, show the card's
  edge face in perspective (thickness grows with distance from the vanishing point, two-tone laminate).
Formula admission: none (no §12.2 row used by this file after the dust was removed).
FORBID: new sliders, springs, ripples, generic flare ghosts, extra blur.
A PACKING: display RGBA mirror (unchanged, C unread).

---

# BRIEFS — fork B (sonnet/batch-63): gen-alien-flora-ecosystem, gen-kimi-nebula

Written BEFORE any WGSL edit. Every item already on a file's `Ideas:` line is KEEP VERBATIM. Neither file uses a §12.2 table
row this pass (all four ideas are domain-native); the reserved rows (golden angle, Beer–Lambert, SDF curvature, Boussinesq)
are not claimed.

---

## gen-alien-flora-ecosystem

```
SHADER: gen-alien-flora-ecosystem
IDENTITY (one sentence): an orbiting view over a grid of glowing alien mushrooms on rolling dark soil, caps drying pale from
  the centre, pinhead buds around each stem, threads in the ground.
KEEP VERBATIM: 4 sliders and roles (density, sway, glow, hue shift); terrain, cell lattice, stem/cap/primordia shapes and
  sizes at default density; sway; camera path and mouse orbit/height mapping; species colours; hygrophanous front, guttation,
  allelopathy ring, mycorrhizal spokes, primordia; SSS, rim, fog, alpha; A = pre-ACES display RGBA (C unread).
ADD (2 native ideas):
  1. Foxfire gill light — real bioluminescent agarics (Mycena chlorophos, Panellus) glow from the lamellae. Radial gills
     with short lamellulae on the flat cap underside emit blue-green light; that light pools on the soil under each cap
     (exact parallel-disc view factor from the soil point to the cap disc) and falls off down the stem. Glow slider scales it,
     mids lift it.
  2. Pellucid-striate margin — "translucent-striate when moist": on the water-soaked side of the EXISTING drying front the thin
     margin flesh shows the same gills as radial lines (dark gill, faint foxfire seeping between them); they vanish where the
     cap has dried. Same gill count/angle as idea 1, anti-aliased by pixel footprint.
FORBID on this file: springs / extraBuffer, ripples, IQ palette, spore-particle systems, new species, new params, moving the
  camera, changing the colour scheme.
A PACKING: pre-ACES display RGBA in A; ACES on writeTexture only (unchanged).
```

§12.1 interrogation: (1) deepen the kernel — the cap is a solid dome with a flat disc under it; the next-better mushroom has a
hymenium (gills) on that disc. (2) physics one step further — a glowing hymenium is an area light: it must light the soil and
stem below it (view factor of a disc); thin wet flesh transmits, so gills show through the margin. (3) promote an
intermediate — `capWet`/`capRel` (drying front) now also gate the striae; `plantFrame` (cell hash) sets gill count.
(6) history — C unused, left unused.

Formula admission: the disc view factor F = ½[1 − (h² + d² − R²)/√((h² + d² + R²)² − 4R²d²)] is standard radiative-transfer
geometry, not a §12.2 row. Deletion test: remove both → HEAD's flora; keep only these → still needs the mushrooms.

HEAD defects found by the checklist (rescues, proven before editing):
- R1 upside down in the app: `uv.y = -uv.y` was added on 2026-10-18 from unflipped harness PNGs; the generative blit
  (`GENERATIVE_BLIT_WGSL = makeBlitWGSL(false)`) shows storage row 0 at the screen BOTTOM, and HEAD stores sky in row 0.
  Fix: remove the line.
- R2 ray overshoot into caps: the y-scaled sphere SDF overestimates (gradient up to 2) so rays end INSIDE the cap and are
  shaded with the underside normal (the bright half-moon on every cap; 3.3 % of pixels at default are hits with SDF < −0.01).
  Fix: ellipsoid distance bound with the same zero set.

---

## gen-kimi-nebula (public/shaders/gen_kimi_nebula.wgsl)

```
SHADER: gen-kimi-nebula
IDENTITY (one sentence): a purple/blue emission-and-dust nebula with an ionizing star (Strömgren bubble) at the pointer,
  supernova-shell click ripples, dust lanes and a field of twinkling stars.
KEEP VERBATIM: 4 sliders + NebulaControls; fbm gas + warp + mids/treble layers; palette; every block on the Ideas line;
  ripples; wind swirl; star placement/cutoff, twinkle, blackbody colour, Airy spikes; input mix, chromatic offset, depth, alpha.
ADD (2 native ideas):
  1. Herbig–Haro jets — two deeply embedded protostars drive narrow bipolar jets: a precessing (S-bent) beam, periodic
     emission knots that travel outward (Speed slider), each lobe ending in a bow-shaped working surface ([SII]/Hα red knots,
     [OIII] blue-green at the bow apex), with a dark edge-on disc silhouette across the source. Coordinates bent by the
     existing `warpVec` so the jets sit in the gas; extinguished by the same dust.
  2. Photoevaporation streamers — inside the ionized bubble, gas boiled off the ionization front flows back toward the star
     as fine radial striations that advect inward (direction-vector noise coordinates, so no atan2 seam), brightest near the
     front and scaled by the local n.
FORBID on this file: new star populations, lens-flare ghosts, springs, extraBuffer, IQ palette, new params, re-adding
  Strömgren/dust/PDR/EGG/bow-shock material.
A PACKING: ACES display RGBA in A (unchanged; C unread).
```

§12.1 interrogation: (1) deepen the kernel — the bubble's n² glow is smooth; a real HII region's interior is streaked by
evaporation flows. (2) physics one step further — the same cold globules that cast EGGs form stars, whose accretion drives
jets (HH 34, HH 30). (3) promote an intermediate — `dist`/`Rs`/`ionized`/`nLocal` (streamers), `warpVec`/`extinction` (jets).
(6) history — C unused, left unused.

Formula admission: no §12.2 row. Deletion test: remove both → HEAD nebula; keep only them → no nebula.

HEAD checks to prove before editing (rescues): pointer/click y mirrored in generative presentation; faint-star jitter and
colour rank derived from a time-varying hash (position/colour change every frame).

---

# BRIEFS — fork C (supernova-core, interactive_neural_swarm)

Written before any WGSL edit.

## SHADER: supernova-core

IDENTITY: a face-on expanding blast: nickel core, four cooling shock shells, RT fingers, a limb-brightened teal/red filament
shell, a sweeping blue pulsar beam, faint spectrum rays, premultiplied over transparency.

KEEP VERBATIM: Sedov r~t^0.4 and its 25 s epoch; four shells and chromatic split; RT fingers (19 periodic cells); reverse shock
(idea 3); light echoes (1); companion shadow cone (2); filament shell (4); pulsar lighthouse (5); convection cells, rim light,
rays, click rings, cobalt flare, fog, ACES + HEAD's gamma + dither, premultiplied alpha; slider roles; A = premultiplied display
RGBA (C unused).

Checklist: previous batch rescued seam / spring / mirrored pointer / dead ray audio / runaway radius. Re-checked in source: no new
rescue planned. Left as before: per-frame ray shimmer hash, gamma after ACES (present blit also applies pow 1/2.2), depth write
rises with ejecta density (opposite of 0 = near). Reported as open calls, not changed.

§12.1: (1) the kernel is a self-similar blast into a uniform medium; the next-better picture has a structured medium and clumpy
ejecta. (2) physics one step further: a progenitor leaves a pre-explosion equatorial ring that the shock lights up knot by knot
(SN 1987A); the densest ejecta clumps are decelerated less and punch ahead of the shock (Vela shrapnel). (3) `blastRadius` is
computed every pixel and nothing outside the shells reacts to its arrival except the echoes. (6) history unused, stays unused.

ADD:
6. Circumstellar string of pearls — a thin tilted ring of old stellar wind, faint until the existing forward shock reaches it, then
   hot spots ignite one by one (hashed inward-protrusion delay) around the ring. Stationary while everything else expands.
7. Ejecta bullets — a handful of dense clumps ahead of the forward shock, each with a parabolic bow shock opening backward and a
   thin trail to the shell. Visible while the shell is inside the frame (early in each epoch); later they leave the frame.

Formula admission: no §12.2 row. FORBID: more concentric screen-centred circles, new springs, pointer re-wiring.

## SHADER: interactive_neural_swarm

IDENTITY: a small web of neon neurons on a dark field, wired to near neighbours, spikes hopping along the wires, spines on the
somas, a stimulus ring around the pointer.

KEEP VERBATIM: hash placement constants and curl drift; N 20..40; CONNECTION_RADIUS and `connectionStrength` (uv topology);
threshold gate; four slider roles; `activationColor`; signal ring; click wavefronts; ideas 1–5; A = ACES display RGB + max
activation in A.a (C unused).

Rescue to prove on HEAD:
- R9 `maxActivation` is the same number on every pixel, and it is added into `signalField`, so empty background gets alpha ≈ 0.5
  and its depth is pulled toward the camera. Fix: use a per-pixel activation (activation × proximity). RGB unchanged by this.

§12.1: (1) the kernel is a proximity graph; the next-better graph shows how an edge comes to exist. (2) one step further: an axon
finds its partner with a growth cone and filopodia; a soma that fires sends the potential back out into its dendrites. (3)
`connectionStrength` throws away every near pair below the gate; `arrival` timing is not used by the spines. (6) C unread.

ADD:
6. Growth cones — pairs just outside wiring range (a hashed subset) extend wavy neurites toward each other with fan-shaped
   filopodia at the tips; reach grows as the distance closes, and the two tips meet where the threshold gate turns them into an
   axon.
7. Back-propagating action potential — after an excitatory spike lands on a soma (ideas 2/4 timing), a bright bead runs from the
   soma out to the tip of each dendritic spine (idea 3).

Formula admission: no §12.2 row. FORBID: moving neurons, new overlays, new springs, changing the connection gate.

---

# BRIEFS — fork D (gen-hyperdimensional-bismuth-lattice, gemstone-fractures)

Written before any WGSL edit.

## HEAD checks

| file | finding | evidence |
|---|---|---|
| bismuth | Iridescence 0 and 1 render identically (`palette` uses `d + iridescence` with period 1). Left open by batch-41 | slider sweep 384×224: 0.0 % px differ. Other three sliders move 22–65 % |
| bismuth | no other new defect found | orientation fix of 2026-11-28 reads right in the flipped view; NaN 0 |
| gemstone | no new defect found | four sliders move 95–100 % px; image input, so no y flip |

Bismuth rescue: remap the palette phase to `0.5 + (iridescence − 0.5)·0.8`. Identity at the 0.5 default (default picture
unchanged); 0 and 1 land on 0.1 / 0.9 and differ. Saved presets away from 0.5 shift hue.

## gen-hyperdimensional-bismuth-lattice

SHADER: gen-hyperdimensional-bismuth-lattice
IDENTITY: an iridescent hopper-stepped bismuth crystal hanging over its molten bath, camera orbiting.
KEEP VERBATIM: 4–8 generation fold, hopper shells, serration; ideas 1–10; orbit camera and the 2026-11-28 y-up fix;
melt plane, crucible glow, foot shadow; four params and roles; ACES; A = display RGBA.
INTERROGATION:
- tactic 1 (deepen the kernel): the melt is a flat shimmer + Fresnel. A real bismuth melt carries an oxide skin.
- tactic 2 (one step further): the crystal was pulled out of the melt, so liquid left on it drains and drips back.
- tactic 3 (promote an intermediate): `tMelt`, `rFoot`, `shimmer` and the crucible term are already there for the bath.
- tactic 6 (history): C is not read; no state added.
ADD:
1. Idea 11 — decant drops: liquid beads gather on the underside, stretch, fall into the bath and send damped rings
   across it. Why here: draining is what happens when a hopper crystal is pulled from the melt.
2. Idea 12 — dross rafts: the oxide skin on the bath, torn open over the hot foot, carried outward by the convection and
   cracked into iridescent rafts with melt glowing in the seams. Why here: every bismuth melt grows this skin; it is the
   same oxide that colours the crystal (palette and Iridescence slider reused).
ADMISSION: both domain-native; no §12.2 row claimed.
FORBID: springs, click fronts, new sliders, extra palette, a second crystal.
A PACKING: ACES display RGBA (unchanged).

## gemstone-fractures

SHADER: gemstone-fractures
IDENTITY: the source photo broken into rotating Voronoi gem shards that read as cut-apart crystal.
KEEP VERBATIM: 3×3 animated Voronoi and the 2026-11-28 F1/F2 start values; per-shard tilt + bounded spin; four params;
R/G/B offset sampling; ideas 1–8; transmission alpha; depth passthrough.
INTERROGATION:
- tactic 1 (deepen the kernel): each shard refracts as one flat window. A cut stone refracts per facet.
- tactic 2 (one step further): a fractured stone shows flat internal cracks that reflect when lit at the right angle.
- tactic 3 (promote an intermediate): crystal-frame coords `pc`, light `Lc`, `ior` and `cellFracture` are already
  computed and unused for any facet structure.
- tactic 6 (history): none read; no state added.
ADD:
1. Idea 9 — pavilion facets (§12.2F Snell vector refraction): eight wedge facets round a central table in the crystal
   frame; `refract()` through each facet normal with the slider's IOR displaces the picture per wedge, and wedges flash
   or go dark as the light angle sweeps them (scintillation), with a faint facet edge.
2. Idea 10 — feather flash (domain-native): some shards (more with Fracture Density) hold a lens-shaped internal crack,
   striated, faintly milky, that flashes silver when the pointer light is square to it and lowers transmission there.
ADMISSION: Snell is on fork D's row list, consumes `ior` and the shard frame; deleting it leaves the same effect.
FORBID: thin-film wash, springs, ripple fronts, new sliders, IQ palette.
A PACKING: ACES display RGBA (unchanged; nothing reads it back).

---

# BRIEFS — fork E (written before any WGSL edit)

## gen-auroral-ferrofluid-monolith

IDENTITY: a tall twisted liquid-metal monolith covered in magnetic wrinkles inside green/magenta aurora curtains.
KEEP VERBATIM: everything in the header's 9 `Ideas:` + both `Fix` notes — box-minus-ridged-noise SDF and the 2026-11-28
march/normal rescue, glyph formation / treble chaos, mouse pole, all four slider roles, the whole aurora volume,
corona, mirrored aurora, dipole flux glyphs, ACES + HEAD display gamma, alpha, depth.
§12.1 interrogation:
- (1) What does the real device do next? A real ferrofluid above critical field does not only wrinkle: it breaks into the
  Rosensweig array — a hexagonal lattice of glossy cones, with a hard onset threshold — and, at the sharpest tips, pinches
  off droplets that elongate along the field and chain along the field lines.
- (2) Which quantity is computed but under-used? `magPole()` and the dipole frame already used for the glyph combing give the
  field lines for free; the field strength at the surface (distance to the pole) can drive an onset threshold.
- (3) Which input only scales? Bass only lengthens spikes; it should push the field over the lattice onset.
- (6) What persists? Nothing; stateless, stays so. Both ideas are closed-form in time.
ADD:
10. Flux-chain droplets — droplets pinched off the crests ride closed dipole loops r = L sin²θ about the mouse pole (same
    axis and twisted field frame as the glyph combing), prolate along the local field tangent, each trailed by a smaller
    satellite droplet; analytic ellipsoid intersection (no cost inside the march); shaded as the same liquid metal and
    mirroring the aurora; they occlude and are veiled by the aurora volume.
11. Rosensweig hex lattice — where the dipole field at the face exceeds a critical value (pole distance + bass), the face
    normal gains an analytic hexagonal peak lattice (cylindrical coords with an integer even column count, so no atan seam):
    glinting cone tips, dark inter-peak wells. Shading only, evaluated once at the hit.
Formula admission: both are domain phenomena of ferrofluid, no §12.2 row claimed.
FORBID: more aurora layers, springs, click rings, new sliders, SDF edits inside the march.
A PACKING: ACES display RGBA (unchanged), C unread.
Rescue candidate (to prove first): substorm breakup phase = time × (6 + 5·bass) jumps with audio.

CARD CHANGE (after rendering, before keeping): idea 11 (Rosensweig lattice) rejected and removed. As a normal
override it hid the 2026-11-28 flux-line glyphs, and under the aurora veil it did not read as a hex array.
Replacement:
11. Capillary rings from the droplets — where each dipole loop leaves the liquid (pinch-off) and re-enters (splash),
    a short dispersive wave packet runs over the surface, tilting the normal and glinting through the aurora.
    Driven only by idea 10's droplets (closed-form age since the event; no click input), hit shading only.
Also from the render review: the droplets' dipole is held within 1.4 units of the axis (`dropAnchor`), so loops stay
by the pillar when the pointer throws the pole far out or toward the lens.

## gen-biomechanical-neural-mycelium

IDENTITY: a flight down a twisting lattice of bio-metallic nodes and hair-fine fibres with travelling pulses.
KEEP VERBATIM: lattice, camera/twist, hyphal jitter, packets, synapse firing, bridge placement and tip-to-tip growth,
septa, cytoplasmic streaming, sine distortion, march (0.7, 110 steps), 4 slider roles, ACES, alpha, depth, 2026-11-28
pointer orientation rescue.
§12.1 interrogation:
- (1) What does the living thing do next? Fungal networks and astrocyte nets both signal colony-wide with calcium waves:
  a front that relays node to node, much slower than a single action potential, leaving a fading refractory glow.
- (2) Under-used quantity: the node lattice cell id is recomputed in map() and thrown away; at the hit it gives each node
  an address, so a relay can ignite whole cells in order.
- (3) Which part of the name has no picture yet? "Biomechanical": the fibres are green organic and plug into nodes with no
  hardware at the junction.
- (6) Persistence: none; stays stateless. Both ideas are closed-form.
ADD:
8. Calcium relay wave — a recurring colony-wide front ignites the lattice cell by cell (arrival time = hop distance from a
   per-wave origin node ahead of the camera, with per-cell delay jitter), flashing each node soma and the strand stubs
   around it, then decaying. Hit shading only. Bass raises its brightness.
9. Bio-metal ferrule collars — where a hypha plugs into a node, a short machined coupling: two ridged brass-steel rings with
   a dark gap, an anisotropic glint. Hit shading only.
Formula admission: domain-native, no §12.2 row claimed.
FORBID: geometry inside map() (file is already at the previous batch's cost cap), additive white blobs, springs.
A PACKING: ACES display RGBA, a = coverage + glow (unchanged), C unread.
