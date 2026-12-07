// ═══════════════════════════════════════════════════════════════════
//  Abyssal Ferrofluid Singularity
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-26, 2026-12-06, 2026-12-07
//  Ideas: step-count AO (§12.2E); SDF curvature wear (§12.2E); spike noses toward the magnet; satellite beads; draining film on retreating spikes; remanent spike field
//  A packing: STATE (r = held spike-tip strength, g = remanent bass field, b = clock time mod 8 s,
//    a = tag -118.5, band (-119,-118]). writeTexture keeps ACES display RGBA with cover alpha.
//  C read: previous A at this texel (film) and at (0,0) (remanent field). Valid when the tag is in band and dt <= 0.5 s.
//  Rescue: gyroid displaces the sphere. The old union against a near-zero sheet filled the frame with one wall.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

// --- CONSTANTS ---
const MAX_STEPS: i32 = 100;
const MAX_DIST: f32 = 100.0;
const SURF_DIST: f32 = 0.001;
const TAG: f32 = -118.5;
const FILM: vec3<f32> = vec3<f32>(0.22, 0.40, 0.56);

// Remanent bass field for this frame (set once in main, read by getDist).
var<private> gBass: f32;

// --- MATH / NOISE HELPERS ---
fn rot2D(angle: f32) -> mat2x2<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return mat2x2<f32>(c, -s, s, c);
}

fn gyroid(p: vec3<f32>, scale: f32) -> f32 {
    let q = p * scale;
    return dot(sin(q), cos(q.zxy));
}

// --- SDF ---
fn getDist(p_in: vec3<f32>) -> f32 {
    var p = p_in;

    // Magnetic Mouse Warp
    if (u.zoom_config.w > 0.5) {
        // Map mouse uv to -1 to 1 space
        let mouse_pos = (u.zoom_config.yz * 2.0) - 1.0;
        let p_warp = vec3<f32>(mouse_pos.x * 3.0, -mouse_pos.y * 3.0, 0.0);
        let dist_to_mouse = length(p - p_warp);
        if (dist_to_mouse < 2.0) {
            p = mix(p, p_warp, 1.0 - smoothstep(0.0, 2.0, dist_to_mouse));
        }
    }

    // Base Sphere
    let dSphere = length(p) - 1.5;

    // Audio Reactivity (bass drives displacement scale)
    let dyn_scale = u.zoom_params.x + gBass * 2.0;

    // Signed gyroid displaces the sphere. Spike density is the frequency.
    let g = gyroid(p + vec3<f32>(0.0, u.config.x * u.zoom_params.y, 0.0), dyn_scale);
    let breath = sin(u.config.x) * 0.06;
    return dSphere - g * 0.045 - breath;
}

// --- NORMALS ---
fn acesFilm(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ── Idea 1: step-count AO (§12.2E) ────────────────────────────────
fn aoFive(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i: i32 = 1; i <= 5; i = i + 1) {
        let h = 0.015 + 0.12 * f32(i) / 5.0;
        occ += (h - getDist(p + n * h)) * sca;
        sca *= 0.5;
    }
    return clamp(1.0 - 2.4 * occ, 0.0, 1.0);
}

// ── Idea 2: SDF curvature (§12.2E) ────────────────────────────────
fn curvature(p: vec3<f32>) -> f32 {
    let e = 0.02;
    let d = getDist(p);
    let s = getDist(p + vec3<f32>(e, 0.0, 0.0)) + getDist(p - vec3<f32>(e, 0.0, 0.0))
          + getDist(p + vec3<f32>(0.0, e, 0.0)) + getDist(p - vec3<f32>(0.0, e, 0.0))
          + getDist(p + vec3<f32>(0.0, 0.0, e)) + getDist(p - vec3<f32>(0.0, 0.0, e));
    return (s - 6.0 * d) / max(e * e, 1e-5);
}

fn getNormal(p: vec3<f32>) -> vec3<f32> {
    let d = getDist(p);
    let e = vec2<f32>(0.001, 0.0);
    let n = d - vec3<f32>(
        getDist(p - e.xyy),
        getDist(p - e.yxy),
        getDist(p - e.yyx)
    );
    return normalize(n);
}

