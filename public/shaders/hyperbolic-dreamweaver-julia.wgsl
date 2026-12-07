// ═══════════════════════════════════════════════════════════════════
//  Hyperbolic Dreamweaver Julia
//  Category: advanced-hybrid
//  Features: hyperbolic-geometry, quaternion-julia, raymarched, depth-aware
//  Complexity: Very High
//  Chunks From: hyperbolic-dreamweaver, spec-quaternion-julia
//  Created: 2026-04-18
//  By: Agent CB-26
// ═══════════════════════════════════════════════════════════════════
//  Raymarches a 4D quaternion Julia set through hyperbolic Poincaré
//  Upgraded: 2026-09-11, 2026-11-01, 2026-11-29, 2026-12-07
//  Ideas: photo albedo on Julia hit; horocycle fog; hyperboloid-perspective rays (Poincare disk compresses toward the rim); Snell refraction of the photo with Cauchy-split RGB; warp-and-weft orbit-trap threads (§12.2E); closest-approach dream halo; dream-thread afterimage (C read: last frame's thread coverage held in A.a; a pale trace lingers where a thread just slipped off); hyperbolic distance contours (circles equally spaced in hyperbolic distance, crowding toward the rim and drifting with the disk's isometry)
//  Rescue (2026-11-29): the camera spread was ~4x the pixel position with no aspect correction, so the Julia body was a speck and all four sliders moved under 2% of pixels (FRAMING); the distance estimate overshot from far outside the set, so the body had vanished by Zoom 0.9 (Zoom now scales the camera spread, identical at the default); bass multiplied absolute time, so the drift teleported under audio (it now scales the drift amplitude)
//  A packing: A.rgb = ACES display RGB without the thread afterimage (writeTexture rgb adds it); A.a = -34.5 - 0.4 W where the ray hit the Julia body (W = held thread coverage 0..1, band [-34.9,-34.5]), else the writeTexture alpha (coverage / fog / halo)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ CHUNK: hash22 (from spec-quaternion-julia) ═══
fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// ═══ CHUNK: quaternionMul (from spec-quaternion-julia) ═══
fn quaternionMul(a: vec4<f32>, b: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(
        a.x*b.x - a.y*b.y - a.z*b.z - a.w*b.w,
        a.x*b.y + a.y*b.x + a.z*b.w - a.w*b.z,
        a.x*b.z - a.y*b.w + a.z*b.x + a.w*b.y,
        a.x*b.w + a.y*b.z - a.z*b.y + a.w*b.x
    );
}

// ═══ CHUNK: quaternionJuliaDE (from spec-quaternion-julia) ═══
fn quaternionJuliaDE(p: vec3<f32>, c: vec4<f32>) -> f32 {
    var q = vec4<f32>(p, 0.0);
    var dq = vec4<f32>(1.0, 0.0, 0.0, 0.0);
    for (var i: i32 = 0; i < 12; i = i + 1) {
        dq = 2.0 * quaternionMul(q, dq);
        q = quaternionMul(q, q) + c;
        if (dot(q, q) > 256.0) { break; }
    }
    let r = length(q);
    let dr = length(dq);
    return 0.5 * r * log(r) / max(dr, 0.001);
}

// ── Idea 5 helper: the same quaternion orbit the DE walks, trapped against the q.x ("warp") and q.y
// ("weft") hyperplanes. Returns the closest approach to each.
fn quaternionJuliaTrap(p: vec3<f32>, c: vec4<f32>) -> vec2<f32> {
    var q = vec4<f32>(p, 0.0);
    var trap = vec2<f32>(1e9, 1e9);
    for (var i: i32 = 0; i < 12; i = i + 1) {
        q = quaternionMul(q, q) + c;
        if (dot(q, q) > 256.0) { break; }
        trap = min(trap, abs(q.xy));
    }
    return trap;
}

