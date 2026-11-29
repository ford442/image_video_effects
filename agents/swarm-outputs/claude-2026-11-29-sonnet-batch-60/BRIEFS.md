# sonnet/batch-60 — BRIEFS (forks A–E concatenated)

---

# BRIEFS — fork A (sonnet/batch-60). Written before any WGSL edit.

## HEAD check (SwiftShader, measured)
Pulsar
- R1 **node bioluminescence is dead**: `mat == 2` (`node_dist < d + 0.1`) is true on 0.00 % of pixels at t = 4 / 9 / 17 (smin with the
  tubes always lowers d by > 0.1 inside the junction). So node emission and the spore bloom never run (`min_dist_to_spore` stays 1000
  on 100 % of pixels) and Spore Glow only drives the beads.
- R2 rays that exhaust the 100 steps (5.4–5.8 % of pixels) keep `steps = 0`, so they are lit with AO = 1.
- Sliders alive: p1 100, p2 41.1, p3 88.0, p4 100 % px. No NaN.
- Open, not touched: hard seam planes / cut tubes from rotating the repeated cell coordinates (Twist = identity; removing it changes
  the whole look); `-u_vec * uv.y` shows the lattice upside down in Generative mode and the held-pointer pitch with it (user call,
  same class as magmatic / abyssal).
Forge
- R3 **weld seams cover the whole body**: seam = min over six fold levels of (plane+edge)/scale has median 0.027 world units, so
  `exp(-18·seam)` is > 0.5 on 77–84 % of hit pixels; the weld term paints the mass cream and buries twin tint / glints / flash.
- R4 pointer well mirrored vertically in the app (influence 0 vs 1: pointer y 0.15 changes displayed rows around 0.63, y 0.85 around 0.34).
- R5 Chromatic Aberration > ~2.2 extrapolates the tint mix below zero (4 % px negative into ACES at p2 = 5, t = 9 → bright).
- Sliders alive: p1 64, p2 30.6, p3 29.3, p4 30 % px.

---

## SHADER: gen-cyber-organic-void-mycelium-pulsar
IDENTITY: a drift through an endless twisted lattice of obsidian hyphae and junction nodes in a violet-blue void, with green spore light.
KEEP VERBATIM: cell repetition, twist, three tubes + node + anastomosis + root fans + sine displacement, sporePulse beads, electroplaque
rings, obsidian + Fresnel sheen, Rayleigh fog, camera path, march, 4 slider roles, ACES, A = ACES display RGBA (C unread).
§12.1: T1 the node is only an SDF sphere with a colour that never shows; T2 a pulsar is a spinning body whose tilted dipole sweeps two
beams — and a fungal network carries electrical spikes from cell to cell; T3 the march already knows each sample's cell, the hit already
knows its distance to the node; T6 C unread, stays unread.
ADD (2):
  5. **Pulsar dipole beams** — every junction node spins a tilted two-sided beam (lighthouse sweep). Seen as shafts in the void
     (closest approach ray ↔ beam segment, kept inside its own cell, hidden behind the hit) and as a bright band where it crosses hyphae.
     Native: it is the "Pulsar" in the name. Bass brightens; Spore Glow scales it.
  6. **Action-potential wavefront** — a plane wave of electrical spikes crosses the lattice cell by cell; the node, its beads and its
     beams fire as the front arrives and recover afterwards. Native: fungal spiking / the existing bead pulses, now ordered across cells.
FORMULA ADMISSION: no §12.2 row claimed. Deletion test: remove both → HEAD lattice; keep only them → light with nothing to sit on.
FORBID: new geometry, springs, click ripples, palette swap.
A PACKING: unchanged.

---

## SHADER: gen-radiant-quantum-crystalline-forge
IDENTITY: a breathing mass of hundreds of small folded crystal beads hanging in a dark violet void, struck periodically by a heat front.
KEEP VERBATIM: fold loop, twist offsets, march, camera dolly, fog + seam fog, twin parity/tint/flash, cleavage glints, strike front,
4 slider roles, ACES, alpha, depth, A = ACES display RGBA (C unread).
§12.1: T1 shading treats the cluster as isolated spheres and ignores the pits between them; T2 a hammer blow on hot work throws spall;
cavities in hot metal radiate like a blackbody while exposed points cool first; T3 `calcNormal` already takes six taps (their sum is the
Laplacian) and `strikeSetup` already has the strike point, phase and fade; T6 C unread, stays unread.
ADD (2):
  7. **Hammer spall** — each blow throws a golden-angle fan of sparks from the strike point; in zero gravity they fly straight, streak
     along their velocity, cool down the blackbody ramp and are hidden behind the mass. §12.2E **golden-angle layout** (row A).
  8. **Cavity incandescence / quenched arrises** — curvature of the SDF at the hit: concave pits between crystals keep forge heat
     (blackbody, hotter after the strike), convex tips cool and catch a hard rim. §12.2E **SDF curvature** (row A), from the taps
     `calcNormal` already takes.
