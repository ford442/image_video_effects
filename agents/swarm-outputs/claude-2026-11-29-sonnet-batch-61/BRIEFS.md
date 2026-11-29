# BRIEFS — sonnet/batch-61

Per-fork Idea Cards, written before each fork's WGSL edits. `optical-flow-tracer` is hygiene only (user: "only needs ACES"): no new idea, no Idea Card.

---

# BRIEFS — fork A (sonnet/batch-61): radial-rgb, anamorphic-flare

Written before any WGSL edit.

## radial-rgb

SHADER: radial-rgb
IDENTITY (one sentence): the source photo seen through an uncorrected radial lens — barrel/pincushion, RGB split, smeared off-axis highlights and a heavy vignette.
KEEP VERBATIM: Brown k1/k2/k3 model; R/B k1 split; Cauchy lateral colour; anamorphic Y stretch; tangential astigmatism 3-tap; spectral tint; coma tails; audio pulse/sparkle/mids; depth composite; both vignettes + cat's-eye + edge mask; semantic alpha; held-pointer decentred axis; 4 params and roles.
INTERROGATION:
- tactic 1 (deepen the kernel): the kernel is a per-channel image-point map. It magnifies each wavelength differently but focuses all three on the same plane — a real uncorrected element does not.
- tactic 2 (physics one step further): the glass that splits colour also reflects: a back-element reflection throws a second image of bright sources, point-mirrored through the optical axis.
- tactic 3 (promote an intermediate): `baseColor` (sharp G-position sample) is the sharp reference a defocus delta can be measured against; `center` (the held, decentred axis) is the mirror point of a ghost.
- tactic 6 (history): C is not read; none added.
ADD (2):
  3. Longitudinal (axial) colour fringing — R and B come to focus off the sensor plane: add (small-disc mean − sharp) to R and B only. Field-independent, so it shows at the frame centre where lateral colour vanishes: magenta halo outside bright edges, green just inside. Radius and amount ride Dispersion. Domain-native (not a §12.2 row).
  4. Back-element ghost — §12.2F "Lens-flare ghosts": uv_g = c + (c − uv)·s, highlight-thresholded, coating-tinted, mirrored about the SAME (possibly decentred) axis, so dragging the lens moves the ghost opposite the pointer. Strength rides Dispersion.
FORMULA ADMISSION (idea 4): family = lighting/optical lens; consumes the existing axis and readTexture; deleting it leaves exactly this lens; the ghost alone is not this effect → additive.
FORBID: springs, ripples, new params, any change to the k-coefficients or vignette constants.
A PACKING: ACES display RGBA (unchanged; C not read).
RESCUE candidate: uv = gid/res (no +0.5) bilinear-averages 2x2 texels even at identity.

## anamorphic-flare

SHADER: anamorphic-flare
IDENTITY (one sentence): a cinematic horizontal blue anamorphic flare — streak, oval ghosts, glare, rays and starburst — hung on the pointer over the photo.
KEEP VERBATIM: pointer light position; threshold gate on the pointer luma; streak + blue-line ghost; per-channel extent; 2:1 oval ghosts; power-law glare; ray web; starburst; halo; audio gain; ACES on base+flare; alpha; 4 params and roles.
INTERROGATION:
- tactic 2: a cylinder element does not flare only under the cursor — EVERY bright source in frame drags a horizontal streak. That is the signature of the format.
- tactic 5 (device artifact): cylinder-element striae (fine parallel hairlines in the streak from the ground surface), lens dirt, mumps. Striae are the one that lives inside the existing streak.
- tactic 3: `lightSrc`/`highlightGate` read one pixel; the streak's per-channel extent `ext` and tint can be reused for scene sources.
- tactic 6: C not read; none added.
ADD (2):
  4. Scene-highlight streaks — horizontal gather of the photo's own highlights, same blue tint and red-short/blue-long extent as the pointer streak, length from Flare Width, amount from Intensity, source threshold from the Threshold slider (floor high enough that only real highlights qualify). Domain-native.
  5. Cylinder-element striae — the pointer streak splits into a bright core plus fainter parallel hairlines whose strength drifts slowly along x. Mean energy kept close to HEAD. Domain-native.
FORBID: springs, ripples, new params, IQ palette, extra ghost sets, changing the ray web.
A PACKING: ACES display RGBA (unchanged; C not read).
RESCUE candidate: uv = gid/res (no +0.5) softens the photo passthrough by a half texel.

## Amendment (after the cost gate; card above is as first written)

