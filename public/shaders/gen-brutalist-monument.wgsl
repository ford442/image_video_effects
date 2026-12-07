// ═══════════════════════════════════════════════════════════════
//  Brutalist Monument - Generative Shader
//  Category: Generative
//  Description: Massive concrete architecture in an atmospheric void.
//  Upgraded: 2026-11-08, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: board-form lines and tie holes on concrete; ledge drip stains; pour joints; aggregate pop-out; recessed floor-reveal slots carved into the pillars; step AO pooling at the massive bases; Henyey-Greenstein sun haze around the Sun Angle (§12.2F); Rayleigh aerial perspective cooling the far masses (§12.2F); occupied bays glowing deep in the floor reveals; rust halos around the tie holes; rising damp at the base of the pour; long-exposure light streaks (warm bays and brass glints held from dataTextureC); ponded rain on the plaza (Fresnel sky mirror)
//  A packing: pre-ACES display RGBA; ACES on writeTexture
//  Fix (2026-11-28): stands upright in the app again (an extra uv.y negation
//       inverted it); eye-level framing, lit sky + sky fill (the frame was near
//       black), direction-aware march bound with an exact floor step, no phantom
//       roof sheet, audio no longer multiplies orbit time, footprint fade on
//       fine concrete detail.
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=SunAngle, y=FogDensity, z=ArtifactScale, w=Complexity

// --- SDF Primitives ---

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
    let q = abs(p) - b;
    return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn sdSphere(p: vec3<f32>, s: f32) -> f32 {
    return length(p) - s;
}

fn sdOctahedron(p: vec3<f32>, s: f32) -> f32 {
    var q = abs(p);
    return (q.x + q.y + q.z - s) * 0.57735027;
}

// --- Transformations ---

fn rotateY(p: vec3<f32>, a: f32) -> vec3<f32> {
    var c = cos(a);
    var s = sin(a);
    return vec3<f32>(c * p.x - s * p.z, p.y, s * p.x + c * p.z);
}

fn rotateX(p: vec3<f32>, a: f32) -> vec3<f32> {
    var c = cos(a);
    var s = sin(a);
    return vec3<f32>(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
}

// --- Noise & Random ---

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
    var i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i + vec2<f32>(0.0, 0.0)), hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash(i + vec2<f32>(0.0, 1.0)), hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

// --- Scene Map ---

