# sonnet/batch-62 — BRIEFS (forks A–E concatenated; written before WGSL)

---

# BRIEFS — fork A (pixel-explode, pixel-sort-glitch)

Written before any WGSL edit.

## pixel-explode

SHADER: pixel-explode
IDENTITY: the photo breaks into square tiles that blast out from the pointer (and from clicks), tumbling over a navy gap with
drop shadows.
KEEP VERBATIM: grid from Scale; neighbour search radius from Detail; force from Intensity; wobble from Speed; bass radius / mids
force; click detonations; nearest-to-pointer z-order; ideas 1-5 (hashed spin, drop shadow, bevel + lift depth, throw stretch,
corner chip); treble crackle; navy gap colour; ACES; A = display RGBA (unread). Saved params untouched.

Mechanism interrogation
1. Deepen the kernel: the coverage test is a flat square that only spins in-plane. A blown tile is a thin card that also turns
   out of plane: it foreshortens, shows an unprinted back past 90 degrees, and shows its side wall edge-on.
2. Physics one step further: tiles torn out of a wall leave broken sockets that are hot right after the blast, hottest at the core.
3. Promote an intermediate: `total_strength` of the pixel's own home cell is computed inside the loop and thrown away; it is the
   socket's heat. The same strength drives the tumble angle.
6. History: C is not read; no continuity is added.

ADD
- Idea 6, card tumble: per-tile out-of-plane flip (angle from hash x lift squared), foreshortened coverage / texture / shadow,
  printed face vs blank slate back, thin side wall on the receding edge.
- Idea 7, torn-socket embers: in the gap, the pixel's own home slot glows along its torn rim, deep red to orange to pale as blast
  strength rises; flickers with Speed and treble; click sockets cool with the ripple's own decay; Intensity 0 = no heat.
Formula admission: no §12.2 row (domain-native).
FORBID: springs, shockwave rings, particles, palette overlays.
A PACKING: ACES display RGBA (unread).

Rescue found on HEAD: depth polarity. HEAD writes gap = 0 and lifted tiles = larger, but app depth is 0 = near.

## pixel-sort-glitch

SHADER: pixel-sort-glitch
IDENTITY: luminance-thresholded pixel sort along horizontal / vertical / edge direction; bright areas break into sorted streaks
on the photo.
KEEP VERBATIM: threshold with pointer-y mix and epicentre boost; three direction modes; window 1-32; Edge Influence incl. the
flowSort branch; ideas 1-3 (anchored span rank sort, FFT-banded span length, span-end R/B slip); click tear; glitch noise; ACES;
A = edgeDir.xy*0.5+0.5, edgeMag, mask (C unread). Saved params untouched.

Mechanism interrogation
1. Deepen the kernel: every line sorts the same nominal window. Real pixel-sort pieces have very uneven interval lengths: a
   few lines run far longer than their neighbours.
