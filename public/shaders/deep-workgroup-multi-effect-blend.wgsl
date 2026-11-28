// ═══════════════════════════════════════════════════════════════════════════
//  Deep-Workgroup Multi-Effect Blend
//  Category: advanced-hybrid
//  Features: deep-workgroup, shared-memory, workgroup-barrier, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-09
//  Ideas: content-arbitrated lane weights; phosphor afterglow decay from C history; held-pointer lane solo lens
//  A packing: display RGB; .a = phosphor afterglow luminance (read back from C next frame)
//  requiresDeepWorkgroup: true
//  Requires: maxComputeInvocationsPerWorkgroup >= 1024 (16×16×4)
//
//  Uses a 16×16×4 workgroup (1024 invocations) where the four Z-layers
//  compute four independent effects on the same tile in parallel:
//    Z=0  Edge detection  (Sobel gradient)
//    Z=1  Bloom           (bright-pass + local spread via shared memory)
//    Z=2  Hue shift       (HSV rotation keyed to time + param)
//    Z=3  Phosphor glow   (green phosphor scanline + decay)
//
//  After all four lanes finish their per-pixel work they write into a
//  shared memory tile.  A single workgroupBarrier() ensures all writes
//  are visible before Z=0 reads all four results and blends them into the
//  final output pixel.
//
//  NOTE: This shader will only be loaded on GPUs that report
//  maxComputeInvocationsPerWorkgroup >= 1024 (Apple M1/M2/M3, NVIDIA RTX,
//  AMD RDNA2+).  The JSON entry carries "requiresDeepWorkgroup": true.
// ═══════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
// zoom_params: x=blend, y=hueSpeed, z=bloomThresh, w=phosphorAmt

// ── Shared memory tile ───────────────────────────────────────────────────────
// Layout: shared[z][y][x]  — 4 effect lanes × 16 × 16 = 1024 vec4 entries
var<workgroup> shared_tile: array<array<array<vec4<f32>, 16>, 16>, 4>;

// ── Helpers ──────────────────────────────────────────────────────────────────

fn luminance(c: vec3<f32>) -> f32 {
    return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

// RGB → HSV
fn rgb_to_hsv(c: vec3<f32>) -> vec3<f32> {
    let K = vec4<f32>(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    let p = select(vec4<f32>(c.bg, K.wz), vec4<f32>(c.gb, K.xy), c.b < c.g);
    let q = select(vec4<f32>(p.xyw, c.r), vec4<f32>(c.r, p.yzx), p.x < c.r);
    let d = q.x - min(q.w, q.y);
    let e = 1.0e-10;
    return vec3<f32>(abs(q.z + (q.w - q.y) / (6.0 * d + e)), d / (q.x + e), q.x);
}

// HSV → RGB
fn hsv_to_rgb(c: vec3<f32>) -> vec3<f32> {
    let K = vec4<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);
    let p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);
    return c.z * mix(K.xxx, clamp(p - K.xxx, vec3<f32>(0.0), vec3<f32>(1.0)), c.y);
}

// ── Main entry point ─────────────────────────────────────────────────────────

