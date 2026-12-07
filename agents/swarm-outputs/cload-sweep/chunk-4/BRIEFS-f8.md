# BRIEFS f8: volumetric-depth-zoom, gen-symbiotic-cyber-mycelium (chunk 4)

## volumetric-depth-zoom (interactive-mouse, image input)

### Frame graph
- **Writes:** writeTexture (ACES display RGBA; alpha = advanced depth-layered alpha) and writeDepthTexture (raymarched slice depth).
- **dataTextureA:** HEAD never writes it ("A packing: display RGBA on writeTexture only"), so HEAD's C holds whatever was last left in A.
- **Chains:** the header says "PASS 1 of 2 / Next: parallax-glow-compositor". That is stale. The JSON has no nextShader, multipassRegistry has no entry, and parallax-glow-compositor is its own standalone definition. So this shader runs alone and C is only what this shader writes to A.
- **New A:** A = (held scan s, clock = time mod 8, 0, tag −56.5). It is state, not colour, and nothing else reads it.

### Idea Card 7 — focal-scan wake (THE READ)
- **Subject:** the focal plane sweeps through depth (a ping-pong rack); Idea 4 already lights the iso-depth contour where it cuts the scene. A swept scanner leaves a decaying trace behind the scan line, like a sonar/lidar sweep, so the depth bands the focus has just crossed stay faintly lit and fade.
- **State:** the per-pixel contour coverage s (the weighted average of Idea 4's contour term over the slices) is held in A.r.
- **Hold:** s_held = max(s_now, s_prev · exp(−dt/0.30 s)). The decay runs in real time: dt = time − C.g (mod 8), with A.g a frame clock.
- **Validity:** history is accepted only if C.a is in (−57, −56] and 0 < dt ≤ 0.5 s.
- **Draw:** only the deficit (s_held − s_now) glows, as a teal-to-cyan wake added in display space after ACES.
- **Read:** the same texel, because the slice drift is about 0.06 px per frame.
- **Safety:**
  - A zero C, a foreign C or a stale clock adds nothing.
  - A still sweep (fg_speed 0) adds nothing.
  - The gain is < 1, so it cannot run away.

### Idea Card 8 — depth-of-field dust motes
- **Subject:** a volumetric zoom is a volume of air. Dust in that air is lit by the orbiting light. A mote on the focal plane is a sharp point; one off it blooms into a soft, faint disc whose area grows and brightness drops as 1/r² (§12.2F inverse-square is saturated, so there is no physics claim beyond the circle of confusion).
- **Construction:**
  - 3 mote layers at fixed depths 0.2, 0.5 and 0.8.
  - Each layer has one hashed candidate per grid cell and drifts with its slice speed.
  - Disc radius = r0 + |layer depth − focal depth| · k. Brightness ∝ (r0 / r)².
  - The motes are lit by light_strength.
- **Cost:** 3 hashes per pixel.

### §12.1
- **Native?** Yes. The focal plane already sweeps and already draws a contour, so the wake is that same contour's past. The dust is the volume the slices represent.
- **Not a blur?** Yes. Only a scalar coverage is held, never the photo.

## gen-symbiotic-cyber-mycelium (generative)

### Frame graph
- **Writes:** writeTexture = ACES display RGBA; A = the same; writeDepthTexture = 1 − t/20. C is unused in HEAD.
- **Chains:** none, and nothing else reads this A.
- **Camera:** ro = (cellSpaceEye · 0.27, cellSpaceEye · 0.21, 2 · time); rd = normalize(uv, 1), with y flipped.
- **New A:** A = (clock = time mod 8, t_hit, 0, −57 − 0.49 · E). E is the held packet excitation, 0..~1.6; band (−58, −57].

### Idea Card 7 — cytoplasmic afterglow (THE READ)
- **Subject:** data packets (Idea 1) travel along the hyphae. A real hypha streams its cytoplasm, and the fibre a packet has just passed keeps glowing for a moment, so each packet drags a fading tail along its fibre.
- **State:** E = packet · 1.6 at the hit point, held in A.a.
- **Reprojection:**
  - The hit point is reprojected into last frame's camera using the REAL dt from the clock in A.r. The camera moves +z at 2 units/s, so roPrev = ro − (0, 0, 2·dt), with no 60 fps assumption.
  - A depth gate rejects disocclusions: C.g (last frame's t_hit) must match |p − roPrev| within 4% + 0.05.
- **Hold:** E_held = max(E_now, E_prev · exp(−dt/0.30)).
- **Draw:** only the deficit glows, in the packet's palette colour, fogged, added after ACES.
- **Safety:**
  - A zero, foreign or stale C is ignored.
  - The gain is < 1.
  - A keeps no colour, so a wrong tap cannot validate itself.

### Idea Card 8 — clamp connections
- **Subject:** basidiomycete hyphae carry a small hooked bypass, a clamp connection, beside every septum (Idea 2 draws the septa).
- **Construction:** at each septum, a short bright hook on one hashed side of the fibre: dot(n, clampDir) high and |s| small around the septum, s being the along-axis offset.
- **Tint:** warm amber, separate from the green septa.
- **Cost:** one hash per hit pixel.

### §12.1
- **Native?** Yes. Both ideas are things hyphae actually do: streaming afterglow and clamp connections.
- **Formula admission:** nothing saturated is used; deficit-hold and real-time decay follow the chunk-3 lessons.
