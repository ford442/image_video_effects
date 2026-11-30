# BRIEFS — fork C (gen-luminescent-silica-diatom-swarm, gen-celestial-quantum-glass-dragonfly) — written before any WGSL edit

## SHADER: gen-luminescent-silica-diatom-swarm
IDENTITY: a forward flight through a lattice of porous, lidded glass diatoms with glowing cores, linked into chains.
KEEP VERBATIM: `map()` domain repetition (cell = 2/density), per-cell rotation, Voronoi pore shell, glowing core, the five
named ideas (chain linking spines; chlorophyll fluorescence; epitheca/hypotheca girdle + copulae; MacDonald–Pfitzer size
generations; core light through pores), pointer light/warp, click phototaxis rings, 6% C trail, four param roles.
ADD (2):
  6. Centric valve ornament — radial costae ribs that fork toward the margin, areolae rows between them, a hyaline central
     area and a marginal ring of strutted processes, on the two valve faces (local pervalvar ±y). Shading only, on the
     rotated cell-local point `map()` already builds. Footprint-faded so far cells do not moiré.
  7. Binary fission — a hashed minority of frustules is dividing: the girdle elongates (new hyaline copulae bands appear in
     the stretched section), a cleavage furrow pinches the middle where the two new valves are laid down (silica glow), and
     the core splits into two daughter cores. Same SDF with the elongation operator; stateless slow cycle per cell.
FORBID: springs, IQ palettes, thin-film wash, new primitives outside the frustule, any new state.
A PACKING: ACES display RGBA in A (unchanged); C read as 6% trail.

§12.1: (1) deepen kernel: pore shell → next real level of frustule morphology is the radial rib/areola ornament.
(2) one step further: the file models size diminution (a consequence of division) but never shows division — idea 7.
(3) promote intermediate: `q` (cell-local rotated point) and `R0` are computed then dropped → idea 6 reads them at the hit.
(6) history: the 6% trail already exists; neither idea needs more.
Formula admission: none from §12.2 (both domain-native). Idea 7 uses the standard SDF elongation operator.

Rescues planned (prove on HEAD): (a) pointer light/warp and click rings vertically mirrored (generative present is y-up);
(b) camera flies exactly in the x=0 / y=0 lattice gap planes → full-height dark seam at screen centre: offset the camera by
a fixed fraction of the cell (clear of frustules and spines); (c) `normalize(0)` guard at the held pointer pixel.

## SHADER: gen-celestial-quantum-glass-dragonfly
IDENTITY: a glass dragonfly seen from behind, two iridescent flapping wing pairs, in a blue plasma storm with pollen and
wingtip vortex rings.
KEEP VERBATIM: wing/body SDF (flap, nodus torsion, KIFS carve, pterostigma bulge, flutter), 90° counter-stroke, tail,
mouse vortex warp (strength 2, falloff e^-2r), camera, fog march, Cauchy thin film, core photon emission, hex compound eye,
decoherence static, pterostigma/nodus glow, ocelli, muscle striations, 6% C trail, spring ω = 8.5 and bank = vel.x·0.35,
four param roles.
ADD (2):
  8. Reticulate wing venation — longitudinal veins fanning from the wing root (costa, radius, radial sector, media,
     cubitus, anal) plus a polygonal cross-vein cell mesh, drawn in the wing's own flapping coordinates; cell density from
     `Fractal Density` (HEAD's slider does nothing: the KIFS carve's zero set does not depend on it). Footprint-faded.
  9. Fresnel glass membrane — the cells between veins transmit the plasma storm behind the wing; reflectance follows
     Fresnel–Schlick with F0 = ((n−1)/(n+1))² from `Refraction Index`, so wings turn mirror-like at grazing angles. The
     thin-film term (reflection) stays on top; veins stay opaque.
FORBID: new creature parts, re-orienting the camera, replacing the thin film, new palettes.
A PACKING: ACES display RGBA (rgb unchanged); only rescue state uses the `.a` of 6 texels of row 0 (never read as colour).

§12.1: (1) the "fractal venation" carve → a real vein network is the next-better approximation of dragonfly venation.
(2) a glass wing that Cauchy-disperses must also transmit and Fresnel-reflect. (3) wing-local `p_w` and `fog_col` are
computed then dropped → ideas 8 and 9 consume them. (6) C.a is written and never read → free for the spring rescue.
Formula admission: Fresnel–Schlick (§12.2F, reserved row) for idea 9: this shader is glass; it consumes the existing normal,
view vector, refraction slider and fog. Idea 8 domain-native.

Rescues planned (prove on HEAD): (a) spring/velocity bank dead — extraBuffer[133..138] is zeroed every frame, so
`mouseVel` is always 0 (moving-pointer render identical to a bank=0 copy): move state to C.a of row-0 texels with a
sentinel; (b) wing phase = absolute time × (1 + 0.5·audio) → at t≈600 a 0.01 bass change moves 23% of pixels: make audio a
bounded phase push; (c) pointer mirrored vertically; (d) `Fractal Density` dead (1 vs 8 moves 0.08% of pixels) — given a
visible job by idea 8.
