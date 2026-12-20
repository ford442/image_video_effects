// ═══════════════════════════════════════════════════════════════════
//  Wave Equation Simulation v3 - Audio-reactive fluid ripple solver
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba, depth-aware, temporal
//  Complexity: Medium
//  Created: 2026-05-10
//  Upgraded: 2026-10-10, 2026-10-26, 2026-12-20
//  Ideas: dispersive biharmonic; bathymetric refraction; crest caustics; whitecaps; shoaling; crest refraction
//  Ideas (2026-12-20): click wave packets; held-pointer dipper; bass standing modes
//  ── Idea Card (2026-12-20) ─────────────────────────────────────────
//  IDENTITY: blue water heightfield with dispersive ripples, caustics, whitecaps
//  KEEP VERBATIM: 9-pt Laplacian + biharmonic dispersion, KG/SG term,
//    bathymetry/shoaling, colouring, 4 saved params and their roles
//  ADD:
//    1. Click wave packets — each engine ripple injects a Gabor packet
//       (gaussian envelope x cos(k r)) whose carrier follows Scale, so the
//       existing biharmonic dispersion visibly spreads it into a chirp.
//    2. Held-pointer dipper — while held, the pointer is an oscillating
//       point source (mids nudge amplitude) that radiates continuous
//       concentric trains, like a vibrating rod dipped in the pool.
//    3. Bass standing modes — bass drives a box eigenmode
//       cos(m pi x) cos(n pi y) as a forcing term (mode pair crossfades
//       every 8 s), so loud passages build Chladni-like standing patterns.
//       Zero audio = no change.
//  RESCUES: click droplets were dead (edge tracked in inert extraBuffer[133],
//    ripples gated on ripples[i].w which is always 0); pointer y not flipped
//    for generative rows; uv at texel corner.
//  FORBID: spring cursor, IQ palettes, display-history sparkles
//  A packing: raw sim (height, velocity, energy, waveIntensity); ACES on the display mix only
//    - FIXED feedback-state bug: the solver reads (height, velocity)
//      from dataTextureC.rg but previously wrote finalColor into
//      dataTextureA, so the feedback loop carried color, not state.
//      Sim state (height, velocity, energy) now goes to dataTextureA
//      so the engine A->C copy (A wins) feeds real state back.
//    - 9-point Laplacian (ortho weight 1.0, diagonal 0.5, renormalized)
//      for isotropic, less grid-aligned wave propagation.
//    - Click droplets: gaussian height pulse on the mouse-down rising
//      edge (tracked via extraBuffer[133]) instead of continuous forcing.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Canonical hashes (shared across codebase for consistent noise character)
fn hash21(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}
fn hash22(p: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(hash21(p), hash21(p + vec2<f32>(17.0, 31.0)));
}

