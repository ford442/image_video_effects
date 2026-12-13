# Cursor — 2026-12-13 first-round four

Re-upgrade of gen-orb (`gen_orb.wgsl`), gen-grid (`gen_grid.wgsl`), gen-voronoi-crystal, gen-julia-set-classic. Cards before the WGSL edits. Existing Ideas stay. Saved slider ids, names, defaults, and ranges stay. SwiftShader only.

## gen-orb

SHADER: gen-orb
IDENTITY: a Lorenz butterfly of glowing trajectories, with fixed-point eyes and a persistent trail.
KEEP VERBATIM: RK4 Lorenz, σ/ρ/β/trail mapping, lobe sparks, fixed-point eyes, Lyapunov sheen, Poincaré flashes, z-peak beads, temperature tint, scent trail in A. Camera rate at silence stays `time * 0.15`.
RESCUES: mids scaled the camera rate (`time * (0.15 + mids * 0.45)`). Silence is unchanged: `time * 0.15 + mids * 1.4`.
ADD:
  1. Unstable-manifold whiskers — a few integrated steps leaving each fixed point, the direction the wing departs.
  2. Convection-roll pools — a dim disc under each wing, the two rolls the equations are a model of.
FORBID: a new attractor, reseeding the streams, extraBuffer state.
A PACKING: ACES display RGBA (unchanged).

## gen-grid

SHADER: gen-grid
IDENTITY: a domain-warped lattice, moiré at the joints, chromatic lines.
KEEP VERBATIM: domain warp, anisotropic H/V weight, phosphor, cell wash, Jacobian crease, dash fatigue, raster beam, emboss, the four sliders.
RESCUES: `cellBin` read `plasmaBuffer[1..8]`, which is never uploaded, so per-cell shimmer was silence. It now picks bass, mids, or treble. The moiré spin is `time * 0.4 + band`, not `time * (0.4 + band)`. Sparkle no longer hashes `sin(time)`. History was ACES colour mixed back in before a second ACES; A now stores pre-ACES and only writeTexture is tone-mapped.
ADD:
  1. Solder beads — a round joint at each lattice crossing, with a darker pin at the centre.
  2. Contact echo — the same lines, shifted a step down-light, so the lattice sits off the background.
FORBID: a new motif in place of the grid.
A PACKING: pre-ACES linear RGB in A; ACES on writeTexture only.

## gen-voronoi-crystal

SHADER: gen-voronoi-crystal
IDENTITY: a field of faceted grains, bright misoriented boundaries, icy colour.
KEEP VERBATIM: the Voronoi kernel, L∞ facets, triple junctions, dislocations, annealing, structural fault, piezo flashes, Michel–Lévy tint, twin lamellae, misorientation weights, the four sliders.
RESCUES: the pointer spring in extraBuffer[133..138] is cleared every frame, so it already fell through to the raw pointer. The writes are gone. Growth speed and bass scaled absolute time inside the seed clock. Default slider 0.5 and silence still pass `time * 0.85`. The dislocation glide is `time * 0.15 + bass * 0.8`.
ADD:
  1. Square growth terraces — steps in the grain-local L∞ frame, beside the existing round growth rings.
  2. Fluid inclusions — one stable bubble per grain, dark centre, bright rim, stuck to the cell id.
FORBID: another Michel–Lévy pass, a time-hashed sparkle.
A PACKING: ACES display RGBA (unchanged).

## gen-julia-set-classic

SHADER: gen-julia-set-classic
IDENTITY: the classic escape-time Julia at the saved C, with smooth colour, traps, and an interior.
KEEP VERBATIM: the iteration, C / zoom / iterations, exterior distance estimate, log stripes, spiral traps, orbit twist, Douady–Hubbard normal and external rays, Fatou shells. A stays raw HDR.
RESCUES: none. Audio offsets C and the palette; it does not scale time.
ADD:
  1. Green's equipotentials — hairline rings of the final escape potential outside the set, not another orbit trap.
  2. Critical-orbit beads — the first iterates of z = 0, the orbit that lands on this Julia set.
FORBID: a second distance estimate, another named orbit trap, Cauchy.
A PACKING: raw HDR display RGBA; ACES on writeTexture (unchanged).
