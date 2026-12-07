# BRIEFS — coordinator (perspective-tilt, gen-harmonic-ferrofluid-kinetics)

Written BEFORE any WGSL edit. HEAD = origin/main acb0cb29. Renders in `/dev/shm/r68/<id>/` (head_*.png).

---------------------------------------------------------------------------------------------------

## perspective-tilt

HEAD render (384 px, SRC=img, defaults 0.5/0.5/0.5/1):
- rest (pointer centred): flat photo fills the frame, meanL .448 stdL .179 meanA .967.
- tilt (0.85,0.25): clean perspective card with mount board, bow, bevel.
- **pointer parked off-canvas (-1,-1)**: the card collapses to an edge-on sliver (meanL .040, meanA .091). The app parks the
  pointer at (-1,-1) on mouse-leave (opus/batch-39), so `mouseOffset` = (-3,-3) and yaw is 3 rad. REAL DEFECT (§3b-4).
- **tilt sensitivity 1.0, pointer at x = .97**: yaw ~1.94 rad (111 deg). `denom < 0` there: we are looking at the BACK of the
  plane and HEAD still draws the photo, mirrored (the light disc moved from top-right to top-left). A real card is opaque.
- SRC=tex gratings under tilt: moire / aliasing on the receding side (one bilinear tap per pixel, minification up to ~3x).
- `uv = gid / res` has no +0.5 (§3b-8).

IDENTITY: a photo on a mount-board card, tilted in perspective by the pointer.
KEEP VERBATIM: ray / plane intersection and the yaw / pitch maths; Tilt Sensitivity / Distance / Pitch Enable / Plane Scale roles
(zoom_params x y z w); vanishing falloff; grazing Scheimpflug smear; cos^4 field falloff; card-edge bevel; mount board;
cylinder bow; ACES display RGBA written to writeTexture AND dataTextureA (C is never read); depth blend.

Mechanism interrogation (§12.1):
- Tactic 1 (deepen the kernel): the lookup is a projective texture fetch; its next-better form is a footprint-aware filter.
  HEAD takes ONE bilinear tap per pixel at any tilt; the screen-pixel footprint on the card is a long thin ellipse.
- Tactic 2 (physics one step further): a print has a glossy coat; tilting a print in front of a light is how you "catch the glare".
- Tactic 3 (promote an intermediate): `planeNormal`, `rayDir`, `denom` exist already; the glare needs only the half-vector with them,
  and the bow's slope is a free normal tilt.
- Tactic 6: C is unused; no history idea fits (a tilting card has no memory).

ADD (2):
  1. Glossy-coat glare — a Blinn lobe from a fixed softbox (upper left, in front) against the card's normal (bowed: the bow's
     slope tilts the normal, so the glare is a band that follows the curl). It sits on the print only (the mount board is matte)
     and veils contrast the way a real coat does. At rest the lobe peak is off-frame, tilting the card sweeps it across.
  2. Perspective-correct footprint filter — the two neighbouring pixel rays are intersected with the plane (2 extra
     intersections), the longer texel-space vector is the footprint's major axis, and 4 taps are spread along
     (footprint - 1 texel) of it. At 1:1 (rest, Plane Scale <= 1) the span is 0 and the picture is bit-identical to HEAD.
RESCUES (not counted):
  R1. Off-canvas pointer (outside 0..1) = no pointer: the card stays flat instead of collapsing to a sliver.
      Loud: leaving the canvas now snaps flat (no state to ease it); HEAD snapped to a sliver.
  R2. Back of the card: `denom < 0` draws the board's back (matte, board colour), not the photo mirrored through the card.
      Only reachable at Tilt Sensitivity > ~0.79 with the pointer near an edge; the default picture does not move.
  R3. Texel-centre uv ((gid + 0.5) / res): half-pixel shift, mean change ~0.
AUDIO (floor, native to a card hanging in front of a light; silence = HEAD + ideas):
  bass  -> the card sways on its hanger: yaw / pitch get +-0.06 rad * bass * sin(time * 5.3 / 4.1) (fixed carrier, audio is amplitude only,
           pitch respects Pitch Enable);
  mids  -> the softbox swings: light azimuth gets +0.6 rad * mids as a bounded OFFSET (no phase jump);
  treble-> the coat roughens: the glare lobe broadens and breaks into paper-tooth sparkle (hash at texel scale, amplitude = treble).
FORBID: springs / ripples / IQ palette / holographic anything; a drop shadow on the transparent void; parallax from the depth map
  (that would make the card not flat).
