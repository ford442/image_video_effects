# BRIEFS f10 — chunk 6: cyber-focus (A.a band (-103,-102])

## Frame graph
- Single pass, interactive-mouse, image effect (reads readTexture). Not in multipassRegistry, no nextShader in/out (coordinator
  triage at c3e3b68; `grep -rn cyber-focus shader_definitions src/renderer/multipassRegistry.ts` → only its own JSON).
- HEAD A = `finalColor` = LINEAR pre-ACES colour (≤ 4, incl. scan-packet glow), A.a = defocus alpha. Nothing reads A; C unread.
- writeTexture = ACES display RGB + defocus alpha. Depth = pass-through of readDepthTexture.
- C = this slot's previous A.

## Idea Card — Idea 3 (THE READ): P-frame skip macroblocks (codec temporal prediction)
- Subject: the glitched region is already modelled as a starving block codec (Idea 1, 8-px block-DCT). A real codec under
  bitrate starvation sends SKIP blocks: the decoder copies the block from the reference (previous) frame, displaced by the
  block's motion vector. The result is the classic stale/frozen macroblock: when the pointer moves the aperture, or the glitch
  blocks jump, starved blocks lag a beat behind as frozen tiles that drift a couple of pixels along their vector.
- Read: `textureLoad(dataTextureC, clamp(pix - mv, 0, res-1), 0)` — offset coord (integer motion vector ≤ 2 px per axis).
- Decision: per macroblock per GOP slot (12 Hz, real time): skip if hash < 0.6·glitch·blockMask·(1 − scanPacket); scan packets
  are keyframes (never skip), click clarity fronts suppress via focusMask. Only outside the aperture (weight = focusMask).
- Packing change (rule b): HEAD's A is pre-ACES linear; copying it into the HDR path would feed history before ACES. A becomes
  the SHOWN DISPLAY colour (post-ACES, incl. the skip copy) and the copy is mixed in display space after ACES.
  A.a = −102 − 0.99·fract(t/8) (band tag + frame clock). Validity: tag in (−103,−102] and dt ≤ 0.5 s, else no copy (zero C /
  foreign C / stale → frame shows HEAD).
- Bounds: a copy is a copy (gain 1 per skip) but a block only skips while its slot hash says so; next slot it refreshes from the
  live picture. Max persistence ≈ one slot (83 ms) at 60 fps; at 10 fps a slot ≈ one frame. No runaway, no fade-in.
- Static photo: blocks that skip copy the previous frame which equals the current one except where the glitch blocks toggle —
  so a still frame stays essentially HEAD; motion shows the lag. Smear impossible beyond one slot.

## Idea Card — Idea 4: focus peaking
- Subject: a focus aid (camera focus-peaking overlay): high-contrast edges INSIDE the in-focus pool are outlined in a thin cyan
  trace, the way a cyber viewfinder confirms focus. 2 extra live taps (right, down), inside the aperture only.
- Weak (≤ 0.35 blend), thresholded on gradient magnitude; the rest of the pool still returns the source pixel.

## §12.1
- Native? yes (codec skip blocks continue Idea 1's codec; peaking is a focus tool). Formula admission: macroblock-carry
  family is 16 files (not saturated); focus peaking not in the usage table.
- Cost: C load only on skipped blocks; peaking 2 taps only inside the pool.