anamorphic-flare ADD 4 "scene-highlight streaks" was built and DROPPED: a horizontal gather needs 10-20
samples per pixel, 1.7x (10 taps, with visible dashes/grain) to 2.2x (20 taps) HEAD against a 1.3x cap.
Replaced by:
  4. Front-element dirt lit by the flare — static defocused oval motes (tall anamorphic bokeh shape) that
     light only where the veil around the source and the streak line reach them; ALU only.
     §12.1 tactic 5 (device artifact: dirt on the front element); consumes the existing light distance,
     streak length, intensity and threshold gate. Domain-native, no §12.2 row.
Idea 5 (striae) unchanged.

---

# BRIEFS — fork B (sonnet/batch-61): magnetic-chroma, crystalline-shatter

Written before any WGSL edit. HEAD slider sweeps (min→max, % px > 2/255, 384x224): magnetic 46.6 / 63.4 / 65.4 / 5.1;
shatter 99.8 / 92.7 / 45.0 / 53.7. All eight live; no NaN in the sweeps.

## magnetic-chroma

SHADER: magnetic-chroma
IDENTITY: the photo split into R/G/B by a magnet that sits under the pointer (smear along an N/S dipole, compass hue, iron filings).
KEEP VERBATIM: params field_strength / radius / chromatic / falloff and their roles; whole-frame channel offsets; per-channel
  RK2 smear with Lorentz gyration; compass hue; N/S pole pair + slow axis turn; iron filings; neon + bloom; alpha; depth;
  A packing = raw field record (fieldStrength, influence, chromaticSep, alpha), C not read.
ADD:
  6. dipole flux lines — the exact field lines of the same N/S pair, drawn as iso-contours of the point-charge stream function
     ψ = cos α_N − cos α_S, with flux pulses running N → S and an R/B fringe that rides Chromatic.
  7. colour-purity error — a magnet held to a colour screen mis-lands the three beams: channels rotate (and the straddled
     phosphor loses a little light) in bands that follow |B| of the file's own field. Amount rides Chromatic, deflection rides |B|·strength.
FORBID: ferrofluid, springs, click rings, cosine palettes.
A PACKING: unchanged (raw field record).

Interrogation (§12.1)
  1 deepen the kernel: the 4-step RK2 smear approximates the field lines; the stream function gives them exactly.
  2 physics one step further: B deflects moving charge; on a colour screen that reads as purity blotches around the magnet.
  3 promote an intermediate: pole positions and |fHere| (computed for the compass, only its angle was used).
  6 history: C is not read and stays unread.
Formula admission: no §12.2 row claimed; both are domain-native and consume quantities the file already has. Delete either:
  still Magnetic Chroma. Keep either alone: not this effect (no smear) → additive.

## crystalline-shatter

SHADER: crystalline-shatter
IDENTITY: the photo broken into Voronoi crystal shards, each refracting and fringing on its own, with glowing cracks; the pointer shatters harder.
KEEP VERBATIM: params cell_scale / refraction / chromatic_aberration / edge_glow and roles; 5x5 Voronoi; ribs; Cauchy split;
  facet Fresnel + flash; crack lines; light-piping halo; 3x3 hairline branches; iridescent tint; pointer proximity zone;
  bass → cell scale and refraction; alpha rule; A packing = ACES display RGBA.
ADD:
  6. chamfered shard edges — each crack wall gets a narrow ground bevel: it mirrors the shard interior (reflection off the side
     face) and is lit / shadowed by the existing sweeping key light through the wall's own normal.
  7. impact star at the pointer — Hertzian impact fracture inside the existing proximity zone: jittered radial cracks, straight
     chord rings between neighbouring radials, and each web segment shifting the photo by its own offset (Refraction).
FORBID: ripple shockwaves, springs, thin-film rainbow as the look, particle glass dust.
A PACKING: unchanged.

Interrogation (§12.1)
  1 deepen the kernel: Voronoi gives d2−d1 only; keeping the second site gives the wall normal and true wall distance.
  2 physics one step further: broken glass has bevelled side faces that catch light, and an impact point has radial + concentric cracks.
  3 promote an intermediate: the second-nearest site (found, then discarded), `lightL`, `mouseDist`.
  6 history: C is not read and stays unread.
Formula admission: no §12.2 row claimed (domain-native). Both consume the Voronoi, key light and pointer the file already owns.

Rescues planned (depth output only, default colour unchanged):
  - `textureLoad(readDepthTexture, coord)` reads a canvas-sized texture with working-size coords (resources.ts: depthRead is
    [fullW, fullH], writeTexture is [sw, sh]): at render scale < 1 it picks the top-left crop. Sample at uv instead.
  - groove sign: depth is 0 = near, so a crack groove must ADD depth; HEAD subtracts (cracks come out nearer than the facets).