// Step-hue cosine palette shared by the surface, the threads and the halo
fn dreamPalette(hue: f32) -> vec3<f32> {
    return 0.5 + 0.5 * cos(6.28318 * (hue + vec3<f32>(0.0, 0.33, 0.67)));
}

// ═══ CHUNK: toneMapACES (from spec-quaternion-julia) ═══
fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3(0.0), vec3(1.0));
}

// ═══ CHUNK: hyperbolicDist (from hyperbolic-dreamweaver) ═══
fn hyperbolicDist(z: vec2<f32>) -> f32 {
    let r2 = dot(z, z);
    let safeR2 = min(r2, 0.99);
    return 0.5 * log((1.0 + safeR2) / (1.0 - safeR2));
}

// ═══ CHUNK: hyperbolicTranslate (from hyperbolic-dreamweaver) ═══
fn hyperbolicTranslate(z: vec2<f32>, t: vec2<f32>) -> vec2<f32> {
    let tLen2 = dot(t, t);
    let zDotZ = dot(z, z);
    let zt = dot(z, t);
    let num = z * (1.0 + tLen2) - t * (1.0 - zDotZ + 2.0 * zt);
    let den = 1.0 + tLen2 - 2.0 * zt;
    let safeDen = max(den, 0.0001);
    return num / safeDen;
}