FORBID: new primitives in the SDF, thin-film, palette swap, ripple overlay.
A PACKING: unchanged.

---

# BRIEFS — fork B (gen-magnetic-storm, tornado-vortex). Written before any WGSL edit.

## HEAD check (SwiftShader, scratch `<scratch>/b/`)
**Storm** (s_head.png, s_head_seam.png, 768x448):
- Pointer + clicks mirrored vertically in the app (generative present flips; HEAD maps mouse.y / ripple.y straight).
- atan2 seam: `fold` (fbm of theta*2) and `rays` (vnoise of theta*38) jump at theta = ±π: a hard horizontal line
  through the oval on the left of the pole.
- Treble "sparkle" is `hash12(uv + …)` on 0..1 uv: not sparkle, a fine diagonal hatch over every field line.
- Moiré near nulls at 384x224 is far weaker at 768x448: resolution behaviour of the HEAD band method, left alone.
**Tornado** (t_head_sweep.png): no tornado at any setting — a thin ring, sub-pixel dots and a white blob.
- R1 Rankine `select` arguments swapped: solid-body OUTSIDE the core (grows without bound), 1/r INSIDE (singular).
  That is the white blob under any off-centre pointer and the dot at default.
- R2 funnel wall measured as radial distance from screen centre while its width is a function of height → a closed
  ring. Ground dust (`smoothstep(0,-.25,uv.y)`, uv.y ∈ 0..1) can never be non-zero; `(uv.y+0.5)` likewise shows the
  author meant a side view: narrow at the ground, wide at cloud base, updraft up.
- R3 debris positions use the PIXEL's vTheta / lift / inflow, so each particle moves per pixel (smear / sparks).
- R4 `plasmaBuffer[1..2]` "FFT bins" are never written: dead audio path.
- R5 alpha ≈ 0.003 mean (layer is invisible when composited); Intensity 0 → `smoothstep(0,0,…)`, blank frame.
- R6 pointer + click y mirrored. R7 spiral / satellite phases are `time * vTheta(r)`: winding grows with t → noise.

## SHADER: gen-magnetic-storm
IDENTITY: a full-frame sheet of striped magnetic field lines swirling round a glowing pole with its auroral oval.
KEEP VERBATIM: curl-noise + dipole field, band_coord line drawing, ideas "Alfvén kinks; auroral oval; whistler
chorus; plasmapause step; reconnection flares; radiation-belt drift", click shock fronts, colours, vignette,
four param roles, alpha formula, depth, A = ACES display RGBA (C unread).
MECHANISM INTERROGATION
- t1: the "magnetosphere" is a dipole in noise with no outer boundary: field lines run to the frame edge forever.
- t2: a solar wind compresses a dipole into a magnetopause (Chapman–Ferraro / Shue shape) with a hot magnetosheath and
  bow shock ahead and Kelvin–Helmholtz waves on the flanks; a storm drives substorms — the oval breaks up and a
  surge travels westward from midnight while expanding poleward (Akasofu).
- t3: `pole_dist`, `rel` (angle to the pole) and the oval's `radial` / `aurora_gain` are already computed.
- t6: C unread; stays unread.
ADD
  7. Magnetopause + sheath: Shue boundary r0·(2/(1+cosθ))^0.58 facing screen-left, stand-off set by Storm Power and
     bass; KH billows growing downflank; field lines dim outside; turbulent sheath streaming antisunward; faint bow shock.
  8. Substorm breakup surge on the EXISTING oval: periodic (rate from Flow Speed) onset on the night side, bright
     head travelling round the oval, poleward bulge, curled folds, violet N2 fringe.
FORMULA ADMISSION: no §12.2 row; domain-native. Deletion test: remove both → HEAD storm; keep only them → an arc and
a bright patch with no field lines, not this effect.
RESCUE: pointer/click y; periodic theta noise (seam); sparkle becomes a per-pixel twinkle.
FORBID: springs, extra ripple overlays, new palette for the lines, starfields.
A PACKING: unchanged ACES display RGBA.

