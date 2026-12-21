# COORDINATOR REVIEW — 2026-12-21 re-upgrade batch 4

| Check | ritual-sand-mandala | tree-box-houses | girih-mirror-halls |
|---|---|---|---|
| Idea Card written before the diff | pass | pass | pass |
| Each idea pointable in WGSL | pass (3) | pass (3) | pass (3) |
| KEEP VERBATIM holds | pass | pass | pass |
| Diff not mostly boilerplate | pass | pass | pass |
| No overlay shared across the batch | pass | pass | pass |
| A packing matches how C is read | pass (unchanged) | pass (unchanged) | pass (unchanged) |
| Saved `params` unchanged | pass | pass | pass |
| Default frame byte-identical to HEAD | pass | pass | pass |
| Naga (naga-wasm 30.0) | valid | valid | valid |
| extraBuffer writes | none | none | none |
| SwiftShader render, nan = 0, t = 2 and T0 = 600 | pass | pass | pass |

Clicks are used by all three, but as three different things: a tap whose ring is folded with
the mandala, a warm pulse handed from box to box, and a flash that lights bevelled seams. None
is a screen-space shockwave.

Open: real-GPU visual QA and thumbnails are external. The pointer-orientation probe did not run
in this VM (see NOTES).
