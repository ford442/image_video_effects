# BRIEFS — chunk 13, fork f7 (hybrid-noise-kaleidoscope, polka-wave)

## hybrid-noise-kaleidoscope — band (-237,-236]
Frame graph: single pass, generative noise (reads no input texture). A = ACES display RGBA (alpha = mix(0.55,1,luma)), read by
nothing (C never read; no nextShader chain, not in multipassRegistry — grep confirms). Depth = fbm noise value. No extraBuffer.
At defaults the pattern geometry is static; only the hue rotates (time·hueSpeed) and audio jumps scale/segments.

Idea Card 4 — seam glint runner (other idea, native: light catching the mirror edge of the tube as it turns)
- What: a small bright glint travels outward along each mirror joint (the Idea-3 seam), each seam at its own phase.
- Formula: k = round(foldAngle/segA); rg = fract(t·0.32 + hash(k))·1.8; glint = seamCore · exp(−(r−rg)²/0.006); added in HDR
  before ACES as warm white × 0.9. Native to a mirror-tube kaleidoscope; no saturated formula.
Idea Card 5 — glint comet tail (THE C READ)
- textureLoad(dataTextureC, coord, 0). A.r = held glint emission, decays exp(−dt/0.18 s) in real time (A.g = clock t mod 8,
  A.a = −236 − 0.99·fract(t/8) tag). Valid only with the tag in band and 0 < dt ≤ 0.5 s. Only held − now is drawn, after ACES,
  warm white × 0.35, on writeTexture only. A no longer stores colour → nothing can smear.
§12.1: subject-native (mirror tube); visible at defaults on its own (runner moves every frame); bounded (max of now and a decaying
past, clamp ≤1, gain < 1); zero-C → frame 1 = runner only, no fade-in; foreign C rejected by the band tag.

## polka-wave — band (-238,-237]
Frame graph: single pass image filter. A = ACES display RGBA (alpha = ink coverage + brightness), read by nothing (no chain,
not in multipassRegistry). Depth = pass-through of readDepthTexture. No extraBuffer.
The wave crest travels continuously (sin(dist·freq − t·speed)) and invertRipple flips cells ink↔paper as it passes.

Idea Card 5 — wet ink set-off (THE C READ)
- Where the passing crest lifts a plate off a cell (ink → paper), the ink was wet: it lingers a moment and lifts in real time.
- textureLoad(dataTextureC, coord, 0). A.rgb = held per-channel ink absorption (dotAccum, 0..1 clamp), decays exp(−dt/0.15 s);
  A.a = −237 − 0.99·fract(t/8) (tag + clock). Only the deficit (held − now) is drawn, after ACES: display × (1 − 0.35·deficit),
  i.e. the paper briefly keeps a tint of the departed ink colour. State only; colour never reused → still photo stays sharp.
- No second idea (HEAD already has four; keep cost down: HEAD already does 5 texture samples).
§12.1: native to offset printing (ink tack/set-off); shows at defaults because the wave runs on its own; bounded; zero-C clean;
foreign C rejected by tag.

Revision (after first measurement): the seam-core glint (seamFrac < 0.02) covered 0.8% px and the tail read only 0.1–0.2%. The glint is
now an absolute-size blob on the seam, exp(−(0.35·dr² + dSeam²)/0.0018) with dSeam = seamFrac·segA·r, tail gain 0.35 → 0.5.
