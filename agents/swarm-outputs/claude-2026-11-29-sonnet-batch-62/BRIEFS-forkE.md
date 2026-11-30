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
