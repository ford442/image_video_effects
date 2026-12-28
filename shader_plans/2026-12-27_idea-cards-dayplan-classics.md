# Idea Cards: further pass on four Dec 12 day-plan generative classics

Date: 2026-12-27. Written after reading `main` at d288206, before any WGSL edit.
Contract: `docs/SHADER_UPGRADE_BATCH.md`.

- `gen-orb` (`public/shaders/gen_orb.wgsl`)
- `gen-grid` (`public/shaders/gen_grid.wgsl`)
- `gen-julia-set-classic`
- `gen-reaction-diffusion` (`public/shaders/gen_reaction_diffusion.wgsl`)

No overlap with the other four Dec 27 batches (fractals, growth-agents, cellular, fields-surfaces,
physics-solvers files are not touched).

## Shared constraints

- **Params:** `zoom_params` is one `vec4` and all four lanes are owned in every file, so an appended
  param could not reach the shader. None is added; saved params stay byte-exact.
- **Default look:** "defaults to zero" is an input that is zero in a still preset. Every idea is
  multiplied by music, the held pointer or a click. In silence, with nothing held and no click, the
  written colour, alpha and depth must match `main` at any slider setting.
- **Music gate:** saturating, `x / (x + k)`. No state, exactly 0 in silence.
- **State:** no `extraBuffer` use. Only `gen-grid` adds state, in A.a (see its card). The
  reaction-diffusion fields in A are not touched.
- **Pointer and clicks:** new pointer code goes through `genPointerUv()` / `genRippleUv()`.
- **Time:** no audio, pointer or slider value multiplies absolute time.
- **Tone:** new light is clamped before the ACES curve.

## Cards

```
SHADER: gen-orb
IDENTITY: the Lorenz butterfly drawn by many short trajectories, glowing, slowly turning
KEEP VERBATIM: RK4 Lorenz flow, lobe-switch sparks, fixed-point eyes, Lyapunov stretch sheen, Poincare
  flashes, Lorenz-map peak beads, convection temperature tint, unstable-manifold whiskers,
  convection-roll pools, trail persistence, params Sigma / Rho / Beta / Trail Persistence
ADD:
  1. Symmetry ghost (mids) - the Lorenz equations are unchanged under (x, y, z) -> (-x, -y, z). For a
     short run of steps after a trajectory hops wings, its mirror twin is drawn pale on the wing it
     just left and fades: the path it would have taken had it stayed
  2. Axis precession (music level) - the attractor's vertical (temperature) axis leans a little and
     sweeps a slow cone, at a fixed rate, so the two wings rock against each other. Eyes, whiskers and
     streams all lean together; the lean angle is zero in silence
  3. Click comets (click) - each click releases one comet beside the eye nearer the click, offset the
     way the click is offset from that eye. It is integrated with the same RK4 flow for the age of the
     click, so it circles the wing, hops lobes as the real flow does, and drags a short tail
FORBID: a star field, a second attractor, new colour ramps for the streams, more click kicks
A PACKING: unchanged (ACES display RGBA)
```

```
SHADER: gen-grid
IDENTITY: a neon lattice bent by a slow FBM warp, with a gravity well under the pointer
KEEP VERBATIM: domain warp, anisotropic H/V lattice, intersection phosphor, cell-field wash, Jacobian
  crease, overstretch dash fatigue, beam-sweep excitation, warp-slope emboss, solder beads, contact
  echo, chromatic lines, mini-grids at the joints, params Warp Amount / Grid Density / Line Thickness /
  Palette Shift
ADD:
  1. Displacement moire (mids) - the warped lattice laid over its own unwarped self beats in fringes,
     and those fringes are the contour lines of the warp displacement (the principle of moire strain
     gauges). Soft bands across the cell interiors, one family per axis
  2. Wash dust (treble) - a few grains sit in each cell's wash, carried with the lattice, crowded
     toward the side the warp pushes them, glinting one at a time
  3. Pointer dent (hold) - a held pointer presses a shallow dent into the sheet. It is shading only:
     a lit far rim, a shadowed near rim, in the same light as the emboss. The warp is not rewritten.
     On release the dent relaxes over about a second
FORBID: a second lattice with its own warp, particles that leave their cell, changing the well
A PACKING: A.rgb unchanged (pre-ACES linear RGB; ACES on writeTexture only). A.a, which `main` wrote
  as a copy of alpha and never read, now holds the dent depth, 0 when nothing has been pressed
```

```
SHADER: gen-julia-set-classic
IDENTITY: the classic escape-time Julia set at the seahorse-valley parameter, banded and glowing
KEEP VERBATIM: escape loop and distance estimate, log|z| stripes, spiral orbit traps, orbit slice
  twist, Douady-Hubbard normals and external rays, Fatou petal shells, Green's equipotentials,
  critical-orbit beads, held pointer steering c, click rings, params C Real / C Imaginary / Zoom /
  Iterations
ADD:
  1. Landing-ray needles (treble) - at the alpha fixed point, alpha = (1 - sqrt(1 - 4c)) / 2, the
     multiplier 2*alpha is close to -1 near the period-2 root, and the rays that land there come in
     along the repelling axis, the direction sqrt(conj(2*alpha)). Orbit points that pass the gate on
     that axis light a thin needle through alpha and through every pinch that maps onto it. Fades as
     c leaves the root
  2. Satellite generations (bass) - the boundary glow is tinted by how many steps an orbit takes to
     first reach the alpha gate, so each bud and all its copies of the same generation share a colour
     and the satellites stand apart from the body they hang on
  3. Trap slide (mids) - the centre of the spiral trap slides from the critical point 0 toward the
     critical value c and back, at a fixed rate. The Julia parameter does not move; at rest the trap
     stays at 0
FORBID: moving c with music beyond what `main` does, a Mandelbrot inset, new palettes
A PACKING: unchanged (raw HDR display RGBA; ACES on writeTexture)
```

