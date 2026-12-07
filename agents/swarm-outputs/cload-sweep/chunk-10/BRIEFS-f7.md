# BRIEFS — chunk 10, fork f7 (kimi_spotlight, iso-hills)

## kimi_spotlight (band (-177,-176], tag -176 − 0.99·fract(t/8))

**Frame graph.** Single pass, image effect. HEAD A = ACES display RGBA (a copy of writeTexture; nothing reads it: no chain,
not in multipassRegistry, no nextShader into it). Alpha = semantic (spot coverage · source alpha). Depth = source + spot bump.
C = previous frame's A in the same slot.

**Checklist / defect.** HEAD keeps its critically-damped beam spring in `extraBuffer[133..138]`. The engine zeroes
[133..255] every frame, and thread (0,0) rewrites them mid-dispatch while other workgroups read them, so each workgroup sees
either the default centre (0.5,0.5) or the writer's one-step value. Proof: two identical HEAD runs with a moving pointer differ
on 28.0 % px (>1/255), with torn vertical bands (`<S>/c10f7/PROOF-kimi-head-race.png`). With a still pointer at (0.25,0.3)
HEAD's spot sits at ≈(0.41,0.43) forever (one Euler step from centre), never on the cursor. → RESCUE: spring position and
velocity live in C texels (0,0)/(1,0); every thread integrates the same previous-frame state (deterministic). At the default
pointer (0.5,0.5) the picture is unchanged.

**Idea Card 3 — retinal persistence of the swept beam (C read).**
- Subject: a flashlight sweeping a dark room; the eye keeps an afterimage of what the beam just lit.
- Mechanism: per texel, held reveal R = max(spotBody, R_prev·exp(−dt/0.3 s)) (A.r); the deficit (R − now) re-reveals the
  live photo at ×0.6 (a mask on the existing mix, not history colour, so nothing smears). Validity: tag in band, dt ≤ 0.5 s.
- Visible: while the beam moves, a fading lit wake behind it. Still pointer: zero deficit → identical to the rescued frame.

**Idea Card 4 — Purkinje shift in the dark surround.**
- Subject: outside the beam the eye is in scotopic (rod) vision: reds go dark first, blue-greens hold, the dark reads bluish.
- Mechanism: the surround grey uses scotopic-weighted luma mixed 0.6 with photopic, tinted (0.90, 0.97, 1.10).
- Visible at defaults in the darkened surround only; gentle.

§12.1: native to the subject (eye under a flashlight); no saturated formula (spring is the HEAD idea, kept; not counted).

## iso-hills (band (-178,-177], tag -177 − 0.99·fract(t/8))

**Frame graph.** Single pass. HEAD A = raw relief (smoothHeight, contour, shade, alpha), read by nothing (no chain, not in the
registry). writeTexture = ACES display + semantic alpha; depth = source + relief. HEAD deterministic (no extraBuffer).

**Idea Card 3 — snowpack hysteresis (C read).**
- Subject: snow line on drifting, rain-eroded terrain: fresh snow falls fast and melts slowly.
- Mechanism: per texel, held snow cover S = max(snowNow, S_prev·exp(−dt/1.0 s)) (A.r); the deficit paints lingering snow
  after ACES (mix toward a shaded snow white). Validity as above.
- Visible where the snow line moves (erosion wobble, bass, terrain drift).

**Idea Card 4 — draining floodwater in fresh carves (C read, same texel).**
- Subject: pressing carves a channel and click drops carve ripples; water fills the cut and drains away.
- Mechanism: held carve depth W = max(carveNow, W_prev·exp(−dt/0.8 s)) (A.g); the deficit is drawn after ACES as a blue
  water film with a sky glint.
- Press/click only.

Formula admission: none saturated (checked `npm run -s upgrades:idea-usage`).
