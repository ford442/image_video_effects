# BRIEFS — fork B (opus/batch-41)

## nebulous-dream — FRAME GRAPH (recorded before any WGSL edit)
- Not in any nextShader / multipass chain (grep shader_definitions: only its own JSON).
- A (dataTextureA) per texel: rgb = linear pre-ACES `finalColor` = mix(blendedColor, C.rgb, persistence); a = volumetric alpha history mix(alpha, C.a, persistence*0.5). No state texels.
- C read: one exact `textureLoad(dataTextureC, gid, 0)` same texel, rgb + a, read as linear colour/alpha (consistent with A). No zero-C early return.
- writeTexture = ACES(max(finalColor,0)) display, alpha finalAlpha. writeDepthTexture = (depth, opticalDepth, 0, finalAlpha).
- ACES on display only, input clamped >= 0: correct. A not tone-mapped: correct.
- Reads: readTexture (source), readDepthTexture (distortion). Image-input (artistic), no Y-flip.
- Audio: none (no plasmaBuffer / extraBuffer reads).
- New ideas add linear light to blendedColor BEFORE the feedback mix -> A packing unchanged.

SHADER: nebulous-dream
IDENTITY: rainbow candy fbm clouds warped over the photo with smoky feedback trails, dust lanes, ionisation rims, stars.
KEEP VERBATIM: value-noise fbm; dust-lane extinction; ionisation-front rim; embedded stars; pointer stir; param roles; A packing.
ADD:
  5. Strömgren HII spheres — a sparse coarse grid of hot O-stars, each ionising a sharply-bounded sphere of H-alpha (red) emission that lights only where there is gas (cloudDensity), with a brighter ionisation-front shell at the Strömgren radius. Audio: bass swells radius (≤ +25 %) and emission (≤ +60 %), stateless and bounded. Domain-native (emission nebulae ARE HII regions around O-stars).
  6. Reflection-nebula blue scatter — outside the Strömgren sphere the same star's light is scattered by the dust column (Idea 2's `dust`) toward blue (Rayleigh-like λ^-4 tint), a soft blue haze where dust is near a hot star. Treble deepens star scintillation (bounded twinkle amplitude, no phase term).
FORBID: ripple rings, spring cursor, IQ palette, galaxy spiral, re-tuning existing ideas.
A PACKING: unchanged (linear pre-ACES colour + alpha history).
§12.1: T2 physics one step further (stars ionise gas → HII spheres; dust scatters starlight → reflection nebula); T3 promote intermediate (dust, cloudDensity reused); T6 history: feedback carries the halos as trails, no packing change. Formula admission: none (domain-native, no §12.2 row).

## gen-neural-fractal-hdr — FRAME GRAPH
- Not in any chain. Generative (presents Y-flipped; ideas are orientation-free, mouse/ripple mapping untouched).
- A per texel: rgb = raw HDR `hdrFinal`, a = exposure (max-1). No state texels. C is NEVER read (no feedback), so A packing is only for downstream chaining; keep it.
- writeTexture = ACES(hdrFinal*toneMapExp)*vignette, alpha exposure+0.1 (input ≥0: palette a+b*cos ≥0, glow ≥0; veins add ≥0). Depth written 0.
- Audio: none. No readTexture use (generative, correct).
- New ideas add to `col` inside evalFractal(full=true) only (bloom neighbours unchanged) → feeds hdrFinal; packing unchanged. No new C read (no need).

SHADER: gen-neural-fractal-hdr
IDENTITY: neural-activation Julia fractal (sigmoid/tanh/swish layers) with palette, trap glow, layer tint, Lyapunov veins, HDR bloom.
KEEP VERBATIM: smooth iteration count; layer fingerprint tint; Lyapunov contours; bloom kernel; param roles; packing.
ADD:
  4. Forward-pass wavefront — a bright band travels through the Lyapunov levels (phase fract(lam*6 - t*0.25)), i.e. a signal propagating layer-to-layer through the sensitivity field; bass raises its brightness (bounded, no phase coupling).
  5. Period-2 limit-cycle basins — the bounded sigmoid/tanh layers settle onto either a fixed point or an oscillating 2-cycle; detect it from the last three orbit points and shade 2-cycle basins with a cool counter-tint / fixed-point basins untouched. Native dynamics of the iterated map.
FORBID: different fractal, cursor springs, ripple rings.
A PACKING: unchanged (raw HDR + exposure).
§12.1: T3 promote intermediate (lyap, orbit history), T2 dynamics one step further (attractor type). Formula admission: none.

### Amendment (after first render, before final)
gen-neural-fractal-hdr Idea 5 "period-2 basins" was DEAD (0.0 % pixels): layer type switches every 10 iterations so orbits never settle into a clean 2-cycle (debug render of |z-z1|,|z-z2|). Replaced by: Idea 5 "output-layer residual activity" — |z_n − z_{n-1}| (unsettled neurons) tints warm with cos(resid*150) firing-rate banding; non-escaped only. Same graph, same packing.
nebulous-dream: halo search reduced 3x3 → 2x2 nearest cells (star jitter 0.35–0.65, reflection window cut at d0−R=0.3) for cost; no seams seen.
