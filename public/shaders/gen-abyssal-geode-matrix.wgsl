// ----------------------------------------------------------------
// Abyssal Geode Matrix
// Category: generative
// Features: raymarching, audio-reactive, mouse-driven, upgraded-rgba
// Upgraded: 2026-11-15, 2026-12-06, 2026-12-07
// Ideas: orbit-trap mineral veins (§12.2E); Beer–Lambert deep-water absorption (§12.2F); step-count AO (§12.2E); druzy terminations; cavity grit; fluorite phosphorescence (C read: a vein the light has moved off keeps a fading blue-green afterglow on the same surface, real-time 0.18 s); marine snow
// A packing: A = state, not colour: (held vein excitation H, hit distance dO, frame clock = time mod 8 s, tag -85.5); C reads it back.
//            writeTexture = ACES display RGBA (alpha = coverage + glow), unchanged except the afterglow/snow add; depth unchanged
// ----------------------------------------------------------------
#include "_prelude.wgsl"

const MAX_STEPS: i32 = 100;
const MAX_DIST: f32 = 100.0;
const SURF_DIST: f32 = 0.001;

// Rescue 5: the gravity well sits a fixed distance AHEAD of the camera (HEAD anchored it at world z = 0,
// which the fly-through camera leaves behind after ~10 s — the pointer stopped doing anything).
var<private> gWell: vec3<f32>;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn sdOctahedron(p: vec3<f32>, s: f32) -> f32 {
    let p_abs = abs(p);
    return (p_abs.x + p_abs.y + p_abs.z - s) * 0.57735027;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let xc = max(x, vec3<f32>(0.0));
    return clamp((xc * (2.51 * xc + 0.03)) / (xc * (2.43 * xc + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Gravity well pull + domain repetition, shared by map() and trapAt() so they always see the same point.
fn foldedStart(p_in: vec3<f32>) -> vec3<f32> {
    var p = p_in;

    // Mouse Interaction (Gravity Well)
    if (u.zoom_config.w > 0.5) {
        let d2 = length(p - gWell);
        if (d2 < 2.0) {
            let force = (2.0 - d2) * u.zoom_params.x * 2.0;
            p = mix(p, gWell, force * 0.1);
        }
    }

    // Domain Repetition
    let c = 4.0;
    return (fract(p/c + 0.5) - 0.5) * c;
}

fn map(p_in: vec3<f32>) -> f32 {
    var p = foldedStart(p_in);

    // Fractal Fold
    var s = 1.0;
    // Rescue: Fractal Speed used to multiply absolute time. Default 1.0 keeps
    // HEAD's spin rate; the slider offsets fold phase instead of the rate.
    let t = u.config.x + (u.zoom_params.y - 1.0) * 2.0;
    let iters = max(1.0, 4.0 * u.zoom_params.w);
    for(var i=0; i<i32(iters); i++) {
        p = abs(p) - vec3<f32>(1.0, 0.5, 0.2) * s;
        let r_mat = rot(t * 0.2 + f32(i));
        p = vec3<f32>(r_mat * p.xy, p.z);
        p = vec3<f32>(p.x, r_mat * p.yz);
        s *= 0.5;
    }

    let d1 = sdOctahedron(p, 1.5 * s);
    return d1;
}

// ── Idea 1: orbit-trap mineral veins (§12.2E) ──────────────────────────
// A geode is mineral: veins and inclusions are what you read first. The same fold loop as map(), run ONCE at the
// hit (not on every march step), tracking how close the orbit passes the x = y fold diagonal, normalised by the
// iteration's own scale. Keep the fold body identical to map().
fn trapAt(p_in: vec3<f32>) -> f32 {
    var p = foldedStart(p_in);
    var s = 1.0;
    let t = u.config.x + (u.zoom_params.y - 1.0) * 2.0;
    let iters = max(1.0, 4.0 * u.zoom_params.w);
    var trap = 1.0e9;
    for(var i=0; i<i32(iters); i++) {
        p = abs(p) - vec3<f32>(1.0, 0.5, 0.2) * s;
        let r_mat = rot(t * 0.2 + f32(i));
        p = vec3<f32>(r_mat * p.xy, p.z);
        p = vec3<f32>(p.x, r_mat * p.yz);
        trap = min(trap, abs(p.x - p.y) / (s * 2.0 + 0.1));
        s *= 0.5;
    }
    return trap;
}

fn getNormal(p: vec3<f32>) -> vec3<f32> {
    let d = map(p);
    let e = vec2<f32>(0.001, 0.0);
    let n = d - vec3<f32>(
        map(p - e.xyy),
        map(p - e.yxy),
        map(p - e.yyx)
    );
    return normalize(n);
}

// ── Idea 3 / Rescue 1: step-count ambient occlusion (§12.2E, snippet E2) ─
// HEAD's "fake AO" was `1.0 - MAX_STEPS/100` — exactly 0 — so the lit crystal
// surface multiplied to black. Five taps along the normal, on the file's own map().
fn aoFive(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 5; i = i + 1) {
        let h = 0.01 + 0.18 * f32(i) / 5.0;
        occ += (h - map(p + n * h)) * sca;
        sca *= 0.5;
    }
    return clamp(1.0 - 3.4 * occ, 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dimensions = vec2<f32>(u.config.zw);
    let coord = vec2<f32>(f32(id.x), f32(id.y));
    if (coord.x >= dimensions.x || coord.y >= dimensions.y) {
        return;
    }

    let uv = (coord - 0.5 * dimensions) / dimensions.y;

    // Camera
    var ro = vec3<f32>(0.0, 0.0, -3.0 + u.config.x * 0.5); // move forward
    let rd = normalize(vec3<f32>(uv.x, uv.y, 1.0));

    // Audio Reactivity
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    // Rescue 5: the well sits 3 units down the ray through the cursor (same +y-down convention as `uv`).
    let mouseUv = vec2<f32>((u.zoom_config.y - 0.5) * dimensions.x / max(dimensions.y, 1.0), u.zoom_config.z - 0.5);
    gWell = ro + vec3<f32>(mouseUv * 3.0, 3.0);

    // Raymarching
    var dO = 0.0;
    var p = vec3<f32>(0.0);
    var glow = 0.0;
    for(var i=0; i<MAX_STEPS; i++) {
        p = ro + rd * dO;
        let dS = map(p);
        dO += dS;
        // Accumulate glow near surfaces; far glow is dimmer (the water is not clear).
        glow += 0.01 / (0.01 + dS*dS) * max(1.0 - dO * 0.05, 0.12);
        if(dO > MAX_DIST || dS < SURF_DIST) { break; }
    }
    let hit = dO < MAX_DIST;

    // ── Idea 2: Beer–Lambert deep-water absorption (§12.2F) ────────────
    // Red dies first, then green: far crystals sink teal → black. Per-channel
    // transmittance along the ray; in-scatter fog is added below.
    let sigma = vec3<f32>(0.30, 0.09, 0.04);
    let absorb = exp(-min(dO, 24.0) * sigma);
    let absorbGlow = exp(-min(dO, 14.0) * sigma);

    var col = vec3<f32>(0.0);
    var vein = 0.0;
    var veinExcite = 0.0;  // Idea 6: this frame's vein excitation (0 on a miss)
    if(hit) {
        let n = getNormal(p);
        let lightDir = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, lightDir), 0.0);
        let ao = aoFive(p, n);

        let baseCol = vec3<f32>(0.05, 0.15, 0.25); // Deep sea
        // Idea 1: warm quartz/amber veins against the cold base; treble makes them shimmer.
        vein = 1.0 - smoothstep(0.0, 0.025, trapAt(p));
        veinExcite = vein * (0.55 + treble * 0.9);
        let veinCol = vec3<f32>(1.0, 0.62, 0.22) * veinExcite;
        col = (baseCol * (0.15 + diff) + veinCol * (0.4 + 0.6 * diff)) * ao * absorb;

        // ── Idea: druzy terminations. Lit faces carry crystal points.
        // Glow Intensity still scales how bright the lining is.
        let tip = abs(fract(p * 4.0) - 0.5);
        let druzy = pow(clamp(1.0 - (tip.x + tip.y + tip.z) * 1.15, 0.0, 1.0), 8.0);
        col += vec3<f32>(0.75, 0.92, 1.0) * druzy * diff * ao * u.zoom_params.z * 0.85;

        // ── Idea: cavity grit. The floor of each repeated cell is duller.
        let cell = foldedStart(p);
        let grit = smoothstep(0.4, -1.4, cell.y);
        col = mix(col, col * vec3<f32>(0.42, 0.38, 0.32), grit * 0.85);
    }

    // Bioluminescence based on audio and proximity.
    // ── Rescue 2: idle floor — HEAD's emissive was cyan*bass + magenta*mids, exactly 0 at silence, so the whole
    // frame was black and glowIntensity did nothing without audio. ──
    // ── Rescue 3: glow normalisation — `glow` sums up to ~100 steps of <= 1 each; HEAD added it raw (meanL 12.8
    // with audio, a white frame). The 0.04 factor puts default exposure mid-range. ──
    let emissiveColor = vec3<f32>(0.0, 1.0, 1.0) * (0.25 + bass) + vec3<f32>(1.0, 0.0, 1.0) * (0.10 + mids);
    col += glow * 0.04 * emissiveColor * u.zoom_params.z * absorbGlow;
    // In-scatter: the abyss is a faint teal, not void.
    col += vec3<f32>(0.0, 0.03, 0.06) * (1.0 - exp(-min(dO, 40.0) * 0.15));

    // ── Rescue 4: output floor — HEAD wrote only writeTexture, raw HDR, alpha a bare 1.0, no depth, no A. ──
    // ACES on display, semantic alpha (surface coverage + glow), depth (near = 1), A = display RGBA.
    var mapped = acesToneMap(col);

    // ── Idea 6: fluorite phosphorescence (THE READ) ──────────────────────
    // Geode veins are fluorite/calcite inclusions: excited by light they keep glowing blue-green after the
    // excitation has moved on. Last frame's held excitation H at this texel comes back from C (A = state:
    // H, hit distance, clock, tag -85.5). It is kept only on the SAME surface (the hit distance may change by
    // the camera's 0.5 u/s fly-through and a little rotation), decays in REAL time (0.18 s), and only the
    // deficit H - now glows, in display space after ACES, on writeTexture only. Zero C, another effect's C,
    // a stale clock or a miss start from the live excitation: no fade-in, nothing to latch.
    let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
    var held = veinExcite;
    if (hit) {
        let prevV = textureLoad(dataTextureC, vec2<i32>(id.xy), 0);
        let dtV = fract((u.config.x - prevV.b) / 8.0) * 8.0;
        let sameSurf = abs(prevV.g - dO) < 0.06 + 0.55 * dtV;
        if (prevV.a <= -85.0 && prevV.a > -86.0 && dtV <= 0.5 && sameSurf) {
            held = max(veinExcite, clamp(prevV.r, 0.0, 1.5) * exp(-dtV / 0.18));
        }
    }
    let phos = smoothstep(0.1, 0.6, held - veinExcite) * absorb.g;
    mapped = mapped + (vec3<f32>(1.0) - mapped) * vec3<f32>(0.25, 0.95, 0.75) * phos * 0.5;

    // ── Idea 7: marine snow ─────────────────────────────────────────────
    // Organic flecks sink through the abyss water between camera and crystal: two hashed layers of soft
    // points drifting down at different rates, faint, teal-lit, and only as dense as the water in front of
    // the hit (deep views show more snow than a crystal face right at the lens).
    var snow = 0.0;
    for (var k = 0; k < 2; k = k + 1) {
        let fk = f32(k);
        let sc = 18.0 + 14.0 * fk;
        let q = (uv + vec2<f32>(0.013 * fk, -u.config.x * (0.010 + 0.008 * fk))) * sc;
        let cellS = floor(q);
        let hS = fract(sin(vec2<f32>(dot(cellS, vec2<f32>(127.1, 311.7)), dot(cellS, vec2<f32>(269.5, 183.3))) + fk * 7.3) * 43758.5453);
        let dS = length(q - cellS - (0.2 + 0.6 * hS));
        snow += (1.0 - smoothstep(0.03, 0.09 - 0.02 * fk, dS)) * step(0.55, hS.x * hS.y + 0.3) * (0.6 - 0.25 * fk);
    }
    let water = 1.0 - exp(-min(dO, 40.0) * 0.15);
    mapped = mapped + vec3<f32>(0.55, 0.85, 0.95) * snow * water * (0.18 + 0.25 * mids);
    let glowLum = clamp(dot(col, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 1.0);
    let coverage = select(0.0, 1.0, hit);
    let alpha = clamp(0.10 + coverage * 0.72 + glowLum * 0.18, 0.10, 0.98);
    let depthOut = coverage * exp(-dO * 0.12);
    let outCol = vec4<f32>(clamp(mapped, vec3<f32>(0.0), vec3<f32>(1.0)), alpha);
    textureStore(writeTexture, vec2<i32>(id.xy), outCol);
    textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(depthOut, 0.0, 0.0, 0.0));
    // A carries the phosphorescence state (Idea 6), not colour: nothing but this shader reads it.
    textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(select(0.0, held, hit), dO, clockNow, -85.5));
}
