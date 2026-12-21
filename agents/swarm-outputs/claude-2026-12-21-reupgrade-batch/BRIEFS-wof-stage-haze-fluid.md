# Idea Card: gen-wof-stage-haze-fluid (2026-12-21, written before the WGSL edit)

HEAD render (3-pass graph advect → pressure ×12 → project+render, 256 px, 120 frames to t = 8, defaults, guard off, silent): meanL 0.171 stand-in / 0.542 over the synthetic photo, nan 0, no validation error. Haze rolls from the two floor hazers and the six-beam fan is visible through it; healthy. §3b check: velocity clamped to 6k px/frame; `rel / max(r, 1e-3)`; drop envelope closed-form. RESCUES: none.

```
SHADER: gen-wof-stage-haze-fluid
IDENTITY (one sentence): stage haze as a stable-fluids sim (advect → Jacobi pressure ×12 → projection) puffed by two floor hazers, lit by a green / cyan / magenta laser fan that only shows where it cuts the haze, blasting outward on the drop.
KEEP VERBATIM: 4 saved params and roles (Haze, Lasers, Decay, Face Radius default 0 = off); the advect / pressure / projection passes and their packing (vel xy, density, pressure); hazers, buoyancy, drop blast from the click or centre; laser fan geometry and colours; `_wof.wgsl` face guard (held pointer moves it); dark stage + truss fallback.
MECHANISM INTERROGATION:
  tactic 1 (add one term the solver implies): stable fluids lose small-scale vorticity to numerical diffusion — vorticity confinement (Fedkiw, Stam & Jensen 2001) puts it back.
  tactic 2 (the real thing): haze in a beam shows bright curling wisps; a smoke-ring cannon throws vortex rings; haze slides around performers; hazers surge on the drop.
  tactic 3: the render pass already loads the 4 neighbours for the projection — their velocities give curl for free.
ADD (4 native ideas):
  1. Vorticity-confinement wisps catching the beams — advect adds ε·(N × ω) (curl from C, N = ∇|ω| normalised), ε small at rest and raised by mids and the blast; the render pass computes |curl| from its projection neighbours and boosts beam scattering in vortical filaments, so curling wisps light up cyan / magenta inside the beams.
  2. Click vortex-ring injector — a click (first ~0.35 s) fires a narrow upward jet with a haze puff at the click point; in 2-D the jet rolls up into a counter-rotating vortex pair (a smoke ring's cross-section) that travels up through the beams. Adds to the existing radial click blast.
  3. Silhouette slip around cast footage — with a source bound, near depth (or very dark shapes when depth is flat) is an obstacle: advect removes the velocity component into the obstacle (free-slip deflection) and thins haze inside it, and the render adds a faint rim where haze piles against the silhouette. No effect on the procedural fallback.
  4. Drop haze-machine surge — on the drop envelope the hazers' output and jet speed surge (×(1 + 2.5·blast)) and the nozzles flare, so the drop fills the stage with fresh haze for the beams to fan through.
FORBID on this file: replacing the solver, springs / extraBuffer state, IQ palettes, particle sparkles, new params, changing beam geometry, anything inside the face guard.
A PACKING: unchanged raw (vel px/frame xy, density, pressure).
PARAMS: no new params. 1 is a small solver term (modest ambient change) plus mids / blast, 2 rides clicks, 3 only with a source bound, 4 rides the existing drop envelope.
```
