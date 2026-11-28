// ═══════════════════════════════════════════════════════════════════
//  Watercolor Bloom
//  Category: image
//  Features: audio-reactive, temporal, upgraded-rgba, semantic-alpha
//  Complexity: Medium
//  Upgraded: 2026-11-10
//  Ideas: pigment granulation in paper valleys; C-history backrun cauliflower
//         (2026-11-10) coffee-ring pigment pooling — pigment collects at the
//         wash boundary (src vs bloom mismatch) and darkens subtractively;
//         wet-on-wet subtractive bleed — a neighbouring wash downstream of
//         the flow mixes in multiplicatively, like real pigments.
//  A packing: display RGBA
// ═══════════════════════════════════════════════════════════════════
//  Applies a soft, feathered watercolor bloom using multi-tap
//  Gaussian-like blurring, paper texture, and wet-edge darkening.
//  The bloom radius and paper absorption expand with audio energy.
//  Temporal feedback (dataTextureC) lets wet paint slowly dry.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=BloomRadius, y=WetEdge, z=PaperTexture, w=DrySpeed

fn hash2(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

// 2D paper-fibre noise (multi-octave)
fn paperNoise(uv: vec2<f32>, scale: f32) -> f32 {
    let p = uv * scale;
    let i = floor(p);
    let f = fract(p);
    let s = f * f * (3.0 - 2.0 * f);
    let a = hash2(i);
    let b = hash2(i + vec2<f32>(1.0, 0.0));
    let c = hash2(i + vec2<f32>(0.0, 1.0));
    let d = hash2(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, s.x), mix(c, d, s.x), s.y);
}

