# BRIEFS — chunk 9, fork f2 (hex-mosaic, galaxy-compute)

## Frame graph
- **hex-mosaic** (interactive-mouse, image effect): single pass. A = ACES display RGBA (copy of writeTexture), read by
  nothing; C never read. Alpha = cover × grout/tile modulation (semantic). Depth = pass-through of readDepth. Not in
  multipassRegistry, no nextShader/prevShader references (grep clean).
- **galaxy-compute** (simulation, image effect over the photo): single pass, no plasmaBuffer/extraBuffer state, no graph,
  not in multipassRegistry, no chain references (grep clean). A = ACES display RGBA (copy of writeTexture), read by nothing.
  Alpha = mix(src.a, cover, 0.85) (semantic). Depth = pass-through. Not an intermediate pass → in scope.
  Note: the params are labelled Gravity / Damping / Star Size / Pattern Opacity but drive zoom / pan x / pan y / opacity
  (open call, not touched).

## Idea Cards

### hex-mosaic — Idea 3 (C read): "closing-window hysteresis" (panes swing back in)
- Subject: a glass mosaic with a clear window cut around the pointer. Real leaded panes that were swung aside close back
  with inertia, not instantly.
- Mechanism: A.r holds the held clear-window amount `clearHeld = max(1-mask, prevClear·exp(-dt/0.35))` (real-time τ),
  A.g the frame clock (time mod 8), A.a tag -146.5 (band (-147,-146]). Valid only for in-band tag and 0 < dt ≤ 0.5 s.
  Effective mosaic mask = min(mask, 1 - clearHeld): the window the pointer leaves stays clear (sharp ORIGINAL photo, not
  a smear) and closes over ~0.35 s. Still pointer: clearHeld == 1-mask → identical to HEAD.
- Packing: C read is state (never reinterpreted as colour); writeTexture keeps HEAD display, alpha, depth.
- Cost: one textureLoad per texel.

### hex-mosaic — Idea 4: "antique glass seeds"
- Antique/cathedral glass carries tiny trapped air bubbles ("seeds"). A sparse per-tile hash places 0–2 small bright
  seeds with a dark lower rim inside each pane interior (tileMask), gain small. Static, deterministic, visible at defaults.

### galaxy-compute — Idea 3 (C read): "core-flare light echo"
- Subject: a spiral galaxy whose core already brightens with bass. Real light echoes: a nuclear flare's light sweeps
  outward and lights the surrounding dust as an expanding ring.
- Mechanism: uniform state, single texel `textureLoad(dataTextureC, vec2(0,0), 0)` = (bass EMA, flare energy, flare age,
  tag+clock: -147 - 0.99·fract(t/8), band (-148,-147]). Onset = bass − EMA(τ 0.25 s); onset > 0.08 that outshines the
  decaying current flare restarts the echo (energy = onset, age = 0). Ring radius R = 1.6·age (p units), width broadens with
  age, brightness E·exp(-age/0.9) × dust (dustScattering + integratedDensity) — the echo is seen only where there is dust.
  Drawn AFTER ACES in display space as a blue-white reflection tint, scaled by Pattern Opacity. Every thread computes the
  same state from the same C texel and writes it to its own A texel (no race).
- Constant audio: EMA tracks bass → no onset → identical to HEAD. Beat-only by construction.

### galaxy-compute — Idea 4: "HII star-forming knots"
- Pink H-alpha knots strung along the spiral-arm crests (outside the bulge), from one value-noise lookup thresholded and
  weighted by armDensity. HDR, before ACES (not C-related). Visible at defaults, small area.

## §12.1 answers
- Native? Yes: pane inertia / glass seeds are glazing physics; light echo / HII regions are galactic astronomy.
- Not a generic mix(cur, prev): both reads hold a scalar STATE driving geometry / an analytic ring.
- Runaway: all held values decay exp(-dt/τ) with τ ≤ 0.9 s, clamped; validity dt ≤ 0.5 s.
- Fade-in: zero C → invalid → HEAD path (no black fade).

## Formula admission
`npm run -s upgrades:idea-usage`: none of the used formulas (hysteresis/exp decay, value-noise knots, light-echo ring) is
SATURATED. Domain-native.
