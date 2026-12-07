# BRIEFS — chunk 12, fork f7 (hyb-iridescent-fbm-glow, tilt-shift)

## hyb-iridescent-fbm-glow — band (-217,-216]
Frame graph: single pass. A = ACES display RGBA (outRGB + IGN dither, alpha = src.a + glow energy), read by nothing
(no C read, not in multipassRegistry, no nextShader chain — grep clean). writeTexture = same RGBA. Depth = pass-through
of readDepthTexture (0 = near). No extraBuffer.

Idea Card 3 — **soap-film glow persistence** (C read)
- Subject: a lit thin film's interference glow is the emissive layer; as the domain-warped film drifts and the bass
  pumps the glow, bright fringes leave a short fading trace in their own interference colour.
- Read: same-texel `textureLoad(dataTextureC, pixel, 0)`. A.rgb holds the per-channel glow light (bounded 0..1, state,
  not the photo); held = max(now, prev·exp(−dt/τ)), τ ≈ 0.15 s, real time from a clock in A.a. Valid only with tag in
  band and 0 < dt ≤ 0.5 s, else history = 0 (no fade-in, foreign C ignored).
- Draw: only the deficit (held − now) × gain ≈ 0.3, added in display space AFTER ACES, on writeTexture only.
  Photo never stored → a still photo cannot smear. max() form → cannot darken.
- Formula admission: peak-hold afterglow (not SATURATED); thin-film itself is HEAD's.

Idea Card 4 — **gravity drainage bands**
- Subject: a vertical soap film drains under gravity, so it is thicker at the bottom — the interference colours stack in
  horizontal bands. Add a small vertical thickness gradient (tens of nm) to HEAD's thickness. Gentle; report % px.

§12.1: native (thin film physics), no new params, no new fetches beyond one textureLoad, cost ≈ +1 load.

## tilt-shift — band (-218,-217]
Frame graph: single pass. A = ACES display RGBA (alpha = focus confidence × sat × depth), read by nothing (grep clean,
no chain). Depth pass-through. No extraBuffer.

Idea Card 5 — **focus-ring rack lag** (C read)
- Subject: a real tilt-shift lens is focused by turning a ring; the focal plane racks toward the new target and settles.
  The focal-plane centre (pointer y) and the tilt angle are uniform state: held in texel (0,0) of A and read with ONE
  `textureLoad(dataTextureC, vec2<i32>(0,0), 0)`; first-order lag τ ≈ 0.15 s in real time; invalid/stale → snap to
  target (no fade-in, foreign C ignored). Geometry only, never colour → no smear.
- A packing: every texel = (held focus centre, held tilt, 0, tag+clock); writeTexture keeps HEAD's RGBA.

Idea Card 6 — **focus breathing**
- Subject: racking focus changes a lens's magnification slightly. While the focus is racking (target − held), the frame
  scales a little about the centre: scale = 1 + k·(target − held). Zero once settled → defaults unchanged; shows only
  while the pointer moves. Formula admission: lens breathing, not in the ledger.