// Lateral camera spread. HEAD spread ray origin and direction across the full disk coordinate, which
// put the whole set inside a few percent of the frame.
const FRAMING: f32 = 0.28;
const ZOOM_REF: f32 = 2.75; // set-coordinate scale of the march (HEAD's value at the default Zoom)
// Quaternion Julia radius for this c orbit is < 1.55; the halo reaches HALO_REACH past it.
const SET_RADIUS: f32 = 1.55;
const HALO_REACH: f32 = 0.6;

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let time = u.config.x;
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));

    // Zoom sets the apparent size through the camera spread; the march itself stays at ZOOM_REF.
    // (HEAD scaled the set's coordinates instead: from far out the quaternion DE overshoots, so by
    // Zoom 0.9 every ray jumped clean over the body and it vanished.)
    let sizeZoom = mix(1.5, 4.0, u.zoom_params.x);
    let zoom = ZOOM_REF;
    let morphSpeed = mix(0.1, 1.0, u.zoom_params.y);
    let colorCycles = mix(0.5, 3.0, u.zoom_params.z);
    let detail = mix(6.0, 12.0, u.zoom_params.w);

    let mousePos = u.zoom_config.yz;
    let isMouseDown = u.zoom_config.w > 0.5;

    // Map to Poincaré disk
    let centered = (uv - 0.5) * 2.0;
    let r = length(centered);
    let lodFactor = smoothstep(0.5, 0.95, r);
    let edgeThreshold = step(r, 0.99);

    // Hyperbolic translation animated
    let intensity = 0.3;
    let hasAudio = arrayLength(&plasmaBuffer) > 0u;
    let bass = select(0.0, plasmaBuffer[0].x, hasAudio);
    let audioReactivity = 1.0 + bass * 0.3;
    // Bass widens the drift. (HEAD multiplied absolute time by it: a phase jump on every level change.)
    let t = vec2<f32>(
        cos(time * 0.2) * intensity * 0.3,
        sin(time * 0.3) * intensity * 0.3
    ) * audioReactivity;
    let translated = hyperbolicTranslate(centered, t);

    // Camera setup in hyperbolic-warped space
    // Camera footprint: aspect-correct (the body was stretched with the frame) and framed by FRAMING.
    let camSpread = vec2<f32>(res.x / max(res.y, 1.0), 1.0) * FRAMING * (sizeZoom / ZOOM_REF);
    var ro = vec3<f32>(translated * camSpread * 1.5, -2.5);
    // 2026-11 Idea 1: hyperboloid-perspective rays. HEAD moved only the ray ORIGIN through the disk;
    // directions were a plain pinhole. The hyperboloid-model spatial coordinate of a Poincare point p
    // is p / (1 - |p|^2) (up to a constant); here p / (1 - 0.8|p|^2), equal to HEAD near the centre,
    // so the scene compresses toward the rim the way a Poincare disk does.
    let diskP = translated;
    let hypScale = 1.0 / max(1.0 - 0.8 * dot(diskP, diskP), 0.15);
    var rd = normalize(vec3<f32>(diskP * camSpread * hypScale, 1.0));

    // Mouse orbit
    if (isMouseDown) {
        let rotY = (mousePos.x - 0.5) * 3.14;
        let rotX = (mousePos.y - 0.5) * 1.57;
        let cy = cos(rotY);
        let sy = sin(rotY);
        let cx = cos(rotX);
        let sx = sin(rotX);
        ro = vec3<f32>(ro.x * cy + ro.z * sy, ro.y, -ro.x * sy + ro.z * cy);
        rd = vec3<f32>(rd.x * cy + rd.z * sy, rd.y, -rd.x * sy + rd.z * cy);
        rd = vec3<f32>(rd.x, rd.y * cx - rd.z * sx, rd.y * sx + rd.z * cx);
    } else {
        let autoRot = time * 0.1;
        let ca = cos(autoRot);
        let sa = sin(autoRot);
        ro = vec3<f32>(ro.x * ca + ro.z * sa, ro.y, -ro.x * sa + ro.z * ca);
        rd = vec3<f32>(rd.x * ca + rd.z * sa, rd.y, -rd.x * sa + rd.z * ca);
    }

    // Animate 4D Julia constant
    let mt = time * morphSpeed;
    let c = vec4<f32>(
        -0.2 + 0.1 * sin(mt * 0.7),
        0.6 + 0.15 * cos(mt * 0.5),
        0.1 * sin(mt * 0.3),
        0.2 * cos(mt * 0.4)
    );

    // Raymarch
    var t_dist = 0.0;
    var hit = false;
    var steps = 0;
    var nearest = 1e9; // closest approach in set units (Idea 6)

    // Bounding sphere: rays that pass wider than the set plus its halo never march; others stop at the
    // far side instead of walking to t = 10. Marching still starts at t = 0, so the hits are unchanged.
    let bound = (SET_RADIUS + HALO_REACH) / zoom;
    let along = dot(ro, rd);
    let missDist2 = max(dot(ro, ro) - along * along, 0.0);
    let reachable = missDist2 < bound * bound;
    let tFar = min(-along + sqrt(max(bound * bound - missDist2, 0.0)), 10.0);

    for (var i: i32 = 0; i < 48; i = i + 1) {
        if (!reachable) { break; }
        let p = ro + rd * t_dist;
        let de = quaternionJuliaDE(p * zoom, c);
        nearest = min(nearest, de);
        let d = de / zoom;
        if (d < 0.001) {
            hit = true;
            steps = i;
            break;
        }
        if (t_dist > tFar) { break; }
        t_dist = t_dist + d;
    }
    // A ray that used all 48 steps without leaving the sphere is stuck in the crumbled surface
    let stalled = reachable && !hit && t_dist <= tFar;

    var col = vec3<f32>(0.0);
    var alpha = 0.0;

    var weaveNow = 0.0;                    // Idea 7: thread coverage at this hit, 0..1
    var threadTint = vec3<f32>(0.0);
    if (hit) {
        let p = ro + rd * t_dist;
        let e = vec2<f32>(0.001, 0.0);
        let n = normalize(vec3<f32>(
            quaternionJuliaDE((p + e.xyy) * zoom, c) - quaternionJuliaDE((p - e.xyy) * zoom, c),
            quaternionJuliaDE((p + e.yxy) * zoom, c) - quaternionJuliaDE((p - e.yxy) * zoom, c),
            quaternionJuliaDE((p + e.yyx) * zoom, c) - quaternionJuliaDE((p - e.yyx) * zoom, c)
        ));
        let lightDir = normalize(vec3<f32>(0.5, 0.8, -0.3));
        let diff = max(dot(n, lightDir), 0.0);
        let spec = pow(max(dot(reflect(-lightDir, n), -rd), 0.0), 32.0);
        let ao = 1.0 - f32(steps) / 48.0;
        let hue = f32(steps) / detail + time * 0.05 * colorCycles;
        let baseColor = dreamPalette(hue);
        // 2026-11 Idea 2: Snell refraction of the photo (HEAD: a pseudo-offset uv + n.xy * 0.08).
        // refract() bends the view ray through the surface; Cauchy-split IORs (1.43 / 1.45 / 1.48) send
        // R, G, B through slightly different directions. Total internal reflection returns the zero
        // vector, which falls back to an undisplaced tap.
        let rfR = refract(rd, n, 1.0 / 1.43);
        let rfG = refract(rd, n, 1.0 / 1.45);
        let rfB = refract(rd, n, 1.0 / 1.48);
        let photoR = textureSampleLevel(readTexture, u_sampler, clamp(uv + rfR.xy * 0.12, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
        let photoG = textureSampleLevel(readTexture, u_sampler, clamp(uv + rfG.xy * 0.12, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g;
        let photoB = textureSampleLevel(readTexture, u_sampler, clamp(uv + rfB.xy * 0.12, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
        let photo = vec3<f32>(photoR, photoG, photoB);
        col = mix(photo * (diff * 0.7 + 0.3) * ao, baseColor * (diff * 0.7 + 0.3) * ao, 0.35) + vec3<f32>(spec * 0.5);

        // ── Idea 5: warp-and-weft orbit-trap threads (§12.2E) ────────
        // Where the orbit grazes a q-space hyperplane a thread surfaces on the body; the two families
        // take opposite phases of the step palette, so the surface reads as woven over the photo.
        let trap = quaternionJuliaTrap(p * zoom, c);
        let warp = exp(-trap.x * 40.0);
        let weft = exp(-trap.y * 40.0);
        let threadCol = (dreamPalette(hue + 0.18) * warp + dreamPalette(hue + 0.68) * weft) / max(warp + weft, 1e-4);
        // Faded where the march needed many steps (grazing, crumbled parts), where veins would be confetti.
        let weave = clamp(max(warp, weft), 0.0, 1.0) * smoothstep(0.35, 0.75, ao);
        col = mix(col, threadCol * (0.45 + diff * 0.9), weave * 0.8);
        weaveNow = weave;              // Idea 7: thread coverage this frame
        threadTint = threadCol;
        alpha = 1.0;
    } else {
        let hyperDist = hyperbolicDist(centered);
        let bgUV = clamp(uv + vec2<f32>(sin(time * 0.1 + uv.y * 3.0), cos(time * 0.1 + uv.x * 3.0)) * 0.02 * (1.0 + hyperDist), vec2<f32>(0.0), vec2<f32>(1.0));
        col = textureSampleLevel(readTexture, u_sampler, bgUV, 0.0).rgb * 0.3;
        alpha = 0.0;
    }

    // ── Idea 8: hyperbolic distance contours ─────────────────────────
    // Circles every 0.35 of hyperbolic distance around the drifting disk centre: equal steps in the
    // metric, so they crowd toward the rim, and because they are taken in the translated disk they drift
    // with its isometry (a Mobius map keeps circles circles, now off-centre). Pale moonlit lines in the
    // background only (alpha is 0 off the body); faded
    // where neighbouring rings come closer than ~6 px (they would alias into moire at the rim).
    if (!hit && edgeThreshold > 0.5) {
        let tr2 = min(dot(translated, translated), 0.99);
        let ringPhase = 0.5 * log((1.0 + tr2) / (1.0 - tr2)) / 0.35;   // hyperbolicDist(translated) / 0.35
        let ringLine = 1.0 - smoothstep(0.03, 0.09, abs(fract(ringPhase) - 0.5));
        // ring spacing in pixels: 0.35 / (d dist / d r), d dist / d r = 2r / (1 - r^4)
        let ringGapPx = 0.35 * (1.0 - tr2 * tr2) * inverseSqrt(max(4.0 * tr2, 1e-6)) * 0.5 * res.y;
        col += vec3<f32>(0.80, 0.86, 1.0) * ringLine * smoothstep(5.0, 10.0, ringGapPx) * 0.10;
    }

    // LOD-aware color enhancement
    let colorEnhancement = 1.0 + hyperbolicDist(centered) * 0.2 * (1.0 - lodFactor);
    let hFog = clamp(hyperbolicDist(centered) / 2.4, 0.0, 1.0);
    let photoBg = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    col = mix(col, photoBg, hFog * 0.45 * (1.0 - alpha));
    col *= colorEnhancement;

    // ── Idea 6: closest-approach dream halo ─────────────────────────
    // The march already measures how near every missed ray came. That distance becomes a halo in the
    // step palette around the body, thinning into the horocycle fog. Windowed to zero both at
    // HALO_REACH and before the bounding sphere, so it has no cut-off edge.
    let reachFade = smoothstep(bound, bound * 0.72, sqrt(missDist2));
    let floorG = exp(-HALO_REACH * 6.0);
    let halo = max(exp(-max(nearest, 0.0) * 6.0) - floorG, 0.0) / (1.0 - floorG)
             * reachFade * (1.0 - alpha) * (1.0 - hFog * 0.6)
             * select(1.0, 0.3, stalled); // keep unconverged pinholes from lighting up
    let haloHue = time * 0.05 * colorCycles + clamp(nearest, 0.0, 1.0) * 8.0 / detail;
    col = col * (1.0 - halo * 0.35) + dreamPalette(haloHue) * halo * 0.85;

    let display = toneMapACES(col);
    let finalColor = mix(display, vec3<f32>(0.0), 1.0 - edgeThreshold);
    let finalAlpha = max(mix(hFog * 0.35, 1.0, alpha), halo * 0.85) * edgeThreshold;
    let outCol = vec4<f32>(finalColor, finalAlpha);

    // ── Idea 7: dream-thread afterimage (THE READ) ───────────────────
    // The warp-and-weft threads (Idea 5) slide over the body as the c-orbit morphs, like threads pulled
    // through a loom while you dream. Where a thread has just slipped off, a pale afterimage of it
    // lingers on the skin and fades. Last frame's thread coverage W lives in A.a as -34.5 - 0.4 W
    // (band [-34.9, -34.5], only where the ray hit the body; kept out of writeTexture). Held x0.82 per
    // frame with max(): only the deficit (held - now) glows, so a resting thread adds nothing, a zero
    // C or another effect's C (outside the band) adds nothing, and gain < 1 keeps it bounded.
    // Same texel (the body turns well under a pixel per frame). Added in display space after ACES.
    var shown = outCol;
    var histTag = finalAlpha;
    if (hit && edgeThreshold > 0.5) {
        let prev = textureLoad(dataTextureC, coord, 0);
        let ours = prev.a < -34.49 && prev.a > -34.91;
        let wPrev = select(0.0, clamp((-34.5 - prev.a) / 0.4, 0.0, 1.0), ours);
        let wHeld = max(weaveNow, wPrev * 0.82);
        let ghost = (wHeld - weaveNow) * (0.55 + 0.45 * (1.0 - lodFactor));
        shown = vec4<f32>(min(outCol.rgb + mix(vec3<f32>(0.9, 0.92, 1.0), threadTint, 0.35) * ghost * 0.45, vec3<f32>(1.0)), outCol.a);
        histTag = -34.5 - 0.4 * wHeld;
    }
    textureStore(writeTexture, gid.xy, shown);
    textureStore(dataTextureA, gid.xy, vec4<f32>(outCol.rgb, histTag));

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depthMod = 1.0 + hyperbolicDist(centered) * 0.1 * (1.0 - lodFactor);
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth * depthMod, 0.0, 1.0), 0.0, 0.0, 0.0));
}
