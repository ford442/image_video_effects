# BRIEFS — chunk 13, fork f8 (sonar-pulse, rotoscope-ink)

## sonar-pulse — band (-239,-238]
Frame graph: single pass. A = ACES display RGBA (finalColor, alpha); nothing reads it (`grep` shader_definitions /
multipassRegistry: no chain, no nextShader). Alpha = luminance/pulse coverage; depth = pass-through of readDepthTexture.
HEAD deterministic (two runs, still off-centre pointer: 0.0 %), no extraBuffer. Rings travel continuously at defaults
(N vs N-1 53.5 % px >4/255).

Idea Card — **PPI phosphor afterglow** (C read)
- Subject: a sonar display is a long-persistence phosphor PPI: the swept echo ring stays green for a moment after the
  pulse has passed. Hold the pulse energy (`totalPulse`, state, 0..1.5) per texel in A.r with real-time decay
  exp(-dt/τ), τ ≈ 0.15 s; accept C only if A.a is in this file's band and 0 < dt ≤ 0.5 s.
- Draw only the deficit (held − now) after ACES on writeTexture, in sonar green, gain ≈ 0.3. Never colour from C.
- §12.1: native to the subject (sonar scope persistence), visible at defaults (rings always travel), bounded
  (held ≤ 1.5, deficit clamp, gain < 1), zero-C start = HEAD, foreign C rejected by the band tag.
- A packing becomes (held pulse, 0, 0, −238 − 0.99·fract(t/8)).
- Formula admission: exponential persistence — not SATURATED in `upgrades:idea-usage`.

## rotoscope-ink — band (-240,-239]
Frame graph: single pass. A = telemetry (outlineConfidence, motionStrength, mouseMask, finalAlpha) — read by nothing
(no chain). writeTexture = ACES display + alpha; depth = mix(depth, outline) (kept). HEAD deterministic (0.0 %), no
extraBuffer. HEAD's brush lines move every frame (temporalNoise at time×8, sin(time×3)): N vs N-1 42 % px >4/255.

Idea Card — **light-table onion skin** (C read)
- Subject: rotoscope animators trace on a light table and see the previous drawing faintly through the paper in blue
  pencil. Hold the traced ink line (taperedLine·inkDensity, state) per texel in A.r, real-time decay τ ≈ 0.15 s, same
  band/clock validity. Draw only the deficit (held − now) after ACES as a faint blue-pencil line (gain ≈ 0.3).
- Visible on a still photo at defaults because HEAD's own line wanders every frame; nothing of the photo is reused.
- A packing becomes (held line, motionStrength, mouseMask, −239 − 0.99·fract(t/8)) (alpha telemetry dropped; unread).
- Formula admission: onion skin / persistence — not SATURATED.

No second idea planned yet for either file (cost first); add one only if the read is cheap.
