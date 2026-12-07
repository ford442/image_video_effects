# BRIEFS — chunk 14, fork f3 (color-blindness, light-leaks)

## Frame graphs
- **color-blindness** (image): single pass. A = writeTexture = ACES display RGBA; alpha = src.a*0.6 + shift + seam (a "changed here"
  mask); depth = passthrough of readDepthTexture. No chain: `grep -rn color-blindness shader_definitions src/renderer/multipassRegistry.ts`
  → only its own JSON; not in multipassRegistry; no nextShader into it. No extraBuffer. C = previous A in the slot.
- **light-leaks** (interactive-mouse): single pass. A = writeTexture = ACES display RGBA; alpha = src.a*0.55 + leak*0.4 + hal*0.2;
  depth passthrough. Same grep: own JSON only, no chain, no extraBuffer. C = previous A.

## Idea Card — color-blindness
- C-read idea: **seam wipe wake** — the split-screen divider is a comparison wiper. A held seam position (texel (0,0) of A:
  r = held x, g = clock time mod 8 s, a = tag band (-249,-248]) chases the pointer with real-time τ = 0.12 s. Pixels between the
  held and live seam show a soft ramp between original and simulated (a wipe edge, not a hard flip), plus a faint ghost divider.
  Uniform state → single-texel textureLoad(dataTextureC, vec2(0,0), 0). Only the wake band is drawn; still pointer → zero change.
- Other idea: **lost-colour fringe** — on the simulated side within ~0.03 uv of the seam, the colour the deficiency removes
  (original − simulated) is added back as a thin tint, so the comparison edge shows exactly what is lost. Split mode only.
- §12.1: subject = a CVD simulator with a comparison divider; motion native to it = the divider being dragged. Static photo stays sharp
  (no per-texel colour history). Bounded: held x in [-0.2,1.2], exp decay. Zero-C: tag invalid → held = live seam, no wake.
- Formula admission: none from the ledger (no SATURATED rows); domain-native (wipe comparison).

## Idea Card — light-leaks
- C-read idea: **emulsion fog memory** — film keeps the exposure the leak gave it. A per texel holds the leak exposure
  (A.r = held exposure, A.g = clock mod 8 s, A.a = tag band (-250,-249]); held = max(now, prev*exp(-dt/τ)), τ = 0.6 s. Where the
  drifting blobs / rebate streak have moved on, the deficit (held − now) is drawn as a red-shifted fog (the deep red-sensitive
  layer keeps the long tail), screen-added after ACES on writeTexture only. Coord = own texel; history is the native leak
  quantity, never colour → a still photo cannot smear.
- Other idea: **perforation beads** — the rebate streak enters through the sprocket holes: the edge gate is modulated
  along the edge by a soft perforation pattern (gentle, 0.75..1.0), also seen by halation (same leakField).
- Formula admission: none from the ledger; domain-native film ideas.
