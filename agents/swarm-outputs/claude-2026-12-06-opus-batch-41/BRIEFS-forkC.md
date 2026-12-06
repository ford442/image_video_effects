# BRIEFS fork C (opus/batch-41)

## Frame graphs (recorded BEFORE any WGSL edit)
### fluid-grid-rgba-fluid
- Chains: none (`grep -rn fluid-grid-rgba-fluid shader_definitions` -> own JSON only; no nextShader / multipass).
- A (dataTextureA) per texel = raw sim state (vel.x, vel.y, pressure, density). No state texels. Never tone-mapped.
- C reads (all exact textureLoad): centre texel (all 4 ch); loadC() = manual bilinear of 4 exact loads (advection backtrace .rg/.a,
  4 neighbours .rgb, tile centre .rg/.b); curlAt() loads .r/.g of 4 neighbours (confinement + tile spin).
- writeTexture = source sample (LDR) + grid lines mixed with hsv dye colour (<=1). Display-referred, LDR; alpha = src alpha,
  lines 0.55..1 by dye. No ACES at HEAD. DECISION: no ACES - output stays <= 1 by construction (new relief shading is clamped
  to [0,1] in display space); adding ACES would darken/shift the photo for no HDR input. Depth passthrough.
- New ideas keep packing: buoyancy/eigenmodes only add to vel / pressure before the store (same channels, same meaning).
### spec-temporal-path-tracer
- Chains: none (own JSON only).
- A per texel = raw HDR accumulation: rgb = running mean radiance, a = n + 0.9*fingerprint (fraction). Never ACES.
- C read: exact textureLoad at gid only; rgb as mean, a split into floor (n) and fract/0.9 (fingerprint).
- writeTexture = ACES(max(accum,0)), alpha = src.a united with convergence. Depth passthrough.
- New ideas change only the per-sample radiance estimate and the horizon (kept < MAX_HISTORY so n+0.9fp packing is unchanged).

## SHADER: fluid-grid-rgba-fluid
IDENTITY: photo cut into a tile grid; a pointer-stirred Navier-Stokes fluid pushes/spins tiles, dye tints the grid lines.
KEEP VERBATIM: solver (advection, diffusion, Jacobi pressure), Ideas 1-3 (stirring, vorticity confinement, tile spin), params, A packing.
RESCUES: grid lines are sub-pixel (lineWeight 0.025 of a ~7 px cell = 0.17 px) so with uv=gid/res only a few columns/rows at the
  top-left alias in (HEAD render: lines only at x<~60px, y<~60px). Fix: line width at least 1 px (max(lineWeight, gridSize/res)).
  Changes default picture (full grid now drawn) - flagged.
ADD:
  4. Audio-driven tank eigenmodes (Faraday sloshing) - bass excites the tank's (1,1) cosine pressure mode, mid (2,1)/(1,2), treble
     (4,3); oscillate at constant rates (no time*audio phase), amplitude = band. Neumann modes respect the walls. Pressure feeds
     -grad p in the existing projection so tiles slosh. Silence: zero term.
  5. Pressure-bulge relief shading - promote the tile-centre pressure gradient to a tile normal; tiles lit from upper-left
     (bulges catch light, troughs shade). HEAD says "pressure creates bulges" but only uses |p| as displacement.
  6. Boussinesq dye buoyancy (§12.2D) - f_y = -beta*density: injected dye sinks/rises as a plume instead of staying put.
FORBID: spring cursor, ripple rings, IQ palette, ACES on state.
A PACKING: raw sim state (vel.xy, pressure, density) - unchanged.
§12.1: T1 kernel: solver already confined; T2 physics: a stirred tank also sloshes in its eigenmodes & dye is heavier than water;
T3 promote: pressure gradient at tile -> relief normal; T6 history: C already holds pressure, reused for the normal.
Formula rows: 1 (Boussinesq). Eigenmodes = domain-native, non-§12.2.

## SHADER: spec-temporal-path-tracer
IDENTITY: 2D Monte-Carlo path tracer over image edges converging into soft GI glow, noisy-then-clean.
KEEP VERBATIM: Ideas 1-3 (stratified lattice, hit falloff, fingerprint TAA), marcher, RR, params, A packing.
RESCUES: none found (checked NaN, alpha, T0=600 seeds, exact C load).
ADD:
  4. Hero-wavelength dispersion - each sample carries one wavelength (R/G/B hero with weight 3); the bounce direction is rotated
     by a wavelength-dependent angle so bounced light fringes into colour at edges (spectral path tracing, the "spec-" name).
     Treble widens the spread (bounded).
  5. Fresnel-Schlick grazing reflectance (§12.2F) - throughput at each bounce scaled by F(cos theta) relative to normal incidence
     so grazing bounces carry more light along walls: rim-lit edges.
  6. Bass-pumped sky emitter with matched horizon - escaped rays (the tracer's only true emitter) brighten with bass, and the
     history horizon shortens with bass so the change shows within ~1 s. Silence: identical to HEAD path.
FORBID: bloom stamp, scanlines, ACES on A.
A PACKING: raw accumulation (rgb mean radiance, a = n + 0.9 fp) - unchanged.
§12.1: T1 deepen: RGB -> spectral sampling; T2 physics: real reflection is Fresnel; T3 promote: hit normal/ray dot thrown away;
T6: horizon reuse for audio visibility. Formula rows: 1 new (Fresnel) + existing.
