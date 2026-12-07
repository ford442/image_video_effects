// ═══════════════════════════════════════════════════════════════════
//  astral-kaleidoscope-julia
//  Category: advanced-hybrid
//  Features: kaleidoscope, quaternion-julia, raymarching, depth-aware, audio-reactive
//  Complexity: Very High
//  Chunks From: astral-kaleidoscope.wgsl, spec-quaternion-julia.wgsl
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: photo-mapped Schlick reflection on the Julia surface; mirror-gap seam (dark line + bevel at the fold seams); quaternion w-slice; skim filament; mirror catchlight beside the bevel; exterior dust on the skim; filament afterglow (C read); reflection-order dimming
//  A packing: A = state, not colour: (held filament glow G 0..1, frame clock = time mod 8 s, 0, tag -76.5 in (-77,-76]);
//             C reads it back (Idea 5). writeTexture = ACES display RGB + alpha (unchanged); depth pass-through
//  Created: 2026-04-18
//  By: Agent CB-16 — Generative & Cosmic Enhancer
// ═══════════════════════════════════════════════════════════════════
//  4D Quaternion Julia set rendered through a kaleidoscope mirror
//  system. The fractal is raymarched, then its UV coordinates are
//  folded into kaleidoscope segments with chromatic separation.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

fn quaternionMul(a: vec4<f32>, b: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(
        a.x*b.x - a.y*b.y - a.z*b.z - a.w*b.w,
        a.x*b.y + a.y*b.x + a.z*b.w - a.w*b.z,
        a.x*b.z - a.y*b.w + a.z*b.x + a.w*b.y,
        a.x*b.w + a.y*b.z - a.z*b.y + a.w*b.x
    );
}

fn quaternionJuliaDE(p: vec3<f32>, c: vec4<f32>, slice: f32) -> f32 {
    var q = vec4<f32>(p, slice);
    var dq = vec4<f32>(1.0, 0.0, 0.0, 0.0);
    for (var i: i32 = 0; i < 12; i = i + 1) {
        dq = 2.0 * quaternionMul(q, dq);
        q = quaternionMul(q, q) + c;
        if (dot(q, q) > 256.0) { break; }
    }
    let r = max(length(q), 1e-4);
    let dr = length(dq);
    return 0.5 * r * log(r) / max(dr, 0.001);
}

fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn rotate2(v: vec2<f32>, a: f32) -> vec2<f32> {
    let s = sin(a); let c = cos(a);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let coord = vec2<i32>(gid.xy);
    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let time = u.config.x;

    // Kaleidoscope parameters
    // A mirror fan only closes for an integer count (a fractional count left a seam at the atan2 cut).
    let segments = max(3.0, round(u.zoom_params.x * 12.0 + 3.0));
    // RESCUE: Rotation Speed used to scale absolute time, so a nudge at long uptime
    // jumped the mirrors by t*Δspeed. Default 0.5 keeps the old rate time*0.25.
    let rotation = time * 0.25 + (u.zoom_params.y - 0.5) * 0.8;
    let spiralStr = u.zoom_params.z * 2.0;
    let aberration = u.zoom_params.w * 0.02;

    // Center with oscillation
    var center = vec2<f32>(0.5, 0.5) + vec2<f32>(sin(time * 0.3), cos(time * 0.4)) * 0.05;

    // ═══ Kaleidoscope UV Transform ═══
    let toPixel = uv - center;
    var r = length(toPixel);
    var a = atan2(toPixel.y, toPixel.x);

    let spiral = r * spiralStr * sin(time * 0.2);
    a = a + rotation + spiral;

    let segmentAngle = 2.0 * PI / segments;
    // ── Idea 6: reflection-order dimming. Wedge k of the fan is seen after k mirror reflections (counting
    // the shorter way round from the primary wedge); every front-surface mirror returns ~96% with a faint
    // green-glass cast, so the image dims and greens sector by sector: R^n, not a path absorption.
    let wedgeRaw = floor(a / segmentAngle);
    let wedge = wedgeRaw - segments * floor(wedgeRaw / segments);
    let reflOrder = min(wedge, segments - wedge);
    let mirrorLoss = pow(vec3<f32>(0.955, 0.975, 0.96), vec3<f32>(reflOrder));
    a = a - segmentAngle * floor(a / segmentAngle);
    if (a < 0.0) { a = a + segmentAngle; }
    if (a > segmentAngle * 0.5) { a = segmentAngle - a; }
    // 2026-11 Idea 2: distance to the nearest mirror seam, in angle.
    let seamDist = min(a, segmentAngle * 0.5 - a);

    // RESCUE: log(r+0.1) is negative across the frame, so the old pulse shoved every
    // ray off axis (0 hits, including the centre). The radius breathes instead.
    let r_pulse = r * (1.0 + 0.12 * sin(time));
    let kUV = center + vec2<f32>(cos(a), sin(a)) * r_pulse;

    // ═══ Quaternion Julia Raymarch ═══
    // Zoom is a constant: it used to be bound to absolute time and ran away.
    // 2.75 seen from z=-2.5 is still a dot (about 1% of rays). z=-1.15 and zoom 1.2
    // put the same set across the wedges. Pointer no longer retunes the Julia.
    let zoom = 1.2;
    let morphSpeed = 0.55;
    let colorCycles = 1.75;
    let detail = 6.0;

    let mousePos = u.zoom_config.yz;
    let isMouseDown = u.zoom_config.w > 0.5;

    var ro = vec3<f32>(0.0, 0.0, -1.15);
    var rd = normalize(vec3<f32>((kUV - 0.5) * 2.0, 1.0));

    if (isMouseDown) {
        let rotY = (mousePos.x - 0.5) * 3.14;
        let rotX = (mousePos.y - 0.5) * 1.57;
        let cy = cos(rotY); let sy = sin(rotY);
        let cx = cos(rotX); let sx = sin(rotX);
        ro = vec3<f32>(ro.x * cy + ro.z * sy, ro.y, -ro.x * sy + ro.z * cy);
        rd = vec3<f32>(rd.x * cy + rd.z * sy, rd.y, -rd.x * sy + rd.z * cy);
        rd = vec3<f32>(rd.x, rd.y * cx - rd.z * sx, rd.y * sx + rd.z * cx);
    } else {
        let autoRot = time * 0.1;
        let ca = cos(autoRot); let sa = sin(autoRot);
        ro = vec3<f32>(ro.x * ca + ro.z * sa, ro.y, -ro.x * sa + ro.z * ca);
        rd = vec3<f32>(rd.x * ca + rd.z * sa, rd.y, -rd.x * sa + rd.z * ca);
    }

    let t = time * morphSpeed;
    let c = vec4<f32>(
        -0.2 + 0.1 * sin(t * 0.7),
        0.6 + 0.15 * cos(t * 0.5),
        0.1 * sin(t * 0.3),
        0.2 * cos(t * 0.4)
    );

    // ── Idea 1: quaternion w-slice. The march used to pin q.w at 0.
    // Bass adds a second slow term. Silence leaves the original slice.
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let slice = 0.12 * sin(time * 0.17) + audio.x * 0.05 * sin(time * 0.11 + 1.3);
    var t_dist = 0.0;
    var hit = false;
    var steps = 0;
    var minD = 10.0;
    for (var i: i32 = 0; i < 48; i = i + 1) {
        let p = ro + rd * t_dist;
        let d = quaternionJuliaDE(p * zoom, c, slice) / zoom;
        minD = min(minD, d);
        if (d < 0.001) { hit = true; steps = i; break; }
        if (t_dist > 8.0) { break; }
        t_dist = t_dist + max(d, 0.002);
    }

    var col = vec3<f32>(0.0);
    var alpha = 0.0;
    var glowNow = 0.0;   // Idea 5: filament glow at this pixel now (0..1)

    if (hit) {
        let p = ro + rd * t_dist;
        let e = vec2<f32>(0.001, 0.0);
        let n = normalize(vec3<f32>(
            quaternionJuliaDE((p + e.xyy) * zoom, c, slice) - quaternionJuliaDE((p - e.xyy) * zoom, c, slice),
            quaternionJuliaDE((p + e.yxy) * zoom, c, slice) - quaternionJuliaDE((p - e.yxy) * zoom, c, slice),
            quaternionJuliaDE((p + e.yyx) * zoom, c, slice) - quaternionJuliaDE((p - e.yyx) * zoom, c, slice)
        ));
        let lightDir = normalize(vec3<f32>(0.5, 0.8, -0.3));
        let diff = max(dot(n, lightDir), 0.0);
        let spec = pow(max(dot(reflect(-lightDir, n), -rd), 0.0), 32.0);
        let ao = 1.0 - f32(steps) / 48.0;
        let hue = f32(steps) / detail + time * 0.05 * colorCycles;
        let baseColor = vec3<f32>(
            0.5 + 0.5 * cos(6.28318 * (hue + 0.0)),
            0.5 + 0.5 * cos(6.28318 * (hue + 0.33)),
            0.5 + 0.5 * cos(6.28318 * (hue + 0.67))
        );
        col = baseColor * (diff * 0.7 + 0.3) * ao + vec3<f32>(spec * 0.5);
        // 2026-11 Idea 1: photo-mapped Schlick reflection. The glossy fractal reflects the photo: the
        // reflected view ray indexes the photo at 0.5 + refl.xy * 0.5, weighted by Schlick Fresnel (F0 0.04).
        let reflRay = reflect(rd, n);
        let envPhoto = textureSampleLevel(readTexture, u_sampler, clamp(vec2<f32>(0.5) + reflRay.xy * 0.5, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        let schlick = 0.04 + 0.96 * pow(1.0 - max(dot(n, -rd), 0.0), 5.0);
        col = col + envPhoto * schlick * 0.8;
        alpha = 1.0;
        glowNow = 0.6 + 0.4 * clamp(spec, 0.0, 1.0);
    } else {
        let bgUV = uv + vec2<f32>(sin(time * 0.1 + uv.y * 3.0), cos(time * 0.1 + uv.x * 3.0)) * 0.02;
        col = textureSampleLevel(readTexture, u_sampler, bgUV, 0.0).rgb * 0.3;
        // ── Idea 2: skim filament. A miss keeps the closest approach and draws
        // the same step-colour where the ray grazed the set.
        let skim = exp(-max(minD, 0.0) * 10.0);
        let skimHue = 0.15 + time * 0.05 * colorCycles;
        let filament = vec3<f32>(
            0.5 + 0.5 * cos(6.28318 * (skimHue + 0.0)),
            0.5 + 0.5 * cos(6.28318 * (skimHue + 0.33)),
            0.5 + 0.5 * cos(6.28318 * (skimHue + 0.67))
        );
        col = col + filament * skim * (0.9 + audio.z * 0.45);
        alpha = max(0.5, skim);
        glowNow = skim;
    }

    // ═══ Chromatic Separation on Kaleidoscope Edges ═══
    let chromaOffset = aberration * (1.0 + spiralStr);
    let uvR = rotate2(kUV - center, chromaOffset) + center;
    let uvB = rotate2(kUV - center, -chromaOffset) + center;

    let bgR = textureSampleLevel(readTexture, u_sampler, clamp(uvR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let bgB = textureSampleLevel(readTexture, u_sampler, clamp(uvB, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;

    if (!hit) {
        col = vec3<f32>(bgR, col.g, bgB);
    }

    // 2026-11 Idea 2: mirror-gap seam. Where the fold meets a mirror there is a dark gap with a thin
    // bevel beside it (the glass edge catching light), on both the fractal and the background.
    let gapW = segmentAngle * 0.03;
    let seamGap = 1.0 - smoothstep(0.0, gapW, seamDist);
    let seamBevel = smoothstep(gapW, gapW * 2.0, seamDist) * (1.0 - smoothstep(gapW * 2.0, gapW * 3.5, seamDist));
    col = col * (1.0 - 0.6 * seamGap) + vec3<f32>(0.08) * seamBevel;
    col = col * mirrorLoss;

    // ── Idea 3: mirror catchlight. A thin line just outside the bevel, tinted
    // by the photo. The dark gap above is unchanged. Mids brighten it.
    let catchD = abs(seamDist - gapW * 4.2) / max(gapW, 1e-4);
    let catchLine = exp(-catchD * catchD * 4.0) * (1.0 + audio.y);
    let catchPhoto = textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    col = col + catchPhoto * catchLine * 0.55 + vec3<f32>(0.85) * catchLine * 0.15;

    // ── Idea 4: exterior dust. Sparse static motes only where the ray grazed
    // the set. A miss far from the surface stays the dim photo.
    let moteH = hash22(floor(uv * res)).x;
    let mote = step(0.972, moteH) * exp(-max(minD, 0.0) * 6.0);
    col = col + vec3<f32>(0.95, 0.92, 1.0) * mote;

    let display0 = toneMapACES(col);

    // ── Idea 5: filament afterglow (THE READ). The Julia surface and its skim filaments glow; the mirrors
    // turn, the camera orbits and the set morphs, so lit filaments sweep across the frame. Like a glow-
    // discharge filament, a lit filament that moves off a pixel keeps a short afterglow. C holds the held
    // glow G at this texel (A = (G, clock, 0, -76.5)); G = max(now, G_prev * exp(-dt / 0.25 s)) in REAL
    // time (dt from the clock). Only the deficit G - now glows, in the filament hue, in display space after
    // ACES, on writeTexture only. Zero / foreign C (tag outside (-77,-76]) or a stale clock: G = now, no
    // trail, no fade-in. A still frame has no deficit. Gain < 1: bounded.
    let prevG = textureLoad(dataTextureC, coord, 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtG = fract((time - prevG.g) / 8.0) * 8.0;
    let gOk = prevG.a <= -76.0 && prevG.a > -77.0 && dtG <= 0.5;
    let gHeld = max(glowNow, select(0.0, clamp(prevG.r, 0.0, 1.0), gOk) * exp(-dtG / 0.25));
    let after = smoothstep(0.02, 0.35, gHeld - glowNow);
    let afterHue = 0.15 + time * 0.05 * colorCycles;
    let afterCol = vec3<f32>(
        0.5 + 0.5 * cos(6.28318 * (afterHue + 0.0)),
        0.5 + 0.5 * cos(6.28318 * (afterHue + 0.33)),
        0.5 + 0.5 * cos(6.28318 * (afterHue + 0.67))
    );
    let display = min(display0 + afterCol * after * 0.6 * mirrorLoss, vec3<f32>(1.0));
    let luma = dot(display0, vec3<f32>(0.299, 0.587, 0.114));
    let finalAlpha = mix(0.7, 1.0, luma) * alpha;

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    textureStore(writeTexture, coord, vec4<f32>(display, finalAlpha));
    textureStore(dataTextureA, coord, vec4<f32>(gHeld, clockNow, 0.0, -76.5));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
