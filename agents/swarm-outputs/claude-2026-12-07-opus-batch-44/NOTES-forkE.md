# NOTES fork E
Gates: precommit OK, naga-wasm OK, dead sliders PASS, extrabuffer PASS (both files).
SVB: static default diff vs HEAD 16% px >2/255 (veil), meanL 0.451->0.455; SHIFT=4 pan (video proxy) 29% px moved, meanL 0.434->0.441; 1-frame (zero C) meanL == 40-frame (0.182 harness).
CS: MPATH 0.3,0.4 -> 0.6,0.6: 15.9% px moved vs HEAD (mostly fringes), meanL 0.624->0.622; scar alone (moving vs static end pointer) 0.29% px brighter >8/255, visible as fading ghost lines of the star.
Timing (mr_ab 384, 2 rounds, noisy shared box): CS p25 0.80/0.92; SVB p25 0.90/1.06. HEAD-copy control run failed (control path error), not repeated.
No rescues. JSON: description appended, `temporal` added; params untouched. Upgraded: + 2026-12-07.
