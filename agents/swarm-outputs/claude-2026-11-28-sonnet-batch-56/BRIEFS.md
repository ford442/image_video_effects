# sonnet/batch-56 — Idea Cards (written before any WGSL edit)

Worktree /root/iv-sonnet-batch-56, branch sonnet/batch-56 off origin/main 8fdfebb5. Single agent (no forks).
All ten already carry `Upgraded:` headers (second pass or later). Existing `Ideas:` items are KEEP VERBATIM.

## User's gap list, as measured at HEAD

- No `textureLoad(dataTextureC)`: true, 10/10. Each gets a C read only through a native time behaviour below.
- Lacks ACES: true for 3 (distortion_gravitational_lens, gen-abyssal-leviathan-iridescence, alucinate).
  neon-edges applies the ACES fit inline (no named function). No fifth file found.
- Fewer than 4 top-level params: true for 5 (kryonic 0, magmatic 3, supernova 0, silica 0, mycelium 0).
  New params default to 0.5 = what the app feeds today, so the default picture does not move for that reason.
- synthwave-grid-warp: no mouse code: true (category interactive-mouse).

## HEAD defects confirmed by render (rescues, not ideas)

- magmatic: camera upside down; `%` hex repeat breaks negative coordinates; prism axis along z; fold uses the
  half-updated vector; fog hides 87 % at the look-at distance. Picture is near-black with no hexes (meanL .046).
- abyssal: camera upside down; `%` hex repeat leaves half the sea empty; pointer mirrored.
- neon-edges: unnormalised 5-scale sum whites out a photo (meanL .886 depth, .757 flat depth).

## Cards

### gen-kryonic-quantum-aether-fractal-core
IDENTITY: frozen folded crystal core with aether glow and a thaw under the pointer.
KEEP: fold DE, rotation, 5 existing ideas, glow march, params' roles.
ADD: 1. refreeze lag — thaw persists in C and refreezes over ~1.5 s (feeds the same melt smin).
     2. hoar-frost feathers — six-fold dendrite needles grow only where stored thaw exceeds live thaw.
A: RGB = ACES display, a = thaw memory.  FORBID: springs, ripples.

### gen-magmatic-cyber-hex-lattice
IDENTITY: cyan-topped hex lattice over a churning magma lake.
KEEP: hex prisms, voronoi magma + crust plates, heat contact, pointer press, 3 params.
ADD: 1. wall thermal memory — contact heat latched in C, cooling down a red ramp (new 4th slider: retention).
     2. blister bubbles — hashed lake cells swell and burst with a hot ring (treble hurries them).
A: RGB = ACES display, a = wall heat.  FORBID: ripples, springs.

### distortion_gravitational_lens
IDENTITY: photo bent by a primary + orbiting masses, Einstein rings, beamed disk.
KEEP: deflection law, Jacobian critical curve, Doppler disk, 4 params.
ADD: 1. event-horizon shadow with a thin photon ring at 2.6 r_s (inside the disk's inner edge).
     2. Shapiro delay — light near the critical curve arrives late: blend toward C there.
Rescue: aspect-correct lens plane (rings were ellipses on widescreen). Floor: ACES at 0.6 exposure.
A: display RGBA (unchanged).

### gen-abyssal-leviathan-iridescence
IDENTITY: drifting iridescent scales over a molten plasma floor.
KEEP: scale SDF, lift/tilt, thin film, meniscus/breathing/transmission ideas, 4 params.
ADD: 1. photophore wake — scales the pointer disturbs flash cyan and fade, history reprojected along the drift.
     2. growth circuli — concentric ridges with film-thickness steps, radial grooves.
A: RGB = display, a = wake memory (HEAD wrote no A).  Floor: ACES, semantic alpha.

### gen-supernova-remnant
IDENTITY: expanding ragged shells round a bright core.
KEEP: Sedov radius, reverse shock, fingers, knots, shell loop, mouse pull, premultiplied alpha.
ADD: 1. recombination afterglow — C sampled slightly inward so trails coast outward, cooling to O-III teal.
     2. pulsar lighthouse — twin rotating synchrotron beams that light only where gas density is.
A: display RGBA (premultiplied, unchanged).

### synthwave-grid-warp
IDENTITY: slatted sun, ridges, streaming neon floor grid.
KEEP: horizon composition, grid scroll, swell, sun, 4 params.
ADD: 1. pointer gravity dent — pointer ray hits the floor; lines bend toward it, deeper when held.
     2. elastic wake — dent depth stored in C relaxes after the pointer leaves; lines glow magenta where dented.
     3. click pulse rings travelling across the floor in world space.
A: RGB = display, a = dent depth (HEAD alpha reached 1.15).

### gen-silica-tsunami
IDENTITY: wave of glass beads rushing past, foam on the crest.
KEEP: wave surface, lattice, dispersion, Beer-Lambert, crest foam, click rings, 4 uniform roles.
ADD: 1. foam wake — foam persists behind the crest (C reprojected along the camera path) and breaks into lace.
     2. crest cleavage — beads riding the crest split along a cut plane with a bright fracture face.
Floor: drop the extraBuffer spring (zeroed per frame, never persisted).
A: RGB = display, a = foam memory; texel (0,0).a = fract(time) for the reprojection step.

### neon-edges
IDENTITY: photo with blackbody neon tubes on its edges, revealed by a pointer spotlight.
KEEP: 5-scale Sobel + Mach, isotherms, scale agreement, Mach trough, current pulses, 4 params.
ADD: 1. Planckian cooling afterglow — departed edges leave a trail that walks down the blackbody ramp.
     2. electrode junctions — hot beads where fine and coarse edge directions disagree (bends, corners).
A: RGB = ACES display, a = tube heat.

### gen-symbiotic-chrono-mycelium-engine
IDENTITY: folded gear wrapped by a twisted hyphal cord with fruiting buds.
KEEP: gear KIFS, cord, wrap helix, buds, streaming pulses, chrono lag, 4 uniform roles.
ADD: 1. spore drift — buds shed spores into C that rise, sway and fade (bass sheds more).
     2. colonising hyphal net — branching vein web creeps over gear faces from the cord outward.
A: RGB = ACES display, a = spore density.

### alucinate
IDENTITY: high-key psychedelic photo remix through warp, kaleidoscope, conformal map, Turing cells.
KEEP: every warp stage, chirality, filigree, lenslets, ripples, 4 params.
ADD: 1. reaction-front luminescence — where cell state jumps between frames a front lights, then decays (C).
     2. conformal dilation tint — hue turns with the map's log magnification |z|/|z^2-c|^2.
A: (a, b, |grad a|, front memory) — .a replaces an unread diffusionRate.
Floor: ACES with an exposure/contrast pair fitted to HEAD's mean and spread.

## Where the build differs from the cards (added after render review)

- magmatic: treble brightens the burst ring instead of hurrying the bubbles (a rate change would jump their phase).
  Wall heat shows on side walls only, so it does not ghost onto the cyan tops.
- silica: cut faces show a deep teal interior with a bright rim; flat bright faces were unreadable on pale beads.
- synthwave: the wake fades in place (no diffusion), which saves two texture taps per floor pixel.
- alucinate: dilation hue is `sin(logMagnification * 2.5)` bands, so the overall palette does not rotate.
- neon-edges: electrodes are mixed toward orange rather than added, which vanished on white-hot tubes.
- mycelium: Mycelial Density also sets net fineness; Temporal Warp and Mouse Influence also stir the spores.
- magmatic, outside the cards: pointer now ray-cast onto the lattice; fog starts at t > 7.
