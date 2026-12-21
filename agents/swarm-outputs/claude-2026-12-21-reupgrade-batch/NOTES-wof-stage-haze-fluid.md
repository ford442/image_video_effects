# Notes: gen-wof-stage-haze-fluid re-upgrade (2026-12-21)

Card: `BRIEFS-wof-stage-haze-fluid.md`. Four ideas across advect + render; the pressure pass is untouched. Saved params byte-exact; `description` extended only. No new params.

## Kept verbatim
Semi-Lagrangian advection, damping, hazer positions / puff rhythm, buoyancy, drop blast from the click or centre, 12 Jacobi iterations, projection and pressure relaxation, six-beam fan geometry / colours / visibility floor, haze veil, `_wof.wgsl` face guard, stage + truss fallback, alpha, depth. A packing unchanged.

## Ideas in the diff
- 5 vorticity confinement (advect): `ε (N × ω)`, ∇|ω| over ±2 px, `ε = 0.05 + 0.15·mids + 0.2·blast`. Render: curl over ±1 and ±2 px → `wisp`, beam visibility ×(1 + 1.3·wisp). A first try at ε = 0.12 with a ±1 stencil amplified grid noise into a hairy texture; tuned down.
- 6 click vortex-ring jet (advect): newest 4 clicks, 0.35 s, Gaussian jet (r = 0.022 H) up + haze puff; rolls up into a mushroom / vortex pair.
- 7 cast slip (advect + render, source bound only): obstacle = near depth (`smoothstep(0.74, 0.84, depth)`, depth → 1 is near) or very dark (luma < 0.1) when depth is flat, faded out over the floor band so the hazers never sit inside a wall; inward velocity removed (free slip), velocity / haze thinned inside; render adds a lit rim where haze meets the outline.
- 8 drop surge: hazer output ×(1 + 2.5·blast), jets ×(1 + 1.5·blast), warm nozzle flare in the render.
- Emissive (rim, nozzle, beams) is clamped with `col` to [0, 10] before ACES as in HEAD.

## Proof (3-pass graph, 256 px, 120 frames to t = 8)
Silent default: meanL 0.171 → 0.188; 27 % of pixels move > 0.02 but 10 % > 0.1 — a solver term changes the haze pattern everywhere (chaotic), the look stays the same rolling haze with darker curling filaments. Over the photo: haze slides off the near disc instead of veiling it, 23 % > 0.02, 4 % > 0.1. Click: mushroom jet + surge + nozzle flare. T0 = 600 matches HEAD's behaviour (0.185 vs 0.170). **Face guard exactness:** max |new − HEAD| inside the ellipse = 0.0. nan 0, no validation errors; naga-wasm valid.

## Limits
Confinement is a modest ambient change by nature. The cast obstacle is a fixed depth / luma key; real-footage QA should check it picks the performers, not set pieces.
