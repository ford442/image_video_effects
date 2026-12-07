// ═══════════════════════════════════════════════════════════════════
//  Neon Topology
//  Category: visual-effects
//  Features: advanced-alpha, topology, neon, contours, mouse-driven, audio-reactive, depth-haze, upgraded-rgba
//  Complexity: High
//  Chunks From: neon-topology, bass_env, depth-aware-fog
//  Upgraded: 2026-05-31
//  Swarm Upgrade: 2026-07-30 (batch 18, Algorithmist)
//    - Wired the mouse: lens bumps the depth field under the cursor.
//    - Honest sliders: y = Height Scale (contour field), w = Glow Strength.
//    - Click contour quakes: ripples[] drop decaying rings into the topology.
//  Upgraded: 2026-09-11, 2026-11-02, 2026-12-07
//  Ideas: slope hachures; hypsometric band fill; index gap; slope shade; vector-scope contour persistence; tide line
//  A packing: state (r = held contour emission, g = frame clock time mod 8 s, b = 0, a = band tag -168.5); C = previous A
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=LineDensity, y=HeightScale, z=MouseForce, w=GlowStrength

const PI:  f32 = 3.14159265358979323846;
const TAU: f32 = 6.28318530717958647692;

// Legacy default of the retired edge-threshold slider (0.5 * 0.1 + 0.02).
const EDGE_THRESHOLD: f32 = 0.07;
// Aspect-corrected mouse lens falloff radius.
const LENS_RADIUS: f32 = 0.35;
// Click-quake lifetime in seconds (~1.5s decaying ring).
const QUAKE_LIFE: f32 = 1.5;

fn bass_env(bass: f32, mids: f32) -> f32 {
  return 1.0 + bass * 0.5 + mids * 0.2;
}

fn edgePreserveAlpha(uv: vec2<f32>, pixelSize: vec2<f32>, edgeThreshold: f32) -> f32 {
    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let dR = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(pixelSize.x, 0.0), 0.0).r;
    let dL = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv - vec2<f32>(pixelSize.x, 0.0), 0.0).r;
    let dU = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(0.0, pixelSize.y), 0.0).r;
    let dD = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv - vec2<f32>(0.0, pixelSize.y), 0.0).r;
    let depthEdge = length(vec2<f32>(dR - dL, dU - dD));
    let edgeMask = smoothstep(edgeThreshold * 0.5, edgeThreshold, depthEdge);
    return mix(0.2, 1.0, edgeMask);
}

