# Notes: gen-frost-fern-dla re-upgrade (2026-12-21)

Card: `BRIEFS-frost-fern-dla.md`. Four ideas, no rescues. Saved params byte-exact (JSON `params` identical to HEAD; `description` extended only). No new params: the uniform exposes only `zoom_params.xyzw` and all four are saved, so new ideas ride the held pointer, clicks, treble and ice age.

## Kept verbatim
Vapour diffusion + screening, the cos(6Δ) aligned growth score, crowding rule, edge / interior seeding rates, breath melt radius, frosted refraction, ice relief, cyan fresh-front glow, sparkle, breath fog, alpha, depth. A packing (ice, vapour + 1, θ, freeze time); A.a now also carries the melt time on clear pixels (HEAD never read A.a off ice).

## Ideas in the diff
- 1 birefringent facet colour: `mature = ice·smoothstep(1, 3, age)`, `ext = sin²(2(θ − 0.35))`, `retard = (0.45 + 1.1·cover)(0.55 + 0.9·ext)`, `interf = ½ − ½cos(2π·retard/λ)` for λ = 650/530/460 nm; `col = mix(col, col·(0.3 + 1.5·interf), mature·(0.35 + 0.65·ext)·0.65·opacity)`.
- 2 warm breath-melt halo + meltwater glaze: amber `haloRing` on ice between 0.8R and 2.2R while held; `tFreeze = t` on melted pixels; `wet = (1 − ice)·exp(−age/2.5)` darkens to clear glass, a bead line where `iceSum` meets the water, and a cool sheen rising toward the top.
- 3 click nucleation stars: in the ripple loop, pixels within 7.5 px whose perpendicular distance to one of the six seed-axis arms is < 0.85 px freeze with that axis; `nucFlash = exp(−7·age)·exp(−d²/70)` birth flash.
- 4 treble tip shimmer: `tipW = ice·step(crowd, 2.5)·exp(−age/1.5)`, glint `pow(½ + ½sin(dot(coord, axisDir)·0.45 − 9t), 4)·smoothstep(0.05, 0.6, treble)`.

## Proof (SwiftShader minirender, defaults, generator mode)
Silent default 256 px / 60 frames: meanL 0.293 → 0.293, 4.5 % of pixels move > 0.02 (the birefringent tint, ≤ 0.13), none > 0.1 outside the tint. Treble 0.9: 1.7 % more pixels move from the shimmer. Click: star + flash, 4.5 % of pixels. Held breath path: amber halo visible; after release the wet disc trails and refreezes. nan 0, no validation errors in all runs; naga-wasm valid; extraBuffer unused.

## Limits
Stills only; the star's growth and the glaze fade need a real-GPU look. Birefringence is a deliberate small default-look change.
