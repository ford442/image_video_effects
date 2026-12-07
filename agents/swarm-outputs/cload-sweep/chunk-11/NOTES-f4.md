# NOTES — chunk 11, fork f4 (256², JSON defaults; diffs px>1/255 (px>4/255))

## quantum-superposition (0.5,0.7,0.2,0.3, SRC=img) — band (-191,-190]
- C read: Idea 4 "quantum Zeno trail" — same-texel `textureLoad(dataTextureC, coord, 0)`; A.r = held observation
  (1 − stability), held = max(now, prev·exp(−dt/0.35 s)), valid only in band and dt ≤ 0.5 s. Drives the glitch test /
  displacement / block size via stability' = 1 − held (state only, no colour reused).
- Idea 5 "interference cross-term": + 0.7·√(w(1−w))·√(I₁I₂)·cos φ in glitch blocks (bright/dark beats).
- A packing: (held obs, 0, 0, −190 − 0.99·fract(t/8)); writeTexture/alpha/depth = HEAD. HEAD's A (display RGB) was unread.
- HEAD vs NEW defaults: 44.4% (31.0%), meanAbs 0.016, meanL 0.618→0.615 — all Idea 5 (read alone with a still pointer 0.0%).
  Idea 5 is a broad change within the glitch blocks (chaos 0.7 covers most of the frame); meanAbs < 0.02.
- Read alone, moving pointer (MPATH 0.2,0.3→0.8,0.7): 60 fps step 51.7% (44.4%); 10 fps step 43.4% (37.5%). Clean, collapsed
  trail behind the pointer, with the existing decoherence fringes on its decaying edge.
- N vs N−1: HEAD 96.7% (77.6%), NEW 96.8% (79.1%) — glitch blocks re-roll every 0.1 s on HEAD.
- Zero-C: frame 1 differs only by Idea 5. SEEDC magenta / own-band stale (−190.5, −190.02) / neighbour band: 0.0% at f3, f10.
  Two NEW runs identical. HEAD has no extraBuffer state.
- T0=600, audio 1,1,1, pressed moving pointer: nan 0, meanL 0.631 (HEAD) / 0.620.
- Sliders min→max px>1/255: 66.1 / 64.8 / 68.4 / 39.5%, no NaN.
- Timing (load 16–22, noisy): paired median 1.05–1.34 at 256 (control 1.06–1.15), 1.11–1.16 at 384 (control 1.01–1.30).
- Gates 4/4. Open calls: HEAD tone-maps twice (A got single ACES, writeTexture double); `floor(time*chaosSpeed)` jumps with
  the speed slider.

## gen-stardust-nebula (0.4,0.5,0.4,0.3, gen) — band (-192,-191]
- Idea 3 "flare stars": 25% of proto-stars flare every 3 s at their own phase, 50 ms rise + exp decay τ 0.15 s; white core
  + Hα-pink ionization halo (edge-windowed in its star cell).
- C read: Idea 4 "recombination afterglow" — same-texel textureLoad; A.r = held ionization (Hα emission + flare-halo
  ionization), held = max(now, prev·exp(−dt/0.5 s)), valid only in band and dt ≤ 0.5 s. Deficit (held − now)·0.9 mixed
  toward Hα crimson in display space after ACES, writeTexture only.
- A packing: (held ion, 0, 0, −191 − 0.99·fract(t/8)); writeTexture colour/alpha/depth otherwise HEAD.
- HEAD is static at defaults (N vs N−1 0.0%). NEW vs HEAD @40f: 2.9% (2.0%), meanAbs 0.0012, meanL 0.714→0.714.
  NEW N vs N−1: 2.6% (1.6%) — flares, no strobe.
- Read alone (NOFB): 60 fps step 0.8% (0.6%); 10 fps step 2.0% (1.4%) — crimson halos lingering after flares. Pressed
  pointer drag (shifts the whole nebula): 60 fps 21.7% (13.6%), 10 fps 2.2% (1.3%).
- Zero-C frame 1: 0.9% (0.4%) (flares only). SEEDC magenta, warm 0.8,0.1,0.2, own-band stale: 0.0% at f3.
- T0=600 + loud + mouse down: nan 0, meanL 0.735 = HEAD; 2.3% (1.7%) vs HEAD.
- Sliders min→max: 97.4 / 100 / 3.0 / 6.1%, no NaN (Star Field and Gas Drift were already weak on HEAD).
- Timing (load 16, noisy): paired median 1.07 / 1.24 / 0.94 (controls 1.09 / 0.94 / 1.08).
- Gates 4/4. Open calls: HEAD tone-maps twice (aces then acesToneMap ×1.1) → very pale picture, which also mutes both new
  ideas; HEAD is static at defaults (drift term tiny), so the read needs flares, bass or a pressed drag.
