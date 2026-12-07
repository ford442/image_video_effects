# BRIEFS — chunk 8, fork f2

## gravity-well-em (band (-127,-126])
Frame graph: single pass. HEAD A = ACES display RGBA (only read back as its own C; nothing else reads it). writeTexture = ACES
display, alpha = scattering-loss alpha. Depth = input depth × (1 − 0.1·distortion). Not in multipassRegistry, no nextShader chain.
HEAD defect: previous mouse kept in extraBuffer[133..134], which the host zeroes every frame while thread (0,0) rewrites it
mid-dispatch → per-workgroup race; the magnetic hue swirl strobes in tiles (HEAD vs HEAD rerun: 45% px differ).

Idea Card — Idea 5 photon-sphere ring-down (C read): photons on the photon sphere leak out over a few orbits, so a moving well's
photon ring (and the ring dimming on button release) rings down instead of vanishing. Held ring intensity per texel, real-time
τ 0.2 s, deficit drawn after ACES, never inside the shadow. Idea 6 n=2 photon subring: a thinner, fainter ring just inside the
critical curve. Rescue: previous mouse from C texels (0,0)/(1,0) over the real frame gap.

## chrono-luma-slit-scan (band (-128,-127])
Frame graph: single pass + history ring (binding 13). HEAD A = ACES display (the ring copies the presented frame, not A).
The ring holds the effect's own output; HEAD already handles it (Original Blend floor 0.04, exact ACES inverse): on an 8-layer
ring a still scene settles at meanL 0.468 vs source 0.504 — not black, so no rescue. Not in registry/chains.

Idea Card — hand-slit afterimage (C read): the held crosshair's slits are swept between last frame's pointer and this one, the
swath is held per texel (τ 0.4 s) and keeps opening onto older frames. Drag time-dilation: the swath remembers its drag speed;
slow → the frame just gone, fast → the oldest frame. Only a 3+-layer ring can open a window, so shallower rings skip the reads.
