# NOTES f3 — chunk 5: gen-neural-fractal-hdr, gen-stellar-mycelium-overdrive

All renders 256², generative, JSON defaults, mouse 0.5,0.5,0, audio 0.3,0.2,0.1. "Read" = same NEW file with NOFB=1 vs normal.
60 fps step = 40 frames tEnd 0.66; 10 fps step = 40 frames tEnd 4.0. Scratch: `<S>/c5f3/`.

## gen-neural-fractal-hdr (band (-69,-68], tag -68.5)
- **Idea 6 — refractory afterhyperpolarisation (THE READ).** The base fractal eval exports the forward-pass wavefront
  activation (Idea 4, before the bass gain) via a `var<private>`. Same-texel `textureLoad(dataTextureC, coord, 0)`:
  W = max(wave, W_prev·exp(−dt/0.35 s)), real time (clock in A.g). The deficit W − wave (smoothstep 0.05..0.6) darkens
  the display colour by up to 40 % and adds a deep-blue tint (0.02, 0.05, 0.16): a cool refractory wake behind the
  wavefront. Display space, writeTexture only.
- **Idea 7 — synaptic sparks.** vein (Idea 3) × wave (Idea 4) × 1.6, white-hot HDR, in the base eval only. No extra cost.
- **A packing:** A was raw HDR (hdrFinal, exposure) that nothing read. Now state: (W held, clock mod 8 s, exposure, −68.5).
  writeTexture packing and alpha (exposure + 0.1), depth (0) unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 11.7 % px>4, meanL 0.595 → 0.596 |
| Sparks alone (NOFB vs HEAD) | 7.0 % |
| Read alone @60 fps | 7.9 % px>4 (meanL 0.554 → 0.552) — arcs trailing the wavefront |
| Read alone @10 fps | 4.7 % (meanL 0.597 → 0.596) |
| N vs N−1 | 62.4 % (HEAD 59.5 %: the field animates) — no new strobe |
| Frame 1 (zero C) vs HEAD | 7.2 % = the sparks only |
| SEEDC 1,0,1,1 and an in-band seed (tag −68.5, stale clock) at f3 / f8 | 0.0 % vs no seed |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.57 → 0.57 |
| Slider sweep (each 0→1) | 98.6 / 100 / 100 / 99.7 % px, no NaN |
| Timing 256 / 384 (copy control) | 1.14 (1.17) / 0.98 (1.05) — within noise |

## gen-stellar-mycelium-overdrive (band (-70,-69], tag -69.5)
- **Idea 5 — phosphorescent pulse wake (THE READ).** Same-texel load. P = max(pulse, P_prev·exp(−dt/0.4 s)) on hits only,
  accepted only on the same surface (|depth − C.b| < 0.02), tag in band and dt ≤ 0.5 s. Deficit (smoothstep 0.1..0.7)
  adds a soft green-white (0.35, 0.6, 0.4)·0.35 after ACES, writeTexture only.
- **Idea 6 — cosmological redshift of far sheets.** Hit colour × mix(1, (1.2, 0.85, 0.65), smoothstep(3, 8, t)·0.6).
- **A packing:** A was a copy of the display RGBA that nothing read. Now state: (P held, clock mod 8 s, depth, −69.5).
  writeTexture packing (ACES display, alpha = coverage/glow) and depth unchanged.

| Check | Result |
|---|---|
| HEAD vs NEW @40 | 31.9 % px>4, meanL 0.551 → 0.556 |
| Redshift alone (NOFB vs HEAD) | 15.5 % |
| Read alone @60 fps | 17.6 % (meanL 0.548 → 0.554) — soft bands trailing each pulse along the strands |
| Read alone @10 fps | 18.7 % (real-time decay: the same picture at both rates) |
| N vs N−1 | 87.7 % (HEAD 87.6 %: pulses + fBm warp move every frame) |
| Frame 1 (zero C) vs HEAD | 15.6 % = the redshift only |
| SEEDC 1,0,1,1 and in-band seed at f3 / f8 | 0.0 % vs no seed |
| T0=600, audio 1,1,1, mouse down | NaN 0, meanL 0.706 → 0.712 |
| Slider sweep (each min→max) | 99.4 / 85.2 / 100 / 36.9 % px, no NaN |
| Timing 256 / 384 (copy control) | 0.94 (1.01) [an earlier noisy run: 1.25 (1.42)] / 1.19 (1.06) |

## Gates
precommit 2/2, naga-wasm 2/2, dead sliders AUDIT PASS, extraBuffer AUDIT PASS (reports/ rewritten by the gates: left alone).

## JSON
One description sentence each; `"temporal"` appended to features. Params byte-exact.

## Open calls (HEAD behaviour, not fixed)
- neural-fractal-hdr: `iterations` (zoom_params.z) also drives the tone-map exposure; `color_speed` also drives bloom
  intensity — sliders double up. Bloom costs 12 extra fractal evaluations per pixel (the shader is the slowest in the set).
- stellar-mycelium: the fBm warp uses `u.config.x` directly and the pulse phase uses `time * pulse_speed` (time*slider jump).
- Both: the in-band seed test could only use a stale clock (SEEDC cannot forge the clock), so it shows rejection, not decay.