// returns (distance, material, distance ignoring the floor plane)
fn map(p: vec3<f32>) -> vec3<f32> {
    // Parameters
    let complexity = u.zoom_params.w; // 0..1
    let artifactScale = u.zoom_params.z; // 0..1
    var time = u.config.x;

    // 1. Infinite Architecture (Pillars/Slabs)
    // Repetition
    let cellSize = 8.0;
    let cellId = floor((p.xz + cellSize * 0.5) / cellSize);

    // Domain repetition for pillars
    // We only repeat in XZ plane
    var q = p;
    var local_xz = (fract((p.xz + cellSize * 0.5) / cellSize) - 0.5) * cellSize;

    // Don't spawn pillar in the center (where the artifact is)
    // Let's clear a clearing of 3x3 cells
    let center_dist = length(cellId);
    var pillar_d = 1000.0;

    if (center_dist > 3.5) { // Rescue: was 2.0 — the r=20 orbit ran through pillars (camera inside SDF)
        // Height variation based on noise
        let h_noise = noise(cellId * 0.1 + vec2<f32>(complexity * 5.0));
        var pillar_height = 2.0 + h_noise * 15.0 + complexity * 10.0;
        // Rescue: a roof ending just inside a reveal slot left a phantom sheet in
        // the carved distance field; drop such roofs (max 0.3 units) clear of it
        let roofPhase = fract((1.5 * pillar_height - 5.0) / 3.0);
        if (roofPhase > 0.55 && roofPhase < 0.65) {
            pillar_height -= (roofPhase - 0.55) * 2.0;
        }
        let pillar_pos = vec3<f32>(local_xz.x, p.y - pillar_height * 0.5 + 5.0, local_xz.y); // Shift down so top is at varied heights
        // Make pillars blocky
        let width = 1.0 + noise(cellId * 0.5) * 2.0;
        pillar_d = sdBox(pillar_pos, vec3<f32>(width, pillar_height, width));
        // ── Idea 5: floor-reveal slots — deep horizontal recesses every 3 m cut back
        //    to an inner core, so each pillar reads as stacked cantilevered slabs
        let band = (abs(fract(p.y / 3.0) - 0.5) * 3.0) - 0.28;   // < 0 inside the slot
        let core = sdBox(pillar_pos, vec3<f32>(width - 0.45, pillar_height + 1.0, width - 0.45));
        pillar_d = max(pillar_d, -max(band, -core));
    }

    // Ground plane
    let ground_d = p.y + 5.0; // Floor at y = -5.0

    // Combine architecture
    var d_arch = min(pillar_d, ground_d);

    // 2. Floating Artifact
    let artifact_pos = vec3<f32>(0.0, 2.0 + sin(time * 0.5) * 1.0, 0.0);
    var p_art = p - artifact_pos;

    let scale = 1.0 + artifactScale * 2.0;
    // An octahedron or a box. The estimate is never below the scaled bounding
    // sphere, so the rotation is only paid when the artifact can be nearest.
    var d_artifact = (length(p_art) - scale) * 0.57735;
    if (d_artifact < d_arch) {
        // Rotate artifact
        p_art = rotateY(p_art, time * 0.5);
        p_art = rotateX(p_art, time * 0.3);
        d_artifact = sdOctahedron(p_art, scale);
    }

    // Subtract a sphere from artifact for visual interest?
    // let d_sub = sdSphere(p_art, scale * 1.2);
    // d_artifact = max(d_artifact, -d_sub);

    // Combine scene
    // Material ID: 1.0 = Concrete, 2.0 = Artifact

    var d = d_arch;
    var mat = 1.0;

    if (d_artifact < d) {
        d = d_artifact;
        mat = 2.0;
    }

    return vec3<f32>(d, mat, min(pillar_d, d_artifact));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// 0 = sun well under the horizon, 1 = full overcast daylight
fn dayFactor(sunY: f32) -> f32 {
    return smoothstep(-0.2, 0.45, sunY);
}

fn lowSunFactor(sunY: f32) -> f32 {
    return (1.0 - smoothstep(0.15, 0.7, sunY)) * dayFactor(sunY);
}

// Colour of the void along a view direction (also the fog's in-scatter colour)
fn atmosphere(rd: vec3<f32>, sunDir: vec3<f32>) -> vec3<f32> {
    let day = dayFactor(sunDir.y);
    let lowSun = lowSunFactor(sunDir.y);
    var horizon = mix(vec3<f32>(0.06, 0.066, 0.1), vec3<f32>(0.27, 0.27, 0.28), day);
    horizon = mix(horizon, vec3<f32>(0.36, 0.23, 0.15), lowSun);
    let zenith = mix(vec3<f32>(0.012, 0.016, 0.034), vec3<f32>(0.07, 0.095, 0.155), day);
    let sky = mix(horizon, zenith, smoothstep(-0.02, 0.45, rd.y));

    // ── Idea 7: Henyey-Greenstein sun haze (§12.2F) — the dusty air scatters
    //    forward, so the void burns brighter toward the sun and the near
    //    pillars cut hard silhouettes against it; follows the Sun Angle slider
    let g = 0.62;
    let cosT = dot(rd, sunDir);
    let hg = (1.0 - g * g) / (12.5663706 * pow(max(1.0 + g * g - 2.0 * g * cosT, 1e-4), 1.5));
    let sunTint = mix(vec3<f32>(1.0, 0.93, 0.82), vec3<f32>(1.0, 0.55, 0.24), lowSun);
    return sky + sunTint * hg * day * 1.3;
}

// ── Idea 9: occupied bays — a hashed few windows deep inside the floor-reveal
//    slots are lit from within, spilling onto the soffit above; the only warm
//    light on the concrete, and the scale cue for how big these masses are
fn bayLight(p: vec3<f32>, n: vec3<f32>, footprint: f32, day: f32) -> vec3<f32> {
    let inward = p.xz - n.xz * 0.2;
    let cellId = floor((inward + 4.0) / 8.0);
    if (length(cellId) <= 3.5 || p.y < -4.8) {
        return vec3<f32>(0.0);
    }
    let local = p.xz - cellId * 8.0;
    let width = 1.0 + noise(cellId * 0.5) * 2.0;
    let fromMid = (fract(p.y / 3.0) - 0.5) * 3.0;          // height within the slot
    let a = abs(local);
    let xFace = a.x > a.y;
    let along = select(local.x, local.y, xFace);
    let depthOut = max(a.x, a.y) - (width - 0.45);         // 0 at the core wall
    if (abs(fromMid) > 0.34 || depthOut < -0.1 || depthOut > 0.47 || abs(along) > width - 0.45) {
        return vec3<f32>(0.0);
    }
    let bayW = 0.8;
    let bayId = floor(along / bayW);
    let faceId = select(select(0.0, 1.0, local.y > 0.0), select(2.0, 3.0, local.x > 0.0), xFace);
    let floorId = floor(p.y / 3.0);
    let seed = hash(vec2<f32>(cellId.x * 1.7 + floorId * 0.31 + faceId * 2.3 + bayId * 0.77,
                              cellId.y * 2.9 + floorId * 1.13 + bayId * 0.19));
    let lit = step(0.72, seed);
    let mullion = smoothstep(0.46, 0.38, abs(fract(along / bayW) - 0.5));
    let backWall = (1.0 - step(0.07, depthOut)) * (1.0 - step(0.5, abs(n.y)));
    let lamp = 0.6 + 0.4 * smoothstep(-0.28, 0.28, fromMid);
    let soffit = step(0.5, -n.y) * exp(-max(depthOut, 0.0) * 5.0) * 0.3;
    // far away the individual panes average out instead of sparkling
    let blur = smoothstep(0.3, 0.8, footprint / bayW);
    let pane = mix(lit * mullion, 0.22, blur);
    let warm = select(vec3<f32>(1.0, 0.56, 0.22), vec3<f32>(0.72, 0.84, 1.0), fract(seed * 17.3) > 0.82);
    return warm * pane * (backWall * lamp + soffit) * mix(2.6, 1.3, day);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    var d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

// Rescue: map() only knows this cell's pillar, so a march must never advance
// far enough to enter a neighbour's (HEAD tunnelled through them). A neighbour
// ahead starts at least 5 units past this cell's centre on that axis; no pillar
// stands within radius 24, so the clearing allows more.
fn cellStep(p: vec3<f32>, rd: vec3<f32>, d: f32) -> f32 {
    let l = p.xz - floor((p.xz + 4.0) / 8.0) * 8.0;
    let ahead = (5.0 - l * sign(rd.xz)) / max(abs(rd.xz), vec2<f32>(1e-4));
    return min(d, max(24.0 - length(p.xz), min(ahead.x, ahead.y)));
}

// pixel = world units one pixel covers per unit of distance
fn raymarch(ro: vec3<f32>, rd: vec3<f32>, pixel: f32) -> vec2<f32> {
    var t = 0.0;
    var mat = 0.0;
    for(var i=0; i<150; i++) {
        var p = ro + rd * t;
        var res = map(p);
        var d = res.x;
        mat = res.y;
        // a hit finer than a third of a pixel is invisible: stop there
        if(d < max(0.002, 0.35 * pixel * t) || t > 150.0) { break; }
        // above the tallest possible pillar and still climbing: open sky
        if (p.y > 36.0 && rd.y > 0.0) { t = 160.0; break; }
        // Rescue: the flat floor is met exactly along the ray, so a grazing view
        // no longer creeps toward it (res.z is the distance to everything else)
        let floorAhead = select(1e4, (p.y + 5.0) / max(-rd.y, 1e-5), rd.y < 0.0);
        t += min(cellStep(p, rd, res.z), floorAhead);
    }
    return vec2<f32>(t, mat);
}

fn softShadow(ro: vec3<f32>, rd: vec3<f32>, mint: f32, maxt: f32, k: f32) -> f32 {
    var res = 1.0;
    var t = mint;
    for(var i=0; i<32; i++) {
        let p = ro + rd * t;
        let h = map(p).x;
        if(h < 0.001) { return 0.0; }
        res = min(res, k * h / t);
        t += cellStep(p, rd, h);
        if(t > maxt) { break; }
    }
    return res;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    // Generative output is presented y-up (storage row 0 is the screen bottom),
    // so rows already increase toward the sky.
    let uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;

    // Parameters
    let sunAngle = u.zoom_params.x * 3.14159; // 0 to PI
    let sun_dir = normalize(vec3<f32>(sin(sunAngle), cos(sunAngle), 0.5));
    let day = dayFactor(sun_dir.y);
    let fogDensity = u.zoom_params.y; // 0..1
    var time = u.config.x;

    // Audio reactivity
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Camera Control
    var mouse = u.zoom_config.yz; // 0..1

    // Orbit camera logic
    let radius = 20.0;
    // Rescue: eye level among the masses (HEAD sat at 15 looking down at bare floor)
    let cam_h = 11.0 - mouse.y * 14.0; // Y-flip: screen top = up
    // Rescue: mids nudge the orbit instead of multiplying elapsed time
    let cam_angle = mouse.x * 6.28 + time * 0.1 + mids * 0.12;

    let ro = vec3<f32>(sin(cam_angle) * radius, cam_h, cos(cam_angle) * radius);
    let ta = vec3<f32>(0.0, 4.0, 0.0); // Look at artifact

    // Camera Basis
    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));

    let rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    // Raymarch
    var res = raymarch(ro, rd, 1.0 / (1.5 * resolution.y));
    var t = res.x;
    var mat = res.y;

    // Background / Fog Color
    let haze = atmosphere(rd, sun_dir);

    var color = haze;
    var alpha = 0.18;

    if (t < 150.0) {
        var p = ro + rd * t;
        let n = calcNormal(p);

        // Lighting
        // world units covered by one pixel here: fades detail finer than that
        let footprint = t / (1.5 * resolution.y);
        let diff = max(dot(n, sun_dir), 0.0);

        // Shadows
        var shadow = 1.0;
        // Cheap shadow check if needed, maybe skip for performance or use softShadow
        if (diff > 0.0) {
            shadow = softShadow(p + n * 0.01, sun_dir, 0.1, 20.0, 16.0);
        }

        // Ambient: overcast sky from above, warm bounce off the plaza from below
        let skyFill = mix(vec3<f32>(0.03, 0.036, 0.06), vec3<f32>(0.26, 0.3, 0.38), day);
        let bounce = mix(vec3<f32>(0.012), vec3<f32>(0.13, 0.11, 0.09), day);
        let ambient = mix(bounce, skyFill, 0.5 + 0.5 * n.y);

        // Material Coloring
        var albedo = vec3<f32>(0.2); // Concrete Grey
        var rough = 0.9;

        if (mat == 2.0) {
            // Artifact: Gold or Black Monolith?
            // Let's go Gold/Brass
            albedo = vec3<f32>(0.8, 0.6, 0.2);
            rough = 0.2;

            // Bass-driven emission pulse
            albedo += vec3<f32>(0.3, 0.2, 0.05) * bass;
        } else {
             // Concrete. Board-form lines and tie holes stay off the brass artifact.
             let n_tex = noise(p.xz * 0.5);
             albedo = vec3<f32>(0.2 + n_tex * 0.1);
             let board = sin(p.y * 36.0) * (1.0 - smoothstep(0.2, 0.5, footprint / 0.175));
             albedo = albedo * (0.86 + 0.14 * board);
             let tieCell = fract(vec2<f32>(p.x * 2.2 + p.z * 1.7, p.y * 1.4));
             let tie = exp(-dot(tieCell - 0.5, tieCell - 0.5) * 80.0) * (1.0 - smoothstep(0.25, 0.7, footprint / 0.3));
             let verticalFace = 1.0 - abs(n.y);
             albedo = albedo * (1.0 - tie * verticalFace * 0.55);
             // ── Idea (2026-11-30): rust halos. The form tie that left the hole
             // also left a rust ring in the concrete around it.
             let tieR = length(tieCell - 0.5);
             let rust = exp(-abs(tieR - 0.16) * 26.0) * verticalFace * (1.0 - smoothstep(0.3, 0.8, footprint / 0.3));
             albedo = mix(albedo, vec3<f32>(0.46, 0.22, 0.08), rust * 0.9);
             // Ledge stains: vertical streaks on upright concrete, stronger in high sun.
             let streak = noise(vec2<f32>(p.x * 7.0 + p.z * 7.0, p.y * 0.25));
             let underLedge = verticalFace * smoothstep(0.58, 0.86, streak) * (0.3 + 0.5 * max(sun_dir.y, 0.0))
                 * (1.0 - smoothstep(0.35, 0.9, footprint / 0.28));
             albedo = albedo * (1.0 - underLedge * 0.5);
             // Idea: pour joints — cold seams between lifts of this board-formed pour.
             let lift = abs(fract(p.y * 0.35) - 0.5);
             let pourJoint = smoothstep(0.46, 0.5, lift) * verticalFace;
             albedo = albedo * (1.0 - pourJoint * 0.45);
             // Idea: aggregate pop-out — pale stones and dark pits in the mix.
             let agg = noise(p.xz * 9.0 + vec2<f32>(p.y * 3.0, p.y * 5.0));
             let grit = verticalFace * (1.0 - smoothstep(0.35, 0.9, footprint / 0.12));
             let pit = smoothstep(0.82, 0.92, agg) * grit;
             let fleck = (1.0 - smoothstep(0.08, 0.18, agg)) * grit;
             albedo = albedo * (1.0 - pit * 0.55) + vec3<f32>(0.45, 0.43, 0.4) * fleck * 0.35;
             // ── Idea (2026-11-30): rising damp. Moisture (Fog Density) wicks
             // up the base of the pour, with a tide mark. Ledge stains stay
             // the streaks from above.
             let damp = smoothstep(-3.1, -4.75, p.y) * (0.3 + fogDensity * 0.7) * verticalFace;
             let tide = exp(-abs(p.y + 4.05) * 5.5) * (0.35 + fogDensity) * verticalFace;
             albedo = mix(albedo, albedo * vec3<f32>(0.52, 0.6, 0.56), damp * 0.8);
             albedo = albedo * (1.0 - tide * 0.4);
        }

        // Specular
        let view_dir = normalize(ro - p);
        let half_vec = normalize(sun_dir + view_dir);
        let spec = pow(max(dot(n, half_vec), 0.0), 32.0 * (1.0 - rough)) * (1.0 + treble * 2.0);

        // Combine Light
        let light_color = mix(vec3<f32>(1.0, 0.95, 0.9), vec3<f32>(1.0, 0.6, 0.32), lowSunFactor(sun_dir.y))
            * 2.1 * smoothstep(-0.05, 0.12, sun_dir.y); // Warm Sun

        // ── Idea 6: step AO — five taps along the normal; the slots, pillar feet and
        //    the ground under the monolith go dark the way heavy poured mass does
        var occ = 0.0;
        var wAo = 1.0;
        for (var k = 1; k <= 5; k = k + 1) {
            let hk = 0.25 * f32(k);
            occ += (hk - map(p + n * hk).x) * wAo;
            wAo *= 0.6;
        }
        let ao = clamp(1.0 - occ * 0.9, 0.15, 1.0);
        let diffuse_light = albedo * diff * light_color * shadow * (0.55 + 0.45 * ao);
        let specular_light = vec3<f32>(1.0) * spec * shadow * (1.0 - rough); // More spec for smooth

        color = albedo * ambient * ao * 1.7 + diffuse_light + specular_light;
        // ── Idea 11: ponded rain on the plaza — rainwater lies in shallow
        //    dips of the floor slab. A pond darkens the wet concrete round its
        //    rim and mirrors the hazy void (and the sun glare) by Schlick
        //    Fresnel, so grazing views turn the plaza into sky-lit sheets.
        if (mat != 2.0 && p.y < -4.98) {
            let pondN = noise(p.xz * 0.21 + vec2<f32>(3.1, 7.7)) * 0.7 + noise(p.xz * 0.9) * 0.3;
            let pond = smoothstep(0.52, 0.6, pondN) * (1.0 - smoothstep(0.6, 2.5, footprint / 0.5) * 0.4);
            let wetRim = smoothstep(0.42, 0.52, pondN) * (1.0 - pond);
            let fres = 0.02 + 0.98 * pow(1.0 - max(dot(-rd, vec3<f32>(0.0, 1.0, 0.0)), 0.0), 5.0);
            let mirror = atmosphere(reflect(rd, vec3<f32>(0.0, 1.0, 0.0)), sun_dir);
            color = color * (1.0 - 0.45 * wetRim) * (1.0 - 0.7 * pond) + mirror * pond * fres * shadow;
        }
        if (mat != 2.0) {
            color += bayLight(p, n, footprint, day);
        }

        // Fog
        // ── Idea 8: Rayleigh aerial perspective (§12.2F) — blue is scattered
        //    out (and haze scattered in) fastest, so distance cools the masses
        //    to blue-grey while the near concrete keeps its warm stone colour
        let beta = (0.003 + fogDensity * 0.026) * vec3<f32>(0.76, 1.0, 1.4);
        let transmit = exp(-beta * t);
        let fog_amount = 1.0 - transmit.g;

        color = color * transmit + haze * (1.0 - transmit);
        alpha = mix(0.92, 0.22, fog_amount);

    }

    // Vignette
    let vign = 1.0 - length(uv) * 0.3;
    color = color * vign;

    // Bass-driven brightness pulse
    color = color * (1.0 + bass * 0.3);

    let coord = vec2<i32>(global_id.xy);

    // ── Idea 10: long-exposure light streaks — brutalism is photographed at
    //    dusk on a long exposure: the warm lit bays and the brass monolith's
    //    glints are the only WARM light in a blue-grey scene, so last frame's
    //    warm, bright texels are held x0.88 (blue fading first, like film
    //    reciprocity) and combined by max(). As the camera orbits and the
    //    octahedron turns they draw short gilt streaks; grey concrete and
    //    sky are never held. C is last frame's A, which here is PRE-ACES HDR
    //    colour (no tone mapping to compound); the gain < 1 cannot run away,
    //    and an all-zero or foreign C is gone within ~0.5 s.
    let prevA = textureLoad(dataTextureC, coord, 0);
    let prevRgb = clamp(prevA.rgb, vec3<f32>(0.0), vec3<f32>(8.0));
    let prevL = dot(prevRgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let warmth = (prevRgb.r - prevRgb.b) / (prevL + 0.05);
    let hot = smoothstep(0.22, 0.55, prevL) * smoothstep(0.45, 0.85, warmth);
    color = max(color, prevRgb * vec3<f32>(0.88, 0.84, 0.72) * hot);
    textureStore(dataTextureA, coord, vec4<f32>(color, alpha));
    textureStore(writeTexture, coord, vec4<f32>(acesToneMap(max(color, vec3<f32>(0.0))), alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(min(t / 150.0, 1.0), 0.0, 0.0, 0.0));
}
