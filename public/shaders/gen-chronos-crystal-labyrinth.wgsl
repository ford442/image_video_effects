// ═══════════════════════════════════════════════════════════════════
//  Chronos Crystal Labyrinth
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-01, 2026-12-07, 2026-12-13
//  Ideas: refractive time-fault seams; hour-line facet caustics; growth-zoning bands; corridor near-miss glow; Cauchy-dispersed hour lines (§12.2F); step-count AO from SDF taps (§12.2E); chrono-echo of the receding walls (C read: held wall nearness, real-time 0.3 s; where a wall just slid off, a fading violet echo wall); chlorite phantom shell (a ghost inner octahedron seen through the facet); cleavage-edge catchlight; negative-crystal inclusions; Ariadne thread in the corridor valley
//  A packing: A = state, not colour: (held wall nearness N, frame clock = time mod 8 s, 0, tag -92.5); C reads it back.
//             writeTexture = ACES display RGBA (coverage alpha), unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: .x = Dispersion, .y = Gravity Strength, .z = Fractal Fold, .w = Glow Intensity

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// Rescue: the flight is z = time * 0.5 through one fold, so after a few tens of seconds
// the camera has left the maze and the frame is only the background. Mirror z every 16
// units. The march is only 20 units and the camera looks along +z, so a longer period
// leaves the next copy out of reach. For |z| < 8 this is the identity; the crystal the
// early flight hits sits inside that.
fn mazeP(p: vec3<f32>) -> vec3<f32> {
    var q = p;
    let period = 16.0;
    q.z = (fract(q.z / period + 0.5) - 0.5) * period;
    return q;
}

