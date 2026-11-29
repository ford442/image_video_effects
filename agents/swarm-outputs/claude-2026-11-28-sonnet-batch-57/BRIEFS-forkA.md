# BRIEFS — fork A (sonnet/batch-57): bismuth lattice + dragon-core

Written before any WGSL edit.

---

SHADER: gen-hyperdimensional-bismuth-lattice
IDENTITY (one sentence): an orbiting, folded hopper-bismuth crystal with thin-film terraces, pulled from a dull molten bath.
KEEP VERBATIM: the 4–8 generation KIFS fold (45° twists, box-shell hopper ledges, treble serration), twin seams, cleavage sheen, ledge shadows, fresh-cleave fronts, recess-thickened oxide, melt plane at y = -2.1 with crucible glow, orbit camera, params Complexity / Iridescence / Twist / Speed, A = ACES display RGBA.

§12.1
- Tactic 1 (deepen the kernel): the thin-film is `palette(phase)`; the next-better approximation of a real oxide is a thickness that varies **across one face** by growth step, not only by view angle.
- Tactic 2 (one step further): a bismuth hopper grows by a screw dislocation — real specimens show **square spiral terraces** on the broad faces. And a pool of molten bismuth is a mirror: it would show the crystal above it.
- Tactic 3 (promote an intermediate): the melt branch already computes `fres` (Schlick) and `shimmer` but reflects nothing; `n` on broad faces gives a face-plane frame for free.
- Tactic 6 (history): A is display only, C unread; no history idea (state not needed).

ADD:
  1. (header idea 9) square growth spirals — screw-dislocation terraces on the faces: each turn is one step higher, so the oxide thickness (phase) steps with it, with a lit riser line; they flow slowly outward (step flow). Native: this is what a hopper bismuth face looks like. Rides Iridescence through the existing palette.
  2. (header idea 10) molten mirror — the melt reflects the crystal: a short second march along the shimmer-rippled reflection ray, only for rays that pass the crystal's bounding sphere, weighted by the melt's existing Fresnel term.
RESCUE: pointer twist centre was mirrored in y (screen top → world bottom).
FORMULA ADMISSION: neither is a §12.2 row (domain-native). Both consume quantities the file already has (normal, hit point, palette phase; melt hit, Fresnel). Deleting both leaves HEAD; neither alone is a crystal.
FORBID: springs, click fronts, new palettes, scanlines, new geometry added to the SDF.
A PACKING: ACES display RGBA (unchanged).

---

SHADER: gen-symbiotic-bismuth-crystal-dragon-core
IDENTITY (one sentence): a breathing folded bismuth labyrinth wrapped round a molten-gold heart artery that beats lub-dub toward the camera.
KEEP VERBATIM: KIFS fold with floor() stair modulation, lumen, capped artery at z = -2.5 (camera outside it — batch-50 rescue), heart-bolus, ichor seep, furnace underlight/haze, fold-count oxide, Schlick silver rim, mouse gravity well, params Zoom / Complexity / Breathing Speed / Iridescence Shift, A = ACES display RGBA.

§12.1
- Tactic 1: the crystal box distance is unsigned (0 everywhere inside), so the normal estimator has nothing to differentiate — a correct signed box is the next approximation of the same solid (rescue, not idea).
- Tactic 2: the artery is a heart vessel; the next thing a heart vessel has at its mouth is a **valve**. A furnace that heats metal makes its **thin edges** glow first.
- Tactic 3: `g_bolus` / `heartBolus` already time the beat but at HEAD you only see a flat cap; the fold loop already computes `fract(bp*5)` (the stair lips) and throws it away.
- Tactic 6: stateless; none.

ADD:
  1. (header idea 6) semilunar valve — three cusps on the artery mouth that part on each lub-dub, with free-edge lips, nodules of Arantius, collagen lines, a fibrous annulus, and a throat showing bolus rings rising up the artery. Native: heart anatomy on the existing heart. Replaces nothing in the SDF; it shades the cap that was a flat disc.
  2. (header idea 7) incandescent hopper lips — the stair lips of the folded bismuth glow with **blackbody** colour (§12.2F, A-owned, furnace only); temperature falls with distance from the artery and each beat's heat arrives later farther out (thermal lag).
RESCUES (to be proved on HEAD):
  R1 degenerate normals: ~82 % of crystal hits have a zero gradient → `normalize(0)`; the oxide/Fresnel look was NaN fallout. Signed box interior + normal epsilon 0.001 → 0.0003 (backward differences straddle the floor() jumps → speckle) + guarded normalize.
  R2 pointer well mirrored in y (and x/y scale ±5 overshoots the screen).
  (The big capsule at defaults = the flat artery cap seen face-on, magnified by the centred mouse well, lit by a view-aligned `pow(ndotv,32)` that adds ≈+1 white over the whole disc. Idea 1 shades it; the SDF cap and camera stay.)
FORBID: springs, clicks, new geometry, moving the camera.
A PACKING: ACES display RGBA (unchanged), no C read.
