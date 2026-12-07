# NOTES — chunk 8, fork f9

All renders: SwiftShader 256², SRC=img, JSON defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. "60 fps step" = 40 frames
tEnd 0.66; "10 fps step" = 40 frames tEnd 4.0. "Read alone" = NEW vs the same NEW with NOFB=1 (C stays zero).

## cyber-halftone-scanner (band (-141,-140], tag -140.5)
- **Idea 5, latent drum charge (C read).** `textureLoad(dataTextureC, vec2<i32>(0, coord.y), 0)`: the beam excitation
  (scanLive + glitch + burst) depends only on the row, so state is per row and one texel per row is read (cost; see timing).
  A = (held beam excitation, clock = time mod 8 s, 0, -140.5). Held = max(now, prev·exp(-dt/0.3 s)); history only with the tag
  in band and 0 < dt ≤ 0.5 s. The deficit (held − now) makes hard dots linger (`hardAmt += 0.8·wake`) and adds a cyan phosphor
  wake after ACES (`+ (0.25,0.9,1.0)·0.32·wake·(0.35 + 0.65·coverage)`). writeTexture keeps HEAD's display colour and semantic
  alpha; depth unchanged.
- **Idea 6, dot gain.** threshold → t + 0.06·t(1−t) (Murray–Davies spread, zero at paper and solid). First try at 0.12 moved
  meanAbs 0.037 / meanL +0.036 — halved. Alone (HEAD vs NOFB): 43.0 % px >1/255, 31.6 % >4/255, meanAbs 0.0154,
  meanL 0.439 → 0.453 (the dots are lit colour, so more ink area = brighter).
- **Read alone:** 60 fps 31.9 % / 24.1 % px (>1, >4/255), meanAbs 0.0064; 10 fps 48.1 % / 24.6 %, meanAbs 0.0068. It is a
  cyan haze trailing the sweep (the beam moves 0.56 screen/s at defaults, so the wake spans the rows passed in the last ~0.6 s).
  At Scan Speed 0 the beam is still → held = now → 0.
- **HEAD vs NEW:** 10 fps 67.4 % / 45.8 % px, meanAbs 0.0206, meanL 0.439 → 0.459. Frame 1 vs HEAD = dot gain only
  (46.9 % / 34.1 %, meanAbs 0.0163).
- **Frame N vs N−1:** HEAD 82.2 %, NEW 84.6 % (the interlaced field and lamp dropout already change every frame).
- **Seeds (NEW frame 3 seeded vs unseeded):** 1,0,1,1 / 0.8,0.4,0.1,1 / own tag with stale clock (0.6,1.0,0,-140.5) /
  neighbour band -141.5 / -141.25: all 0.0 %.
- **T0=600, loud 1,1,1, mouse down:** nan 0; meanL 0.565 (HEAD 0.528: dot gain + loud treble boost); moving pointer 0.552.
- **Timing** (paired median NEW/HEAD, HEAD-copy control; load 20–22, noisy): per-texel read 1.38 (ctl 1.02) at 256² →
  switched to the per-row read (bit-identical output, 0.0 %): 1.17 (ctl 1.10) at 256², 1.12 (ctl 1.21) at 384².
- **Sliders (min→max, % px >1/255):** 82.6 / 93.3 / 53.7 / 92.3. Dead-slider gate PASS.
- **Gates:** precommit PASS (naga skipped, bindgroup compatible), naga-wasm PASS, dead sliders PASS, extraBuffer PASS; rg 1.

## biomimetic-scales (band (-142,-141], tag -141.5)
- **Idea 3, erector-muscle settle (C read).** `textureLoad(dataTextureC, global_id.xy, 0)`; A = (held lift force, held push
  angle, clock, -141.5), gaps write (0, 0, clock, -141.5). Every texel of a scale computes the same force, so the per-texel
  value is the scale's value. Held = prev·exp(-dt/0.45 s); if held > the live force, the scale keeps the held force and its
  held push direction (normal re-tilted from the stored local normal). Validity: tag in band, 0 < dt ≤ 0.5 s. HEAD's A
  (diff, spec, 1, alpha) was never read.
- **Idea 4, lateral-line pores.** On scale row floor(0.55·mix(10,60,ScaleSize)) every scale has a dark canal pore (r 0.09–0.14
  grid units) with a lit lip. Alone (HEAD vs NEW, still pointer): 0.4 % / 0.3 % px — a fine dotted line; small at 256²
  (a grid unit is ~7 px), larger in the app.
- **Read alone, pointer path (0.2,0.3)→(0.8,0.7):** 60 fps 27.3 % / 14.6 % px, meanAbs 0.0075, meanL 0.371 → 0.374 — a band of
  raised scales settling along the path; 10 fps (slow pointer) 4.6 % / 1.0 %. Still pointer: 0 %.
- **HEAD vs NEW (still pointer):** 0.4 % / 0.3 % px (pores only), meanL 0.371 → 0.370. Frame N vs N−1: 0.0 % (= HEAD).
- **Seeds:** magenta, warm, -140.5, -141.25: 0.0 %. A seed with THIS shader's own tag AND a matching recent clock
  (0.6, 1.0, 0, -141.5 at t 0.3) is accepted as own state (86.6 % px at frame 3, decays within ~1 s). Only this shader writes
  that band, so a real foreign C cannot hit it.
- **T0=600, loud, mouse down:** nan 0; meanL 0.371 (= HEAD); moving pointer 0.375.
- **Timing** (load ~21, noisy): 1.17 (ctl 1.16) at 256²; 1.32 (ctl 0.99) at 384² on 8 rounds, 1.11 (ctl 1.07) on 16 rounds.
- **Sliders:** 97.0 / 89.0 / 50.3 / 14.5 % px. Dead-slider gate PASS.
- **Gates:** precommit PASS, naga-wasm PASS, dead sliders PASS, extraBuffer PASS; rg 1.

## Open calls (not fixed)
- cyber-halftone-scanner: Scan Speed scales `time` directly (time×slider jump when dragged); the interlaced field steps per
  frame (`time*24`) — HEAD behaviour.
- biomimetic-scales: bass modulates the grid density, so with real audio the grid itself shifts and a held per-texel force can
  land on a neighbouring scale for a frame (bounded, decays); the gap branch keeps HEAD's 0.2× source.
