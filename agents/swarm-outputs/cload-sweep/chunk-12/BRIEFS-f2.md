# BRIEFS — chunk 12, fork f2 (pp-bloom, chroma-threads-gabor)

## Frame graph
- **pp-bloom** (post-processing, image). Single pass. A = writeTexture = ACES display RGBA (alpha = 0.5·src.a + 0.8·bloom luma,
  translucency for compositing). Depth = pass-through of readDepthTexture. C never read on HEAD. No nextShader chain, not in
  multipassRegistry (grep: only its own JSON). No extraBuffer use.
- **chroma-threads-gabor** (advanced-hybrid, image). Single pass. A = writeTexture = ACES display RGBA (alpha = thread
  coverage 0.42..1). Depth = 0.85·src depth + 0.15·core·mask. C never read on HEAD. No chain, not in multipassRegistry.
  No extraBuffer use (HEAD is deterministic).

## Idea Card — pp-bloom, Idea 5 "vidicon comet-tail lag"
- Subject: a bloom is the camera/lens response to highlights. Image-tube (vidicon/plumbicon) cameras have photoconductive lag:
  a bright highlight that moves or dims leaves a decaying comet tail of its own glow.
- Read: same-texel `textureLoad(dataTextureC, coord, 0)`. A.rgb holds the DISPLAY-space bloom contribution
  (acesToneMap of the bloom spread, bounded 0..1) as state; held = max(now, prev·exp(−dt/τ)), τ 0.18 s real time; accepted
  only with this file's band tag (−206 − 0.99·fract(t/8), band (−207,−206]) and dt ≤ 0.5 s. Only the deficit (held − now)
  is added to writeTexture after ACES (gain ~0.5), never fed into HDR.
- Static photo: bloom constant → deficit 0 → nothing smears. Shows on moving sources (video) and when bass lowers the
  threshold then releases (bloom swells, then the tail lingers).
- §12.1: physical (photoconductive lag), not a generic mix; bounded (max of decayed state, gain < 1, clamp); zero C → held =
  now (no fade-in); foreign C rejected by the band tag.

## Idea Card — chroma-threads-gabor, Idea 5 "string ring-down"
- Subject: the threads are plucked strings that shiver near the pointer row. A real string keeps ringing after the pluck
  moves on and its vibration decays (damping).
- Read: one texel per row, `textureLoad(dataTextureC, vec2(0, y), 0)` (the thread influence depends only on the row).
  A.r holds the row's vibration amplitude (influence·activeAmp); held = max(now, prev·exp(−dt/τ)), τ 0.3 s real time,
  band tag −207 − 0.99·fract(t/8) (band (−208,−207]), dt ≤ 0.5 s. The vibration uses the held amplitude, so rows the
  pointer just left keep shivering and settle. Geometry only (displacement), C colour never reused → cannot smear.
- Still pointer: held = now → identical to HEAD.

Formula admission: neither idea uses a SATURATED family (`npm run -s upgrades:idea-usage`): photoconductive lag and string
damping are subject-native temporal ideas.
