# COORDINATOR REVIEW — 2026-12-25 re-upgrade batch

| Check | candle-wax | frost-pinecone | snowdrift-lanterns | origami-flock |
|---|---|---|---|---|
| Idea Card written before the diff | pass | pass | pass | pass |
| Each idea pointable in WGSL | pass (4) | pass (4) | pass (4) | pass (4) |
| KEEP VERBATIM holds | pass (spill side rescued) | pass | pass | pass (long hold now wheels) |
| Diff not mostly boilerplate | pass | pass | pass | pass |
| No overlay shared across the batch | pass | pass | pass | pass |
| A packing matches how C is read | pass (air b, row 0) | pass (thaw level in a) | pass (raw wake; was unread) | pass (0,0.w) |
| Saved `params` unchanged | pass | pass | pass | pass |
| Default frame vs HEAD | byte-identical | byte-identical | byte-identical | byte-identical |
| extraBuffer writes | none | none | none | none |
| nan = 0, T0 = 0 and 600, FP32 and FP16 | pass | pass | pass | pass |

Self-review by the author of the batch, not an independent read.

Open: real-GPU visual QA and thumbnails are external. Idle cost on the CPU renderer is up about
10 to 65 %; worth a look on a real GPU for the candle.