// Mouse lens: aspect-corrected smoothstep falloff, 1.0 at cursor -> 0.0 at ~0.35.
fn mouseLensMask(uv: vec2<f32>, mouse: vec2<f32>, aspect: f32) -> f32 {
    let delta = (uv - mouse) * vec2<f32>(aspect, 1.0);
    return smoothstep(LENS_RADIUS, 0.0, length(delta));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let uv = vec2<f32>(global_id.xy) / resolution;
    let pixelSize = 1.0 / resolution;
    let aspect = resolution.x / resolution.y;
    let time = u.config.x;
    let hasAudio = arrayLength(&plasmaBuffer) > 0u;
    let audioBass = select(0.0, plasmaBuffer[0].x, hasAudio);
    let mids = select(0.0, plasmaBuffer[0].y, hasAudio);
    let treble = select(0.0, plasmaBuffer[0].z, hasAudio);

    // ── Honest slider contract (matches JSON param order) ────────────
    let density = u.zoom_params.x;                          // Line Density
    let heightScale = mix(0.5, 2.0, u.zoom_params.y);       // Height Scale
    let mouseForce = u.zoom_params.z;                       // Mouse Force
    let glow = u.zoom_params.w;                             // Glow Strength

    let contourLevels = density * 10.0 + 3.0 + audioBass * 4.0;
    let intensity = glow * 2.0 * bass_env(audioBass, mids);

    // ── Mouse lens: bump the sampled depth near the cursor ───────────
    let mouse = u.zoom_config.yz;
    let lensMask = mouseLensMask(uv, mouse, aspect);
    let mouseDownBoost = 1.0 + u.zoom_config.w * 0.5;

    // ── Click contour quakes: pebbles dropped into the topology ──────
    var quake = 0.0;
    var quakeGlow = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        let live = step(0.0, age) * (1.0 - smoothstep(0.0, QUAKE_LIFE, age));
        let rDelta = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
        let rDist = length(rDelta);
        let ring = sin(rDist * 24.0 - age * 8.0) * exp(-rDist * 5.0) * exp(-age * 2.5);
        quake += ring * live;
        quakeGlow += abs(ring) * live;
    }

    // Depth field warped by the mouse lens and click quakes.
    var depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    depth += lensMask * mouseForce * 0.25 * mouseDownBoost;
    depth += quake * 0.1;

    // Branchless contour lines (height scale stretches the contour field).
    let contourPhase = depth * heightScale * contourLevels;
    let contour = fract(contourPhase);
    let line = smoothstep(0.05, 0.0, contour);
    let major = step(0.95, fract(contourPhase * 0.2));
    let lineWithMajor = line * (1.0 + major * 0.6);

    // Audio elevation: bass adds phantom contours above actual depth
    let phantomPhase = (depth + audioBass * 0.1) * contourLevels * 0.5;
    let phantomLine = smoothstep(0.03, 0.0, fract(phantomPhase)) * audioBass * 0.5;

    // Neon color with treble shimmer — hue now on a slow constant drift
    // (time * 0.15 * TAU ~= old 1 rad/s drift), color identity preserved.
    let dR = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(pixelSize.x, 0.0), 0.0).r;
    let dL = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv - vec2<f32>(pixelSize.x, 0.0), 0.0).r;
    let dU = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(0.0, pixelSize.y), 0.0).r;
    let dD = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv - vec2<f32>(0.0, pixelSize.y), 0.0).r;
    let grad = vec2<f32>(dR - dL, dU - dD);
    let gLen = max(length(grad), 0.001);
    let slopeDir = grad / gLen;
    let hachure = abs(sin(dot(uv * resolution, vec2<f32>(-slopeDir.y, slopeDir.x)) * 0.35));
    let between = (1.0 - line) * smoothstep(0.08, 0.45, contour);
    let hach = pow(hachure, 8.0) * between * clamp(gLen * 8.0, 0.0, 1.0);
    let hypo = 0.5 + 0.5 * sin(vec3<f32>(contourPhase * 0.7, contourPhase * 0.7 + 2.1, contourPhase * 0.7 + 4.2));

    let hueDrift = time * 0.15;
    let phase = depth * 10.0 + hueDrift * TAU + PI + treble * 2.0;
    let neonColor = 0.5 + 0.5 * sin(vec3<f32>(phase, phase + 2.094, phase + 4.188));

    // Lens rim: a faint ring tracing the mouse lens radius.
    let rim = smoothstep(0.04, 0.0, abs(length((uv - mouse) * vec2<f32>(aspect, 1.0)) - LENS_RADIUS)) * mouseForce * 0.35;

    // Depth atmospheric haze
    let haze = exp(-depth * 3.0) * 0.3;

    let bgSample = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let bg = bgSample.rgb;
    let bgGray = vec3<f32>(dot(bg, vec3<f32>(0.299, 0.587, 0.114))) * 0.4;
    // ── Idea 1: index gap ──
    // Every major contour breaks along its tangent, the way an index line leaves a label slot.
    let slopeTangent = vec2<f32>(-slopeDir.y, slopeDir.x);
    let slot = smoothstep(0.14, 0.0, abs(fract(dot(uv * resolution, slopeTangent) * 0.032) - 0.5));
    let indexedLine = lineWithMajor * (1.0 - major * slot * 0.88);
    // ── Idea 2: slope shade ──
    // The hypsometric fill darkens where the depth gradient is steep.
    let slopeShade = 1.0 - clamp(gLen * 5.5, 0.0, 0.7);
    let emitStrength = (indexedLine + phantomLine + quakeGlow * 0.6 + rim + hach) * intensity;
    let emission = neonColor * emitStrength;
    let hypoFill = hypo * between * 0.18 * intensity * slopeShade;
    var final_color_raw = mix(bgGray + emission + hypoFill, vec3<f32>(0.1, 0.15, 0.25), haze);
    // ── Idea 6: tide line ──
    // A survey datum: bass raises the sea level over the low ground, which takes a deep-water tint,
    // and the shoreline contour is drawn as a bright cyan coastline.
    let seaLevel = 0.08 + audioBass * 0.12 + 0.015 * sin(time * 0.5);
    let underwater = smoothstep(seaLevel, seaLevel - 0.03, depth);
    let shore = smoothstep(0.012, 0.0, abs(depth - seaLevel));
    final_color_raw = mix(final_color_raw, final_color_raw * vec3<f32>(0.55, 0.75, 1.05), underwater * 0.35)
                    + vec3<f32>(0.15, 0.6, 0.75) * shore * intensity * 0.5;
    let aa = 2.51; let bb = 0.03; let cc = 2.43; let dd = 0.59; let ee = 0.14;
    let final_color = clamp((final_color_raw * (aa * final_color_raw + bb)) / (final_color_raw * (cc * final_color_raw + dd) + ee), vec3<f32>(0.0), vec3<f32>(1.0));

    // Edge-aware alpha: folds in the useful terms of the removed dead `alpha`.
    let edgeMask = edgePreserveAlpha(uv, pixelSize, EDGE_THRESHOLD);
    let finalAlpha = clamp(mix(bgSample.a, 1.0, intensity * lineWithMajor * 0.7) * edgeMask
                           + phantomLine * 0.2 + quakeGlow * 0.3, 0.0, 1.0);

    // ── Idea 5: vector-scope contour persistence ──
    // The map is traced like a vector display: where a contour moves (mouse lens, click quake, bass
    // re-levelling), the phosphor it just left keeps glowing in the line's own neon hue and fades in
    // real time. C holds the per-texel emission strength; only the deficit is drawn, after ACES.
    let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clockNow = fract(time / 8.0) * 8.0;
    let dtHold = fract((clockNow - prevC.g) / 8.0) * 8.0;
    let holdValid = prevC.a > -169.0 && prevC.a <= -168.0 && dtHold <= 0.5;
    let heldPrev = select(0.0, prevC.r * exp(-dtHold / 0.18), holdValid);
    let heldEmit = max(emitStrength, heldPrev);
    let trace = clamp(heldEmit - emitStrength, 0.0, 1.0);
    let display = clamp(acesToneMap(final_color) + neonColor * trace * 0.35, vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(display, finalAlpha));
    textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(min(heldEmit, 4.0), clockNow, 0.0, -168.5));
    textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
