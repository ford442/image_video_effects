# BRIEFS — chunk 9, fork f3 (cyber-grid-pulse, neon-edge-diffusion)

## cyber-grid-pulse (band (-149,-148], tag -148.5)
**Frame graph.** Single pass, image effect. HEAD writes `writeTexture` = ACES(fc) display RGBA, and `dataTextureA` = fc,
the PRE-ACES HDR colour (the header says "ACES display RGBA": wrong; nothing reads A). Alpha = semantic (grid edge + capture
+ click glow + luma + bass + base alpha). Depth = source depth passed through. Not in multipassRegistry, no nextShader chain
(`grep -rn cyber-grid-pulse shader_definitions src/renderer/multipassRegistry.ts`: only its own JSON). Deterministic (two HEAD
runs 0.0 %); HEAD already rescued its extraBuffer spring (raw cursor), so no race.

**Idea card 5 — captured-cell phosphor release (C read).** Cells the radial pulse crest captures fill with quantised neon;
when the crest moves on, the cell's phosphor keeps glowing and decays (P1-style persistence, τ 0.3 s real time) instead of
snapping off. State in A: (held capture, clock = time mod 8 s, 0, tag -148.5). Per-texel `textureLoad(dataTextureC, gid, 0)`;
history valid only if A.a in band and 0 < dt ≤ 0.5 s. Only the deficit (held − now) is drawn, after ACES, in display space,
as a dimming cyan fill tinted by the cell's quantised level. A still photo: the crest animates by design, so the release
shows at defaults; nothing from the photo itself is held (held quantity = capture coverage, a subject quantity).
§12.1: native (Tron capture → phosphor release); not generic mix; cannot darken the frame (additive deficit, bounded ≤ 1).

**Idea card 6 — HUD corner brackets.** Captured cells light L-shaped corner brackets in their own cell (a lock-on reticle),
scaled by capture. Pure geometry on the existing cellId/fract(gridUV); no fetches.

## neon-edge-diffusion (band (-150,-149], tag -149.5)
**Frame graph.** Single pass. A = outCol = display RGBA (ACES emission + dither, alpha = semantic glow intensity); header
says "no history is read back". Depth = source depth softened by alpha. Not in a chain/registry. Deterministic.

**Idea card 6 — cursor-excited gas persistence (C read).** The cursor hotspot boosts (strikes) edges near the pointer and
ripples flash them; when the excitation leaves, neon gas de-ionises slowly: the held edge energy decays in real time (τ 0.35 s)
and the deficit (held − now) is drawn after ACES as a cooler, redder tail. Per-texel `textureLoad(dataTextureC, pixel, 0)`;
A = (held edge energy, clock, 0, tag -149.5). A static photo with a still pointer: edge constant → deficit 0 → stays sharp.

**Idea card 7 — overdriven white-hot core.** Where the undilated edge is strongest the tube is overdriven and its core
whitens (adds a neutral term before ACES, bounded by smoothstep on edgeC). No fetches.

**Formula admission:** neither idea uses a SATURATED family (`npm run -s upgrades:idea-usage`): persistence/decay and
reticle geometry are domain-native.
