# BRIEFS — chunk 14, fork f4

## venetian-blinds (band (-251,-250])

### Frame graph
- A per texel (HEAD): ACES display RGBA (`outCol`), identical to writeTexture. Alpha = image alpha × gap shadow, or slat opacity 0.88–0.98.
- Depth out: input depth pulled toward 0.22–0.37 on slats and tape (0 = near).
- C = previous frame's A in the same slot. Nothing else reads A.
- No chain: `grep -rn venetian-blinds shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON. Not in multipassRegistry, no nextShader.
- extraBuffer: unused. No race and no rescue.
- HEAD openness is ONE uniform scalar: param y + (mouse.y − 0.5) + bass·0.35. Every slat snaps to it in the same frame.

### Idea card 1 (the C read): ladder cascade
- Subject: real blinds tilt through a ladder tape from the wand at the top. The top slat turns first, and the turn runs down the stack, so lower slats lag.
- State: each row holds the openness of its own slat in A, at column x = 0:
  - `.r` = held openness (0..1);
  - `.a` = tag −250 − 0.99·fract(t/8), giving a frame clock in band (−251,−250].
- Read: `textureLoad(dataTextureC, vec2(0, row), 0)`, one texel per row (row-uniform state, chunk 8 lesson).
- Update: a first-order real-time lag toward the HEAD openness target, `o += (target − o)·(1 − exp(−dt/τk))`.
  - τk grows down the blind: τ = 0.05 s for the top slat, 0.45 s for the bottom one.
  - Applied only if the tag is in band and 0 < dt ≤ 0.5 s; otherwise it snaps to the target (zero C or foreign C: no fade, no latch).
- Drawn: the held per-slat openness replaces the uniform openness in slat geometry, tilt view, alpha and depth. Display colour is never mixed.
- Bounds: a convex combination, clamped to 0..1; it cannot run away.
- At defaults with a still pointer and constant audio: target constant → state = target → picture = HEAD. It shows under pointer Y motion and bass beats; measure with MPATH and BEAT.
- Ledger: this is not the SATURATED "(overlay) spring". It is a first-order per-slat lag native to the blind mechanism, not a pointer spring overlay.

### Idea card 2: tilt shading
- The lit face of a slat follows its own tilt. A slat turned up shows its upper half brighter and its lower half darker; turned down is the reverse.
- Formula: `light *= 1 + 0.22·tiltk·normY`, where tiltk is the per-slat tilt.
- Effect: the cascade also reads as a brightness wave down the stack.
- At defaults (openness 0.5) tilt = 0, so the effect is neutral. It is visible once the mouse is off centre.

### §12.1
- Subject: a slatted window blind over a photo.
- Native time behaviour: slat rotation propagating through the ladder tape.
- Not reimagined: geometry, tape, bounce and glint are unchanged. Params are byte-exact.
