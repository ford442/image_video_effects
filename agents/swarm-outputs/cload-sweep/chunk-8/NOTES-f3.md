# NOTES — chunk 8, fork f3

Renders: SwiftShader 256², SRC=img, saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 unless stated. "Read alone" = normal vs
NOFB=1 (C stays zero → held = now → deficit 0), MPATH pointer sweep, 40 frames at tEnd 0.66 (60 fps step) and 4.0 (10 fps step).

## quantized-ripples — band (-129,-128], rg 1
- Idea 5 drying wet trail (C read, per texel, state): held crest wetness, real-time τ 0.6 s, validity tag + dt ≤ 0.5 s; deficit
  drawn after ACES (×(1−0.22·wet), saturation ×(1+0.3·wet)). Idea 6 wet-film glint: +0.07·wet·max(lit,0) after ACES.
- A packing: (heldWet, clock, 0, −128.5). writeTexture alpha/depth unchanged.
- HEAD vs NEW at defaults (still pointer): 9.6 % px >1/255, 1.2 % >4/255, meanAbs 0.0014, meanL 0.498→0.496 (wake behind the
  pointer's animated rings).
- Read alone, pointer sweep 0.25,0.4→0.75,0.6: 60 fps 32.5 % / 9.9 % px (meanAbs 0.0056, meanL 0.498→0.493); 10 fps 9.7 % / 1.4 %.
  Wet streak along the pointer path plus wakes behind each crest; no stepped copies.
- Click ripples: 0 % in the stock harness (RIPPLES holds a constant age, so rings never move); expected to show on real clicks.
- Frame N vs N−1: NEW 46.7 % vs HEAD 46.1 % (HEAD's rings animate). Zero-C frame 1 = HEAD (0.0 %).
- Seeds (NEW f3 seeded vs unseeded): magenta, warm, in-band −128.5 stale clock, neighbour band −129.5: all 0.0 %.
- T0=600 + loud audio + pressed pointer sweep: no NaN, meanL 0.478 (HEAD 0.489).
- Sliders (pressed pointer): p0 97.4 %, p1 0.0 %, p2 13.2 %, p3 0.0 %; dead-slider gate PASS. p1/p3 shape click ripples only (as HEAD).
- Timing (load ~20, noisy): 256² paired median 1.23 (copy 1.20); 384² 0.90 (copy 0.94).
- Gates 4/4.

## fiber-optic-weave — band (-130,-129], rg 1
- Idea 3 plucked-fibre ring-down (C read, per texel, state): held pluck amplitude, τ 0.5 s, validity as above; the deficit adds a
  travelling bend wave (HEAD's pluck wave form, 1.27 Hz in time) ×0.045 to the fibre offset. Idea 4 ring-down bend leakage: the
  ringing bend's curvature leaks orange light, added after ACES (×0.35·glow).
- A packing: (heldPluck, clock, 0, −129.5); HEAD stored pre-ACES RGB + alpha there (header said "display RGBA"), unread.
- HEAD vs NEW at defaults (still pointer): 0.0 %.
- Read alone, pointer sweep 0.25,0.3→0.75,0.7: hover 60 fps 20.9 % / 5.5 % px, 10 fps 4.2 % / 0.9 %; pressed 60 fps 34.0 % /
  20.9 % (meanL 0.550→0.555), 10 fps 10.1 % / 4.2 %. The released fibres wobble (visible on the disc edges) and leak a faint
  orange lattice along the swept rows.
- Frame N vs N−1: identical to HEAD (50.4 %). Zero-C frame 1 = HEAD.
- Seeds: all four 0.0 %.
- T0=600 + loud audio + pressed sweep: no NaN, meanL 0.583 (HEAD 0.580).
- Sliders: 91.5 / 75.1 / 74.5 / 44.1 % px; dead-slider gate PASS.
- Timing (load ~20, noisy): 256² 0.90 (copy 1.59); 384² 0.90 (copy 0.55).
- Gates 4/4.

## Open calls (not fixed)
- quantized-ripples: Damping and Decay Mode do nothing without click ripples (HEAD behaviour).
- fiber-optic-weave: uv lacks the half-texel offset; the header's "display RGBA" A packing was wrong in HEAD (it stored pre-ACES RGB).
- Both reads are pointer-driven (quantized-ripples also shows a small wake around the still pointer's rings).