// Gaussian weighted tap blur
fn bloomSample(uv: vec2<f32>, offset: vec2<f32>, weight: f32) -> vec4<f32> {
    return textureSampleLevel(readTexture, u_sampler, clamp(uv + offset, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0) * weight;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims  = u.config.zw;
    if (f32(gid.x) >= dims.x || f32(gid.y) >= dims.y) { return; }

    let uv    = vec2<f32>(gid.xy) / dims;
    let coord = vec2<i32>(gid.xy);
    let ps    = 1.0 / dims;
    let time  = u.config.x;

    // Audio
    let audio  = plasmaBuffer[0].xyz;
    let bass   = audio.x;
    let mid    = audio.y;

    // Params
    let bloomR    = mix(0.003, 0.025, u.zoom_params.x) * (1.0 + bass * 2.0);
    let wetEdge   = mix(0.0, 1.0, u.zoom_params.y);
    let paperStr  = mix(0.0, 0.25, u.zoom_params.z);
    let dryRate   = mix(0.01, 0.18, u.zoom_params.w);

    let mouse = u.zoom_config.yz;
    let held = step(0.5, u.zoom_config.w);
    let aspect = dims.x / dims.y;
    let mouseDelta = (uv - mouse) * vec2<f32>(aspect, 1.0);
    let wetBrush = (1.0 - smoothstep(0.04, 0.32, length(mouseDelta))) * held;

    var clickBloom = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var rippleIndex = 0u; rippleIndex < rippleCount; rippleIndex = rippleIndex + 1u) {
        let ripple = u.ripples[rippleIndex];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let delta = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
            clickBloom += smoothstep(0.026, 0.0, abs(length(delta) - age * 0.36)) * exp(-age * 1.35);
        }
    }

    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

    // Multi-tap bloom kernel (13-tap approximation)
    let OFFSETS = array<vec2<f32>, 13>(
        vec2<f32>( 0.0,  0.0),
        vec2<f32>( 1.0,  0.0), vec2<f32>(-1.0,  0.0),
        vec2<f32>( 0.0,  1.0), vec2<f32>( 0.0, -1.0),
        vec2<f32>( 1.0,  1.0), vec2<f32>(-1.0,  1.0),
        vec2<f32>( 1.0, -1.0), vec2<f32>(-1.0, -1.0),
        vec2<f32>( 2.0,  0.0), vec2<f32>(-2.0,  0.0),
        vec2<f32>( 0.0,  2.0), vec2<f32>( 0.0, -2.0)
    );
    let WEIGHTS = array<f32, 13>(
        0.2, 0.1, 0.1, 0.1, 0.1,
        0.05, 0.05, 0.05, 0.05,
        0.025, 0.025, 0.025, 0.025
    );

    var bloom = vec4<f32>(0.0);
    for (var i = 0; i < 13; i++) {
        bloom += bloomSample(uv, OFFSETS[i] * ps * (bloomR / ps.x) * (1.0 + wetBrush * 0.5 + clickBloom * 0.4), WEIGHTS[i]);
    }

    // Watercolor pigment: desaturate slightly, push toward warm tones
    let luma = dot(bloom.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let desat = mix(bloom.rgb, vec3<f32>(luma), 0.15);
    let warm  = desat + vec3<f32>(0.02, 0.01, -0.02) * (1.0 - luma);

    // Paper texture + granulation in fibre valleys
    let paper = paperNoise(uv, 80.0) * paperStr;
    var col   = warm * (1.0 - paper * 0.5) + vec3<f32>(paper * 0.03);
    let valleys = smoothstep(0.55, 0.18, paperNoise(uv * vec2<f32>(1.7, 1.0), 110.0));
    col = mix(col, col * vec3<f32>(0.78, 0.82, 0.88), valleys * paperStr * 2.4);
    let pigmentRunner = pow(max(0.0, sin(uv.x * 63.0 + uv.y * 29.0 - time * 15.0)), 14.0);
    col += vec3<f32>(0.12, 0.05, 0.16) * pigmentRunner * (0.08 + audio.z * 0.14 + wetBrush * 0.12);

    // Wet-edge darkening: darken near the brightest/darkest transition
    let edgeDark = 1.0 - wetEdge * smoothstep(0.3, 0.7, luma) * 0.5;
    col *= edgeDark;

    // Coffee-ring pooling: where the sharp source disagrees with the bloomed
    // wash we are at the drying boundary; pigment pools there (subtractive).
    let boundary = smoothstep(0.03, 0.18, length(src.rgb - bloom.rgb));
    let pooled = col * mix(vec3<f32>(1.0), clamp(bloom.rgb * 1.2, vec3<f32>(0.25), vec3<f32>(1.0)), 0.6);
    col = mix(col, pooled * 0.82, boundary * wetEdge * 0.7);

    // Wet-on-wet bleed: a neighbouring wash multiplies in (pigment, not light).
    let bleedDir = normalize(vec2<f32>(sin(uv.y * 18.0 + time * 2.0), -1.0));
    let neighbour = textureSampleLevel(readTexture, u_sampler, clamp(uv - bleedDir * bloomR * 3.0, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb;
    let bleedAmt = (0.18 + wetBrush * 0.35 + mid * 0.1) * smoothstep(0.02, 0.2, length(neighbour - src.rgb));
    col = mix(col, col * clamp(neighbour * 1.35, vec3<f32>(0.2), vec3<f32>(1.2)), bleedAmt);

    // Advect wet pigment along a smooth diagonal flow, then let it dry.
    let wetFlow = vec2<f32>(sin(uv.y * 18.0 + time * 2.0), -1.0) * (1.0 + wetBrush * 2.0 + mid);
    let historyCoord = clamp(coord - vec2<i32>(round(wetFlow)), vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1));
    let prev = textureLoad(dataTextureC, historyCoord, 0);
    let prevLuma = dot(prev.rgb, vec3<f32>(0.299, 0.587, 0.114));
    let washLuma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
    let backrunAmt = smoothstep(0.02, 0.14, prevLuma - washLuma) * (1.0 - dryRate);
    let cauliflower = paperNoise(uv * vec2<f32>(3.1, 2.4) + vec2<f32>(time * 0.07, 0.0), 48.0);
    let frill = smoothstep(0.42, 0.72, cauliflower) * backrunAmt;
    col = mix(col, mix(prev.rgb, col, 0.35), frill * 0.55);
    let retention = clamp(1.0 - dryRate + wetBrush * 0.04, 0.0, 0.995);
    let freshPigment = vec4<f32>(col + vec3<f32>(0.12, 0.04, 0.08) * clickBloom, bloom.a);
    let accumulated = mix(freshPigment, prev, retention * (1.0 - mid * 0.1));
    var finalColor  = accumulated;

    // Semantic alpha
    let alpha = clamp(src.a * (0.85 + luma * 0.15), 0.0, 1.0);
    finalColor.a = alpha;

    finalColor = vec4<f32>(acesToneMap(clamp(finalColor.rgb, vec3<f32>(0.0), vec3<f32>(4.0))), alpha);
    textureStore(writeTexture, coord, finalColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(luma, 0.0, 0.0, 1.0));
    textureStore(dataTextureA, coord, finalColor);
    // B write removed: single-pass, A→C copy wins, B was never read (pass2-stores).
}
