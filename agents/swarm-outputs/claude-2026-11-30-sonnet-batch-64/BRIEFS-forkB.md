# BRIEFS — fork B (written before any edit to public/shaders)

Diagnosis below was measured on scratch copies only (`<S>/b/v/`).

---

## SHADER: gen-cosmic-web-filament

IDENTITY: a fast-evolving, psychedelically coloured Voronoi cosmic web — thin glowing strands around dark voids, a pointer void well.

KEEP VERBATIM: voronoi3D filament = 1/(F2−F1); warp chain (Zel'dovich, spiral, domain warp, quaternion rotation, Klein);
Apollonian gate; striation; cosmicPalette; quasar junctions; walls; galaxy beads; CMB/SZ backdrop; weak-lensing galaxies;
feedback + channel-offset taps; ACES; four param roles (Warp Strength, Filament Density, Evolution Speed, Void Pull);
click shocks; A = ACES display RGBA.

HEAD defects (measured):
- R1 the web is invisible. `structDensity` is 0.000 in every pixel at t=4 and t=17 (debug dump: voidSDF 2.9–4.1, then ~13.6, while
  the mask is `smoothstep(-0.1,0.1,-voidSDF)`). Inverted since bb26e6f1 (06-28); before that structDensity = filDensity. Quasar
  junctions, beads, tempGrad, glow and alpha (mean 0.06) are all dead; what shows is walls + CMB + lensing dots.
  Flipping the sign alone saturates (filDensity median 1.06 → flat sheet), so the strand term also needs a real ridge:
  micro-detail moves from an additive floor to a modulation of the ridge.
- R2 per-pixel confetti: `age/metal = fract(sin(v*100)*43758)` hashes a continuous distance → white-noise hue per pixel.
  Replace with the already-computed smooth fields (fbmDetail, mf, noise3). No added cost.
- R3 motion speeds up without bound: the rotation is applied to a point whose z drifts with time, so per-frame change grows
  (1/60 s: pixels moving >0.1 = 52% at t=4, 80% at t=60). Rotate about the drift centre.
- R4 pointer well, halo and click shocks are vertically mirrored in generative present (use 1 − y).
- R5 treble multiplies absolute time in hue, striation and quasar pulse (phase jumps) → bounded offsets.

§12.1: (1) kernel — F2−F1 finds strands; the next-better description of the same tessellation is F3−F1, which finds its vertices.
(2) physics — matter drains along filaments into those vertices; clusters of hot gas sit there. (3) promote — voronoi3D computes
all 27 distances and discards the third. (6) history — already used for trails; nothing new.

ADD:
  5. Cluster nodes: hot intracluster gas where F3−F1 → 0, blue-white, soft inverse-square core (§12.2F Soft inverse-square).
     Native: galaxy clusters are the nodes of the cosmic web.
  6. Cold-stream infall: knots travel along the strands into the nodes (wavefronts of F3−F1 + t, masked by the strand).
     Native: accretion along filaments; domain idea, no §12.2 row.
FORBID: new geometry, springs, ripple restyle, palette swap.
A PACKING: ACES display RGBA (unchanged).

---

## SHADER: volumetric-cloud-nebula

IDENTITY: a warp-flight through raymarched emission clouds — cosine nebula colours, dark cores, light echo, streaking stars, trails.

KEEP VERBATIM: 5-octave value fbm; cosine nebulaColor and its index (radius + HEAD density); Beer–Lambert march, 60 steps; orbit
camera; echo shell, absorbing cores, star streaks, silver lining, virga; treble ion flashes; advected trail; ACES;
params x density, y colour shift, z distance, w extinction (+ flow); A = ACES display RGBA.

HEAD defects (measured) — white frame (meanL 0.955, stdL 0.004), three stacked causes:
- N1 silver lining and virga (17 Oct) are added per step without step opacity (≈ +2 radiance).
- N2 shader `pow(ACES, 0.4545)` on top of the engine's gamma (double encode).
- N3 density = fbm − 0.3 while fbm is 0.48 ± 0.09: 98% of the volume is fog, so there are no clouds (still flat after N1+N2,
  stdL 0.019; every earlier revision was flat or blown out, so there is no good revision to restore). Raise the optical-density
  threshold and gain; keep HEAD's density for the colour index so nebulaColor maps as before.
- N4 bass scales absolute orbit time (camera jumps radians per beat) → bounded angle offset; streak length still follows bass.
Cost: noise3d builds a vec3 hash and uses only .x → scalar hash, same value, pays for the ideas.

§12.1: (1) kernel — single-scatter march with grey extinction; next-better is wavelength-dependent extinction and a real light
source. (2) physics — dust dims blue first, so stars and deep gas behind dust redden; the star behind the V838 Mon echo lights its
own reflection nebula. (3) promote — accumulated optical depth is only used for alpha. (6) history — trails already; nothing new.

ADD:
  6. Interstellar reddening: per-channel Beer–Lambert transmittance (blue extinct most) on deep gas, sky and stars
     (§12.2F Fresnel/HG/Beer–Lambert row).
  7. Embedded source star: its steady light scatters off the dust — forward-peaked Henyey–Greenstein phase with a soft
     inverse-square falloff, blue reflection nebula + the star seen through gaps (§12.2F rows: same HG/Beer–Lambert row,
     Soft inverse-square).
FORBID: new noise layer, camera redesign, saturation grade, extra density samples per step.
A PACKING: ACES display RGBA (unchanged).

Formula admission: both rows per file consume quantities already computed (F distances; step optical depth, ray, radius); no new
state or bindings; deleting an idea leaves HEAD's mechanism intact.
