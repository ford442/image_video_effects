# cursor/reupgrade-cellular-automata — idea cards

Written before WGSL edits. Each file keeps its existing ideas, kernel, and saved slider ids, names, defaults, and ranges.

```
SHADER: gen-conway-game-of-life
IDENTITY (one sentence): neon Conway on a coarse grid, morphing through Day & Night and HighLife, with trails.
KEEP VERBATIM: Moore neighborhood, the three rule weights, A = (alive, generation, activity, alpha). Params seed 0.3, rule morph 0.2, grid 0.5, trail 0.5.
ADD:
  1. Orthogonal bonds — a bright bar on each shared edge between live cells, so a block reads as one organism and a diagonal pair stays apart.
  2. Longevity ash — a cell that dies after a long life leaves a stable hashed brown mottling, distinct from the isolation-blue and crowd-red deaths.
RESCUES:
  - extraBuffer[133..138] spring never survives the frame. The pointer is the live zoom_config. The writes go away.
  - Rule morph was time * slider. Default 0.2 keeps fract(config.x * 2.2 * 0.2 * 0.12). The slider is a phase.
  - Audio seeds hashed time*11, so they re-rolled every frame. They now hash the cell. Silence still seeds nothing.
  - Oscillator strobe was sin(time*16) on an already-scaled clock (~5.6 Hz). Slowed to sin(config.x * 3.2).
FORBID: a new CA family; painting into A (A is the state).
A PACKING: raw alive, generation, activity, alpha
```

```
SHADER: gen-cellular-automata-tapestry
IDENTITY (one sentence): Gray-Scott reaction-diffusion woven into a tapestry, A and B stored raw.
KEEP VERBATIM: 3x3 convolution, anisotropy weights, feed/kill, mouse injects B, A = (nextA, nextB, 0, 1). Params diffusion A 1, B 0.5, feed 0.055, kill 0.062.
ADD:
  1. Mitotic furrow — a dark crease where B is a local minimum between two nuclei, so a splitting spot reads as two.
  2. Mordant grains — stable specks hashed from the pixel, lit only where the reaction is hot, like dye caught in the gel.
RESCUES: none on the clock. Feed and kill are rates of the PDE, not multipliers of absolute time. Display ideas stay off A.
FORBID: another solver; writing the glaze into A.
A PACKING: raw sim (nextA, nextB, 0, 1)
```

```
SHADER: gen-multi-scale-evolutionary-cellular-gardens
IDENTITY (one sentence): three species and a substrate, rules drifting, encoded so the next frame can decode the sim from the picture.
KEEP VERBATIM: growth kernel, near disc, far ring, Red Queen, lichen, hyphae, wind. Display stays the invertible pigment mix. Params mutation 0.5, competition 0.5, fertility 0.4, diversity 0.5.
ADD:
  1. Allelopathy — coral (species 1) in the near neighborhood suppresses lichen (species 3) that is already present.
  2. Litter — a drop in local population returns a little substrate, so a die-off feeds the next generation.
RESCUES:
  - Mutation rate multiplied absolute time in colorPhase and rulePhase. Default zoom 0.5 is mutationRate 1.2, and the clock stays t * 0.01 * that rest value. The slider is a phase. Encode and decode share the formula.
FORBID: any paint on writeTexture that is not the linear pigment encoding. That would poison the next frame's decode. No extra neighborhood taps. Beer-Lambert alpha stays as it is.
A PACKING: ACES display RGBA that is an invertible encoding of (s1, s2, s3, resource)
```

```
SHADER: gen-crystal-lattice-growth
IDENTITY (one sentence): golden-ratio dendrites grown from one seed, odd arms mirrored, hopper edges and striae already on each segment.
KEEP VERBATIM: five-step branch, radial symmetry, A = raw HDR, ACES on writeTexture. Params symmetry 0.4, growth 0.5, hue 0.6, thickness 0.4.
ADD:
  1. Growth-front cap — a hot bead only on the outermost tip of each arm, wider than the existing junction dot.
  2. Re-entrant notch — a dark gap at the middle of each segment, the hopper face caving in.
RESCUES: none. Growth rate scales length, not absolute time. Hue is fract(slider + t * 0.04), so 0 and 1 match (one full turn) and the middle does not.
FORBID: another recursion level; a second crystal species.
A PACKING: raw HDR display RGBA in A; ACES on writeTexture
```