---

# BRIEFS — sonnet/batch-61 fork C (written before WGSL edits)

## SHADER: hyperbolic-dreamweaver-julia

IDENTITY: a 4D quaternion Julia body raymarched in the middle of a Poincaré-disk view of the photo, with horocycle fog toward the rim.

KEEP VERBATIM: 4 params and roles (zoom → set scale, morph_speed → Julia constant motion, color_cycles → hue speed, detail → step-hue divisor); 12-iteration quaternion DE; 48-step march, hit < 0.001, far 10; hyperbolicTranslate drift; hyperboloid-perspective rays; held-mouse orbit / auto rotation; photo albedo on hit; Snell + Cauchy refraction; horocycle fog; disk mask and alpha law; A = ACES display RGBA.

HEAD DEFECTS (rescues):
- R1 framing: per-pixel ray origin (1.5·p) AND diverging directions (p·hypScale) spread the camera ≈4·p at the set's depth, with no aspect correction, so the body is a speck. All four sliders move only 0.1–1.9 % of pixels (sweep, min/max vs default). Fix: scale the lateral camera spread and aspect-correct it. Disk, fog and photo background unchanged.
- R2 audio phase jump: `sin(time * 0.3 * (1 + bass*0.3))` multiplies absolute time by audio, so at t=100 a bass step of 0.05 teleports the drift. Fix: bass scales the drift amplitude. Silent picture identical.
- Cost guard (no look change): bounding-sphere reject / far exit so rays that cannot reach the set stop early.

MECHANISM INTERROGATION:
- tactic 1 (deepen the kernel): the escape iteration only returns a distance; the orbit itself carries structure it never shows.
- tactic 2 (physics/geometry one step further): the "dreamweaver" body has two natural thread directions in q-space (two hyperplanes) → warp and weft.
- tactic 3 (promote an intermediate): the march computes the distance at every step and discards it on a miss; the closest approach is a free halo.
- tactic 6 (history): C is never read; no history idea.

ADD:
5. Warp-and-weft orbit-trap threads (§12.2E Orbit trap): at the hit point, trap the quaternion orbit against the q.x and q.y hyperplanes; two thread families in two phases of the existing step palette, woven over the photo-albedo surface.
6. Closest-approach dream halo (domain-native, §12.1 tactic 3): rays that graze the set keep their minimum DE and glow in the existing palette, fading into the horocycle fog; also raises alpha where it glows.

FORMULA ADMISSION: Orbit trap — family E, consumes the file's own iteration, deleting it leaves the same effect, alone it is not a picture → additive. Halo consumes the march's own distances.

FORBID: geodesic/kaleidoscope overlays that replace the photo disk, springs, ripples, new params.

A PACKING: ACES display RGBA (unchanged; C not read).

## SHADER: volumetric-depth-zoom

IDENTITY: the photo seen as five depth slices zooming about the pointer, a swept focal plane picking which slice reads, with a relief-lit rim, fog and faint clock rings.

KEEP VERBATIM: 4 params (fg_speed → focal sweep + near-slice drift, bg_speed → far drift, parallax_str, fog_density); 5 slices, zoom 1+4·d, ping-pong wrap; DOF weight × density; slice drift; focal sheet; iso-depth contour; rim glint; fog colour; advanced alpha; clock rings + click fronts at their current amplitude; ACES on writeTexture only.

HEAD DEFECTS (rescues):
- R1 relief stripes: normal taps use `gid/res` (texel boundaries) with the nearest sampler, so offsets round differently per row/column → full-frame vertical and horizontal lighting stripes (visible in a diffuse-only render). Fix: integer `textureLoad` neighbours.
- R2 ring strobe: ring phase is `time * (5 + treble*7)` and hue phase `time * (0.8 + mids)`; at t=100 a treble step 0.20 → 0.22 moves 97 % of pixels. Fix: audio offsets the phase instead of multiplying time. Silent picture identical.

MECHANISM INTERROGATION:
- tactic 1: "DOF" only reweights slices; an out-of-focus slice is as sharp and registered as an in-focus one.
- tactic 2: a real fast lens shows colour fringes off the focal plane (longitudinal CA: one side magenta, the other green) and breathes (magnification changes) during a rack focus.
- tactic 3: `|depth − focal|` per slice is computed for the weight and the contour; its sign is thrown away.
- tactic 6: no history read; none added.

