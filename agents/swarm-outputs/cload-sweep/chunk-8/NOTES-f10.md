# NOTES — chunk 8, fork f10

All renders 256², at the JSON defaults, audio 0.3,0.2,0.1.

## neon-contour-interactive
| check | result |
|---|---|
| read alone (NOFB vs NEW), still pointer | 60 fps step: 1.5 % px > 4/255; 10 fps step: 0.2 % |
| read alone, pointer path (0.2,0.3)→(0.8,0.7) | 60 fps step: 15.6 % / 11.4 % px (>1 / >4/255), meanL 0.303→0.308; 10 fps step: 1.9 % / 1.1 % |
| unlit glass alone (HEAD vs NOFB) | 46 % / 36 % px, meanAbs 0.012, meanL 0.290→0.302 |
| frame 1, HEAD vs NEW | the glass only |
| frame N vs N-1 | identical to HEAD (44.7 % / 21.6 %) |
| SEEDC 1,0,1,1 · 0.8,0.4,0.1,1 · tag -142.5 · tag -143.5 | 0.0 % at frame 3 |
| T0=600, loud, pressed | no NaN; meanL 0.398 vs HEAD 0.388 |
| timing (load 12–17, noisy) | 256: 1.58 (ctl 1.52); 384: 0.86 (ctl 0.91) |
| gates | precommit, naga, dead sliders, extraBuffer pass; rg count 1 |

The glass started at 0.075 grey over a wider band (45 % px); it was narrowed and dimmed to 0.045.

## gen-harmonic-ferrofluid-kinetics
| check | result |
|---|---|
| HEAD vs NEW at defaults (not pressed) | 0.0 % |
| pressed static, flux spikes alone (HEAD vs NOFB) | 6.0 % / 2.1 % px |
| drag (0.3,0.4)→(0.7,0.6) pressed, read alone | 60 fps step: 20.7 % / 14.4 %; 10 fps step: 13.5 % / 7.6 % |
| release mid-run, HEAD vs NEW | 6.2 % / 2.5 % at 1.2 s: the mound slumps instead of vanishing |
| frame N vs N-1 (pressed) | 24.0 % vs HEAD 23.9 % |
| seeds (magenta, warm, tag -142.5, own tag -143.5 with a stale clock) | 0.0 % at frame 3 |
| T0=600, loud, pressed | no NaN, meanL 0.069 = HEAD |
| timing (noisy) | 256: 0.88 (ctl 1.01) |
| gates | 4/4; rg count 1 |

## Open calls (not fixed)
- Both reads show only with pointer activity: neon mostly while the pointer moves (or as starter cells fail), the ferrofluid only while pressing, dragging or releasing.
- Neon: the in-code idea numbering in HEAD repeats (Idea 1/2 twice); left as is.
- Ferrofluid: the iridescence uses raw `u.config.x`; the flow wavelength fix from an earlier batch is kept.
