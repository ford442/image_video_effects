# BRIEFS — chunk 12, fork f1 (neon-contour-drag, dynamic-halftone)

## neon-contour-drag — band (-205,-204]
Frame graph: single pass. A = ACES display RGBA (emission only, no photo), alpha = emissive alpha (0.3·glow·0.5),
depth = pass-through of readDepthTexture. Nothing reads A; not in multipassRegistry; no nextShader chain (grep clean).
No extraBuffer use. C = previous frame's A in the same slot.

Idea Card — **neon gas afterglow wake** (C read)
- Subject: a neon tube's ionised gas does not go dark the instant the drive moves on; the glow decays over tens of ms.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`. A.r = held display peak of the emission (max channel, 0..1),
  A.g = hue of the held light, A.a = tag/clock (-204 − 0.99·fract(t/8)).
- held = max(now, prev·exp(−dt/0.15 s)), only when the tag is in band and 0 < dt ≤ 0.5 s. Deficit (held − now) × 0.3 drawn
  in the held hue after ACES, on writeTexture only. Contour runners leave tails; a moving pointer (warp + inverted core)
  leaves a neon wake ("Neon Wake" is the shader's display name). A stores state, never colour → nothing can smear;
  the output is emission only (no photo) anyway.
- §12.1: native (gas persistence), not a generic mix; bounded (deficit ≤ held ≤ 1, gain 0.3); zero C → frame 1 = HEAD.
- Formula admission: exponential afterglow / held-peak; not SATURATED.
No other idea (shader already has six; C read is the one new idea).

## dynamic-halftone — band (-206,-205]
Frame graph: single pass. A = ACES display RGB premultiplied by dot-coverage alpha; alpha = dot coverage weight;
depth = pass-through. Nothing reads A; not in multipassRegistry; no chain. No extraBuffer use.

Idea Card — **blanket recovery wake** (C read)
- Subject: on an offset press the rubber blanket takes a moment to recover after pressure; dots the pointer just swelled
  stay fat briefly and shrink back as the press moves on (dot-gain hysteresis).
- Read: single texel `textureLoad(dataTextureC, vec2(0,0), 0)` (uniform state): a lagged pointer position that trails the
  live pointer with τ 0.25 s (exact exponential step in real time, valid only with the tag and 0 < dt ≤ 0.5 s; else snap to
  the pointer). Every thread integrates the same value → deterministic. Influence = max(live, 0.85·influence at the lagged
  pointer) per dot (all 9 neighbour dots use the same rule, so dot shapes stay consistent across cells).
- A packing: texel (0,0) = (lag.xy, 0, tag/clock); every other texel keeps HEAD's premultiplied display RGBA.
- Still pointer → lag = pointer → identical to HEAD. Formula: exponential lag (not "spring": first order, no velocity).
- §12.1: native press memory, geometry-only (no colour reuse), bounded, zero C → snap.
