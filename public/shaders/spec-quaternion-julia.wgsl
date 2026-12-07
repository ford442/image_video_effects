// ═══════════════════════════════════════════════════════════════════
//  spec-quaternion-julia
//  Category: generative
//  Features: quaternion, 4D, raymarching, fractal, audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Very High
//  Chunks From: chunk-library (hash22)
//  Created: 2026-04-18
//  By: Agent 3C — Spectral Computation Pioneer
//  Upgraded: 2026-07-26 (Batch 16 — Optimizer pass), 2026-11-01, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: hyperplane slice drift (the 3-D cut slides through the 4-D set via w0); DE cone soft shadow;
//         equipotential shells (§12.2E smooth iteration count); five-tap DE ambient occlusion (§12.2E step-count AO);
//         real-axis orbit trap (§12.2E); neighbouring-slice ghost; chronophotographic slice echo (retreating
//         lobes leave a fading echo of the last cut, C read); fourth-dimension contour lines on the body
//  Rescue (2026-11-29): the first march step overshot INTO the set (about half the default hit pixels were
//    accepted at negative distance; the body vanished at Zoom 1) — steps are now bounded outside the
//    bounding sphere; integer step-count hue gave rainbow salt-and-pepper — now the smooth escape count;
//    a vertical drag pitched the view ray but not the camera (body left the frame); background alpha
//    rose away from the body.
//  A packing: A.rgb = raw HDR colour (pre-ACES, same space as col), A.a = −4 − hit-ness: −5 on the body, decaying
//         toward −4 on echoes, −4 elsewhere — C.a in [−5, −4] marks this shader's own frame (zero C / foreign pictures fail).
//         ACES on writeTexture only; writeTexture alpha unchanged.
// ═══════════════════════════════════════════════════════════════════
//  4D Quaternion Julia Set Raymarched
//  Raymarches a 4D quaternion Julia set projected into 3D and then
//  to screen. The 4th dimension animates over time creating organic
//  morphing fractal forms.
//
//  Upgrade notes:
//   - 'Detail Level' slider now truly drives the DE iteration count.
//   - Background alpha is clamped to [0,1] (rgba32float contract).
//   - Bass multiplies morph speed, mids drift the 4D constant c.w.
//   - IQ cosine palette keyed on the minimum orbit-trap distance
//     accumulated over the whole march (classic Julia glow bands).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// |q| bound of the filled set for every c this shader can build: (1 + sqrt(1 + 4|c|)) / 2 <= 1.6.
const JULIA_BOUND: f32 = 1.65;

// Min distance of the orbit to the real axis, from the most recent DE call.
var<private> g_axisTrap: f32 = 1000.0;

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// Sacred quaternion algebra — component order must never change.
fn quaternionMul(a: vec4<f32>, b: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(
        a.x*b.x - a.y*b.y - a.z*b.z - a.w*b.w,
        a.x*b.y + a.y*b.x + a.z*b.w - a.w*b.z,
        a.x*b.z - a.y*b.w + a.z*b.x + a.w*b.y,
        a.x*b.w + a.y*b.z - a.z*b.y + a.w*b.x
    );
}

// Distance estimator for the 4D quaternion Julia set.
// Returns: x = distance estimate, y = orbit trap (min |q| over iteration).
// The escape radius (256.0) and the 0.5 * r * log(r) / dr estimator are
// preserved verbatim — fractal correctness depends on them. r is clamped
// away from 0 before log() to avoid a first-iteration -inf.
fn quaternionJuliaDE(p: vec3<f32>, c: vec4<f32>, iters: i32, w0: f32) -> vec2<f32> {
    // 2026-11 Idea 1: the start quaternion is (p, w0). HEAD fixed the slice at w0 = 0. dq still starts
    // at 1 (the derivative is taken with respect to p), so the DE derivation is unchanged.
    var q = vec4<f32>(p, w0);
    var dq = vec4<f32>(1.0, 0.0, 0.0, 0.0);
    var trap = 1000.0;
    g_axisTrap = 1000.0;

    for (var i: i32 = 0; i < iters; i = i + 1) {
        dq = 2.0 * quaternionMul(q, dq);
        q = quaternionMul(q, q) + c;
        trap = min(trap, length(q));
        // ── Idea (2026-11-30): orbit trap to the real axis (§12.2E).
        g_axisTrap = min(g_axisTrap, length(q.yzw));
        if (dot(q, q) > 256.0) { break; }
    }

    let r = max(length(q), 0.0001);
    let dr = length(dq);
    let dist = 0.5 * r * log(r) / max(dr, 0.001);
    return vec2<f32>(dist, trap);
}

