# BRIEFS — chunk 13, fork f6 (engraving-stipple, pp-ssao)

## engraving-stipple — band (-235,-234], tag -234 − 0.99·fract(t/8)
**Frame graph.** Single pass. HEAD A = telemetry (ink, combinedHatch, burin, finalAlpha); no shader reads it (grep: no
nextShader into/out of it, not in multipassRegistry). writeTexture = ACES display RGB + line-density alpha; depth =
mix(depth, 0.18 + ink·0.75, 0.26). C = previous frame's A in the same slot.

**Idea Card — Idea 3 "fresh-cut copper gleam" (C read).**
- Subject: a burin ploughing copper throws a bright fresh-metal lip that dulls (oxidises / is wiped) within a moment.
- Quantity held: the normalised burin cut (pointer tool packet × pressure + click-engraved rings) in A.r — STATE, not colour.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`; history valid only when C.a is in this file's band and
  0 < dt ≤ 0.5 s (clock in A.a); decays exp(−dt/0.18 s). held = max(now, decayed).
- Draw: only the deficit (held − now) as a copper gleam, added after ACES on writeTexture only, gain ≈ 0.3.
- Why native: the tool packet travels at time·16 under the pointer (centre at defaults), so the gleam trails the moving
  packet at defaults; click rings leave a cooling copper ring.
- Risks: static frame smear — none (state only; a still pointer still has moving packets, gleam is the packet's own wake).
**Other ideas:** none (HEAD already has four; keep cost low).
**§12.1:** subject = copperplate engraving; temporal native quantity = freshly cut metal; reads in display space only as a
deficit add; bounded (≤ gain); converges in ≤ 0.5 s from any foreign C (band tag).
**Formula admission:** no SATURATED formula (no fresnel / thin-film etc.); plain exp decay.

## pp-ssao — band (-236,-235], tag -235 − 0.99·fract(t/8)
**Frame graph.** Single pass. HEAD A = ACES display RGBA copy of writeTexture; nothing reads it. Alpha = src.a·0.35 +
occlusion·0.55 + pointer/click terms; depth = pass-through centre depth.

**Idea Card — Idea 3 "temporal kernel accumulation" (C read).**
- Subject: SSAO's sample kernel rotates every frame (angle + time·0.75), so a single frame's estimate is noisy; real SSAO
  accumulates the estimate over frames, rejecting history where depth changed (disocclusion).
- Quantity held: the raw AO estimate (pre-intensity, 0..1) in A.r and the centre depth in A.g — STATE.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`; valid only in band, 0 < dt ≤ 0.5 s, and |prevDepth − depth| < 0.02
  (disocclusion reject); blend weight w = 1 − exp(−dt/0.12 s) toward the current estimate (real time).
- Effect: the AO darkening is steadier (less kernel-rotation shimmer); moving depth edges reject history (no ghosting).
- Static frame: depth static, AO of the same geometry → converges to the kernel-averaged AO, no smear of colour (colour is
  re-shaded from the live source every frame).
**Other ideas:** none.
**Formula admission:** not step-ao; exponential accumulation with depth rejection (§12.9 I history validity).
