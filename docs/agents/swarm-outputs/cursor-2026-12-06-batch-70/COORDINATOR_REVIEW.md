# Coordinator review — cursor/batch-70 (ACES)

Reviewed against `docs/agents/swarm-outputs/cursor-2026-12-06-batch-70/BRIEFS.md` and the SwiftShader notes. Pass means the numbered ideas are in the WGSL, the kept mechanism is still the picture, and the render is finite.

| Shader | Result | Why |
|---|---|---|
| vortex-warp-coupled | pass | Billows and Ekman veer are in the warp path. ACES is display-only. Hash sparkle is gone. Still a twirl of the photo. |
| nebulous-dream | pass | Trunks and jets hang off the existing HII loop. Flow and colour clocks match HEAD at the JSON defaults. Still candy clouds and pink spheres. |
| fluid-grid-rgba-fluid | pass | Groove and ceramic shade show on a still frame. Pinning is in the sample offset. No ACES, as the packing note requires. Viscosity and decay stay visually quiet; they were quiet before and are still read. |
| spectrogram-displace-pass1 | pass | Plasma bands move the field when bass/mids/treble are non-zero and add nothing when they are zero. Group delay shears the waterfall. `analysisY` was not edited. Pass 2 still owns display ACES. |
| hybrid-sdf-plasma | pass | Doubling and scum are on the existing dots and tooth. The press is still a press. Paper grain no longer depends on absolute time. No ACES. |

No formula is shared by three files. Band-to-scale is only on the spectrogram. ACES was applied only where the display was linear and the file had not already refused it.

Open: real-GPU QA and thumbnails. Fluid viscosity / decay remain hard to see on a short run. Spectrogram Freq Range and Magnification match at the two JSON endpoints because values under 0.01 are rewritten to 1; the interior of each slider moves the field.
