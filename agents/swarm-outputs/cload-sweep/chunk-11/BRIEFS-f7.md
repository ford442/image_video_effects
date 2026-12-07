# BRIEFS — chunk 11, fork f7 (flux-core, digital-compression)

## Frame graph
- flux-core: single pass. A = ACES display RGBA (same as writeTexture), read by nothing (C unread). Alpha = source alpha +
  bolt energy. Depth = pass-through. No chain: `grep -rn flux-core shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON.
- digital-compression: single pass. A = diagnostic (influence, artifactStrength, blocks·0.01, alpha), read by nothing.
  writeTexture = ACES display RGB + alpha (artifact/influence). Depth = pass-through. No chain.
- HEAD defect (digital-compression): spring cursor in extraBuffer[133..138] — the engine rewrites extraBuffer each frame and
  thread (0,0) writes mid-dispatch, other workgroups read either zeros (window at the corner) or the raw mouse.
  Three identical HEAD runs with a still pointer at (0.3,0.6) differ 18.3 % / 24.0 % px >1/255 (torn vertical seam).
  → RESCUE: spring state into C texels (0,0)/(1,0), every thread integrates the same previous-frame state.

## Idea cards
### flux-core — band (-197,-196], tag a = -196 − 0.99·fract(t/8)
1. C read — **ionized channel afterglow** (lightning residual channel): A.r holds the arc emission (bolt·attenuation, 0..1);
   held = max(now, prev·exp(−dt/0.15 s)), valid only in band and dt ≤ 0.5 s. Only the deficit (held − now) is drawn,
   after ACES on writeTexture, as a cooling violet glow, gain ≈0.35. Bolts animate every frame (fbm in time) → visible at defaults.
2. **dart-leader restrike**: the next bolt prefers the still-hot channel: the bolt edge threshold is lowered by ≤0.03·held
   (real dart leaders follow the residual ionized path). Bounded: held ≤ 1, decays; gain < 1.
- §12.1: subject = electrical arc; both ideas are plasma physics of the arc itself; no colour history is reused (state only).

### digital-compression — band (-198,-197], tag a = -197 − 0.99·fract(t/8)
1. C read — **progressive refinement lag**: per-texel A.r = held crush (influence). held = max(influence, prev·exp(−dt/0.35 s)).
   Blocks that the focus window newly uncovers sharpen over a few frames like a codec refining quality after a cut;
   the trailing edge re-crushes instantly. Drives blocks / quant step / chroma levels. State only → nothing can smear.
2. **DCT basis ringing** (block-dct, 5 uses, not saturated): in busy crushed blocks a faint 2-D cosine basis pattern
   (k,l ∈ 1..3 hashed per block) shows, the classic visible-basis artefact of a coarse DCT quantiser. Scaled by Artifacts.
- RESCUE: spring into C texels (0,0) = (posx, posy, velx, tag) and (1,0) = (vely, 0, 0, tag).
- A packing becomes (held crush, artifactStrength, blocks·0.01, tag+clock); writeTexture unchanged in meaning.
