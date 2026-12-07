# NOTES f9 — chunk 6: gen-plasma-mandala, gen-sentient-plasma-silk-nebula-forge

All renders: 256², generative, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1. "Read" = NOFB=1 vs feedback on NEW.

## gen-plasma-mandala (band (-101,-100], tag -100.5)
- **Idea 8, recombination afterglow (THE READ):** same-texel `textureLoad(dataTextureC, coord, 0)` of state.
  A = (held emission E, clock = t mod 8 s, 0, -100.5). E_now = plasma-wave crests (smoothstep(0.45,0.85,plasma)·vignette)
  + cyclotron beads·0.5 + vortex cores + X-points + click fronts·0.6. E = max(E_now, E_prev·exp(−dt/0.3 s)), real time;
  valid only for tag in band and 0 < dt ≤ 0.5 s. Deficit (E − E_now) drawn violet-blue after ACES, writeTexture only.
  - Change from BRIEFS: vortex cores + X-points alone gave 0.0 %: at defaults the diocotron phase moves ≈ 0.03 rad/s
    (spin·1.7 − 0.6t nearly cancel). Adding the travelling plasma crests and the beads made it visible.
- **Idea 9, magnetic flux-surface contours:** thin lines on fract(field·7), fading outside the column. Alone ≈ 3.2 % px (frame 1).
- **A packing:** state (above). writeTexture RGBA (alpha = HEAD's coverage) and depth unchanged; nothing else reads A.

| check | result |
|---|---|
| HEAD vs NEW @40 (0.1 s step) | 4.5 % px>4, meanL 0.408 → 0.409 |
| read alone, 60 fps step (tEnd 0.66) | 5.8 % px>4 |
| read alone, 10 fps step (tEnd 4.0) | 2.4 % px>4: soft wakes behind the beads, no stepped copies (panel checked) |
| frame N vs N−1 | HEAD 32.2 % → NEW 33.6 % |
| frame 1 vs HEAD | 3.2 % (contours only; read adds 0) |
| seeds at frame 3 (magenta, warm, in-band −100.5 and −101.5 with stale clock) vs no seed | 0.0 % all |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.597 → 0.602 |
| sliders 0→1 | 80 / 53 / 100 / 97 % px, no NaN |
| timing paired median (control) | 256²: 1.26 (0.95), re-run 1.17 (1.02); 384²: 1.06 (1.00). Load 11–19. |

## gen-sentient-plasma-silk-nebula-forge (band (-102,-101], tag -101.5)
- **Idea 7, glow-discharge afterglow (THE READ):** same-texel `textureLoad` of state. A = (held glow G, clock, 0, -101.5).
  G_now = 1 − exp(−glow·0.12) (the volumetric core glow the march accumulates). G = max(G_now, G_prev·exp(−dt/0.35 s)), real
  time. Deficit smoothstep(0.02,0.25, G − G_now) drawn violet after ACES, writeTexture only.
  - Change from BRIEFS: the planned shuttle-heat hold (same-surface gated) showed 0.0 % at 60 fps — the silk rotates fast, so
    the same-surface gate drops almost every texel. The core glow is smooth across the frame, so a same-pixel hold has no edges
    to smear; it shows as thin faint violet trails behind moving strand edges.
- **Idea 8, embedded protostars:** sparse hashed star points on miss pixels (3-px cells, fixed in screen space, no twinkle),
  dimmed by the core glow. Alone ≈ 1.2 % px (HEAD vs NEW before the read).
- **A packing:** state (above). writeTexture RGBA and depth unchanged; nothing else reads A.
- **HEAD behaviour found:** at t ≈ 2–5 s and ≈ 20 s (Spindle Speed 0.5) the camera sits inside the fold SDF and every ray hits
  at once → a flat purple frame (stdL ≈ 0). The harness's default 4.0 s window falls in it, so measurements use T0=10.

| check (T0=10) | result |
|---|---|
| HEAD vs NEW @40 | 1.8 % px>4, meanL 0.679 → 0.680 |
| read alone, 60 fps step | 4.6 % px>4 |
| read alone, 10 fps step | 1.6 % px>4 (thin trails; panel checked) |
| frame N vs N−1 | HEAD 59.2 % → NEW 59.2 % |
| frame 1 vs HEAD | 0.1 % |
| seeds at frame 3 (as above) | 0.0 % all |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.462 → 0.462 |
| sliders 0→1 | 100 / 99 / 100 / 0 % (Color Shift: HEAD palette period 1 → identical endpoints), no NaN |
| timing paired median (control) | 256²: 1.36 (1.25, noisy), re-run 1.03 (0.96); 384²: 1.13 (1.03) |

## Gates (both)
precommit 2/2, naga-wasm 2/2, dead sliders AUDIT PASS, extraBuffer AUDIT PASS; rg `textureLoad(dataTextureC` 1 each.
JSON: one description sentence + "temporal" each; params byte-exact.

## Open calls (not fixed)
- silk forge: flat frame while the camera is inside the SDF (t ≈ 2–5 s, ≈ 20 s at defaults); Color Shift endpoints identical;
  `time*Spindle Speed` jumps when the slider moves.
- mandala: the diocotron vortex cores are almost stationary at defaults (spin and the −0.6t term cancel); in-shader ACES then
  the present gamma as everywhere.
- Both: the gates rewrote reports/*; left for the coordinator.
