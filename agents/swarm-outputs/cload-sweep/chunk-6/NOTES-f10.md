# NOTES f10 — chunk 6: cyber-focus (A.a band (-103,-102])

All renders 256², SRC=img (plus SRC=tex where noted), defaults 0.3,0.5,0.4,0.5, mouse 0.5,0.5, audio 0.3,0.2,0.1.

## Idea 3 — P-frame skip macroblocks (THE READ)
- Same-texel `textureLoad(dataTextureC, gid, 0)`, executed only for skipped blocks outside the aperture.
- Per 8-px macroblock and per 12 Hz GOP slot (real time), a block skips if hash < 0.6·glitch·blockMask·(1 − scanPacket):
  it shows last frame's SHOWN display colour (mixed by focusMask, after ACES). Scan packets are keyframes (never skip).
- A packing (changed): A = shown display RGB + A.a = −102 − 0.99·fract(t/8) (band tag + clock). Valid only for tag in
  (−103,−102] and dt ≤ 0.5 s. HEAD's A (linear pre-ACES colour) was unread; writeTexture (ACES RGB + defocus alpha) and
  depth are unchanged.
- **Rescue (own design):** the first version copied along a ±2 px motion vector. Re-applied on every frame of a slot, it slid
  the tile content and hatched it with diagonal streaks (13.7 % px). Changed to a zero-vector skip: the tile freezes cleanly.

## Idea 4 — focus peaking
- Two live taps (right, down) inside the in-focus pool only; gradient smoothstep(0.08, 0.2) → thin cyan trace at ≤ 0.35.
- Alone (frame 1, C zero): 0.3 % px on the smooth default photo, 5.4 % on the textured source.

## Measurements (px > 4/255)
| Check | Result |
|---|---|
| HEAD vs NEW @40 (img / tex) | 6.5 % / 11.8 %, meanL 0.511 → 0.513 |
| Read alone (NOFB), still pointer, 60 / 10 fps step | 6.7 % / 6.1 % — frozen tiles of the moving scan packets and toggling glitch blocks |
| Read alone, pointer sweep (0.3,0.4)→(0.7,0.6), 60 / 10 fps | 7.5 % / 6.8 % — tiles lag behind the aperture |
| Frame N vs N−1 (HEAD → NEW) | 28.8 % → 25.5 % (frozen tiles change less often) |
| Frame 1 (zero C) vs HEAD | 0.3 % (peaking only) |
| Seeds at frame 3 vs no seed: magenta; in-band −102.5 (stale clock); out-of-band −103.5 | 0.0 % / 0.0 % / 0.0 % |
| T0=600, audio 1,1,1, mouse down | no NaN, meanL 0.507 → 0.509 |
| Sliders 0→1 (p1..p4) | 83.0 / 43.6 / 61.2 / 58.4 % px; dead-slider gate PASS |

A still photo cannot smear: a tile holds at most one 83 ms slot, then refreshes from the live picture (gain 1 per copy, no
accumulation, no fade-in).

## Timing (paired median NEW/HEAD, HEAD-copy control in brackets) — NOISY, load average 23–27
- 256²: 1.04 (0.75).
- 384²: 1.58 (0.99), then 0.83 (1.08) and 1.01 (1.40). The extra work is one load on skipped blocks and two taps in the
  pool, so the 1.58 is noise; please re-time on a quiet box.

## Gates
precommit ✅, naga-wasm ✅, dead sliders PASS, extraBuffer PASS. rg `textureLoad(dataTextureC` = 1.
JSON: one description sentence + `"temporal"`; params byte-exact.

## Open calls (HEAD behaviour, not fixed)
- `glitchOffset` uses `time` directly with mids in the rate (`time*(4+mids*3)`), so the block toggles jump with mids.
- The in-focus pool returns the source pixel without the ACES that the rest of the frame gets (header says so by design);
  writeTexture applies ACES to everything, so the pool is tone-mapped once there.