// FIX 2026-11-09: restored @workgroup_size(16, 16, 4). A blanket 16x16x1 rewrite left lid.z
// always 0, so only the edge lane ran and lanes 1..3 blended in as zero (a 1/4-brightness image).
@compute @workgroup_size(16, 16, 4)
fn main(
    @builtin(global_invocation_id)   gid: vec3<u32>,
    @builtin(local_invocation_id)    lid: vec3<u32>,
    @builtin(workgroup_id)           wgid: vec3<u32>,
) {
    let resX = u32(u.config.z);
    let resY = u32(u.config.w);

    // Out-of-bounds threads still participate in the workgroup barrier below
    // (barriers must be in uniform control flow); they only skip the final store.
    let inBounds = gid.x < resX && gid.y < resY;

    let time        = u.config.x;
    let uv          = (vec2<f32>(gid.xy) + 0.5) / vec2<f32>(f32(resX), f32(resY));
    let texelSize   = vec2<f32>(1.0) / vec2<f32>(f32(resX), f32(resY));

    // Parameters
    let blendMix    = clamp(u.zoom_params.x, 0.0, 1.0);   // 0=original..1=full effect
    let hueSpeed    = u.zoom_params.y * 2.0;               // hue rotation speed
    let bloomThresh = 0.3 + u.zoom_params.z * 0.6;        // bloom threshold
    let phosphorAmt = u.zoom_params.w;                     // phosphor intensity

    // Base colour for this pixel
    let base = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;

    var lane_result = vec4<f32>(0.0);

    // ── Z=0  Sobel edge detection ────────────────────────────────────────────
    if (lid.z == 0u) {
        // Sample 3×3 neighbourhood
        let tl = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>(-1.0, -1.0), 0.0).rgb);
        let tc = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 0.0, -1.0), 0.0).rgb);
        let tr = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 1.0, -1.0), 0.0).rgb);
        let ml = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>(-1.0,  0.0), 0.0).rgb);
        let mr = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 1.0,  0.0), 0.0).rgb);
        let bl = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>(-1.0,  1.0), 0.0).rgb);
        let bc = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 0.0,  1.0), 0.0).rgb);
        let br = luminance(textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 1.0,  1.0), 0.0).rgb);

        let gx = -tl - 2.0*ml - bl + tr + 2.0*mr + br;
        let gy = -tl - 2.0*tc - tr  + bl + 2.0*bc + br;
        let edge = clamp(sqrt(gx*gx + gy*gy) * 3.0, 0.0, 1.0);

        // Colour edges with a neon cyan tint
        let edgeColour = vec3<f32>(0.0, edge, edge * 0.8);
        // .a carries this lane's arbitration weight (Idea: content-arbitrated lane weights).
        lane_result = vec4<f32>(mix(base.rgb, edgeColour, edge * blendMix), 0.6 + edge * 2.0);
    }

    // ── Z=1  Bloom (bright-pass + local average) ─────────────────────────────
    if (lid.z == 1u) {
        // 5-tap cross blur (approximates bloom spread)
        let c0 = textureSampleLevel(readTexture, u_sampler, uv,                                           0.0).rgb;
        let c1 = textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 2.0,  0.0), 0.0).rgb;
        let c2 = textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>(-2.0,  0.0), 0.0).rgb;
        let c3 = textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 0.0,  2.0), 0.0).rgb;
        let c4 = textureSampleLevel(readTexture, u_sampler, uv + texelSize * vec2<f32>( 0.0, -2.0), 0.0).rgb;
        let blurred = (c0 + c1 + c2 + c3 + c4) / 5.0;

        // Keep only bright parts (bright-pass filter)
        let thresh = bloomThresh * (1.0 - bass * 0.25);
        let bright = max(vec3<f32>(0.0), blurred - thresh) / (1.0 - thresh);
        let bloom  = base.rgb + bright * 1.5 * (1.0 + bass * 0.5);
        lane_result = vec4<f32>(mix(base.rgb, clamp(bloom, vec3<f32>(0.0), vec3<f32>(1.2)), blendMix),
                                0.6 + luminance(bright) * 3.0);
    }

    // ── Z=2  Hue shift ───────────────────────────────────────────────────────
    if (lid.z == 2u) {
        var hsv = rgb_to_hsv(base.rgb);
        hsv.x = fract(hsv.x + time * hueSpeed * 0.05 * (1.0 + mids * 0.5));
        let shifted = hsv_to_rgb(hsv);
        // Saturated pixels show the hue rotation, so they vote for this lane.
        lane_result = vec4<f32>(mix(base.rgb, shifted, blendMix), 0.6 + hsv.y * 1.2);
    }

    // ── Z=3  Phosphor scanline glow ──────────────────────────────────────────
    if (lid.z == 3u) {
        // Scanline: brighten even rows, dim odd rows
        let scanline = select(0.75, 1.0, (gid.y & 1u) == 0u);

        // Green channel boost (classic green phosphor)
        let phosphor = vec3<f32>(
            base.r * 0.3,
            base.g * 1.4,
            base.b * 0.3
        ) * scanline;

        // Add faint horizontal scan glow
        let glow = vec3<f32>(0.0, 0.05 * scanline, 0.0) * luminance(base.rgb);
        // Idea: phosphor afterglow — the green trace decays from last frame's A.a (read via C),
        // so motion leaves a P1-style persistence tail instead of an instant scanline tint.
        let dims = vec2<i32>(i32(resX), i32(resY));
        let prev = textureLoad(dataTextureC, clamp(vec2<i32>(gid.xy), vec2<i32>(0), dims - vec2<i32>(1)), 0).a;
        let prevGlow = select(0.0, clamp(prev, 0.0, 1.5), prev == prev);
        let decay = 0.85 * phosphorAmt;
        let afterglow = max(luminance(base.rgb) * 1.4 * scanline, prevGlow * decay);
        let result = clamp(phosphor + glow + vec3<f32>(0.1, 1.0, 0.25) * max(afterglow - luminance(base.rgb) * 1.4 * scanline, 0.0),
                           vec3<f32>(0.0), vec3<f32>(1.5));
        // .a = afterglow (its vote is uniform, computed in the blend). The tile stays at
        // 16 KiB: a separate afterglow array would exceed maxComputeWorkgroupStorageSize.
        lane_result = vec4<f32>(mix(base.rgb, result, phosphorAmt * blendMix), afterglow);
    }

    // Write this lane's result into shared memory
    shared_tile[lid.z][lid.y][lid.x] = lane_result;

    // ── Synchronise all lanes ─────────────────────────────────────────────────
    workgroupBarrier();

    // ── Z=0 blends all four results and writes the final pixel ───────────────
    if (lid.z == 0u && inBounds) {
        let edge_out     = shared_tile[0][lid.y][lid.x];
        let bloom_out    = shared_tile[1][lid.y][lid.x];
        let hue_out      = shared_tile[2][lid.y][lid.x];
        let phosphor_out = shared_tile[3][lid.y][lid.x];

        // Idea: content-arbitrated lane weights — each lane's .a is a vote (edge strength,
        // bloom energy, saturation, phosphor amount), so edges read as neon, highlights bloom
        // and flat colour hue-shifts instead of a uniform 25% wash of everything.
        var w = vec4<f32>(edge_out.a, bloom_out.a, hue_out.a, 0.6 + phosphorAmt * 0.6);

        // Idea: held-pointer lane solo lens — while held, a disc under the pointer solos the
        // lane chosen by angle around it (4 quadrants = 4 lanes), a live A/B of the workers.
        let aspect = f32(resX) / max(f32(resY), 1.0);
        let toM = (uv - u.zoom_config.yz) * vec2<f32>(aspect, 1.0);
        let held = u.zoom_config.w > 0.5;
        let lensMask = select(0.0, smoothstep(0.2, 0.17, length(toM)), held);
        let quad = u32(floor((atan2(toM.y, toM.x) / 6.2831853 + 0.5) * 4.0)) % 4u;
        let solo = vec4<f32>(f32(quad == 0u), f32(quad == 1u), f32(quad == 2u), f32(quad == 3u)) * 8.0;
        w = mix(w, solo + 1e-3, lensMask);

        let blended = (edge_out.rgb * w.x + bloom_out.rgb * w.y + hue_out.rgb * w.z + phosphor_out.rgb * w.w)
                    / max(w.x + w.y + w.z + w.w, 1e-4);

        let rgb = mix(base.rgb, blended, blendMix);
        let alpha = clamp(base.a * (0.8 + 0.2 * blendMix) + lensMask * 0.1, 0.0, 1.0);
        let final_colour = vec4<f32>(rgb, alpha);

        textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(acesToneMap(final_colour.rgb), final_colour.a));
        textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(rgb, phosphor_out.a));
        let depth_in = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
        textureStore(writeDepthTexture, gid.xy, vec4<f32>(depth_in, 0.0, 0.0, 0.0));
    }
}