// Distance functions
fn sdOctahedron(p: vec3<f32>, s: f32) -> f32 {
    let q = abs(p);
    return (q.x + q.y + q.z - s) * 0.57735027;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Map the world
fn map(p: vec3<f32>) -> vec2<f32> {
    let mp = mazeP(p);
    var q = mp;

    // Domain repetition / folding
    q = abs(q) - u.zoom_params.z;
    q = abs(q) - u.zoom_params.z * 0.5;

    // Core geometry
    let d = sdOctahedron(q, 1.0);

    let audio = plasmaBuffer[0].xyz;
    let displacement = audio.x * 0.08 * sin(mp.x * 10.0 + u.config.x) *
        cos(mp.y * 10.0 + u.config.x);

    // Idea 1: diagonal time-fault planes pass through the repeated crystal cells.
    let fault_phase = abs(fract(dot(mp, vec3<f32>(0.17, 0.11, -0.13)) - u.config.x * 0.035) - 0.5);
    let fault_seam = 1.0 - smoothstep(0.025, 0.09, fault_phase);
    // Rescue: mids used to scale absolute time inside the sine. Silence matches the old rate.
    let fault_offset = fault_seam * 0.018 * sin(mp.z * 4.0 - u.config.x * 0.7 - audio.y * 1.2);

    return vec2<f32>(d + displacement + fault_offset, fault_seam);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

// ── Idea 5: step-count AO (§12.2E) — 4 SDF taps along the normal; crevices between folded facets darken.
fn aoFour(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 4; i = i + 1) {
        let h = 0.05 + 0.4 * f32(i) / 4.0;
        occ += max(h - map(p + n * h).x, 0.0) * sca;
        sca *= 0.55;
    }
    return clamp(1.0 - 3.0 * occ, 0.0, 1.0);
}

// Hour-line caustic profile (the HEAD expression, now a function of the probe position).
fn hourLine(pp: vec3<f32>) -> f32 {
    let hour_phase = abs(fract(atan2(pp.y, pp.x) / TAU * 12.0 + pp.z * 0.18 - u.config.x * 0.12) - 0.5);
    return pow(1.0 - clamp(hour_phase * 7.0, 0.0, 1.0), 3.0);
}

fn hash13(c: vec3<f32>) -> vec3<f32> {
    var q = fract(c * vec3<f32>(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yxz + 33.33);
    return fract((q.xxy + q.yzz) * q.zyx);
}

// Idea 11 — the corridor valley is the two smaller folded axes. A hairline there is the path.
fn threadLine(p: vec3<f32>) -> f32 {
    let fold = u.zoom_params.z;
    var q = abs(mazeP(p)) - fold;
    q = abs(q) - fold * 0.5;
    let a = abs(q);
    let lo = min(a.x, min(a.y, a.z));
    let hi = max(a.x, max(a.y, a.z));
    let mid = a.x + a.y + a.z - lo - hi;
    return exp(-length(vec2<f32>(lo, mid)) * 7.0);
}

// Raymarching loop
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dims = textureDimensions(writeTexture);
    let coords = vec2<i32>(global_id.xy);
    if (coords.x >= i32(dims.x) || coords.y >= i32(dims.y)) {
        return;
    }

    let resolution = vec2<f32>(f32(dims.x), f32(dims.y));
    var uv = vec2<f32>(coords) / resolution;
    let base_uv = uv;
    uv = uv * 2.0 - 1.0;
    uv.x *= resolution.x / resolution.y;

    // Mouse Interaction: Gravity well
    let mouse_uv = u.zoom_config.yz;
    var mouse_clip = mouse_uv * 2.0 - 1.0;
    mouse_clip.x *= resolution.x / resolution.y;

    var distortion = 0.0;
    if (u.zoom_config.w > 0.0) {
        distortion = u.zoom_params.y / (1.0 + pow(length(uv - mouse_clip), 2.0));
    }

    // Setup camera and rays
    let ro = vec3<f32>(0.0, 0.0, -5.0 + u.config.x * 0.5);
    let ta = vec3<f32>(0.0, 0.0, u.config.x * 0.5);

    let cw = normalize(ta - ro);
    let up = vec3<f32>(0.0, 1.0, 0.0);
    let cu = normalize(cross(cw, up));
    let cv = normalize(cross(cu, cw));

    var rd = normalize(uv.x * cu + uv.y * cv + 1.5 * cw);

    // Apply distortion to ray direction
    rd = normalize(rd + (uv.x * cu + uv.y * cv) * distortion);

    // Raymarching
    var t = 0.0;
    var d = 0.0;
    var fault_seam = 0.0;
    var corridor = 0.0;
    var threadAcc = 0.0;
    for(var i = 0; i < 100; i = i + 1) {
        let p = ro + rd * t;
        let res = map(p);
        d = res.x;
        fault_seam = res.y;
        if(d < 0.001 || t > 20.0) { break; }
        // Idea 4 — corridor near-miss glow: rays grazing crystal walls collect leaked light
        corridor += exp(-abs(d) * 30.0) * 0.012 / (1.0 + t * 0.15);
        // Idea 11 — Ariadne thread, same step, no extra map() call
        threadAcc += threadLine(p) * exp(-abs(d) * 5.0) * 0.008;
        t += d * 0.5; // Step size
    }
    corridor = min(corridor, 1.5);
    threadAcc = min(threadAcc, 1.5);

    var col = vec3<f32>(0.0);
    var alpha = 0.04;
    let hit = t < 20.0;
    let audio = plasmaBuffer[0].xyz;

    if(hit) {
        let p = ro + rd * t;
        let n = calcNormal(p);

        // Refraction / Chromatic dispersion approximation
        let disp = u.zoom_params.x * 0.1;
        let rR = reflect(rd, n); // Simple reflection for now
        let rG = reflect(rd, n + vec3<f32>(disp));
        let rB = reflect(rd, n - vec3<f32>(disp));

        // Simplified lighting / glow
        let l = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let dif = max(dot(n, l), 0.0);
        let glow = u.zoom_params.w * (1.0 / (1.0 + t*t*0.1));

        col = vec3<f32>(dif) * vec3<f32>(0.5, 0.7, 1.0) + vec3<f32>(glow * 0.5, glow * 0.2, glow * 0.8);
        // ── Idea 5: crevice occlusion on the lit body (seams/caustics added below stay bright)
        let ao = aoFour(p, n);
        col *= mix(0.45, 1.0, ao);

        // Add pseudo-dispersion colors based on normal
        col += vec3<f32>(abs(rR.x), abs(rG.y), abs(rB.z)) * 0.3;

        // Idea 1: the fault seam locally splits and brightens refracted facets.
        let fault_chroma = vec3<f32>(1.0, 0.22 + audio.y * 0.1, 0.7) * fault_seam;
        col += fault_chroma * (0.35 + disp * 0.4);

        // Idea 2: twelve narrow hour lines sweep across folded facets as caustics.
        // ── Idea 4: Cauchy dispersion (§12.2F) — n(λ)=1.45+B/λ², B from Dispersion; each channel's refracted ray
        // shifts the probe position, so the twelve lines split into R/G/B fringes (Dispersion 0 → HEAD mono lines).
        let cauchyB = u.zoom_params.x * 0.08;
        let nCol = vec3<f32>(1.45) + cauchyB / vec3<f32>(0.4225, 0.3025, 0.2025);
        let refR = refract(rd, n, 1.0 / nCol.x);
        let refG = refract(rd, n, 1.0 / nCol.y);
        let refB = refract(rd, n, 1.0 / nCol.z);
        let pm = mazeP(p);
        let pR = pm + (refR - refG) * 3.0;
        let pB = pm + (refB - refG) * 3.0;
        let hourRGB = vec3<f32>(hourLine(pR), hourLine(pm), hourLine(pB));
        let hour_caustic = hourRGB.y;
        let caustic_color = mix(vec3<f32>(0.15, 0.55, 1.0), vec3<f32>(1.0, 0.65, 0.12), fault_seam);
        col += caustic_color * hourRGB * (0.3 + glow * 0.15 + audio.z * 0.08);

        // Idea 3 — growth zoning: bands parallel to facet edges, like zoned quartz; Fractal Fold sets density
        var zq = abs(pm) - u.zoom_params.z;
        zq = abs(abs(zq) - u.zoom_params.z * 0.5);
        let edgeDist = min(zq.x, min(zq.y, zq.z));
        let bandCount = 5.0 + u.zoom_params.z * 3.0;
        let zone = fract(edgeDist * bandCount - u.config.x * 0.02);
        let zoneLine = smoothstep(0.08, 0.0, abs(zone - 0.5) - 0.38);
        let zoneTint = mix(vec3<f32>(0.75, 0.6, 1.0), vec3<f32>(0.6, 0.95, 1.0), fract(floor(edgeDist * bandCount) * 0.37));
        col = col * (0.88 + 0.12 * zone) + zoneTint * zoneLine * (0.12 + disp * 0.15 + audio.y * 0.06);
        // ── Idea 8: chlorite phantom shell. An earlier, smaller growth surface coated in chlorite stays
        // inside the crystal as a ghost octahedron. Step a short way along the refracted ray (n = 1.45),
        // apply map's two folds, and draw a thin green-grey line where the phantom (scale 0.8) is crossed;
        // the parallax places it behind the facet. No extra map calls.
        let pIn = pm + refract(rd, n, 1.0 / 1.45) * 0.35;
        var qPh = abs(pIn) - u.zoom_params.z;
        qPh = abs(qPh) - u.zoom_params.z * 0.5;
        let phantomD = abs(sdOctahedron(qPh, 0.8));
        let phantom = exp(-phantomD * 70.0) * smoothstep(0.0, 0.3, dif + 0.2);
        col = mix(col, col * 0.7 + vec3<f32>(0.32, 0.5, 0.36), phantom * 0.45);

        // ── Idea 9: cleavage-edge catchlight. Octahedron edges are where two folded axes match.
        // A thin trace stays on the edge; a tight Blinn term on the existing light is the flash.
        var fq = abs(pm) - u.zoom_params.z;
        fq = abs(fq) - u.zoom_params.z * 0.5;
        let fa = abs(fq);
        let eGap = min(abs(fa.x - fa.y), min(abs(fa.y - fa.z), abs(fa.z - fa.x)));
        let edge = exp(-eGap * 22.0);
        let hv = l - rd;
        let hl = length(hv);
        let ndh = clamp(dot(n, hv / max(hl, 1e-4)), 0.0, 1.0);
        let spec = select(0.0, pow(ndh, 20.0), hl > 1e-3);
        col += vec3<f32>(0.85, 0.92, 1.0) * edge * (0.18 + 0.82 * spec) * (0.28 + glow * 0.12);

        // ── Idea 10: negative-crystal inclusions. A few cavities sit just inside the facet.
        // Projected along the green refracted ray (already used for the hour lines). Not another march,
        // and not the chlorite shell — these are small holes with a bright rim, stuck to the world cell.
        let rlen = length(refG);
        if (rlen > 0.5) {
            let view = refG / rlen;
            let inward = fq / max(length(fq), 1e-3);
            var speck = 0.0;
            for (var k = 0; k < 3; k = k + 1) {
                let h = hash13(floor(pm * 2.0) + vec3<f32>(f32(k) * 1.7, 0.4, 0.9));
                let center = fq - inward * (0.05 + h.x * 0.16) + (h - 0.5) * 0.12;
                let toC = center - fq;
                let along = dot(toC, view);
                let lateral = length(toC - view * along);
                let seen = smoothstep(0.01, 0.05, along) * smoothstep(0.45, 0.18, along);
                speck = max(speck, exp(-lateral * 26.0) * seen);
            }
            let hole = smoothstep(0.4, 0.8, speck);
            col = mix(col, col * 0.42 + vec3<f32>(0.1, 0.18, 0.15), hole * 0.65);
            col += vec3<f32>(0.7, 0.95, 0.82) * speck * (1.0 - hole) * 0.45;
        }
        alpha = clamp(0.2 + dif * 0.45 + fault_seam * 0.2 + max(hourRGB.x, max(hourRGB.y, hourRGB.z)) * 0.25 + glow * 0.08 + zoneLine * 0.05 + edge * 0.06, 0.0, 1.0);
    } else {
        // Background
        col = vec3<f32>(0.05, 0.05, 0.1) * (1.0 - length(uv) * 0.5);
    }
    let corridor_col = mix(vec3<f32>(0.25, 0.5, 1.0), vec3<f32>(0.9, 0.5, 1.0), 0.5 + 0.5 * sin(t * 0.4 + u.config.x * 0.3));
    col += corridor_col * corridor * u.zoom_params.w * (0.6 + audio.x * 0.4);
    col += vec3<f32>(1.0, 0.68, 0.22) * threadAcc * (0.2 + u.zoom_params.w * 0.1);
    alpha = clamp(max(alpha, max(corridor * 0.35, threadAcc * 0.18)), 0.0, 1.0);

    col += vec3<f32>(audio.x * 0.08, audio.y * 0.04, audio.z * 0.1) *
        (0.35 + 0.65 * (1.0 - length(base_uv - vec2<f32>(0.5))));

    let display_rgb = acesToneMap(max(col, vec3<f32>(0.0)));

    // ── Idea 7: chrono-echo of the receding walls (THE READ) ────────────
    // The labyrinth keeps an echo of where its walls just stood: as the camera flies on, a wall that
    // slides off a pixel leaves a translucent violet echo that fades in real time. A holds state, not
    // colour: the held wall nearness N = max(near, N_prev x exp(-dt / 0.3 s)) and a frame clock, so the
    // fade is the same at any frame rate. Only the deficit N - near draws, in display space after ACES,
    // on writeTexture only (A keeps no echo). Zero C / another effect's C (tag outside (-93,-92]) / a
    // stale clock read as "no hold": nothing draws, no fade-in. max() with gain < 1 cannot run away.
    let near = select(0.0, clamp(1.0 - t / 20.0, 0.0, 1.0), hit);
    let prevEcho = textureLoad(dataTextureC, coords, 0);
    let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
    let dtEcho = fract((u.config.x - prevEcho.g) / 8.0) * 8.0;
    let echoOk = prevEcho.a <= -92.0 && prevEcho.a > -93.0 && dtEcho <= 0.5;
    let heldNear = max(near, select(0.0, clamp(prevEcho.r, 0.0, 1.0), echoOk) * exp(-dtEcho / 0.3));
    let echo = smoothstep(0.03, 0.25, heldNear - near);
    let echoCol = vec3<f32>(0.62, 0.45, 1.0);
    let shown_rgb = mix(display_rgb, max(display_rgb, echoCol), echo * 0.5);

    let source_depth = textureLoad(readDepthTexture, coords, 0).r;
    let depth = select(source_depth, clamp(1.0 - t / 20.0, 0.0, 1.0), hit);
    textureStore(writeTexture, coords, vec4<f32>(shown_rgb, alpha));
    textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, vec4<f32>(heldNear, clockNow, 0.0, -92.5));
}