// Edge-safe height fetch for the Laplacian neighborhood
fn sampleHeight(p: vec2<i32>, maxCoord: vec2<i32>) -> f32 {
    return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxCoord), 0).r;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let uv = (vec2<f32>(global_id.xy) + vec2<f32>(0.5)) / max(resolution, vec2<f32>(0.001));
    let time = u.config.x;
    let px = vec2<i32>(global_id.xy);

    // Audio reactivity
    let bass   = plasmaBuffer[0].x;
    let mids   = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Depth drives bathymetry. The photo is sampled later, along the height slope.
    let inputDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // Slider params (saved-preset contract: same ids/defaults/mapping order)
    let intensity   = clamp(u.zoom_params.x * (1.0 + bass * 0.2), 0.0, 1.0);
    let speedParam  = clamp(u.zoom_params.y * (1.0 + mids * 0.15), 0.0, 1.0);
    let scaleParam  = clamp(u.zoom_params.z * (1.0 + treble * 0.1), 0.0, 1.0);
    let detailParam = clamp(u.zoom_params.w, 0.0, 1.0);

    // Wave physics parameters — each slider drives a real solver constant
    let damping    = mix(0.96, 0.999, detailParam);              // Detail: trail persistence
    // Idea 2 — bathymetric refraction: shallower photo depth slows the wave.
    let bathy      = mix(0.55, 1.0, clamp(inputDepth, 0.0, 1.0));
    let wave_speed = max(mix(0.1, 1.0, speedParam) * bathy, 0.001);
    let tension    = max(mix(0.001, 0.05, scaleParam), 0.0001);  // Scale: restoring force
    let dropletAmp = mix(0.6, 3.0, intensity);                   // Intensity: pulse energy

    // ── Feedback state read ────────────────────────────────────────
    // dataTextureC now carries solver state (via engine A->C copy), not color.
    let state = textureLoad(dataTextureC, px, 0);
    var height   = state.r;
    var velocity = state.g;

    // Sanitize: kill NaN and clamp stale pre-fix color values (0..1 garbage)
    height   = select(height, 0.0, height != height);
    velocity = select(velocity, 0.0, velocity != velocity);
    height   = clamp(height, -8.0, 8.0);
    velocity = clamp(velocity, -8.0, 8.0);

    // Initialize flat surface (branchless)
    let flatMask = f32(abs(height) < 0.001 && abs(velocity) < 0.001);
    height   = mix(height, 0.0, flatMask);
    velocity = mix(velocity, 0.0, flatMask);

    // ── 9-point Laplacian (isotropic stencil) ──────────────────────
    let maxCoord = vec2<i32>(max(i32(resolution.x) - 1, 0), max(i32(resolution.y) - 1, 0));
    let n  = sampleHeight(px + vec2<i32>( 0,  1), maxCoord);
    let s  = sampleHeight(px + vec2<i32>( 0, -1), maxCoord);
    let e  = sampleHeight(px + vec2<i32>( 1,  0), maxCoord);
    let w  = sampleHeight(px + vec2<i32>(-1,  0), maxCoord);
    let ne = sampleHeight(px + vec2<i32>( 1,  1), maxCoord);
    let nw = sampleHeight(px + vec2<i32>(-1,  1), maxCoord);
    let se = sampleHeight(px + vec2<i32>( 1, -1), maxCoord);
    let sw = sampleHeight(px + vec2<i32>(-1, -1), maxCoord);
    // Weights: 1.0 orthogonal, 0.5 diagonal; total neighbor weight = 6.0
    let laplacian = ((n + s + e + w) + 0.5 * (ne + nw + se + sw) - 6.0 * height) * (1.0 / 6.0);
    // Idea 1 — dispersive biharmonic. Scale (restoring force) stiffens short waves.
    let n2 = sampleHeight(px + vec2<i32>( 0,  2), maxCoord);
    let s2 = sampleHeight(px + vec2<i32>( 0, -2), maxCoord);
    let e2 = sampleHeight(px + vec2<i32>( 2,  0), maxCoord);
    let w2 = sampleHeight(px + vec2<i32>(-2,  0), maxCoord);
    let lapWide = (n2 + s2 + e2 + w2) * 0.25 - height;
    let biharmonic = lapWide - laplacian;
    let dispersion = scaleParam * 0.45;
    // ── Idea: crest refraction — the photo slides along the height slope
    let slope = vec2<f32>(e - w, n - s);
    let refrUV = clamp(uv + slope * (0.012 + intensity * 0.028), vec2<f32>(0.0), vec2<f32>(1.0));
    let inputColor = textureSampleLevel(readTexture, u_sampler, refrUV, 0.0);

    // ── Pointer + click wave packets ───────────────────────────────
    // Generative rows are y-up: the pointer acts at 1 - mouse.y.
    let aspect    = resolution.x / max(resolution.y, 1.0);
    let mouse     = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
    let mouseDown = u.zoom_config.w > 0.5;
    let bassKick  = bass;  // extraBuffer history is engine-reset each frame
    let dropSigma = mix(0.025, 0.060, scaleParam);
    // Idea 1 — Gabor packet carrier; Scale shortens it so dispersion chirps it.
    let packetK   = mix(70.0, 190.0, scaleParam);

    // Idea 2 — held-pointer dipper: an oscillating point source while held.
    let dmv     = (uv - mouse) * vec2<f32>(aspect, 1.0);
    let dm      = length(dmv);
    let dipSig  = dropSigma * 0.45;
    let droplet = exp(-(dm * dm) / (dipSig * dipSig)) * sin(time * 18.0)
                * f32(mouseDown) * dropletAmp * (0.12 + mids * 0.08);

    // Engine click ring buffer: (uv, startTime, 0); zero startTime = empty.
    var ripplePulse = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp  = u.ripples[i];
        let age = time - rp.z;
        if (rp.z > 0.0 && age >= 0.0 && age < 0.15) {
            let rv = (uv - vec2<f32>(rp.x, 1.0 - rp.y)) * vec2<f32>(aspect, 1.0);
            let rd = length(rv);
            let env = exp(-(rd * rd) / (dropSigma * dropSigma * 2.0));
            ripplePulse += env * cos(rd * packetK) * dropletAmp * 0.35 * (1.0 - age / 0.15);
        }
    }

    // Audio rain: strong bass transients seed small ambient droplets
    let beatSeed  = floor(time * 4.0);
    let beatPos   = hash22(vec2<f32>(beatSeed, beatSeed * 1.37 + 7.7));
    let beatForce = bassKick * intensity * 3.0;
    let db        = distance(uv, beatPos);
    let rainDrop  = exp(-(db * db) / (0.02 * 0.02)) * beatForce;

    // ── Klein-Gordon / Sine-Gordon nonlinear term (preserved) ──────
    let nonlinear  = clamp(detailParam, 0.0, 1.0);
    let massKG     = tension * 0.5;
    let massSG     = nonlinear * tension * sin(height * PI);
    let nonlinTerm = mix(-massKG * height, -massSG, nonlinear);

    // Idea 3 — bass standing modes: a box eigenmode forced by bass. Mode
    // pair steps every 8 s and crossfades, so nothing pops.
    let modeT    = time / 8.0;
    let modeIdx  = floor(modeT);
    let modeFade = smoothstep(0.0, 1.0, fract(modeT));
    let mA = floor(hash22(vec2<f32>(modeIdx, 3.1)) * 5.0) + 2.0;
    let mB = floor(hash22(vec2<f32>(modeIdx + 1.0, 3.1)) * 5.0) + 2.0;
    let shapeA = cos(mA.x * PI * uv.x) * cos(mA.y * PI * uv.y);
    let shapeB = cos(mB.x * PI * uv.x) * cos(mB.y * PI * uv.y);
    let modeShape = mix(shapeA, shapeB, modeFade);
    let modeForce = modeShape * sin(time * 6.0) * bass * bass * intensity * 0.004;

    // Bass amplifies droplet energy and mouse impact
    let audioBoost = 1.0 + bass * detailParam * 2.0;

    // ── Wave equation integration with nonlinear term ──────────────
    let acceleration = (laplacian - biharmonic * dispersion) * wave_speed * wave_speed + nonlinTerm;
    // ── Idea: shoaling — the wave grows where bathymetry already slowed it
    let shoal = inverseSqrt(max(bathy, 0.35));
    velocity = velocity * damping + acceleration * shoal + modeForce;
    height   = height + velocity + (droplet + ripplePulse + rainDrop) * audioBoost;

    // ── Colour by topological charge and energy density ────────────
    let kinetic     = velocity * velocity;
    let potential_e = 1.0 - cos(height);
    let energy      = clamp((kinetic + potential_e) * 0.5, 0.0, 1.0);

    let topoCharge = clamp(laplacian * 10.0, -1.0, 1.0);

    let kinkPhase = fract(height / TAU);
    let kinkColor = vec3<f32>(
        0.5 + 0.5 * sin(kinkPhase * TAU),
        0.5 + 0.5 * sin(kinkPhase * TAU + 2.09440),
        0.5 + 0.5 * sin(kinkPhase * TAU + 4.18879)
    );

    let wallGlow     = abs(topoCharge);
    let energyBright = energy * (1.0 + bass * 0.5);

    let t = height * 0.5 + 0.5;
    let waterColor = mix(
        vec3<f32>(0.03, 0.08, 0.25),
        vec3<f32>(0.85, 0.95, 1.0),
        smoothstep(0.0, 1.0, t)
    );
    // Crest/trough relief shading from the isotropic Laplacian
    let relief = clamp(laplacian * 4.0, -0.5, 0.5);
    let shaded = waterColor * (1.0 + relief);
    var generatedColor = mix(shaded, kinkColor, wallGlow * nonlinear)
                       + vec3<f32>(1.0, 0.8, 0.4) * energyBright * 0.4;
    // Idea: crest caustics — focus lines under steep crests. Display only.
    let crestGate = smoothstep(0.05, 0.45, height);
    let caustic = exp(-laplacian * laplacian * 48.0) * crestGate;
    generatedColor = generatedColor + vec3<f32>(0.65, 0.88, 1.0) * caustic * (0.22 + scaleParam * 0.35);
    // Idea: whitecaps where height and speed are both large.
    let steep = abs(velocity) * (0.35 + abs(laplacian));
    let foam = smoothstep(0.12, 0.42, steep) * smoothstep(0.0, 0.25, height);
    generatedColor = mix(generatedColor, vec3<f32>(0.9, 0.95, 1.0), foam * (0.25 + speedParam * 0.35));

    // Alpha derived from wave intensity and energy (no hardcoded 1.0)
    let waveIntensity = clamp(abs(height) + abs(velocity) * 2.0 + energy, 0.0, 1.0);
    let opacity       = mix(0.5, 0.95, intensity);
    let finalRGB      = mix(inputColor.rgb, generatedColor, opacity);
    let finalAlpha    = clamp(waveIntensity * opacity + energy * 0.3 + inputColor.a * 0.2, 0.0, 1.0);

    let finalColor = vec4<f32>(acesToneMap(finalRGB * 1.1), finalAlpha);

    // Depth
    let depth = clamp(energy + inputDepth * 0.5, 0.0, 1.0);

    // ── Mandatory writes ───────────────────────────────────────────
    textureStore(writeTexture, px, finalColor);
    // Solver state -> dataTextureA (engine copies A->C; A wins).
    // Layout: r = height, g = velocity, b = energy, a = wave intensity.
    textureStore(dataTextureA, px, vec4<f32>(height, velocity, energy, waveIntensity));
    textureStore(writeDepthTexture, px, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