ADD (2):
5. Longitudinal chromatic aberration + defocus split (domain-native lens artifact): one extra tap per slice, radially offset by the SIGNED focus gap; R takes the offset tap, B its mirror, G softens. Zero offset on the focal plane.
6. Second lens idea, chosen by look test between: (a) focus breathing with the focal sweep, (b) bokeh highlight weighting of defocused slices. Chosen one recorded in NOTES.

FORMULA ADMISSION: none from §12.2 (both domain-native); both consume the existing focal sweep and slice samples.

FORBID: new overlays, removing or re-tuning the rings (user call), A/B writes, new params.

A PACKING: display RGBA on writeTexture only (A not written, C not read; unchanged).

---

# Fork D briefs — sonnet/batch-61 (written before any WGSL edit)

## SHADER: gen-singularity-forge-blackbody

IDENTITY: a raymarched black hole with a thin blackbody-coloured accretion disk, polar jets and a photon ring.
KEEP VERBATIM: 4 params (Disk Density → torus thickness + temperature span; Jet Intensity; Gravity Warp → radial position warp; Time Dilation → clock); blackbodyColor / diskTemperature; Keplerian Doppler; orbiting thermal hotspots; cooling ballistic jet knots; photon ring at 1.5 Rs; ACES on display; A = ACES display RGBA.

§12.1 interrogation
- t1 (deepen the kernel): the march is a straight ray with a radial position warp; the next-better approximation of the same lens is that rays passing near the hole also image the far side of the disk (secondary image).
- t2 (physics one step further): a black-hole disk image is not just the direct ellipse; light from behind is bent over and under the shadow. Differential (Keplerian) rotation shears disk turbulence into trailing lanes.
- t3 (promote an intermediate): the ray impact parameter (closest approach to the origin) decides capture, ring and arc, and is analytic from ro/rd; `diskTemperature`, hotspot phase and Doppler are already computed for the direct hit.
- t6 (history): C is never read; stays that way.

ADD
- Idea 3: lensed far-side arc — rays that miss the disk directly but pass between the photon ring and ~1.9 pick up the secondary image of the far side of the disk (same temperature law, hotspots and Doppler), arched over the shadow, fainter underneath. Belongs here because it is what a disk around a black hole looks like.
- Idea 4: Keplerian-sheared turbulence lanes — brightness lanes in disk coordinates advected at r^-1.5 (two-phase flow map so they never wind up), on the direct disk and its lensed arc.

FORMULA ADMISSION: no §12.2 row claimed (domain-native). Rayleigh/blackbody row already in the file.

RESCUES (HEAD defects, proof in NOTES)
- Photon ring accumulated per march step through a 3-D shell → a filled white ball over the hole. Re-expressed in impact parameter: a thin ring.
- Jet emission per step (blackbody radiance up to ~28) with a 1/r tail → whole-frame grey fog. Step-weighted, localised beam, launched from the poles.
- Haze inside the shadow greys the hole → shadow term from the same impact parameter.
- Disk squashed-space distance overshoots → broken patchy disk. Conservative disk step; fbm skipped far from the disk to pay for it.
- Audio multiplied absolute time (disk noise / camera) → phase jumps. Audio becomes a bounded offset.
- Click count (`config.y`) multiplied jet glow by 1+sin(n) → jets vanish at 11 clicks.
- Pointer y mirrored in generative mode and pointer frame not following the camera orbit.

FORBID: springs, click shockwaves, IQ palette, new params, a different object.
A PACKING: ACES display RGBA (unchanged).

## SHADER: gen-luminescent-singularity-loom

IDENTITY: glowing folded threads woven around a central sphere that bends the rays passing it, with shuttle beads running along the threads.
KEEP VERBATIM: 4 params (Thread Density, Loom Speed, Glow Intensity, Color Shift); abs-fold thread lattice; gravity-well mouse warp (down only); gravitational ray-bending; shuttle beads; bass pluck; heddle shed; pluck antinode glint; palette; fog; lensing rim; ACES+gamma; A = display RGBA.

§12.1 interrogation
- t1: sphere tracing on a field whose twist depends on length(q) (not 1-Lipschitz); the better march is a relaxed step that can back out of an overshoot, and only converged rays shaded.
- t2 (physics one step further): real thread is spun yarn — plies twist along it. The thing at the centre of the loom is what lights it.
- t3: `threadField` already finds the nearest folded thread and its axis coordinate; the cross-section angle of that same thread is computed and discarded.
- t6: C never read; unchanged.

