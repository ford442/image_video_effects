# BRIEFS — fork E (written before any WGSL edit)

## gen-auroral-ferrofluid-monolith

IDENTITY: a tall twisted liquid-metal monolith covered in magnetic wrinkles inside green/magenta aurora curtains.
KEEP VERBATIM: everything in the header's 9 `Ideas:` + both `Fix` notes — box-minus-ridged-noise SDF and the 2026-11-28
march/normal rescue, glyph formation / treble chaos, mouse pole, all four slider roles, the whole aurora volume,
corona, mirrored aurora, dipole flux glyphs, ACES + HEAD display gamma, alpha, depth.
§12.1 interrogation:
- (1) What does the real device do next? A real ferrofluid above critical field does not only wrinkle: it breaks into the
  Rosensweig array — a hexagonal lattice of glossy cones, with a hard onset threshold — and, at the sharpest tips, pinches
  off droplets that elongate along the field and chain along the field lines.
- (2) Which quantity is computed but under-used? `magPole()` and the dipole frame already used for the glyph combing give the
  field lines for free; the field strength at the surface (distance to the pole) can drive an onset threshold.
- (3) Which input only scales? Bass only lengthens spikes; it should push the field over the lattice onset.
- (6) What persists? Nothing; stateless, stays so. Both ideas are closed-form in time.
ADD:
10. Flux-chain droplets — droplets pinched off the crests ride closed dipole loops r = L sin²θ about the mouse pole (same
    axis and twisted field frame as the glyph combing), prolate along the local field tangent, each trailed by a smaller
    satellite droplet; analytic ellipsoid intersection (no cost inside the march); shaded as the same liquid metal and
    mirroring the aurora; they occlude and are veiled by the aurora volume.
11. Rosensweig hex lattice — where the dipole field at the face exceeds a critical value (pole distance + bass), the face
    normal gains an analytic hexagonal peak lattice (cylindrical coords with an integer even column count, so no atan seam):
    glinting cone tips, dark inter-peak wells. Shading only, evaluated once at the hit.
Formula admission: both are domain phenomena of ferrofluid, no §12.2 row claimed.
FORBID: more aurora layers, springs, click rings, new sliders, SDF edits inside the march.
A PACKING: ACES display RGBA (unchanged), C unread.
Rescue candidate (to prove first): substorm breakup phase = time × (6 + 5·bass) jumps with audio.

CARD CHANGE (after rendering, before keeping): idea 11 (Rosensweig lattice) rejected and removed. As a normal
override it hid the 2026-11-28 flux-line glyphs, and under the aurora veil it did not read as a hex array.
Replacement:
11. Capillary rings from the droplets — where each dipole loop leaves the liquid (pinch-off) and re-enters (splash),
    a short dispersive wave packet runs over the surface, tilting the normal and glinting through the aurora.
    Driven only by idea 10's droplets (closed-form age since the event; no click input), hit shading only.
Also from the render review: the droplets' dipole is held within 1.4 units of the axis (`dropAnchor`), so loops stay
by the pillar when the pointer throws the pole far out or toward the lens.

## gen-biomechanical-neural-mycelium

IDENTITY: a flight down a twisting lattice of bio-metallic nodes and hair-fine fibres with travelling pulses.
KEEP VERBATIM: lattice, camera/twist, hyphal jitter, packets, synapse firing, bridge placement and tip-to-tip growth,
septa, cytoplasmic streaming, sine distortion, march (0.7, 110 steps), 4 slider roles, ACES, alpha, depth, 2026-11-28
pointer orientation rescue.
§12.1 interrogation:
- (1) What does the living thing do next? Fungal networks and astrocyte nets both signal colony-wide with calcium waves:
  a front that relays node to node, much slower than a single action potential, leaving a fading refractory glow.
- (2) Under-used quantity: the node lattice cell id is recomputed in map() and thrown away; at the hit it gives each node
  an address, so a relay can ignite whole cells in order.
- (3) Which part of the name has no picture yet? "Biomechanical": the fibres are green organic and plug into nodes with no
  hardware at the junction.
- (6) Persistence: none; stays stateless. Both ideas are closed-form.
ADD:
8. Calcium relay wave — a recurring colony-wide front ignites the lattice cell by cell (arrival time = hop distance from a
   per-wave origin node ahead of the camera, with per-cell delay jitter), flashing each node soma and the strand stubs
   around it, then decaying. Hit shading only. Bass raises its brightness.
9. Bio-metal ferrule collars — where a hypha plugs into a node, a short machined coupling: two ridged brass-steel rings with
   a dark gap, an anisotropic glint. Hit shading only.
Formula admission: domain-native, no §12.2 row claimed.
FORBID: geometry inside map() (file is already at the previous batch's cost cap), additive white blobs, springs.
A PACKING: ACES display RGBA, a = coverage + glow (unchanged), C unread.
