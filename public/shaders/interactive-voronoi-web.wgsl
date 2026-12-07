// ═══════════════════════════════════════════════════════════════════
//  interactive-voronoi-web
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-09-21, 2026-10-31, 2026-12-07
//  Ideas: living neural web (pulses racing strands, firing synapse nodes); bass-synchronized firing bursts; myelin swell; refractory dim; calcium-indicator afterglow
//  A packing: state — r = held strand firing, g = 0, b = 0, a = -185 - 0.99*fract(t/8) (band (-186,-185] tag + frame clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGB + web alpha.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Voronoi Web
// Param1: Web Thickness
// Param2: Cell Scale
// Param3: Glow Strength
// Param4: Pulse Speed

fn hash2(p: vec2<f32>) -> vec2<f32> {
    var p2 = vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)));
    return -1.0 + 2.0 * fract(sin(p2) * 43758.5453123);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;
    var st = uv;
    st.x = st.x * aspect;

    let time = u.config.x;
    var mousePos = u.zoom_config.yz;
    var mouseSt = mousePos;
    mouseSt.x = mouseSt.x * aspect;

    let thickness = u.zoom_params.x * 0.1 + 0.01;
    let scale = u.zoom_params.y * 10.0 + 3.0;
    let glow = u.zoom_params.z * 2.0;
    let pulseSpeed = u.zoom_params.w;

    // Scale space
    let i_st = floor(st * scale);
    let f_st = fract(st * scale);

    var m_dist = 1.0;  // Minimum distance
    var m_point = vec2<f32>(0.0);

    // 1st pass: Find closest point
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            var neighbor = vec2<f32>(f32(x), f32(y));
            var point = hash2(i_st + neighbor);

            // Animate points
            var p_anim = 0.5 + 0.5 * sin(time * pulseSpeed + 6.2831 * point);
            var diff = neighbor + p_anim - f_st;
            var dist = length(diff);

            if (dist < m_dist) {
                m_dist = dist;
                m_point = point;
            }
        }
    }

    // 2nd pass: Distance to borders (Voronoi edges)
    var m_dist2 = 1.0;
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            var neighbor = vec2<f32>(f32(x), f32(y));
            var point = hash2(i_st + neighbor);
            var p_anim = 0.5 + 0.5 * sin(time * pulseSpeed + 6.2831 * point);

            var diff = neighbor + p_anim - f_st;
            var dist = length(diff);

            if (dist > m_dist + 0.0001) { // Skip the closest point itself
                // Intersection of two perpendicular bisectors logic simplified for "border distance"
                // Actually simpler: just find 2nd closest distance.
                // But better for edges: dot( (p1+p2)/2 - uv, normalize(p2-p1) )
                m_dist2 = min(m_dist2, dist);
            }
        }
    }

    // Check distance to mouse as an "external" voronoi point that overrides?
    // Or just overlay a web from the mouse?
    // Let's make the mouse attract the web lines.

    // Instead of complex 2nd pass edge detection, let's use the difference between closest and 2nd closest
    // This creates "mountains" at the edges.
    let edgeVal = m_dist2 - m_dist;

    let cellPhase = hash2(m_point).x * 6.2831;
    let pulseWave = sin(m_dist * 14.0 - time * (2.0 + pulseSpeed * 6.0) + cellPhase);
    let pulse = pow(max(pulseWave, 0.0), 4.0);

    // ── Idea: myelin swell ──────────────────────────────────────────
    // Thickness stays the slider. The charge already on the strand
    // swells that width as it passes.
    let myelin = thickness * (1.0 + pulse * 1.6);
    let web = smoothstep(myelin, 0.0, edgeVal);

    // ── Idea: refractory dim ────────────────────────────────────────
    // The negative half of the same pulse darkens the photo under the strand.
    let refractory = smoothstep(0.2, -0.65, pulseWave) * smoothstep(myelin * 1.8, 0.0, edgeVal);

    // Mouse influence: Glow intensity based on distance to mouse
    let distToMouse = length(st - mouseSt);
    let mouseInfluence = smoothstep(0.5, 0.0, distToMouse);

    // Sample original image. Refractory half-cycle darkens it before the glow.
    var color = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let srcA = color.a;
    color = vec4<f32>(color.rgb * (1.0 - refractory * 0.55), srcA);

    let bass = plasmaBuffer[0].x;

    // Living neural web — pulses race the strands (pulse computed above).
    let webPulse = web * (0.4 + pulse * 2.2);

    // Synapse nodes — the animated cell points themselves glow as firing hubs.
    let animPt = 0.5 + 0.5 * sin(time * pulseSpeed + 6.2831 * m_point);
    let nodeDist = length(animPt - f_st);
    let nodeFire = 0.6 + 0.4 * sin(time * 3.0 + cellPhase);
    let node = smoothstep(0.16, 0.0, nodeDist) * nodeFire;

    // Idea 2: bass-synchronized firing burst — on top of each cell's own
    // independent flicker, a bass hit sends one synchronized convulsion
    // through every strand and node at once, like a shared nerve impulse.
    let burst = bass * bass;

    // Mix web
    let webColor = vec3<f32>(0.0, 0.8, 1.0) + vec3<f32>(0.5 * sin(time), 0.0, 0.5 * cos(time));
    let nodeColor = vec3<f32>(0.7, 0.95, 1.0); // hotter white-cyan at the synapses

    // Final composite — strands carry traveling pulses, nodes flare.
    let finalGlow = webPulse * (glow + mouseInfluence * 2.0) * (1.0 + burst * 0.8);
    color = mix(color, vec4<f32>(webColor, 1.0), clamp(finalGlow * 0.5, 0.0, 1.0));
    color = color + vec4<f32>(webColor * finalGlow, 0.0);
    color = color + vec4<f32>(nodeColor * node * (glow + 0.5 + mouseInfluence * 2.0) * (1.0 + burst * 1.2), 0.0);

    let outRgb = aces(max(color.rgb, vec3<f32>(0.0)));
    let alpha = clamp(0.42 + web * 0.4 + node * 0.22 + color.a * 0.12, 0.0, 1.0);
    // ── Idea 5: calcium-indicator afterglow — in calcium imaging a strand keeps fluorescing after its spike has passed,
    // because the indicator decays far slower than the action potential. A holds the strand's firing (web * pulse);
    // it cools in real time (tau 0.25 s) and only the deficit (held - now) is drawn, in indicator green, after ACES.
    // The photo under the web is never stored, so nothing can smear; stale or foreign C (wrong tag, gap > 0.5 s) is ignored.
    let coord = vec2<i32>(global_id.xy);
    let firing = web * pulse;
    let prevS = textureLoad(dataTextureC, coord, 0);
    let clock = fract(time / 8.0) * 8.0;
    let inBand = prevS.a <= -185.0 && prevS.a > -186.0;
    let prevClock = clamp(-185.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let decayed = select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.25), inBand && dtS <= 0.5);
    let heldFiring = max(firing, decayed);
    let afterglow = (heldFiring - firing) * 0.4 * (0.5 + glow * 0.5);
    let glowRgb = min(outRgb + vec3<f32>(0.25, 1.0, 0.55) * afterglow, vec3<f32>(1.0));
    textureStore(writeTexture, coord, vec4<f32>(glowRgb, alpha));
    textureStore(dataTextureA, coord, vec4<f32>(heldFiring, 0.0, 0.0, -185.0 - 0.99 * (clock / 8.0)));

    // Pass depth
    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