// Continuous escape count (Green's-function potential) of the degree-2 map: the integer part is the
// iteration the orbit leaves |q| = 16, the fraction removes the step between iterations.
fn quaternionJuliaCount(p: vec3<f32>, c: vec4<f32>, iters: i32, w0: f32) -> f32 {
    var q = vec4<f32>(p, w0);
    for (var i: i32 = 0; i < iters; i = i + 1) {
        q = quaternionMul(q, q) + c;
        let r2 = dot(q, q);
        if (r2 > 256.0) {
            return f32(i) + 1.0 - log2(max(0.5 * log(r2) / log(16.0), 1.0));
        }
    }
    return f32(iters);
}

// Classic IQ cosine palette: a + b*cos(2*pi*(c*t+d)).
fn iqCosinePalette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let cp = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.00, 0.33, 0.67);
    return a + b * cos(6.28318 * (cp * t + d));
}

fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3(0.0), vec3(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    // HEAD had no bounds guard: every dispatched invocation wrote.
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let time = u.config.x;

    // ── Slider wiring (saved-preset contract: zoom_params.x/y/z/w) ──
    let zoom = mix(1.5, 4.0, u.zoom_params.x);          // Fractal Zoom
    let morphSpeedBase = mix(0.1, 1.0, u.zoom_params.y); // Morph Speed
    let colorCycles = mix(0.5, 3.0, u.zoom_params.z);    // Color Cycles
    // Detail Level: PRIMARY role is the DE iteration count (8..16).
    let iters = 8 + i32(u.zoom_params.w * 8.0);
    // Secondary role retained: hue divisor for iteration colouring.
    let detailHue = mix(6.0, 12.0, u.zoom_params.w);

    // ── Audio reactivity (engine FFT: x = bass, y = mids) ──
    let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
    let morphSpeed = morphSpeedBase * (1.0 + bass * 1.5);

    let mousePos = u.zoom_config.yz;
    let isMouseDown = u.zoom_config.w > 0.5;

    // Camera setup (aspect-corrected)
    let aspect = res.x / max(res.y, 1.0);
    var ro = vec3<f32>(0.0, 0.0, -2.5);
    var rd = normalize(vec3<f32>((uv - 0.5) * 2.0 * vec2<f32>(aspect, 1.0), 1.0));

    // Mouse orbit (zoom_config.w gating semantics preserved)
    if (isMouseDown) {
        let rotY = (mousePos.x - 0.5) * 3.14;
        let rotX = (mousePos.y - 0.5) * 1.57;
        let cy = cos(rotY);
        let sy = sin(rotY);
        let cx = cos(rotX);
        let sx = sin(rotX);
        ro = vec3<f32>(
            ro.x * cy + ro.z * sy,
            ro.y,
            -ro.x * sy + ro.z * cy
        );
        // Rescue: HEAD pitched rd only, so a vertical drag aimed the camera off the body.
        ro = vec3<f32>(ro.x, ro.y * cx - ro.z * sx, ro.y * sx + ro.z * cx);
        rd = vec3<f32>(
            rd.x * cy + rd.z * sy,
            rd.y,
            -rd.x * sy + rd.z * cy
        );
        rd = vec3<f32>(
            rd.x,
            rd.y * cx - rd.z * sx,
            rd.y * sx + rd.z * cx
        );
    } else {
        // Auto rotation
        let autoRot = time * 0.1;
        let ca = cos(autoRot);
        let sa = sin(autoRot);
        ro = vec3<f32>(ro.x * ca + ro.z * sa, ro.y, -ro.x * sa + ro.z * ca);
        rd = vec3<f32>(rd.x * ca + rd.z * sa, rd.y, -rd.x * sa + rd.z * ca);
    }

    // Animate 4D Julia constant; mids drift the 4th dimension (c.w).
    let t = time * morphSpeed;
    let c = vec4<f32>(
        -0.2 + 0.1 * sin(t * 0.7),
        0.6 + 0.15 * cos(t * 0.5),
        0.1 * sin(t * 0.3),
        0.2 * cos(t * 0.4) + mids * 0.15
    );

    // 2026-11 Idea 1: the 3-D cross-section slides through the 4-D set (|w0| <= 0.18 keeps it inside
    // the bounded region), so lobes grow and pinch as w0 drifts.
    let w0 = 0.18 * sin(t * 0.37);

    // Raymarch — track min DE (for alpha) and min orbit trap (for palette).
    var t_dist = 0.0;
    var hit = false;
    var orbitTrap = 1000.0;
    var trapMin = 1000.0;
    var steps = 0;

    for (var i: i32 = 0; i < 64; i = i + 1) {
        let p = ro + rd * t_dist;
        let de = quaternionJuliaDE(p * zoom, c, iters, w0);
        let d = de.x / zoom;
        orbitTrap = min(orbitTrap, d);
        trapMin = min(trapMin, de.y);
        if (d < 0.001) {
            hit = true;
            steps = i;
            break;
        }
        if (t_dist > 10.0) { break; }
        // Rescue: far from the set the DE over-estimates, and HEAD's first step landed inside it.
        // Outside the bounding sphere a step may not pass the sphere itself.
        let outside = length(p) - JULIA_BOUND / zoom;
        t_dist = t_dist + select(d, min(d, outside + 0.02), outside > 0.0);
    }

    var col = vec3<f32>(0.0);
    var alpha = 0.0;

    if (hit) {
        // Normal via central differences
        let p = ro + rd * t_dist;
        let e = vec2<f32>(0.001, 0.0);
        let n = normalize(vec3<f32>(
            quaternionJuliaDE((p + e.xyy) * zoom, c, iters, w0).x - quaternionJuliaDE((p - e.xyy) * zoom, c, iters, w0).x,
            quaternionJuliaDE((p + e.yxy) * zoom, c, iters, w0).x - quaternionJuliaDE((p - e.yxy) * zoom, c, iters, w0).x,
            quaternionJuliaDE((p + e.yyx) * zoom, c, iters, w0).x - quaternionJuliaDE((p - e.yyx) * zoom, c, iters, w0).x
        ));

        // Lighting
        let lightDir = normalize(vec3<f32>(0.5, 0.8, -0.3));
        let diff = max(dot(n, lightDir), 0.0);
        let spec = pow(max(dot(reflect(-lightDir, n), -rd), 0.0), 32.0);
        let ao = 1.0 - f32(steps) / 64.0;

        // 2026-11 Idea 2: DE cone soft shadow. 12 steps from the surface toward the light: the
        // narrowest ratio of clearance h to distance t sets the penumbra, so lobes shade each other.
        var shadow = 1.0;
        var st = 0.02;
        let sro = p + n * 0.01;
        for (var si: i32 = 0; si < 12; si = si + 1) {
            let sh = quaternionJuliaDE((sro + lightDir * st) * zoom, c, iters, w0).x / zoom;
            shadow = min(shadow, 8.0 * sh / st);
            st = st + clamp(sh, 0.01, 0.2);
            if (sh < 0.0005 || st > 2.0) { break; }
        }
        shadow = clamp(shadow, 0.0, 1.0);
        let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);

        // ── Idea 4: five-tap DE ambient occlusion (§12.2E step-count AO) ─
        // Where the estimator reports less clearance than the probe distance along the normal,
        // another lobe is close: the creases between lobes lose ambient light.
        var occ = 0.0;
        var weight = 1.0;
        var weightSum = 0.0;
        for (var ai: i32 = 1; ai <= 5; ai = ai + 1) {
            let h = 0.016 * f32(ai);
            let clearance = quaternionJuliaDE((p + n * h) * zoom, c, iters, w0).x / zoom;
            // An open surface reads clearance of about h / 2 from this estimator.
            occ = occ + clamp(1.0 - 2.0 * clearance / h, 0.0, 1.0) * weight;
            weightSum = weightSum + weight;
            weight = weight * 0.75;
        }
        let crease = 1.0 - 0.55 * occ / weightSum;

        // IQ cosine palette keyed on the minimum orbit-trap distance
        // over the whole march — classic Julia glow bands.
        // Rescue: iteration colouring uses the continuous escape count just off the surface
        // (HEAD used the integer march step count, which is noise from pixel to pixel).
        let surfCount = quaternionJuliaCount((p + n * 0.04) * zoom, c, iters, w0);
        // 5 is the typical count there, so the body keeps its HEAD base hue and only tips and creases drift.
        let hue = (surfCount - 5.0) / detailHue + time * 0.05 * colorCycles;
        let trapKey = clamp(trapMin * 0.35, 0.0, 1.0);
        let baseColor = iqCosinePalette(trapKey * colorCycles + hue);

        // Orbit-trap glow: tight bands where the orbit grazed the origin.
        let glow = exp(-trapMin * 3.0);
        let glowColor = iqCosinePalette(trapKey * colorCycles + hue + 0.15);

        col = baseColor * (diff * mix(0.35, 1.0, shadow) * 0.7 + 0.3) * ao * crease
            + glowColor * glow * 0.6 * crease
            + vec3<f32>(spec * 0.5 * shadow)
            + baseColor * fresnel * 0.25 * crease;
        // The trap is whatever the last DE call stored. One more call at the surface.
        let axisSample = quaternionJuliaDE((p + n * 0.02) * zoom, c, iters, w0);
        let axisVein = exp(-g_axisTrap * 1.6) * (0.35 + 0.65 * colorCycles) * step(axisSample.x, 2.0);
        col = col + baseColor * axisVein * 0.28 * crease;

        // ── Idea 8 (2026-12-07): fourth-dimension contour lines ─────────────
        // How far the surface of the next cut (w0 + 0.06) lies from this point is the body's
        // w-topography: thin lines at equal steps of it show where the body will swell or recede
        // as the slice slides through the 4-D set. One DE at the surface point.
        let nextCut = quaternionJuliaDE(p * zoom, c, iters, w0 + 0.06).x / zoom;
        let wLevel = nextCut * 500.0;
        let wLine = pow(1.0 - abs(fract(wLevel) - 0.5) * 2.0, 6.0) * (1.0 - smoothstep(2.5, 4.0, abs(wLevel)));
        col = mix(col, col * 0.35 + glowColor * 0.55, wLine * 0.6 * crease);
        alpha = 1.0;
    } else {
        // Background: sample input image distorted, plus a faint halo of
        // the nearest fractal approach keyed off the march orbit trap.
        let bgUV = uv + vec2<f32>(sin(time * 0.1 + uv.y * 3.0), cos(time * 0.1 + uv.x * 3.0)) * 0.02;
        col = textureSampleLevel(readTexture, u_sampler, bgUV, 0.0).rgb * 0.3;
        let halo = exp(-orbitTrap * 6.0);
        col = col + iqCosinePalette(clamp(trapMin * 0.35, 0.0, 1.0) * colorCycles) * halo * 0.25;

        // ── Idea 3: equipotential shells (§12.2E smooth iteration count) ─
        // The escape potential at the ray's closest point to the origin: thin shells at each
        // integer level are the level sets that wrap every Julia set, and they follow the
        // slice, pinching and swelling with the body. Levels crowd toward the surface, so the
        // line contrast fades out before it aliases.
        let perigee = ro + rd * max(-dot(ro, rd), 0.0);
        let level = quaternionJuliaCount(perigee * zoom, c, iters, w0);
        let tri = abs(fract(level) - 0.5) * 2.0;           // 1 on a level, 0 between two
        let shell = pow(tri, 5.0) * smoothstep(0.9, 1.5, level) * (1.0 - smoothstep(4.0, 6.0, level));
        let shellTint = iqCosinePalette(level * 0.19 * colorCycles + time * 0.05 * colorCycles);
        col = col + shellTint * shell * exp(-orbitTrap * 1.6) * 0.3;

        // ── Idea (2026-11-30): neighbouring-slice ghost. The 4-D set has thickness;
        // one DE at the perigee, w0 shifted, shows the slice this cut just missed.
        let ghostDe = quaternionJuliaDE(perigee * zoom, c, iters, w0 + 0.08).x / zoom;
        let ghost = exp(-max(ghostDe, 0.0) * 9.0);
        col = col + shellTint * ghost * 0.16;

        // Rescue: HEAD's orbitTrap / 10 grew away from the body. Alpha is now the
        // brightness the background pixel actually contributes.
        alpha = clamp(max(col.r, max(col.g, col.b)) * 2.5, 0.0, 1.0);
    }

    // ── Idea 7 (2026-12-07): chronophotographic slice echo (THE READ) ──────────
    // The body is one 3-D cut of a 4-D set sliding through w. Where a lobe has just retreated (this
    // pixel misses the body now, but held body or echo last frame), the previous cut lingers as a fading
    // echo, like Marey's chronophotographs of a figure in motion. A keeps raw HDR colour, the same space
    // as col (no tone-map compounding); A.a carries −4 − hit-ness, so C.a in [−5, −4] is this shader's
    // own body/echo and a zero C or any foreign picture is ignored. 0.94 per frame on both colour
    // and hit-ness, cut below 0.05, max() with the background: bounded, never brighter than its source.
    var hitMark = select(0.0, 1.0, hit);
    if (!hit) {
        let cMax = vec2<i32>(res) - vec2<i32>(1);
        let prevA = textureLoad(dataTextureC, clamp(vec2<i32>(gid.xy), vec2<i32>(0), cMax), 0);
        // Marker band [-5, -4]: a zero C, any display picture (a in 0..1) and NaN all fail the window.
        let inBand = step(-5.0, prevA.a) * step(prevA.a, -4.0);
        let prevHit = clamp(-4.0 - prevA.a, 0.0, 1.0) * inBand;
        let echoW = prevHit * 0.94;
        if (echoW > 0.05) {
            let echoCol = max(prevA.rgb, vec3<f32>(0.0)) * 0.94;
            col = max(col, echoCol);
            hitMark = echoW;
            alpha = max(alpha, clamp(max(echoCol.r, max(echoCol.g, echoCol.b)) * 2.5, 0.0, 1.0));
        }
    }

    // Blue-noise-ish dither to hide banding in the tonemapped gradients.
    let dither = (hash22(vec2<f32>(gid.xy) + vec2<f32>(fract(time), fract(time * 0.7))).x - 0.5) * (1.0 / 255.0);
    let display = toneMapACES(col) + vec3<f32>(dither);
    textureStore(writeTexture, gid.xy, vec4<f32>(display, alpha));
    textureStore(dataTextureA, gid.xy, vec4<f32>(col, -4.0 - hitMark));
    let depth_in = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, gid.xy, vec4<f32>(depth_in, 0.0, 0.0, 0.0));
}
