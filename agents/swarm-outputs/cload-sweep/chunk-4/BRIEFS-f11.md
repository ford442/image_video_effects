# BRIEFS f11 — chunk 4 extras: scan-distort-gpt52 (A.a band (-63,-62])

## Frame graph
- Single pass. Not in multipassRegistry; the only definition is shader_definitions/distortion/scan-distort-gpt52.json (no nextShader).
- HEAD A = writeTexture = (toSrgb(ACES(color)), alpha) — display RGBA (an in-shader gamma on top of the present blit's: batch-42 double-gamma open call, left alone). alpha = saturate(effect strength). Depth = pass-through of readDepthTexture.
- C = this shader's own A from the previous frame (HEAD never read it). Nothing else reads this A, so A may become state; writeTexture keeps HEAD's packing and alpha.
- The picture moves every frame by itself at defaults: three band jitters (sin(time·7/5.3/8.1)), block jitter, the scan-head tear and the rolling raster.

## Idea Card 6 — P22 phosphor decay of torn lines (THE READ)
- Subject: on a real CRT, when a line tears/jitters sideways, the phosphor dots where the picture WAS keep glowing for tens of ms; P22 red decays slowest, blue fastest. So every torn/jittered edge drags a short warm afterglow behind its last position.
- State: A.rgb = held picture H (the torn source picture in display space, before scanlines/grain/grade: trace-free), A.a = -62 - 0.99·fract(t/8) (band tag + frame clock; rgba32float).
- Read: exact same-texel `textureLoad(dataTextureC, pixel, 0)`. Valid only if A.a in (-63,-62] and dt in (0, 0.5] s; otherwise H = picture now (no fade-in, no latch).
- H_c = max(pic_c, H_prev_c · exp(-dt/τ_c)), τ = (R 0.12, G 0.09, B 0.04) s — real time, gain < 1, bounded by max().
- Draw only the deficit d = H − pic (≥ 0), thresholded, added in display space at the very end, writeTexture only. A static picture (no jitter) has d = 0: no smear.
- §12.1: subject-native (CRT phosphor), formula family "per-channel lag / held-glow deficit" (§12.9 I history of a subject quantity), not SATURATED.

## Idea Card 7 — beam-current spot growth
- Subject: the electron beam spot grows with beam current, so bright lines get FATTER and dark lines stay thin (the scanline gaps close in highlights).
- Form: the scanline profile `scan` is sharpened toward thin crests in the dark (pow > 1) and widened in the light (pow < 1) using the picture luma already sampled. No extra texture fetches.
- Visible at defaults wherever the raster is (Scan Intensity 0.6).
