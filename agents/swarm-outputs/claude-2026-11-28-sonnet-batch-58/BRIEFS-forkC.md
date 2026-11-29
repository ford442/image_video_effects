# BRIEFS — fork C (accretion forge, supernova core). Written before any WGSL edit.

## gen-astral-plasma-accretion-forge

HEAD findings (384x224; `<scratch>/c/s1.png`, sweep table):
- Framing: camera `(0,2,-4)` looks straight along +z, never at the origin, so the disk centre sits at 87.5 % of the frame height at every time (orbit rotates camera and ray together). Half the disk is off screen; meanL 0.036.
- `pow(length(p.xz) - 1.6) * 3.2, 2.0)`: negative base for r < 1.6 (undefined on real GPUs; SwiftShader squares it).
- Core Density moves 3.7 % of pixels (extinction only).

Interrogation: (1) the march approximates a null geodesic by a straight line; the next-better operator is the bent photon path. The file already uses the critical impact parameter 2.598 x 0.2 for its photon ring, so rs = 0.2 is fixed by HEAD. (2) Inside the innermost stable orbit gas cannot circle: it spirals in. HEAD leaves r < 1 empty. (3) `bImp = |ro x rd|` is computed and used only for glows: it is the conserved angular momentum the deflection needs. (6) C unread; none added.

IDENTITY: noisy Keplerian-twisted blackbody torus, red-orange, around a small black horizon with a bright photon ring and polar flares; auto orbit, drag orbit.
KEEP VERBATIM: torus SDF + fbm + two-phase shear + flare smin; 80-step volumetric march; dust lanes; redshift; Rossby knots; Doppler beaming; bloom / flare glow; reconnection knots; photon ring; auto orbit and drag orbit; Core Density / Accretion Spin / Flux Intensity / Core Temp roles; ACES; A = ACES display RGBA.
RESCUE (not ideas): aim the camera basis at the hole; square instead of pow(negative); Core Density also scales emission, factor exactly 1 at 0.5.
ADD:
  1. Schwarzschild ray bending (domain-native): `dv/ds = -1.5 rs h^2 x / r^5` along the march, h from the entry ray, rs = the existing 0.2. The far side of the disk lenses around the hole, the shadow grows to the radius the photon ring already marks, capture replaces the straight-ray sphere test.
  2. Plunging-region inspiral streams (domain-native): between the inner rim and the horizon, gas falls in trailing log-spiral filaments, evaluated where the (bent) ray crosses the midplane, redshifted by the existing `redshift_g`, faster and brighter toward the hole; rate from Accretion Spin, colour from Core Temp.
Admission: no §12.2 rows. Both consume existing quantities (bImp, rs, redshift_g, midplane); no state.
FORBID: springs, click rings, palettes, extra bodies.
A PACKING: ACES display RGBA (unchanged).

## supernova-core

HEAD findings (`<scratch>/c/s1.png`, sweep table):
- Horizontal seam left of centre: `angle * 3.0` fed to non-periodic noise, jumps 6 pi at atan2's branch cut.
- Companion "spring" in `extraBuffer[133..134]`: zeroed by the engine every frame, so only the tile holding invocation (0,0) ever steps it (14 % of the way from origin) and other invocations race. The pointer, rim light, asymmetry and the shadow-cone idea do not follow the cursor.
- Pointer and click y are used unflipped although generative present shows row 0 at the bottom.
- Spectrum rays read `plasmaBuffer[1..8]`, never uploaded: always 0.
- Blast radius grows without bound with `time`: shells leave the frame after some minutes.
- `pow(negative, 2.0)` in reverse-shock and echo rings.

Interrogation: (1) the shells are 2D rings; the next-better model of the same shell is its projection as a thin 3D sphere (chord length through it, limb brightening, front and back faces). (2) A core-collapse leaves a neutron star: a pulsar. (3) `dist / blastRadius` gives the sphere's z = sqrt(R^2 - r^2) for free. (6) C unread; none added.

IDENTITY: central blast with concentric cooling shock rings, iron RT fingers, reverse shock, light echoes, spectrum rays, companion shadow, click Sedov rings; pale blackbody on black.
KEEP VERBATIM: Sedov r ~ t^0.4 with its constants; four shells; RT fbm; reverse shock; light echoes; shadow cone; convection cells; rim light; rays; click rings; cobalt flare; fog; ACES + gamma + dither; premultiplied alpha composition; Expansion / Ray Count / Shockwave Speed / Chromatic Shift roles.
RESCUE (not ideas): periodic angle noise; stateless companion at the true cursor; mouse/click y = 1 - y; rays read the engine FFT bins `extraBuffer[5..132]` (read-only); remnant epoch cycles (first cycle identical to HEAD timing, ejecta fade at the wrap); squares instead of pow.
ADD:
  1. Limb-brightened filament shell (domain-native, Cas A): the blast front seen as a thin 3D shell — O III teal / S II red filament web on front and back hemispheres, slowly turning against each other, brightened by chord length at the limb.
  2. Pulsar lighthouse (domain-native; soft inverse-square §12.2F, row C): neutron star at the core, tilted magnetic axis sweeping two synchrotron-blue cones that flash when one points at the viewer and light the ejecta they cross; spin from Shockwave Speed.
Admission: consumes dist, blastRadius, ejecta terms; no state, no params.
FORBID: new springs, new click effects, palettes, new bodies besides the remnant's own star.
A PACKING: premultiplied ACES display RGBA (unchanged).
