# BRIEFS — chunk 7, fork f3 (luma-magnetism, cmyk-halftone-explosion)

## luma-magnetism (interactive-mouse, image effect)
Frame graph: single pass. HEAD A = ACES display RGBA identical to writeTexture (alpha = filings/bloom/cap/wall coverage,
used only by present = ignored). Depth: writes the input depth through. C not read. No chain: not in multipassRegistry,
no nextShader into it (coordinator triage at 1d0bfe9).
Idea Card — **remanent filings print** (C read): iron filings stay where the field laid them when the magnet moves on and
are slowly shaken loose. State in A: r = held filings coverage, b = frame clock (time mod 8 s), a = -108.5 (band (-109,-108]).
Decay exp(-dt/0.35 s), valid only for dt ≤ 0.5 s and a tag in band. Only the deficit max(held − now, 0) is drawn (after ACES)
as a dark filings tint → a still magnet adds nothing (no static smear). Bounded: held ≤ 1, gain 0.55.
Idea Card — **needle grains**: filings are short needles lying along B; the band is broken into field-aligned cells
(5 px along fieldDir, 1.6 px across) with a hash → density 0.4..1.
§12.1: subject = iron filings in a field; both ideas are filings physics (remanence, needle shape), not generic filters.
Formula admission: exp decay + hash cells, domain-native.

## cmyk-halftone-explosion (advanced-hybrid, image effect)
Frame graph: single pass. HEAD A = ACES display RGBA = writeTexture (alpha = ink coverage + dispersion + glow). No chain,
not in registry. C not read.
Idea Card — **wet-ink doubling** (C read): wet ink from the previous impression of a moving plate prints a faint second
image (the press defect "doubling"). State in A: rgb = held C/M/Y plate coverage, a = −109 − 0.99·fract(time/8)
(band (-110,-109] + clock). Real-time drying exp(-dt/0.1 s), dt ≤ 0.5 s. Only the deficit (held − now) is drawn after ACES as
plate-coloured multiply, gain 0.3·inkDarkness. Black plate omitted (it holds registration).
Idea Card — **ink mottle**: solid ink film thickness varies in slow blotches (value noise, ~24 cells across) → ink darkness
0.7·(0.84..1.14).
§12.1: subject = a press print; doubling and mottle are print defects. Domain-native.