A PACKING: ACES display RGBA (unchanged); the glare is added before ACES; C unread.
Idea-usage: no §12 row claimed (domain-native; footprint filter = tactic 1). Neither SATURATED.

---------------------------------------------------------------------------------------------------

## gen-harmonic-ferrofluid-kinetics

HEAD render (384 px, flipped vertically per generative present; defaults 0.5/1.0/0.5/0.2; frameMs ~4 s on SwiftShader):
- meanL .069 stdL .030 meanA .382, nan 0. T0=600 identical statistics (the yellow glints are the iridescence phase).
- the sheet fills only the BOTTOM ~35 % of the frame: the fog `1 - exp(-0.02 d^2)` is total beyond ~10 units and the camera
  looks straight ahead from y = 3. 60 % of the frame is the flat background colour. OPEN CALL, not changed.
- **pointer**: held at the screen top-left (0.2,0.2) the bump appears at about (0.30,0.61) (the horizon); held at the centre it is at
  ~66 % down. HEAD maps the pointer as if the camera looked straight down: `mouse_pos = ((mx-.5)*10, 0, (my-.5)*10)`.
  The bump is never under the cursor. REAL DEFECT (§3b-4).
- 100 march steps, rays that run out are drawn as background (no speckle from exhaustion); normal eps = SURF_DIST = 0.001 gives
  a mottled orange tip-transmission on the domes (existing look, left alone).

IDENTITY: a dark ferrofluid sheet of pinched Voronoi spikes riding a slow travelling wave, lit by a single light, with a held-pointer mound.
KEEP VERBATIM: map() (travelling warp `freq = .35 + .15 * flow`, inverted Voronoi spikes + `pow(.., 1.75)` pinch, labyrinth troughs,
held mound `exp(-d*2)*1.5`), Spike Density / Flow Speed / Glossiness / Subsurface Intensity roles; Rosensweig tip pinch, crest glint,
three-tap crevice AO, labyrinth troughs, tip transmission; fog; ACES display RGBA in A; depth = d0 / MAX_DIST.

Mechanism interrogation (§12.1):
- Tactic 5 (artifact of the real thing): a technician photographing ferrofluid names three: the black-mirror reflection of the studio
  lights, spikes leaning into a magnet and growing with the field, and Faraday patterns when the pool is vibrated.
  HEAD has none of the three (its highlight is one Blinn spot, the magnet is a gaussian mound).
- Tactic 2: the mound is the pointer's magnet; the first-order side effect of a magnet is that spikes near it get TALLER and tilt toward it.
- Tactic 3: `n`, `view_dir`, `fresnel` are computed and only used for a Blinn spot and the orange term; the reflected ray is free.

ADD (2):
  1. Studio-strip reflection — the surface is a black mirror: reflect the view ray in the normal and look up a small procedural studio
     (dim horizon gradient + one horizontal softbox strip at the existing light direction), weighted by a (1 - n.v)^4 reflectance and
     the crevice AO. The strip runs along the near flanks of the domes the way it does on photographs of ferrofluid.
  2. Magnet lean and growth — under the HELD pointer the spike field is sheared toward the magnet in proportion to height (tips lean
     into it) and its amplitude grows with the local field `exp(-d^2 / 2.2)`. Hover changes nothing, so the default is HEAD + idea 1.
RESCUE (not counted):
  R1. The held bump is placed where the pointer's RAY meets the sheet (camera ray from the cursor, plane y = 0.35, horizontal reach
      capped at 12 units), computed once per pixel in main and shared through `var<private>`. Only the held look moves.
  R2. Texel-centre uv.
AUDIO (floor; silence = HEAD + idea 1):
  bass  -> field strength B: spike amplitude x (1 + 0.4 bass) and pinch exponent 1.75 + 0.5 bass (a stronger field pinches harder);
  mids  -> the pool is vibrated: a Faraday standing pattern (three plane waves at 0/60/120 deg, hex dimples, fixed standing carrier
           cos(time * 6.5), amplitude = mids) added to the height;
  treble-> the gloss tightens: the existing spec power x (1 + 0.6 treble) and crest glint gain + 0.4 treble. Light only, never geometry.
FORBID: replacing the Voronoi with a hex lattice (changes the picture), a Gray-Scott or particle layer, satellite droplets (SDF risk),
  a time-multiplied-by-audio phase, extraBuffer state.
Y: generative file; the pointer acts at `1 - zoom_config.z` (kept). Judge PNGs flipped vertically.
A PACKING: ACES display RGBA (unchanged).
Cost cap 1.3x. Idea-usage: no §12 row claimed.