ADD
- Idea 4: spun-yarn ply — helical two-ply striation (cross-section angle + axis coordinate) on thread surfaces, grooves slightly darker, crowns slightly brighter. Native: it is yarn on a loom.
- Idea 5: singularity key light (§12.2F "Soft inverse-square") — threads facing the centre take a warm light that falls off as 1/(r²+r0²), scaled by Glow Intensity, bass-breathing. Native: the singularity is the light source of the loom.

FORMULA ADMISSION: Soft inverse-square (assigned to fork D); consumes the hit position and normal the file already has.

RESCUES
- Overshooting march: ~19% of pixels ended deep inside geometry and were shaded as hits (salt-and-pepper round the lens and in alpha).
- `mids` multiplied absolute loom time in the shuttle-bead phase → bead jumps.
- Added during work: Thread Density 0 / early frames render one flat colour (camera inside a thread) → clearing.
- Added in review: flat-sided core, far-weave sparkle; forge temperature ramp over the visible radii.

FORBID: springs, click fronts, new palette, new params.
A PACKING: ACES+gamma display RGBA (unchanged).

---

# BRIEFS — fork E (gen-koch-snowflake-storm)

## Finding that changes the starting point
HEAD is not the last upgraded version. `001c634d` (opus/batch-27, PR #1656) fixed a white wash and added 3 ideas;
`9b5cd56e` (google-labs-jules[bot], "Fix rotate and float errors, update prelude_migration", in main via PR #1658)
put the file back to its 2026-09-14 text (pasted header, white wash, 3 ideas gone, JSON description reverted).
Base for this pass = the `001c634d` file (salvage), then fixes and 2 new ideas. The white wash the coordinator saw is
that regression.

## Idea card

SHADER: gen-koch-snowflake-storm (3rd pass)
IDENTITY (one sentence): rocking three-lobed ice flakes with budding offspring and spectral 22° halos tumbling
through a dark storm of falling snow around the pointer.
KEEP VERBATIM: `snowflake_sdf`, offspring lobes, `iceHalo` bands, gust ripples, orbit/flutter motion, storm sky,
3-layer parallax snowfall, rime feathers, thundersnow cloud flash, 4 param roles, single ACES.
RESCUES:
  R0. restore `001c634d` (white wash; HEAD meanL .886 / std .027).
  R1. glow hard cut-outs: `edge` divides the min distance by whichever shape won, so it jumps 3x where a child wins
      over its parent (straight-edged wedges in the glow). Use the min of d/size over shapes (continuous).
  R2. pointer and click ripples are mirrored in y (generative present puts storage row 0 at the screen bottom).
  R3. `pow(negative, 2.0)` in `iceHalo` (indeterminate in WGSL) → square by multiplication.
  R4. thundersnow `sin(time*37)` swings full-frame meanL .38↔.59 at ~5.9 Hz at high bass (photosensitivity) →
      slow shimmer under 3 Hz.
  R5. alpha ignored the snowfall (sky/snow alpha .02) → snow coverage added.
ADD (2 native ideas):
  6. Koch generator frost etch — the real Koch snowflake curve (segment IFS folded onto one third) engraved inside
     each parent body, vertices on the offspring lobes; Recursion Depth adds generations continuously. The file is
     named for a curve it never draws (the outline is a sum of sinusoids).
  7. Parhelia (sun dogs) on the existing 22° halo — flat-falling hex plates focus the halo light into two bright
     spots level with each flake, red toward the flake, with white-blue tails along the parhelic circle; they bob
     with the flake's flutter. Chromatic Dispersion + treble, same as the halo.
FORBID: springs, new palette beyond ice blues + the halo's own spectrum, a second particle system.
A PACKING: ACES display RGBA (unchanged); C not read.

## §12.1 interrogation
- 1 deepen the kernel: the "Koch" kernel is a radial sine series, an approximation of the curve; the next-better
  approximation of the same object is the actual IFS curve (idea 6), layered inside so the silhouette stays.
- 2 physics one step further: a 22° halo from hexagonal ice has a first-order companion when plates fall flat:
  parhelia at the same height as the light, with the parhelic tail (idea 7).
- 3 promote an intermediate: `spin` (flutter) is only used to rotate; it now also tilts the parhelion axis.
  `recursionF`'s fraction is thrown away by `i32()`; the etch uses it.
- 6 history: C is not read; nothing here needs state (falling and orbit are analytic).

## Formula admission
No §12.2 row claimed (E owns Golden-angle / Wallis / Boussinesq; none fits). Both ideas are domain-native
(Koch IFS; atmospheric ice optics) and consume quantities the file already has (flake local frame, size,
Recursion Depth, halo radius/width, flutter spin).