// --- MAIN COMPUTE ---
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = textureDimensions(writeTexture);
    if (id.x >= dims.x || id.y >= dims.y) { return; }
    let uv = vec2<f32>(id.xy) / vec2<f32>(dims);

    // History validity: tag in band and a short real-time step (also rejects C holding another effect).
    let tNow = u.config.x;
    let clockNow = fract(tNow / 8.0) * 8.0;
    let prevC = textureLoad(dataTextureC, vec2<i32>(id.xy), 0);
    let prev0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let dtC = fract((clockNow - prevC.b) / 8.0) * 8.0;
    let dt0 = fract((clockNow - prev0.b) / 8.0) * 8.0;
    let okC = prevC.a > -119.0 && prevC.a <= -118.0 && dtC <= 0.5;
    let ok0 = prev0.a > -119.0 && prev0.a <= -118.0 && dt0 <= 0.5;

    // ── Idea 6: remanent spike field ──
    // Ferrofluid spikes do not collapse the instant the field drops: the bass that raises
    // them is held and relaxes with tau 0.45 s, so a kick leaves the spikes standing briefly.
    let bassNow = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let heldBass = select(0.0, clamp(prev0.g, 0.0, 1.0) * exp(-dt0 / 0.45), ok0);
    gBass = max(bassNow, heldBass);

    // Map to -1, 1 space correcting aspect ratio
    var p_uv = uv * 2.0 - 1.0;
    p_uv.x *= f32(dims.x) / f32(dims.y);

    // Camera setup
    let ro = vec3<f32>(sin(u.config.x * 0.2) * 4.0, sin(u.config.x * 0.1) * 2.0, cos(u.config.x * 0.2) * 4.0);
    let cam_target = vec3<f32>(0.0);

    let cd = normalize(cam_target - ro);
    let cr = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), cd));
    let cu = normalize(cross(cd, cr));

    let rd = normalize(cr * p_uv.x + cu * p_uv.y + cd * 1.5);

    // Raymarching
    var dO = 0.0;
    var dS = 0.0;
    var hit = false;
    for(var i = 0; i < MAX_STEPS; i++) {
        let p = ro + rd * dO;
        dS = getDist(p);
        dO += dS * 0.8;
        if(dS < SURF_DIST) {
            hit = true;
            break;
        }
        if(dO > MAX_DIST) {
            break;
        }
    }

    var col = vec3<f32>(0.0);

    if (hit) {
        let p = ro + rd * dO;
        let n = getNormal(p);

        // Lighting
        let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let reflectDir = reflect(-lightDir, n);
        let viewDir = normalize(ro - p);
        let spec = pow(max(dot(viewDir, reflectDir), 0.0), 32.0); // Simple specular

        // Fresnel / Iridescence
        let fresnel = 1.0 - max(dot(n, viewDir), 0.0);
        let iriCol = vec3<f32>(0.0, 1.0, 1.0) * pow(fresnel, 3.0) + vec3<f32>(1.0, 0.0, 1.0) * pow(fresnel, 5.0);

        // Core glow (inverse distance from center)
        let distCenter = length(p);
        // Rescue: the old smoothstep lived inside the ball, so the visible surface
        // (radius ~1.5) never saw it and Glow Intensity moved no pixels.
        // Treble still brightens it. The slider multiplies this term below.
        let core = smoothstep(1.72, 1.22, distCenter);
        let glow = vec3<f32>(0.28, 0.03, 0.6) * core * (0.4 + 0.6 * clamp(plasmaBuffer[0].z, 0.0, 1.0));

        let ao = aoFive(p, n);
        let kappa = curvature(p);
        let tipLight = smoothstep(0.25, 1.4, kappa);
        let crease = smoothstep(0.05, 0.85, -kappa);
        // ── Idea: spike noses ──
        // Faces that point at the cursor magnet take the highlight. Centred pointer is the origin.
        let muv = u.zoom_config.yz * 2.0 - 1.0;
        let magnet = vec3<f32>(muv.x * 3.0, -muv.y * 3.0, 0.0);
        let toMag = magnet - p;
        let magDir = toMag / max(length(toMag), 1e-4);
        let nose = pow(clamp(dot(n, magDir), 0.0, 1.0), 6.0);
        // ── Idea: satellite beads ──
        // Stable in space (sines of position), sitting on the tips the curvature already marks.
        let beadWave = sin(p.x * 19.0) * sin(p.y * 16.0) * sin(p.z * 17.0);
        let bead = smoothstep(0.55, 0.92, beadWave) * smoothstep(0.2, 0.85, tipLight + nose);
        col = vec3<f32>(diff * 0.28) * ao
            + vec3<f32>(spec) * (0.35 + 0.65 * tipLight) * (0.45 + 0.85 * nose)
            + mix(vec3<f32>(0.0), iriCol, u.zoom_params.z)
            + glow * u.zoom_params.w * ao
            + vec3<f32>(0.75, 0.82, 0.9) * bead * 0.55;
        col *= 1.0 - crease * 0.45;
        let cover = clamp(0.55 + fresnel * 0.4 + tipLight * 0.1, 0.0, 1.0);
        col = acesFilm(max(col, vec3<f32>(0.0)));
        // ── Idea 5: draining film on retreating spikes ──
        // Where a spike tip stood a moment ago, a thin wet film still clings and glints, then drains
        // (tau 0.15 s, real time). Only the deficit (held tip - tip now) is drawn, in display space.
        let heldTip = max(tipLight, select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.15), okC));
        col = min(col + FILM * (heldTip - tipLight), vec3<f32>(1.0));
        let final_col = vec4<f32>(col, cover);
        textureStore(writeTexture, id.xy, final_col);
        textureStore(writeDepthTexture, id.xy, vec4<f32>(clamp(dO / MAX_DIST, 0.0, 1.0), 0.0, 0.0, 0.0));
        textureStore(dataTextureA, id.xy, vec4<f32>(heldTip, gBass, clockNow, TAG));
        return;
    }

    col = vec3<f32>(0.01, 0.01, 0.02) * (1.0 - length(p_uv));
    var bg = acesFilm(max(col, vec3<f32>(0.0)));
    // Idea 5 off the silhouette: film left where a spike just withdrew past the edge.
    let heldBg = select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.15), okC);
    bg = min(bg + FILM * (0.6 * heldBg), vec3<f32>(1.0));
    let bgAlpha = clamp(0.18 + (1.0 - length(p_uv)) * 0.12, 0.0, 1.0);
    let missed = vec4<f32>(bg, bgAlpha);
    textureStore(writeTexture, id.xy, missed);
    textureStore(writeDepthTexture, id.xy, vec4<f32>(clamp(dO / MAX_DIST, 0.0, 1.0), 0.0, 0.0, 0.0));
    textureStore(dataTextureA, id.xy, vec4<f32>(heldBg, gBass, clockNow, TAG));
}