2. Physics one step further: "melting pixels" (the shader's own description): the bright end of a run runs on past its edge into
   the protected darks and fades.
3. Promote an intermediate: `maskSmooth` already says which pixels are protected; `across` + hash already identify a sort line.
6. History: C unread; not used.

ADD
- Idea 4, long-stride lines: hashed 3-px line bands sample their span at stride 3 (same sample count, so no extra cost), giving
  runs three times longer; bass raises how many bands do it. Anchoring and rank sort unchanged.
- Idea 5, melt drips (§12.2B Dropout bursts: hashed line x exponential tail along the scan axis): on a hashed subset of sort
  lines, protected pixels just past a bright edge (looking back along sortDir) take that bright colour with exp(-d/L); L follows
  Sort Window Size and bass.
Formula admission: Dropout bursts is family B (distortion), consumes mask + sort direction the file already has, deletion test
passes both ways (without it: HEAD sort; alone: not a pixel sort).
FORBID: springs, new click fronts, palettes, thin-film.
A PACKING: unchanged.

Rescues found on HEAD
- R1: uv = gid/res samples texel corners: with sorting off a 1-px checkerboard comes out flat grey (std 0.000). Fix: +0.5.
- R2: Angular mode at default Edge Influence 0.5: where the gradient points -x, mix((1,0),(-1,0),0.5) = 0 and normalize(0) makes
  right edges of bright shapes sample the top-left pixel (558 red pixels on a test card). Fix: fall back to (1,0).

---

# BRIEFS — fork B (spatio-temporal-3d-conv, hyb-chromatic-circuit) — written before any WGSL edit

## HEAD defects measured first (SwiftShader, `agents/mr_hist_forkB.mjs` with the engine's `repeat` u_sampler)
- st3d R1: u_sampler is `repeat` (resources.ts:209-216) and HEAD clamps tap uv to [0,1], so the outermost texel ring averages in
  the OPPOSITE edge. Static scene, 60 frames: border ring differs from a clamp-sampler run by mean .040 / max .071.
- st3d R2: NR at Strength 1: the period-4 blinker is stuck pure BLACK (source rgb ≈ .12/.11/.05) and faint streaks trail the
  disc. Cause: `accumColor / accumW` is applied at full k even when accumW ≈ .04 (empty ring layers "match" a dark pixel), so
  the live frame never enters again. At Strength .7 (default) 25 % live frame hides it.
- circuit R1: neighbour cell id = floor((center+offset)/r) with offset .866025 lands just under the integer for the upward
  directions → the two ends of an edge disagree. GPU trace-mask readback, 512², defaults: 25 of 323 drawn edges are one-sided.
- circuit R2: `fract(time * (0.55 + treble*0.35) + rnd)` — absolute time × audio rate, packets teleport when treble moves.
- circuit R3: chroma / edge taps clamp to uv [0,1] on the same `repeat` sampler (border band blends opposite edges).

---

SHADER: spatio-temporal-3d-conv
IDENTITY: a quiet photo/video filter with one Mode slider — temporal denoise, shutter-style motion blur, temporal sharpen —
  built from a 3×3×T convolution over the history ring.
KEEP VERBATIM: Gaussian 3×3 spatial kernel on live + each history layer; age 1..T weights per mode; 4 params and roles;
  ideas 1–4 (similarity weights, variance-driven NR strength, linear-light shutter, noise-gated coring); MB 0.95 cap;
  textureNumLayers wrap; alpha math; depth passthrough; A = writeTexture.
FLOOR (user-requested): ACES on display RGB; history taps decoded per tap with the exact inverse (clamp to [0,1], guarded
  sqrt/divide) so all HEAD maths runs in HEAD's space and tone mapping never compounds. Knowingly regrades every image.
INTERROGATION:
  1 deepen the kernel — NR is purely temporal; where similarity kills temporal support (motion) a real 3DNR hands over to a
    spatial range-weighted filter. Sharpen is an unbounded temporal unsharp mask; the next-better version bounds overshoot.
  2 one step further — a shutter that integrates light also has a flash timing (rear-curtain sync: crisp subject at the END of
    the streak). Temporal sharpening is LCD "overdrive"; its named artefact is inverse ghosting / crushed coronas.
  3 promote an intermediate — `accumW` / Σtw (temporal support) is computed and thrown away; it is a ready-made motion mask.
    The nine live taps already give a local min/max envelope.
  6 history — colour history is read as the shader's own previous outputs; no new packing.
ADD:
  5. (NR) motion-gated spatial fallback: dilated (±2 px) range-weighted ring on the live frame, blended in where temporal
     support collapses — noise stops "popping back" on moving things.
  6. (Sharpen) overdrive limiter — temporal anti-halo envelope (§12.2A anti-halo): residual passes untouched inside the live
     3×3 min/max, then rolls off exponentially toward half-way to black / white. No crushed-black squares or inverse ghosts.
  7. (Motion blur) rear-curtain sync: where the live pixel moved AND is brighter than the integrated trail, the exposure's last
     instant is stamped crisp (unblurred centre tap) at the head of the streak.
RESCUES: R1 half-texel tap clamp; R2 NR blend × saturate(accumW) (no effect where Σ weights ≥ 1, i.e. static areas).
ADMISSION (idea 6): photographic-table row; consumes taps already fetched; no new state; delete it → same sharpen filter.
FORBID: pointer, springs, ripples, palettes, scan lines, any new param/state, grain.
A PACKING: ACES display RGBA (the ring = this shader's own display outputs, decoded on read).

---

SHADER: hyb-chromatic-circuit
IDENTITY: a hex-grid circuit board of glowing opal traces, pads and pulses laid over the photo with radial chromatic split.
KEEP VERBATIM: hex lattice + neighbour gating (same hash, same cells), 6 segments, travelling packet, via pads (annular ring +
  drill, size by degree), copper-ridge bevel + sheen, edgeBoost/hexFill, chroma split, hue formula, 4 params and mapping, alpha
  base terms, depth relief, ACES, A = display.
INTERROGATION:
  1 deepen — the net graph is drawn per half-edge; each cell owns only its half, so a "signal" dies at the midpoint.
  2 one step further — a real PCB signal has a driver and a receiver; a board's unused copper is a ground pour with a
    clearance moat (cross-hatched on flex/RF boards); nets carry series resistors.
  3 promote an intermediate — `degree` (already summed) says which cells carry no net at all → where the pour goes.
  6 history — none read; stay stateless.
ADD:
  3. directed nets: edge-shared hash (midpoint key, identical from both ends) picks driver/receiver and phase; the packet crosses
     the WHOLE trace; the driver pad flares at launch (HEAD flare) and the receiver pad flashes on arrival.
  4. hatched ground pour in cells carrying no net: 45° cross-hatched copper under solder mask, pulled back (anti-pad clearance)
     from edges facing a gated neighbour.
  5. (keep only if it reads) series terminator: an SMD chip (dark body, two tin end caps) across the midpoint of ~1 in 7 nets,
     placed by the same edge hash so both halves agree.
RESCUES: R1 neighbour/self id floor(x/r + 0.25); R2 packet phase from time only, treble stretches the packet instead;
  R3 half-texel clamp on offset taps.
ADMISSION: domain-native; no §12.2 row claimed.
FORBID: pointer, springs, ripples, IQ palette, new state/params.
A PACKING: ACES display RGBA (unchanged; C unread).

---

## Revision after rendering (appended; the briefs above are as written beforehand)
st3d — two of the three planned ideas did not survive their own pictures:
- Planned 5 (NR motion-gated spatial fallback) DROPPED: too faint on a clean source (0.74 % of px), and on a noisy one it moved the
  result away from the clean reference (error .0075 → .013) because HEAD's live branch is already 3×3-filtered.
- Planned 7 (rear-curtain sync) DROPPED: the flash plus its motion gate fired in speckles around moving edges and on static hard
  edges, and read as damage rather than as a flash.
- Final numbering: Idea 5 = overdrive limiter (planned 6). Idea 6 = LIGHT PAINTING (replaces planned 7): in Motion Blur, a
  star-trail "lighten" stack, max over (live², history²·age weight·0.9) in linear light, is mixed in where it is a highlight
  (smoothstep .60–.90) at 0.65·strength. No new taps, no new state. Domain: long-exposure photography; delete it → same shutter.
- R2 gate is saturate(2·accumW), not saturate(accumW): full trust from half a frame of agreeing weight, so the Strength and Depth
  sliders keep more of their reach.
- Cost: the 3×3 Gaussian weights are now computed once per pixel and indexed (same values) to help pay for the per-tap decode.
circuit — ideas 3, 4, 5 and rescues R1–R3 as planned in the picture; for cost, idea 3's phase/direction and idea 5's placement come
from the two END-NODE hashes (plus a lattice tag, because HEAD's A/B lattices share cell ids; ties broken by segment index) instead
of a new midpoint hash; the chip is evaluated once per pixel on the nearest axis. Chips land on about one net in seven.

### Circuit revision 2 (coordinator review of the renders; this note was appended after the WGSL edit, not before)
- Idea 4 redrawn: no per-cell moat and no hatch. The pour is a distance field to the real copper (own traces, the six ring traces
  between neighbours, every populated pad), clearance .31 lattice units from a trace centreline; flat mask-green cast plus a slightly
  brighter lip along the copper edge, about half the former contrast. Continuous across hex borders, populated cells or not.
- Idea 5 redrawn: a tan AC-coupling chip capacitor instead of a black-bodied resistor (a resistor's body is dark by nature, which
  read as dirt): silver end caps with a wider fillet, lit shoulder, contact shadow, sized and squared to the trace in pixels.
  About one net in eight; selector squared before hashing so chips do not line up along twin-node diagonals.
- Cost trim: nearest own trace taken outside the loop; contact shadow computed in the chip frame.

---

# BRIEFS — fork C (gen-sentient-holographic-neuro-lace-matrix, gen-neuro-kinetic-bloom)

Written before any WGSL edit.

## SHADER: gen-sentient-holographic-neuro-lace-matrix
IDENTITY: a flight down the channel of an endless teal holographic gyroid lace, with a breathing wave, step-lit depth fog,
scan lines, conduction beads and a pointer-borne neuron node.
KEEP VERBATIM: gyroid sheet |g| < thick and its scale/offset; breathing wave; camera flight; march limits; fog; pull node +
held bloom + vortex loops; saltatory bead timing; scan line + wake; glitch; 4 param roles; alpha/depth rules; ACES display A.
Interrogation (§12.1)
- T1 deepen kernel: the kernel is one thin triply-periodic sheet. Next approximation of "lace": a second, finer scale of the
  same lattice woven into that sheet.
- T2 physics one step further: a holographic membrane is translucent. Light through it falls off with path length
  (thickness / |n.v|), so face-on thin patches transmit and grazing views stay opaque.
- T3 promote intermediate: lattice coordinate `q`, `thick`, the normal and the `beads` term are computed and used once.
- T6 history: C is not read; stays that way.
ADD:
  10. Neurite filigree — the zero set of a 3x-frequency gyroid, evaluated on the membrane at the hit point, traces a thread
      network; the existing bead trains light the threads. (domain-native)
  11. Lace fenestration — the cells between threads are thinned membrane; a short second march shows the next lace layer
      behind them with Beer-Lambert transmission from `thick` / |n.v|. (§12.2F Beer-Lambert)
Admission: row 11 is a volumetric/translucency term on a surface already marched; consumes `thick`, `n`, `rd`. Deleting
either leaves this effect; neither exists without the sheet.
RESCUES (to prove on HEAD): pointer y mirrored in Generative present; dotted ring where the pull warp's Lipschitz bound
jumps from 1 to 1+w at the sphere edge.
FORBID: springs, click fronts, new params, new motif, changing the gyroid or the bead timing.
A PACKING: ACES display RGBA (unchanged).

## SHADER: gen-neuro-kinetic-bloom
IDENTITY: a deep-sea garden of twisted neuron-like flora — pearled trunks with green checker veins, boutons, a hopping
spike, violet astrocyte haze, camera looking into a repeated field.
KEEP VERBATIM: domain repetition + twist + mouse rotation; trunk/side-branch/fork/bouton layout; pearling; veins and their
displacement; nodeSpacing and the saltatory front; vesicle shell; march; fog; astrocyte haze; click rings; 4 param roles;
ACES display A.
Interrogation (§12.1)
- T1 deepen kernel: the trunk is a capsule with a sine radius. A real axon is myelinated segments separated by bare nodes of
  Ranvier, and the file already spaces its spike at `nodeSpacing`.
- T2 physics one step further: vesicle release currently only tints where the shell meets a surface. A flash at a terminal
  also lights the tissue around it.
- T3 promote intermediate: `nodeSpacing`, the bouton distances and `release` are computed and barely shown.
- T6 history: C is not read.
ADD:
  7. Myelin sheath with nodes of Ranvier — pale lipid sleeves on the trunk between multiples of `nodeSpacing`, pinched bare
     gaps exactly where the spike lands; sheath insulates part of the vein glow. (domain-native)
  8. Synaptic flash light — a releasing bouton lights nearby surfaces with a soft inverse-square falloff that decays after
     the release. (§12.2F Soft inverse-square)
Admission: row 8 consumes the bouton distance and release phase already in map(); computed once at the hit.
RESCUES (to prove on HEAD): audio rate multiplied absolute time (conduction, release, pearling jump with bass); pointer
repulsion and click rings vertically mirrored; cell id uses floor() while repetition uses round() (phase seam through every
flora centre); alpha not fogged (noise in alpha where nothing is visible).
FORBID: springs, new params, replacing the vein pattern, new creature parts that change the silhouette field.
A PACKING: ACES display RGBA (unchanged).

---

# BRIEFS — fork D (gen-raptor-mini-flow, fractal-image-surf) — written before any WGSL edit

## gen-raptor-mini-flow (image input: paints agents from the photo's structure tensor; no y flip, mouse maps directly)

HEAD defects found (proof sheet `<S>/d/rh_sheet.png`):
- R1 `st -= dir * time * maxSpeed * (1 + coherency)` with a PER-PIXEL `dir`: the lattice shears without bound. Discrete
  raptors exist only near t = 0; by t = 12 moiré, by t = 300 per-pixel noise. This is the default picture.
- R2 pointer mapped at double scale: `uv` spans ±0.5·(aspect, 1) but `mouse = (m*2-1)·(aspect, 1)`; a pointer at 75 %
  hunts at the right edge.

SHADER: gen-raptor-mini-flow
IDENTITY: a lattice of glowing predator agents, oriented by the photo's structure tensor and the cursor, with green glow,
  scale rings and pursuit wakes on a dark flow-coloured ground (the photo itself is never painted).
KEEP VERBATIM: 4 params and roles (turn → radial↔flow blend; speed → travel speed; rage → glow radius + scale-ring
  frequency; flow → cursor↔eigenvector blend); 20 cells per screen height; Sobel structure tensor 3×3-smoothed for the
  background flow visualisation; eigen-axis hue; bass rage (radius, red); anisotropic body (idea 1); soft inverse-square
  wake (idea 2); ACES; A = display RGBA.
RESCUE SHAPE: an agent is anchored to its cell. Its heading comes from a coarse tensor at the CELL CENTRE (uniform inside
  one animal) and it travels along that heading and loops (fade out / fade in), never farther than the 2×2 cell block
  each pixel evaluates. Background tensor stays per pixel but is fetched as the 25 unique taps instead of 108.
ADD (3 native ideas):
  3. Lane sense toward the prey — a structure-tensor eigenvector is an AXIS with no sense (HEAD always points it +x). A
     hunter takes the sense of the lane that closes on the cursor, so blend with `toPrey` never cancels and wakes fan
     behind animals that all hunt inward along edges.
  4. Stalk-and-pounce gait — the patrol is not constant velocity: a slow crouched creep (short body) then a lunge (long
     body, long wake). Body length follows the animal's own velocity (squash and stretch), harder lunges near the prey.
  5. Eyeshine — two forward eyes (tapetum reflection) that light up when the animal faces the prey; makes heading
     readable and is only meaningful on a predator.
INTERROGATION: t1 kernel = per-cell SDF in a heading frame → velocity-dependent anisotropy. t2 real predators stalk then
  pounce; their eyes reflect toward what they watch. t3 `toMouse` and the eigen axis are computed and never compared. t6 no
  history read; none added.
FORMULA ADMISSION: none of fork D's reserved §12.2 rows fit an agent field; all three are domain-native.
FORBID: painting the photo underneath, click rings, springs, a new solver, C feedback.
A PACKING: ACES display RGBA (C never read).

## fractal-image-surf (image input)

HEAD defects found (`<S>/d/h2_sheet.png`): no broken slider or NaN in the probes. One small one: `uv = gid / res`
(texel corners) so even the "still" lake is a bilinear 2×2 blur of the photo.

SHADER: fractal-image-surf
IDENTITY: the photo surfing a Julia→Mandelbrot→Burning-Ship morph: torn escape bands, white foam on the escape lip,
  blue-white orbit-trap glow, and a calm interior lake where the photo holds still.
KEEP VERBATIM: 4 params and roles (iterations, zoom, offset x/y); the three iteration functions and bailout; morph weights;
  z displacement per layer; fbm warp and jacobian; crest lift; lake mix 0.82; spec, veins, foam, glint, grain; ACES; depth
  recipe; alpha recipe; A = display RGBA.
ADD (3 native ideas):
  6. Shoreward swell — equipotential crests in the exterior, phased by the smooth escape count the file already computes,
     march toward the set boundary; the photo bends along the true exterior normal (z / dz, derivative carried in the
     existing loops), crest faces catch light and troughs shade, and the foam surges as a crest reaches the lip.
  7. Spray prism (§12.2F Cauchy dispersion) — where a swell crest is breaking, R/G/B refract by λ-dependent amounts along
     that same normal.
  8. Ripples on the lake — level sets of the interior orbit's convergence (|z_n − z_{n−1}|, concentric about the
     attractor) drawn as faint slow rings of light; displacement-free, the photo stays still.
INTERROGATION: t1 escape-time potential → distance-estimator derivative gives the normal HEAD lacks. t2 a surf break has
  swell → breaking foam → spray. t3 smooth count n and the interior orbit's final step are computed/implicit and unused for
  motion. t6 C never read; none added.
FORMULA ADMISSION: Cauchy dispersion — lighting/optical row; this file refracts a photo through water, consumes the swell
  normal it computes, deleting it leaves the surf, alone it is not this effect. Smooth iteration count already shipped.
FORBID: springs, click fronts, IQ palette, raymarch, moving the lake's picture, new params.
A PACKING: ACES display RGBA (unchanged).

---

# BRIEFS — fork E (gen-acoustic-obsidian-resonator, gen-phyllotaxis-galaxy-spiral)

Written before any WGSL edit. HEAD probes: `<S>/e/obs_head_probe.png`, `obs_dbg_cmp.png`, `obs_m2.png`, `phy_para_crop.png`.

---

SHADER: gen-acoustic-obsidian-resonator
IDENTITY (one sentence): a fly-through lattice of tall rotating obsidian monoliths, each pierced by an octahedral cavity,
  with gold sheen on the glass that swells with bass, cracks with mids and is pulled by a held pointer.
KEEP VERBATIM: box-minus-octahedron SDF, domain repetition + rotation, camera dolly, step-count shading and gold emissive,
  tetrahedron normal/curvature taps, soft-box reflection, scars (Idea 1), schiller + edge wear (Idea 2), pull formula,
  four param roles (rotation / pull force / fracture / spacing), alpha, depth, ACES, saved params.
MECHANISM INTERROGATION:
  t1 deepen the kernel: the march only knows surfaces; the cavity the SDF subtracts has nothing in it. A per-cell emitter
     can be integrated analytically (ray closest approach per z slab) with the march's own hit distance as occluder.
  t2 physics one step further: volcanic glass quenches from a melt — a still-molten interior radiates as a black body;
     a plate driven at its resonances gathers dust on Chladni nodal lines.
  t3 promote an intermediate: `lp` (object-local hit point, only used by the schiller) gives face coordinates and distance
     to the cell centre; `t` (hit distance) occludes the cores; `n` lights the cavity walls.
  t6 history: C is never read; stays that way.
ADD:
  3. Molten golden core (§12.2F blackbody) — Planckian incandescence at the centre of every octahedral cavity, seen only
     through the openings and spilling onto the inner walls; bass raises temperature and size. The catalog description has
     promised "revealing molten golden cores" and no core was ever drawn.
  4. Chladni resonance figures — square-plate standing-wave nodal lines on the monolith faces where gold dust collects;
     the mode pair drifts slowly and mids push it to higher modes. It is an acoustic resonator: this is what one does.
FORMULA ADMISSION: blackbody is a photographic/optical emitter term applied to an emitter the description already names;
  consumes `lp`, `t`, bass. Chladni is domain-native (not §12.2). Deleting either leaves HEAD; neither replaces the SDF.
RESCUE: R1 held-pointer pull mirrored vertically in Generative present (pointer displayed (.8,.15) changed pixels centred
  at displayed (.69,.71)).
NOT FIXING (open): boxes are taller than the repetition cell (4 > spacing/2 = 3.75) so some rays land inside geometry
  (4–10 % px) and cells show flat cut faces; the soft-box "sky" comes from below in Generative present.
FORBID: springs, click fronts, IQ palette, new geometry replacing the monoliths, thin-film rainbow.
A PACKING: ACES display RGBA (unchanged; C unread).

---

SHADER: gen-phyllotaxis-galaxy-spiral
IDENTITY (one sentence): an inclined galaxy whose stars are the florets of a golden-angle (Vogel) spiral, with Hubble
  colours, density-wave arms, dust lanes, HII knots, parastichy sheen and a bright Sersic bulge.
KEEP VERBATIM: 350-floret loop (positions, shear, density wave, colours, bracts, rim), Sersic bulge/disk, dust lane,
  parastichy two-family sheen, shock rings, four param roles, twinkle/hover glow, tint, ACES, alpha base terms, depth,
  saved params.
MECHANISM INTERROGATION:
  t1 deepen the kernel: Vogel's golden angle in 2D has a 3D sibling (golden-angle sphere lattice) — the natural layout
     for the spheroidal population a disk galaxy also has.
  t2 physics one step further: a supernova in a dusty disk lights the surrounding dust as an expanding light echo; the
     telescope that took the "Hubble palette" shows bright points with an Airy ring and four spider-vane spikes.
  t3 promote an intermediate: `lane` and `armCrest` (dust and gas already computed per pixel) are the echo's albedo; the
     floret position formula sites the supernova; `viewOffset` gives the halo parallax.
  t6 history: C is never read; stays that way.
ADD:
  7. Golden-angle globular-cluster halo (§12.2E golden-angle layout) — a small Fibonacci-sphere population of old yellow
     clusters around the disk, turning slowly in 3D, in front of and behind it, with parallax under the held pointer.
  8. Supernova light echo (§12.2F Airy disc) — stateless epochs pick a floret to explode: a flash with Airy ring and
     screen-fixed diffraction spikes, then a ring of reflected light that brightens only where the dust lanes and arms are.
FORMULA ADMISSION: both rows operate on the existing floret formula / dust terms; deleting either leaves HEAD; neither is a
  galaxy on its own.
RESCUES (change the default picture, state it):
  R1 atan2 seam: parastichy frequencies pAng/PHI and pAng/PHI*1.618 are non-integer per turn (2.618, 4.236) and HII cells
     use 9 per radian — a hard horizontal break (phy_para_crop.png). Use Fibonacci arm counts 3 and 5 and 56 knot cells.
  R2 HII knot cells run to the frame corners and read as dashed red rings outside any galaxy; fade them past the disk.
  R3 click fronts mirrored vertically in Generative present (click at displayed y .15 → ring changes centred at y .65).
  R4 held pointer: pan was added after rotation, so its direction turns with time (pointer right: galaxy centroid
     (.24,.45) at t=2, (.55,.24) at t=22) and vertical was mirrored. Apply in screen space before rotation, y flipped.
NOT FIXING (open): the "chromatic aberration" is a constant warm tint (exp of ~0).
FORBID: nebula repaint, IQ palette, springs, replacing the floret loop.
A PACKING: ACES display RGBA (unchanged; C unread).
