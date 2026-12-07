# BRIEFS f2 — chunk 6: pixel-tornado, gravity-lens

## Frame graph
- **pixel-tornado** (image, `shader_definitions/image/pixel-tornado.json`): single pass, not in multipassRegistry, no nextShader in/out.
  HEAD A = ACES display RGBA (`outColor`), written, never read (no C reader). writeTexture = ACES display RGBA, alpha =
  source coverage + funnel/debris density. Depth = scene depth along the swirl, debris lifted. C = this slot's previous A.
- **gravity-lens** (interactive-mouse, `shader_definitions/interactive-mouse/gravity-lens.json`): single pass, not in the
  registry, no chain. HEAD A = raw lens fields (b, potential, ringGlow, |deflection|), unread. writeTexture = ACES display,
  alpha = photo alpha ∪ opaque shadow + glow coverage. Depth = 1 − b/(2θE). C = this slot's previous A.
- `grep -rn 'pixel-tornado\|gravity-lens' shader_definitions src/renderer/multipassRegistry.ts`: only each file's own JSON.

## Idea Card — pixel-tornado
```
SHADER: pixel-tornado
IDENTITY: the photo spun into a pointer-led tornado funnel with a calm eye, debris wall, hook echo and suction vortices
KEEP VERBATIM: all 7 Ideas + REPAIR, 5-tap arc blur, param roles (Strength, Funnel Width, Turbulence, Inward Pull), writeTexture packing/alpha/depth
ADD:
  8. debris dust pall (C READ) — the debris the wall flings stays aloft as dust after the chunk has passed: held debris
     coverage D = max(now, D_prev·exp(-dt/0.5 s)); only the deficit (D − now) draws a pale brown dust tint after ACES.
     Rotating chunks/hook drag short dust tails; a moving funnel leaves a damage-path of settling dust.
  9. funnel translation lag (C READ of texel (0,0)) — a real funnel has mass and ground friction: it cannot teleport to the
     pointer. The eye eases toward the pointer with τ 0.25 s (real time); zero/foreign/stale C starts it at the pointer.
FORBID: generic history blend of the picture, colour ghosts of the photo, new params, extra blur taps
A PACKING: A = state: (D, eye.x, eye.y, −86 − 0.99·fract(t/8)) — band (-87,-86] + frame clock. writeTexture/depth unchanged.
```
§12.1: tactic 2 (physics one step further: debris → lofted dust settling), tactic 5 (artifact: a tornado's damage path),
tactic 4 (temporal version of the eye position). Same-noun ✓ (debris, dust, funnel). Deletion ✓ (additive). Expert ✓.
Formula admission: max-hold + exp(-dt/τ) decay (not a SATURATED row); no new formula families.

## Idea Card — gravity-lens
```
SHADER: gravity-lens
IDENTITY: a pointer-held Schwarzschild lens: Einstein ring, inverted counter-image, photon ring, shadow, sub-halo caustics
KEEP VERBATIM: all 7 Ideas, lens equation, chromatic split, param roles, writeTexture packing/alpha/depth
ADD:
  8. Shapiro time-delay counter-image (C READ) — the light paths of the two images differ in length and in gravitational
     delay, so the inverted counter-image inside θE shows the source as it was a moment ago. A holds a lagged source field
     L = mix(L_prev, src, 1 − exp(−dt/0.4 s)) (real time; unlensed, so dragging the lens moves nothing). Inside θE the
     counter-image adds (L(β) − src(β))·gain: exactly 0 on a still picture; a moving source shows its delayed copy only in
     the counter-image. Exact textureLoad of C at the lensed source texel (offset coord), plus C at gid for the IIR.
  9. Kerr D-shaped shadow — a spinning hole drags the prograde photon orbit inward: the shadow and photon ring flatten on
     the approaching (Doppler-bright) limb, so the shadow reads as a "D" that turns with the limb.
FORBID: domain twist (SATURATED), history blur of the whole frame, new params
A PACKING: A = (L.rgb lagged source, −87 − 0.99·fract(t/8)) — band (-88,-87] + clock. Nothing reads A. writeTexture/depth unchanged.
```
§12.1: tactic 2 (lens → time delay between images, the measured observable of real lenses), tactic 2/5 (spin → Kerr
shadow asymmetry, what EHT images show). Same-noun ✓. Deletion ✓. Expert ✓ (astronomer). Formula admission: blackbody/
lens equation reused; no SATURATED rows (domain twist rejected for frame dragging for that reason).
