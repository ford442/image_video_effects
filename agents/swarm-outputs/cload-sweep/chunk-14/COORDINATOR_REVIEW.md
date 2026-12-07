# Coordinator review — opus/cload-sweep-14 (LIST rows 278–285, files 261–267 of 267)

HEAD is origin/main 51cabea (main has not moved, so there was nothing to merge). Row 279 (poincare-tiling-map) was excluded at freeze (intermediate pass). Triage: none of the 7 reads C (literal or helper), none is in multipassRegistry or a nextShader chain.

**Method.** Same as chunks 2–13: every file rendered at HEAD and NEW (SwiftShader, 256²) at the saved defaults, mouse 0.5,0.5, audio 0.3,0.2,0.1 — frames 40 vs 39 at a 0.1 s step; frame 1 with zero C; a magenta foreign seed at frame 3; T0 = 600 with loud audio and mouse down (no NaN in any of the 14 renders). NEW frame 3 with vs without the magenta seed is 0.0% in all 7 files. Pointer-, beat- and cut-driven reads were measured by the forks with harness copies (NOFB isolation at 60 and 10 fps steps; MPATH sweeps; SRCCUT for pp-tone-map); see NOTES-f1…f4. The coordinator re-checked color-blindness after its trim (defaults 0.0% vs the fork version, MPATH sweep read 6.6% px, seed 0.0%).

**Timing.** All 7 re-timed on a quiet box after the forks finished: interleaved, 10 rounds × 4 frames, paired median vs HEAD, byte-identical HEAD-copy control; pp-tone-map and color-blindness again at 16 rounds (timing.txt).

| file | 256² | 384² |
|---|---|---|
| chromatographic-separation | 1.11 (ctl 0.97) | 1.14 (ctl 0.93) |
| neon-flashlight | 1.18 (ctl 1.03) | 1.22 (ctl 1.05) |
| pp-tone-map | 1.31 (ctl 1.00); 16 rounds 1.30 (ctl 0.96) | 1.29 (ctl 1.02); 16 rounds 1.30 (ctl 1.04) |
| rainbow-vector-field | 1.14 (ctl 0.99) | 1.13 (ctl 1.00) |
| color-blindness | 1.24 (ctl 1.00) after coordinator trim (fork version 1.35–1.41) | 1.27 (ctl 0.98) |
| light-leaks | 1.27 (ctl 1.01) | 1.30 (ctl 1.02) |
| venetian-blinds | 1.26 (ctl 1.01) | 1.18 (ctl 0.95) |

## Verdicts

| # | file | C-read idea | other idea | rescue / fix | verdict |
|---|---|---|---|---|---|
| 278 | chromatographic-separation | drying wet band: paper behind the solvent front stays damp, held wetness in A (τ 0.7 s), drying deficit as a cool darkening after ACES | coffee-ring tide mark | fork: none | PASS. Shows at defaults (the front travels): NEW N−1 vs N 10.1% px >4/255 vs HEAD 4.7% |
| 280 | neon-flashlight | glow-in-the-dark charge: beam-lit edges/catch/ribs charge a phosphor coat (τ 0.5 s), afterglow deficit after ACES | phosphor decay hue (green → blue) | fork: charging from the full-frame sweep rings washed 65% px → beam-lit terms only | PASS. Pointer-driven (15.4% px at 60 fps); 0.0% with a still pointer |
| 281 | pp-tone-map | eye-adaptation lag: adapted level in C (0,0), metered by thread (0,0); τ 0.35 s brightening / 1.1 s darkening; bounded ±1.5-stop gain | Purkinje shift while dark-adapting | none | PASS at budget (1.30 / 1.30 at 16 rounds). Identical to HEAD on a still frame; shows on cuts (meanAbs 0.09–0.11 three frames after a ×2.5 / ×0.35 cut). The gain enters before tone mapping; accepted as a bounded exposure state, not stored colour (chunk 9 / 13 rule) |
| 282 | rainbow-vector-field | crest phosphor wake: held crest value (τ 0.22 s) cools from white to the local hue after tone mapping; fetch gated to the window behind the crest | crest–spoke crossing glints | none | PASS. Shows at defaults: read alone 14% px at 60 and 10 fps steps; glints 3.9–5.6% px |
| 283 | color-blindness | seam wipe wake: held divider x in C (0,0) chases the pointer (τ 0.12 s); the swept strip ramps between the two views | lost-colour fringe on the simulated side | coordinator: fork version timed 1.35–1.41; ghost divider dropped and wake + fringe made branch-free (SwiftShader paid for the untaken uniform branch: state alone 1.06) → 1.24 / 1.27; identical at defaults (0.0%), 0.6% px under a sweep (the ghost) | PASS. Pointer-driven: read alone 6.6% px >4/255 on a 0.66 s sweep |
| 284 | light-leaks | emulsion fog memory: held leak exposure (τ 0.5 s), deficit as red-shifted fog screened after ACES | perforation beads on the rebate streak | none | PASS at budget (1.27 / 1.30). Weak at defaults (slow drift: 0% px >4/255); 41.7% px at 60 fps when the pointer moves the leaks |
| 285 | venetian-blinds | ladder cascade: per-row slat openness in A column 0, read one texel per row; lag grows down the tape (τ 0.05 → 0.45 s); drives geometry, not colour | tilt shading of each slat face | none | PASS. Pointer- or beat-driven (83% / 58% px at 60 fps); 0% with a still pointer. Tilt shading 29% px >1/255, 0% >4/255 |

No rescues this chunk (no file uses extraBuffer spring state; every HEAD rendered identically twice). One coordinator fix: the color-blindness cost trim.

## Open calls (listed, not fixed)
- Weak or conditional reads: light-leaks (slow default drift; pointer moves the leaks), pp-tone-map (cuts or brightness changes only; identical to HEAD on a still photo). Pointer-only: neon-flashlight, color-blindness, venetian-blinds (also beat-driven). Shows at defaults: chromatographic-separation, rainbow-vector-field.
- At budget: pp-tone-map 1.30 / 1.30 (HEAD is a ~3 ms pass; the C(0,0) fetch alone costs ~1.2 and the meter tap count made no difference), light-leaks 1.27 / 1.30.
- Broad changes: venetian-blinds under pointer moves (83% px at 60 fps; geometry only, settles to HEAD); light-leaks under pointer moves (41.7%); pp-tone-map right after a cut (by design, decays in ~1–2 s).
- pp-tone-map: the adaptation gain enters before tone mapping; accepted because it is a bounded exposure offset (±1.5 stops, ±3 stops of tracking), not stored colour (same rule as film-cross-process in chunk 9 and spec-spherical-harmonics-light in chunk 13).
- color-blindness: coordinator trim (above). On SwiftShader an untaken uniform branch still cost ~0.15–0.2 of HEAD on this cheap pass; the branch-free form keeps both ideas.
- Own-format seeds with a matching clock are accepted by design and clear within ~2 s (color-blindness ~0.7 s, pp-tone-map ~2 s, rainbow-vector-field by frame 10, chromatographic-separation, venetian-blinds).
- HEAD issues: chromatographic-separation rotation slider spans a full turn (endpoints coincide) and its JSON param names (viscosities, temperature) do not match what the shader drives; venetian-blinds Phase Shift endpoints coincide (0 and 1 are a full slat period); pp-tone-map underexposure toe turns the frame near-white just below middle exposure (slider 0.49: meanL 0.798, stdL 0.012); rainbow-vector-field header says it feeds prismatic-feedback-loop but nothing links them, and Displacement Scale only affects depth.
- Fork timings were taken at load 4–6; superseded by the table above.