## SHADER: tornado-vortex
IDENTITY: a Rankine-vortex tornado — condensation funnel with a clear eye and breakdown swell, debris, lightning,
mouse probe, click satellite vortices.
KEEP VERBATIM: Rankine circulation/inflow/updraft constants, funnel width profile, ideas "clear eye; breakdown bulb",
debris golden-angle layout and count, OkLab funnel mix, SSS, satellite vortices, lightning + blackbody, fog, probe,
tone-map stack, four param roles, A = ACES display RGBA.
MECHANISM INTERROGATION
- t1: the funnel is one distance-to-wall band; a real condensation funnel is a thin rotating shell.
- t2: a high-swirl vortex breaks into several suction vortices orbiting inside the core near the ground.
- t3: `coreRadius`, `bulb`, funnel width and `vTheta` are computed and barely visible.
- t6: C unread; stays unread.
RESCUE: R1–R7 above (side view: radius = horizontal distance from the axis, height = row). Loud default change.
ADD
  3. Hollow-shell optics: limb-brightened optical depth through the wall, near-wall and far-wall spiral bands
     sliding in opposite screen directions (rotation sense becomes readable).
  4. Suction vortices: three thin helical sub-vortex ropes orbiting inside the core, bright in front, dim behind,
     confined to the lower half, strength from Intensity (swirl), mids brighten.
FORMULA ADMISSION: no §12.2 row; domain-native. Deletion test: remove both → the rescued HEAD funnel outline; keep
only them → no debris/eye/probe/lightning identity.
FORBID: springs, new weather (rain, cloud raymarch), palette swap.
A PACKING: unchanged ACES display RGBA.

---

# BRIEFS — fork C (crystal-mosaic, tesseract-fold). Written before any WGSL edit.

