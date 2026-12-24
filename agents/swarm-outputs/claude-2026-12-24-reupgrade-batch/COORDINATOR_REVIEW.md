# COORDINATOR REVIEW — 2026-12-24 re-upgrade batch

| Check | music-box | cryo-forge | hearth-embers | nutcracker-orrery |
|---|---|---|---|---|
| Idea Card written before the diff | pass | pass | pass | pass |
| Each idea pointable in WGSL | pass (4) | pass (4) | pass (4) | pass (4) |
| KEEP VERBATIM holds | pass | pass (hold on the cap now grips) | pass | pass |
| Diff not mostly boilerplate | pass | pass | pass | pass |
| No overlay shared across the batch | pass | pass | pass | pass |
| A packing matches how C is read | pass (texel 19,0 added) | pass (offset, grip in 0,0) | pass (texels 1..3,0 added) | pass (wind in 0,0.w) |
| Saved `params` unchanged | pass | pass | pass | pass |
| Default frame vs HEAD | byte-identical | byte-identical | max 3.3e-4 at one corner (rescue) | byte-identical |
| extraBuffer writes | none | none | none | none |
| SwiftShader render, nan = 0, T0 = 0 and 600 | pass | pass | pass | pass |

Held input does four different things: turns a crank, grips tongs, works a bellows, winds a
spring. Clicks run an arpeggio, crack the metal, poke the logs, send a chime down the gears.
§12.2 formulae: thin-film phase on cryo-forge only (saturated; reason on the card).

Open: real-GPU visual QA and thumbnails are external.
