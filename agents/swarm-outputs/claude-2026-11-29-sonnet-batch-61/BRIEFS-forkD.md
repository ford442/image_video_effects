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
