# NOTES — chunk 10, fork f7 (kimi_spotlight, iso-hills)

Harness: `agents/mr_render.mjs`, SRC=img, 256², defaults unless stated. Scratch: `/tmp/claude-0/s/348013241724/scratchpad/c10f7/`.

## kimi_spotlight — band (-177,-176], tagclock = -176 − 0.99·fract(t/8)
- **RESCUE (HEAD proof).** The spring lived in extraBuffer[133..138] (zeroed every frame, written by thread (0,0) mid-dispatch).
  Two identical HEAD runs with a moving pointer differ on 28.0 % px, with torn vertical bands (`PROOF-kimi-head-race.png`). With a
  still pointer at (0.25,0.3) HEAD's spot sits at ≈(0.41,0.43), never on the cursor. Now the spring position and velocity are in
  C texels (0,0)/(1,0). Every thread runs the same k=36, c=12 integration, with dt from the C clock clamped to 0.1, and the spring
  snaps to the target when history is invalid. NEW moving-pointer runs ×2: 0.0 %. The spot now sits on the cursor: HEAD vs NEW
  with the pointer at (0.25,0.3) is 83.7 % px >4/255, meanL 0.358→0.317. The default picture is unchanged by the rescue
  (pointer 0.5,0.5).
- **Idea 3, retinal persistence (C read, per texel).** Held beam coverage R = max(spotBody, R_prev·e^(−dt/0.3)) in A.r. The
  deficit ×0.6 is added to `reveal`, so the wake shows the live photo (a mask, no colour reuse, no smear). It is 0 with a still
  beam. Read-alone on the moving pointer: 10 fps step 9.4 % px >4/255 (meanAbs 0.003); 60 fps step 3.9 %.
- **Idea 4, Purkinje shift.** The surround grey is 0.6 scotopic (0.10,0.50,0.40), tinted (0.90,0.97,1.10). At defaults it moves
  36.7 % px >4/255 but meanAbs is only 0.0070 (meanL 0.364→0.362): **listed as a broad gentle change** (> 3 % px > 4/255).
- **A packing:** STATE (heldBeam,0,0,tagclock); (0,0) = (pos,0,tag) and (1,0) = (vel,0,tag). writeTexture stays ACES display
  RGBA, alpha and depth unchanged.
- **Checks.**
  - Zero-C frame 1 equals the HEAD picture except for Purkinje (no fade-in).
  - SEEDC magenta and own-tag-stale-clock: 0.0 % at frame 3.
  - Frame N vs N-1 (moving pointer): 52.5 % >4/255, the beam moving.
  - T0=600 with audio 1,1,1 and a pressed moving path: finite, meanL 0.34–0.49, no NaN.
  - Sliders: all 4 alive.
- **Timing (384², 15×20, paired median):** 1.12, control 0.99. An earlier run at load 22 gave 1.40 / control 1.01 (noisy).
- **Gates:** precommit ✓, naga-wasm ✓, dead-slider PASS, extraBuffer audit PASS (no extraBuffer use remains).
- **Open calls:** the click pulse `sin(time*10)` is a time*slider-free strobe; left as is.

## iso-hills — band (-178,-177], tagclock = -177 − 0.99·fract(t/8)
- **Idea 3, snowpack hysteresis (C read, per texel).** Held snow S = max(snowNow, S_prev·e^(−dt/1.5)) in A.r. The deficit ×0.7
  ×(1−haze) mixes toward shaded snow (acesTone(snow·shade·1.15)) after ACES.
  - Read-alone, defaults: 0.8 % px. The snow line moves only by terrain drift and rain at bass 0.
  - Audio 0.6,0.3,0.2: 2.1 % (10 fps step), 1.9 % (60 fps step). Audio 1,1,1: 2.6 %.
  - It is confined to the snow caps.
- **Idea 4, draining floodwater (C read, same texel).** Held carve W = max(mouseCarve·10 + drop-crest water, W_prev·e^(−dt/0.8))
  in A.g. The deficit ×0.6 is a blue film plus a sky glint, after ACES.
  - Press-only. Water-alone on the pressed path: 17.5 % px (10 fps), 12.5 % (60 fps).
  - The harness's RIPPLES have a constant age, so drop water cannot be shown there: 0 % (mechanism same as the press path).
- **A packing:** STATE (heldSnow, heldWater, 0, tagclock). HEAD's raw-relief A was read by nothing.
- **Checks.**
  - HEAD vs NEW at defaults: 0.6 % px, meanL 0.513→0.514.
  - Frame 1 vs HEAD: 0.0 %.
  - SEEDC magenta and own-tag-stale: 0.0 %.
  - Determinism: 0.0 %.
  - Frame N vs N-1 (press path): 4.4 %.
  - T0=600 loud with press and ripples: finite, meanL 0.57.
  - Sliders: all 4 alive.
- **Timing (384², 15×20, paired median):** 1.13, control 0.96.
- **Gates:** 4/4.
- **Open calls:** the ripple carve scales with smoothness (default 0), so it is dead at defaults; HEAD feature, left as is.