HEAD copies / probes: `<scratch>/headsrc/`, `<scratch>/c/`. Renders use `agents/mr_forkc.mjs` (copy of mr_wide with
the synthetic depth inverted to the app's 0 = near).

## HEAD check (measured before editing; 384x224, t=4)
- crystal-mosaic sliders min→max, % px > 2/255: 96.8 / 38.6 / 33.9 / 35.3. All alive. No NaN, no seam found in the sweep.
  No rescue. Seen, left alone: tile rotation is done in uv space, so on wide frames it skews slightly (HEAD look).
- tesseract-fold sliders: 100 / 99.9 / 100 / 98.7. All alive.
- **tesseract R1 (proved):** noise octave count steps with distance from the pointer (`lod = i32(5 − 2·d0/scale)`),
  each step shifts the drift's DC → hard stair-stepped seams (Projection Scale 0, or pointer in a corner).
  HEAD vs lod-pinned: 0.0 % px at defaults, 32 % px > 8/255 at (0.5,0,0.2,0.8), pointer (0.2,0.6).
- **tesseract R2 (proved):** the early-exit (Edge Glow < .02 && Face Opacity < .02) writes the raw photo beyond
  d0 > 2.6·scale: a hard circle with alpha jumping ~0 → 1 (`th_exit.png`, params .5,0,0,0, pointer .05,.1).
- Not defects after test: kaleido with non-integer segment count (nearest-integer fold is even, continuous);
  jagged colour borders in the rosette (folded image content; unchanged by making the palette periodic).

---

## SHADER: crystal-mosaic
IDENTITY: the photo cut into a grid of hand-set glass tesserae with lead came, facet creases, chamfered edges and a
cursor lamp.
KEEP VERBATIM: grid + u=v crease; lead came; chamfer refraction/dispersion; chamfer-face lamp; per-tile rotation and
tint jitter; caustics/Fresnel/rim/SSS/sparkle/depth shift; ACES; alpha; four param roles; A = ACES display RGBA.
MECHANISM INTERROGATION
- t1 (deepen the kernel): the tile is a flat square on a flat bed. A real tessera is (a) nipped to shape and
  (b) pressed into mortar at its own slope.
- t2 (physics one step further): unevenly bedded glass reflects a lamp tile by tile — whole pieces flash as the light
  moves (the Byzantine setting trick, used with gold-leaf smalti).
- t3 (promote an intermediate): `tileCell` hash, `triCenter` and the cursor lamp vector exist; the whole face never
  uses them (only the chamfers see the lamp).
- t6 (history): C unread; stays unread.
ADD (2):
  6. **Tilted setting bed + gold-leaf smalti** — each tessera gets a fixed out-of-plane tilt; the existing cursor lamp
     shades the whole face by that tilt and flashes the pieces whose tilt meets the half-vector. A hashed share of
     pieces is gold-leaf glass (warm tint, warm flash). Strength rides Mouse Influence / lamp reach; treble lifts flash.
  7. **Andamento: contour-nipped tesserae** — the luminance gradient across each tile (4 taps at the tile centre) turns
     that tessera's cut outline (up to ~20°) to run along the contour; the nipped-off corners show dark mortar.
     Flat areas keep the square HEAD cut exactly.
FORMULA ADMISSION: no §12.2 row claimed (both domain-native mosaic craft). Consumes image taps, tile hash and the
existing lamp; no state, no param. Deletion test: remove both → HEAD mosaic; keep only them → not recognisable.
FORBID: springs, click fronts, new palette, Voronoi re-cut, colour flattening that erases the photo.
A PACKING: ACES display RGBA (unchanged, C unread).

## SHADER: tesseract-fold
IDENTITY: the photo folded into a rotating, iridescent stained-glass kaleidoscope with lead cames, breathing in 4-D.
KEEP VERBATIM: XW/YW rotation + divide; organic drift; kaleido; 3-step abs fold; crease-trap came + bevel;
fold-count thickness; grid lead, inner wave, diffraction, neon glow; click shells; held shear; vignette; four param
roles; A = display RGBA (post-ACES, gamma), no history.
MECHANISM INTERROGATION
- t1: the 4-D lift shows one sheet. A tesseract's tell is the second cell seen inside/behind the first.
- t2: leaded glass: where two cames cross there is a soldered joint.
- t3: `wB` and `pTilt` give the far cell's projection for free (divide with the opposite sign); the fold loop passes
  through the crease intersections but only records distance to a single crease.
- t6: C unread; stays unread.
ADD (2):
  4. **Far cell through the glass** — the same point projected with the opposite w (and the smaller inner-cell scale)
     runs through the same kaleidoscope and the same three folds; its creases appear as a thin, dimmer lattice behind
     the near panes, attenuated by the near fold-count thickness and hidden behind near cames.
  5. **Soldered came joints** — second trap in the existing loop (distance to the crease intersection) draws a domed
     metal bead with a small highlight where cames cross; size rides Edge Glow Width, treble lifts the glint.
FORMULA ADMISSION: no new §12.2 row (the orbit-trap row is already in this file from HEAD; joints extend that trap).
Deletion test passes both ways.
RESCUE: R1 continuous octave fade (fractional LOD, faded octave replaced by its mean) — identical where d0/scale ≤ 1,
i.e. the default view. R2 remove the early-exit.
FORBID: new springs/ripples, a separate wireframe hypercube overlay, scanlines.
A PACKING: unchanged.

---

# BRIEFS — fork D (crystal-illuminator, crystal-refraction). Written before any WGSL edit.

## HEAD check (384x224, SwiftShader)
- illuminator sliders 0->1, % px: size 97.9, ior 99.6, light 93.0, purity 82.5. All live. NaN 0 (incl. t=300, held, extremes).
- refraction sliders 0->1: facets 13.0, dispersion 20.2, strength 18.3, **thickness 0.0 % rgb** (alpha only, 22.8 %).
  The present blit returns alpha 1.0 on an opaque canvas, so Crystal Thickness does nothing on screen -> rescue.

---

## SHADER: crystal-illuminator
IDENTITY: the photo seen through a field of cut-glass Voronoi facets lit by the cursor lamp.
KEEP VERBATIM: Voronoi sites + drift, 3x3 search, facet normal / roughness mix, arris bevel, Snell refraction + slab,
TIR with critical angle set by ior, bounce sample + pavilion glint, lamp diffuse/spec/attenuation, Beer-Lambert alpha,
per-facet click front, four param roles, ACES, A = display RGBA (C unread).
MECHANISM INTERROGATION
- t1 (deepen the kernel): refraction uses one ior for all wavelengths; the next-better version is n(lambda).
- t2 (physics one step further): a gem's TIR happens on a *pavilion* of several flat facets meeting at a culet, and
  you see their junctions through the crown, shifted by the refraction of the face you look through. Dispersion at the
  critical angle is what throws "fire".
- t3 (promote an intermediate): `in_ray` (the refracted ray) is computed and only used for the image offset - it also
  says where on the pavilion this pixel looks. `ior` / `cos_crit` are scalar; per channel they give coloured thresholds.
- t6 (history): C unread; stays unread.
ADD (2):
  5. Pavilion star seen through the crown - under every facet cell sit 5-7 flat pavilion mains meeting at a culet; the
     refracted ray picks the main it lands on, so TIR / bright-dark is decided per pavilion triangle (not per whole cell)
     and the junction lines parallax against the crown seams. Native: this is what looking into a cut stone shows.
  6. Cauchy dispersion (§12.2F) - n(lambda) = A + B/lambda^2 at 650/550/450 nm, spread widening from quartz to diamond:
     R/G/B image rays separate, and each channel has its own critical angle, so pavilion triangles near threshold flash
     one spectral colour.
FORMULA ADMISSION: Cauchy - family F, consumes the existing ior / in_ray / cos_crit; no state or param; deletion test
passes both ways. Pavilion star - domain-native, consumes in_ray and the existing cell id.
FORBID: rainbow rings, thin-film restyle, springs, new params, aspect re-gridding of the Voronoi (changes every cell).
A PACKING: unchanged - ACES display RGBA.

---

## SHADER: crystal-refraction
IDENTITY: one round cut stone under the cursor, a lens of angular facets around a flat table over the photo.
KEEP VERBATIM: wedge facets from Facet Count, radial displacement and strength falloff, linear R/G/B dispersion,
table window, facet-centre highlight, fire flashes + spill, click strike, frosted girdle, alpha function, ACES x0.8,
four param roles, A = display RGBA.
MECHANISM INTERROGATION
- t1: the crown is approximated by one ring of wedges; a brilliant crown is star + kite + upper-girdle facets.
- t2: a well-cut stone seen face-up shows dark "arrows" (the pavilion mains obstructed by the viewer's head).
- t3: `calculateAdvancedAlpha` computes a spectral Beer-Lambert absorption and averages it into alpha only.
- t6: C unread; stays unread.
RESCUE: Crystal Thickness is invisible in the app (alpha only). Apply the file's own absorption coefficients to the
transmitted image over `pathLength * (thickness - min)`: zero at slider 0, body colour grows with thickness.
Default picture changes slightly (state %).
ADD (2):
  6. Brilliant crown cut - each wedge becomes a kite (bezel) facet with star facets inboard at the wedge joins and a
     pair of upper-girdle half facets outboard; each has its own slope (displacement) and shade, meet edges glint.
  7. Pavilion arrows - one dark arrow per main facet, shaft under the table, head under the kite, dimmed by the click
     strike (a lit pavilion fills the arrow in).
FORMULA ADMISSION: no §12.2 row claimed (both domain-native). Delete both -> HEAD stone; keep only them -> no lens, not
this effect -> additive.
FORBID: clock-ring overlays, second stone, springs, new params.
A PACKING: unchanged - ACES display RGBA.

---

# BRIEFS — fork E (spec-quaternion-julia, temporal-frequency-decomposition). Written before any WGSL edit.

## SHADER: spec-quaternion-julia
IDENTITY: a small raymarched 4D quaternion Julia body that morphs as the 3-D slice drifts, coloured by orbit trap with a rainbow trap halo around it.
KEEP VERBATIM: `quaternionMul` order; DE (escape 256, 0.5 r ln r / dr); slice drift `w0` (Idea 1); DE cone soft shadow (Idea 2); IQ palette keyed on `trapMin`; trap glow; spec / fresnel / step AO; halo; camera framing and the four slider roles (Detail = iteration count + iteration-colour divisor); A = raw HDR colour (no reader); ACES + dither on writeTexture; depth passthrough.

HEAD CHECK (proved on HEAD, 384x224, t=4):
- R1 march overshoot. The DE over-estimates far from the set, so the FIRST step from the camera lands inside it: at default zoom 0.4, 457 of 948 hit pixels are accepted at NEGATIVE distance (508 at step <= 1); at zoom 0.7, 246 of 336; at zoom 1.0, 0 hit pixels (the fractal vanishes). The smooth cyan "lobes" are this artefact. Fix: while outside the bounding sphere (|q| <= 1.65 covers every c the shader can build), a step may not exceed the distance to that sphere (+0.02).
- R2 integer step-count hue. `steps / detailHue` jumps ~0.11 hue per march step, so every correctly marched pixel (see zoom 0, where HEAD does not overshoot) is rainbow salt-and-pepper. Fix: same "iteration colouring / detailHue" role, but from the continuous (smooth) escape count of a point just off the surface.
- R3 held drag: ro is yawed only, rd is yawed and pitched, so a vertical drag aims off the body (centroid y = 22 or 202 of 224 at pointer top / bottom; centre 112). Fix: pitch ro too.
- R4 background alpha = orbitTrap/10 rises AWAY from the body (corners opaque-ish, the lit halo transparent). Fix: alpha = brightness coverage of the background pixel.

MECHANISM INTERROGATION
- t1 (deepen the kernel): the DE iteration is an escape-time map; HEAD only reads its distance and trap, never its escape potential.
- t2 (physics one step further): the escape potential (Green's function) has level sets surrounding every Julia set; the surface itself occludes ambient light in its folds.
- t3 (promote an intermediate): `ro`/`rd` give each background ray's closest point to the origin for free; the hit normal `n` is already there for AO probes.
- t6 (history): C unread, stays unread.

ADD (2):
  3. Equipotential shells (§12.2E "smooth iteration count"): background pixels evaluate the smooth escape count at the ray's perigee and draw thin shells at each integer level inside the existing halo, tinted by the existing palette. The classic Julia exterior picture, bent by the real 4-D slice, so the shells pinch and swell with the body. Colour Cycles tints them; Detail sets how deep the count runs.
  4. Five-tap DE ambient occlusion (§12.2E "step-count AO"): five probes along the hit normal darken the creases between lobes; multiplies the existing diffuse/ambient terms. Hit pixels only.
FORMULA ADMISSION: both E rows (mine), consume the file's own DE / iteration / normal, no new state or params. Deletion test both ways passes.
FORBID: new fractal, cut-away, palette swap, ripple/spring overlays, reframing the zoom slider.
A PACKING: raw HDR colour in A (unchanged, no reader).

## SHADER: temporal-frequency-decomposition
IDENTITY: the video, with a coloured glow on whatever flickers or oscillates at the chosen temporal frequency.
KEEP VERBATIM: Hann window; DC-detrended 8-sample DFT over the output ring (layer count from textureNumLayers, age 0 = live); phase -> hue; lens (spring code, ×1.8, dead-zone sharpen); click pings; 8 FFT voices; ACES on the glow only; four slider roles; A = display RGBA = writeTexture; alpha formula.

HEAD CHECK: no new provable defect I will fix. Open (engine-structural): the ring holds OUTPUTS, so at Base Blend 0 ("glow only") the analysis sees only its own glow and the frame is black (meanL 0.001, std 0). Needs an input ring from the engine.

MECHANISM INTERROGATION
- t1: one DFT bin says how much energy sits at f, not how much of the pixel's temporal energy is THAT frequency; Parseval gives it from one extra accumulator.
- t2: a lock-in / video-magnification rig adds the band-passed signal back to the picture so the rhythm can be seen in the footage itself.
- t3: `realAcc` after detrending IS the cosine amplitude of the band at age 0 (x_hat(0) = 2·re/ΣW); `meanC` and ΣW are computed and used once.
- t6: history is read as colour; no packing change. Anything added to the base feeds back through the output ring, so the gain must be provably < 1.

ADD (2):
  4. Spectral-purity gate (Parseval tonality): purity = 2|X|² / windowed variance (luma). A clean tone at f keeps the full saturated phase hue; broadband change (a moving edge, noise) fades to a paler, dimmer glow. Never amplifies (gain <= 1), so the HEAD loop gain does not rise.
  5. Eulerian band-pass magnification: the instantaneous band signal 2·re/ΣW (signed, per channel) is added back to the base photo, weighted by purity and Base Blend, a little stronger inside the lens. Tuned flicker visibly breathes harder in its own colour; still pixels get exactly 0. Gain capped at 0.5 so sum |h_k|·gain < 1 over the whole frequency slider.
FORMULA ADMISSION: no §12.2 row claimed (domain-native), no new state / param / binding.
FORBID: new overlays, springs, palette swap, a second history store, writing B.
A PACKING: display RGBA, A = writeTexture (unchanged).

REVISION (review round): idea 5 (band-pass magnification) is DROPPED. It added a signed term to the photo, which the output ring
re-analyses; near the period-4 frequency it left a pixel lit behind a mover and a longer dashed trail.
  5'. Per-channel spectrum tint — `magnitude` is computed per R, G, B and HEAD only averages it (t3, promote an intermediate).
      A clean tone takes the colour of the channels that actually oscillate; every factor <= 1, so no energy is added to the ring.
RESCUE: glow drive (brightness x audio voice) capped at 3.0, falling to 1.8 near Nyquist, so the output-ring loop dies out after motion stops.