```
SHADER: gen-reaction-diffusion
IDENTITY: an excitable medium, Gray-Scott or FitzHugh-Nagumo, with warm fronts and dark troughs
KEEP VERBATIM: both kinetics, 9-tap Laplacian, slider roles x/y/z/w, reseed-on-black init, refractory
  trough, gradient-stretched feed, refractory stimulus gate, curvature slowing, ripple-ring seeding,
  mids-driven feed/kill drift, front-tangent anisotropic diffusion, A and B writes
ADD:
  1. Collision scar (mids) - where two fronts meet they annihilate, and the line they met on is the
     freshest refractory tissue with older tissue on both sides: a ridge of the recovery variable.
     That ridge is found from the stored field (negative Laplacian of v, flat gradient, activator
     down) and drawn as a pale seam that heals as recovery does. Display only
  2. Hyperpolarised wake (bass) - after the dark trough the activator sits below its rest value before
     it climbs back. The rest value is solved from the same kinetics; the undershoot behind each pulse
     shows as a faint cool band trailing the trough. Display only
  3. Held wave break (hold) - while the pointer is held, one half of the stimulus disc is made
     refractory instead of excited, so the wave leaves one-sided and its free end curls into a short
     spiral. Click parity picks the side. The break exists only while held; in Gray-Scott the blocked
     half is starved of the second species
FORBID: a second field, a new solver, extraBuffer springs, a palette change
A PACKING: unchanged (raw sim fields in A, slot chain in B; ACES on writeTexture only)
```

## As built

Ten ideas are in the files. One card idea was dropped.

| Shader | Where each idea lives |
|---|---|
| gen-orb | 1 the `ghostGate` / `sinceSwitch` / `twin` block in the stream loop; 2 `gPrecAxis` / `gPrecLean` and the Rodrigues turn in `projectLorenz`; 3 the `comet` loop after the whiskers |
| gen-grid | 1 the `moireGate` block (`dispCells`, `fringe`, `contour`); 2 the `dustGate` loop; 3 `dentPrev` / `dentNow` / `dentShade` and the A.a write |
| gen-julia-set-classic | 1 `alphaFix`, `rayAxis` and `needle`, set at first gate arrival; 2 `firstGate`, `genRim`, `isSatellite`; 3 `trapC` and `zt` |
| gen-reaction-diffusion | 2 `uRest` / `undershoot`; 3 `waveBreak` / `mouseStimB` and the `dv` term |

- **Dropped: the reaction-diffusion collision scar.** A stateless ridge test on the recovery field lit
  the texel-scale grain the solver already leaves in refractory tissue on `main`, as dotted specks, and
  did not find the seams. Without a stored field it cannot be told apart, and A is not to change. The
  file takes two ideas.
- **Moved from the cards:** the Julia needle is taken at an orbit's first arrival in the alpha gate
  only. Summed over the whole orbit it lit every slow passage through the gate and washed the interior
  white. Satellite tint also covers the bud interiors, and generations 0 and 1 (the body) are left alone.
  The grid moire gained a hairline on each fringe edge, because dimming alone did not read on the dark
  cells.
- **Rescues (pointer orientation):** `pointer-orientation-probe.mjs` reports the click ripples of
  `gen-orb` and the pointer and ripples of `gen-reaction-diffusion` as mirrored on `main`. `gen-grid`
  and `gen-julia-set-classic` read their pointer and clicks the same raw way (the probe finds no local
  response in them). All four now use `genPointerUv()` / `genRippleUv()`. Open call: in `gen-grid` the
  gravity well acts at low strength under an unpressed pointer too, so with the pointer parked off the
  centre row the default picture moves to the mirrored row. The Julia `c` steering and the orb camera
  drag are not positions and are unchanged.
- **Default look** (SwiftShader, silence, pointer on the centre row, no click, two slider settings,
  start times 0 and 600 s): `gen-grid`, `gen-julia-set-classic` and `gen-reaction-diffusion` are
  byte-identical to `main`. `gen-orb` differs in 0.6 % of pixels by at most 1.1e-6, from the compiler
  rounding the edited projection differently; no pixel differs by 1e-3.
- **Grid dent:** after a hold and release the frame returns to exactly the never-pressed frame.
- **Cost with music and a held pointer, SwiftShader 384 px:** grid 51 -> 59 ms, Julia 19 -> 23 ms,
  reaction-diffusion 23 -> 22 ms. Orb at rest 478 -> 575 ms at 96 px (the ghost and comet loops are
  skipped in silence; the rise is the lean branch in the shared projection). No real GPU was measured.
- **Not done:** `npm run upgrades:record` writes the shared ledger `reports/shader-upgrade-ledger.json`,
  which this batch was told not to touch. Thumbnails are not refreshed.
