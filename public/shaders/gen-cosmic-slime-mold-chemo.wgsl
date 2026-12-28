// ═══════════════════════════════════════════════════════════════════
//  Cosmic Slime Mold — chemoattractant pass
//  Category: generative
//  Features: audio-reactive, mouse-driven, multi-pass, upgraded-rgba
//  Complexity: Low
//  Created: 2026-12-13
//  Upgraded: 2026-12-28
//  Ideas: diffusing chemoattractant field fed by oat-flake food pellets,
//         the feeder, clicks and the living trail itself
//  Ideas (2026-12-28): a click drops one more oat flake, which feeds the field
//         for 20 s where it landed (drawn by the render pass)
//  A packing: rgb = HDR history passed through from C untouched;
//             a = chemoattractant (0..3); texel (0,0) passes through
//             (its alpha is the growth-memory tag, 7 + memory)
// ═══════════════════════════════════════════════════════════════════
//  Runs twice before the render pass (graph repeat 2): one blur + decay +
//  deposit step each. Shares its pellet layout with the render pass.

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

fn hash1(n: f32) -> f32 {
    return fract(sin(n * 127.1) * 43758.5453123);
}

// Food pellet k for the current 24 s epoch, in the render pass's centred,
// aspect-corrected uv (y up in storage rows). .z = 0..1 fade in/out.
fn pellet(k: i32, time: f32, aspect: f32) -> vec3<f32> {
    let epoch = floor(time / 24.0 + f32(k) * 0.25);
    let ph = fract(time / 24.0 + f32(k) * 0.25);
    let s = epoch * 7.13 + f32(k) * 31.7;
    let p = vec2<f32>((hash1(s) - 0.5) * 0.8 * aspect, (hash1(s + 1.9) - 0.5) * 0.8);
    let fade = smoothstep(0.0, 0.12, ph) * (1.0 - smoothstep(0.85, 1.0, ph));
    return vec3<f32>(p, fade);
}

fn chemoAt(p: vec2<i32>, dimsI: vec2<i32>) -> f32 {
    let q = clamp(p, vec2<i32>(0), dimsI - vec2<i32>(1));
    // (0,0) carries the growth-memory tag; read its neighbour instead.
    let qq = select(q, vec2<i32>(1, 0), q.x == 0 && q.y == 0);
    let a = textureLoad(dataTextureC, qq, 0).a;
    return select(clamp(a, 0.0, 3.0), 0.0, a > 3.5);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = textureDimensions(writeTexture);
    let dimsI = vec2<i32>(dims);
    let pixel = vec2<i32>(gid.xy);
    if (any(pixel >= dimsI)) { return; }
    let res = vec2<f32>(dims);
    let time = u.config.x;
    let aspect = res.x / res.y;

    let own = textureLoad(dataTextureC, pixel, 0);
    if (pixel.x == 0 && pixel.y == 0) {
        textureStore(dataTextureA, pixel, own);
        return;
    }

    // 3x3 binomial blur at a stride that scales with the frame height, so
    // the field spreads the same fraction of the frame at any working size.
    let stride = max(1, i32(res.y / 90.0));
    var sum = 0.0;
    for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
            let w = f32((2 - abs(dx)) * (2 - abs(dy)));
            sum += w * chemoAt(pixel + vec2<i32>(dx, dy) * stride, dimsI);
        }
    }
    var c = sum / 16.0 * 0.996;

    let uv = (vec2<f32>(pixel) + 0.5 - res * 0.5) / min(res.x, res.y);
    let bass = plasmaBuffer[0].x;

    // Food pellets emit steadily.
    for (var k = 0; k < 4; k++) {
        let pl = pellet(k, time, aspect);
        let d = length(uv - pl.xy);
        c += 0.05 * pl.z * exp(-d * d * 900.0) * (1.0 + bass * 0.5);
    }
    // The feeder (pointer held) and fresh clicks; generative rows are y-up.
    let mUv = genPointerUv();
    let mouseNorm = (mUv - 0.5) * vec2<f32>(aspect, 1.0);
    if (u.zoom_config.w > 0.5) {
        let d = length(uv - mouseNorm);
        c += 0.08 * exp(-d * d * 400.0);
    }
    let n = min(u32(u.config.y), 50u);
    for (var i = 0u; i < n; i++) {
        let r = u.ripples[i];
        let age = time - r.z;
        let rp = (genRippleUv(i) - 0.5) * vec2<f32>(aspect, 1.0);
        let d = length(uv - rp);
        if (r.z > 0.0 && age >= 0.0 && age < 1.0) {
            c += 0.12 * (1.0 - age) * exp(-d * d * 600.0);
        }
        // Idea (2026-12-28): the click's dropped flake emits like a pellet for 20 s
        // (same fade as the render pass draws it with).
        if (r.z > 0.0 && age >= 0.0 && age < 20.0) {
            let drop = smoothstep(0.0, 0.5, age) * (1.0 - smoothstep(16.0, 20.0, age));
            c += 0.05 * drop * exp(-d * d * 900.0) * (1.0 + bass * 0.5);
        }
    }
    // The living trail deposits a little, so used tubes keep themselves fed.
    let trail = dot(max(own.rgb, vec3<f32>(0.0)), vec3<f32>(0.2126, 0.7152, 0.0722));
    c += 0.0008 * smoothstep(0.8, 2.5, trail);

    textureStore(dataTextureA, pixel, vec4<f32>(own.rgb, clamp(c, 0.0, 3.0)));
}
