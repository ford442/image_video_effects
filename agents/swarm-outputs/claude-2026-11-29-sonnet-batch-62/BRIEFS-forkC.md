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
