// ═══════════════════════════════════════════════════════════════════
//  Radiant Quantum-Crystalline Forge
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-27, 2026-11-08, 2026-11-29, 2026-12-07
//  Ideas: crystallographic twin facets; accretion weld seams; blackbody seam cooling; cleavage-plane glints; hammer-strike heat front with cooling tail; albite twin flash (§12.2E fold-count parity revives the twin facets); hammer spall sparks in a golden-angle fan (§12.2E golden-angle layout); cavity incandescence with quenched arrises (§12.2E SDF curvature); cooling spall streaks (C read, blackbody per-channel lag); temper-colour bands behind the strike front
//  HEAD fixes (2026-11-29): weld seams covered ~80% of the body (min over six fold levels is ~0 everywhere) and painted it
//         cream — only the three coarse fold levels make seams now; pointer well was mirrored vertically (generative
//         present is y-up); Chromatic Aberration above ~2.2 sent negative colour into ACES
//  A packing: ACES display RGBA (C read back as display colour for the cooling spall streaks)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Density, y=Chroma, z=Fog, w=Mouse Influence

const MAX_STEPS: i32 = 80;
const MAX_DIST: f32 = 50.0;
const SURF_DIST: f32 = 0.01;

fn rotate(a: f32) -> mat2x2<f32> {
    let c = cos(a);
    let s = sin(a);
    return mat2x2<f32>(c, -s, s, c);
}

var<private> g_seam: f32 = 1.0;

fn mapSDF(p_in: vec3<f32>) -> vec2<f32> {
    var p = p_in;
    let t = u.config.x * 0.5;
    let audio = plasmaBuffer[0].x; // bass drives fold expansion
    let density = u.zoom_params.x;

    p.x += sin(p.z * 0.2 + t) * 0.5;
    p.y += cos(p.x * 0.2 + t) * 0.5;

    var scale: f32 = 1.0;
    var refl = 0.0;
    var seam = 10.0;
    let iter = 6;
    for(var i = 0; i < iter; i++) {
        // ── Rescue R2 (§12.2E fold count as material): HEAD's `twin = f32(i & 1)` was
        // overwritten every pass and always ended as 1.0, so the twin tint never split.
        // Count the mirror reflections the point goes through; parity = twin domain.
        refl += f32(p.x < 0.0) + f32(p.y < 0.0) + f32(p.z < 0.0);
        let plane = min(abs(p.x), min(abs(p.y), abs(p.z)));
        let edge = min(min(abs(abs(p.x) - abs(p.y)), abs(abs(p.y) - abs(p.z))), abs(abs(p.z) - abs(p.x)));
        // Rescue R3: HEAD took the minimum over all six levels, which is ~0 everywhere on the
        // surface, so the "seams" flooded the body. Only the three coarse fold levels weld.
        seam = min(seam, select(10.0, (plane + edge) / max(scale, 0.001), i < 3));
        p = abs(p) - vec3<f32>(1.2, 0.8, 1.5) * density * (1.0 + audio * 0.2);
        let rot = rotate(t * 0.2 + f32(i) * 0.5);
        p = vec3<f32>(rot * p.xy, p.z);
        let rot2 = rotate(t * 0.3);
        p = vec3<f32>(p.x, rot2 * p.yz);

        let s = 1.8;
        p *= s;
        scale *= s;
    }

    g_seam = seam;
    let twin = refl - 2.0 * floor(refl * 0.5);
    let d = (length(p) - 1.0) / scale;
    return vec2<f32>(d, twin);
}

// Tap spacing for the normal. Wide enough that the same six taps also measure the SDF
// curvature across the pits between crystals (Idea 8).
const NORMAL_E: f32 = 0.008;

// xyz = normal, w = sum of the six taps (for the Laplacian).
fn calcNormal(p: vec3<f32>) -> vec4<f32> {
    let e = vec2<f32>(NORMAL_E, 0.0);
    let xa = mapSDF(p + e.xyy).x;
    let xb = mapSDF(p - e.xyy).x;
    let ya = mapSDF(p + e.yxy).x;
    let yb = mapSDF(p - e.yxy).x;
    let za = mapSDF(p + e.yyx).x;
    let zb = mapSDF(p - e.yyx).x;
    return vec4<f32>(normalize(vec3<f32>(xa - xb, ya - yb, za - zb)), xa + xb + ya + yb + za + zb);
}

// Idea 3 helper: blackbody-ish ramp, 0 = cold dull red, 1 = white-hot.
fn blackbody(heat: f32) -> vec3<f32> {
    let h = clamp(heat, 0.0, 1.0);
    return vec3<f32>(
        smoothstep(0.0, 0.35, h),
        smoothstep(0.25, 0.75, h) * 0.9,
        smoothstep(0.6, 1.0, h) * 0.85
    ) * (0.35 + 1.1 * h);
}

// ── Idea 5 helper: hammer-strike heat front with a cooling tail. Every ~4.5 s a blow lands
// on the camera-facing side of the mass; a spherical heat front spreads from the strike point
// across the surface (arrival-gated by world distance to the strike) and the metal behind it
// cools along the blackbody ramp. Radius of the mass ≈ 3.5·density. The per-blow constants
// are built once per pixel (strikeSetup); strikeHeat is only length + two exp per march step.
struct Strike {
    at: vec3<f32>,
    front: f32,
    w: f32,
    tailW: f32,
    env: f32,
    sid: f32,
    ph: f32,
    massR: f32,
}

fn strikeSetup(time: f32, density: f32) -> Strike {
    let massR = 3.5 * density + 0.2;
    let sid = floor(time * 0.22);
    let ph = fract(time * 0.22);
    let h1 = fract(sin(sid * 12.9898 + 1.3) * 43758.5453);
    let h2 = fract(sin(sid * 78.233 + 4.1) * 43758.5453);
    var st: Strike;
    st.at = vec3<f32>((h1 - 0.5) * 1.3 * massR, (h2 - 0.5) * 1.3 * massR, -0.8 * massR);
    st.front = ph * 2.2 * massR;
    st.w = 0.10 * massR + 0.08;
    st.tailW = 0.16 * massR + 0.05;
    st.env = 1.0 - smoothstep(0.8, 1.0, ph);   // fade out before the next blow: no pop
    st.sid = sid;
    st.ph = ph;
    st.massR = massR;
    return st;
}

fn strikeHeat(pw: vec3<f32>, st: Strike) -> f32 {
    let r = length(pw - st.at);
    let dx = (r - st.front) / st.w;
    let shell = exp(-dx * dx);
    let tail = step(r, st.front) * exp(-max(st.front - r, 0.0) / st.tailW);
    return (shell + 0.3 * tail) * st.env;
}

// ── Idea 7 (§12.2E golden-angle layout): hammer spall. Each blow throws a fan of hot scale off
// the strike point, spread by the golden angle over the camera-facing hemisphere. Zero gravity:
// every flake flies straight, streaks along its own velocity, cools down the blackbody ramp and
// disappears behind the crystal mass. Analytic ray-to-segment distance, outside the march.
const SPARKS: i32 = 20;
const GOLDEN_ANGLE: f32 = 2.39996323;
// cos / sin of the golden angle: the fan is walked by rotating one vector, no trig per flake
const GOLDEN_ROT: vec2<f32> = vec2<f32>(-0.73736888, 0.67549029);

fn spall(ro: vec3<f32>, rd: vec3<f32>, tMax: f32, st: Strike, pxSize: f32) -> vec4<f32> {
    var acc = vec3<f32>(0.0);
    var cover = 0.0;
    // the fan starts on the camera-facing side so it is not born buried in the mass
    let origin = st.at + vec3<f32>(0.0, 0.0, -0.25 * st.massR);
    // rays that miss the sphere holding every flake (plus its glow width) skip the loop
    let toO = origin - ro;
    let along = dot(toO, rd);
    let reach = 1.55 * st.massR + 4.0 * max(0.0058 * st.massR, pxSize * (along + 1.55 * st.massR));
    if (dot(toO, toO) - along * along > reach * reach || st.ph >= 0.98) { return vec4<f32>(0.0); }
    var spoke = vec2<f32>(cos(st.sid * 1.7), sin(st.sid * 1.7));
    for (var k = 0; k < SPARKS; k++) {
        let fk = f32(k);
        let arm = spoke;
        spoke = vec2<f32>(arm.x * GOLDEN_ROT.x - arm.y * GOLDEN_ROT.y, arm.x * GOLDEN_ROT.y + arm.y * GOLDEN_ROT.x);
        let hv = fract(sin(fk * 91.7 + st.sid * 13.1) * 43758.5453);
        let life = 0.55 + 0.43 * hv;                 // all dead before the next blow lands
        let age = st.ph / life;
        if (age >= 1.0) { continue; }
        let rr = sqrt((fk + 0.5) / f32(SPARKS));
        // mostly sideways, so flakes cross the frame instead of flying past the camera
        let dir = normalize(vec3<f32>(arm * rr, -(0.55 - 0.45 * rr * rr)));
        // decelerating flight: fast off the anvil, then drifting
        let travel = (0.45 + 1.1 * hv) * st.massR * (1.0 - (1.0 - age) * (1.0 - age));
        let head = origin + dir * travel;
        let seg = dir * min(travel, (0.07 + 0.20 * (1.0 - age) * hv) * st.massR);
        let tail = head - seg;
        let w0 = ro - tail;
        let b = dot(rd, seg);
        let c = dot(seg, seg);
        let d = dot(rd, w0);
        let e = dot(seg, w0);
        let s = clamp((e - b * d) / max(c - b * b, 1e-5), 0.0, 1.0);
        let q = tail + seg * s;
        let t = dot(q - ro, rd);
        if (t <= 0.0 || t >= tMax) { continue; }
        let off = ro + rd * t - q;
        // needle-thin: a bright head tapering into a cooling tail
        let width = max(0.0058 * st.massR, 1.0 * pxSize * t) * (0.4 + 0.6 * s);
        let x2 = dot(off, off) / (width * width);
        if (x2 > 10.0) { continue; }                 // beyond ~3 widths the flake adds nothing
        let body = exp(-x2) * smoothstep(0.0, 0.7, s) * (1.0 - smoothstep(0.65, 1.0, age));
        acc += blackbody((0.98 - 0.55 * age) * (0.5 + 0.5 * s)) * body * 1.8;
        cover = max(cover, body);
    }
    return vec4<f32>(acc, cover);
}

// ── Idea 10 helper: oxide temper chart of struck steel, 0 = just behind the front (straw)
// through bronze and purple to 1 = blue. Piecewise-linear between four chart colours.
fn temperColour(x: f32) -> vec3<f32> {
    let straw = vec3<f32>(0.95, 0.82, 0.45);
    let bronze = vec3<f32>(0.78, 0.45, 0.20);
    let purple = vec3<f32>(0.52, 0.24, 0.62);
    let blue = vec3<f32>(0.22, 0.38, 0.90);
    let k = clamp(x, 0.0, 1.0) * 3.0;
    return mix(mix(straw, bronze, clamp(k, 0.0, 1.0)), mix(purple, blue, clamp(k - 2.0, 0.0, 1.0)), clamp(k - 1.0, 0.0, 1.0));
}

// ── Idea 9 helper: 0..1 — how close this ray passes to the spall origin, relative to the
// reach of the fan (same sphere test spall() uses to skip the loop).
fn spallReach(ro: vec3<f32>, rd: vec3<f32>, st: Strike) -> f32 {
    let origin = st.at + vec3<f32>(0.0, 0.0, -0.25 * st.massR);
    let toO = origin - ro;
    let along = dot(toO, rd);
    let miss = sqrt(max(dot(toO, toO) - along * along, 0.0));
    return 1.0 - smoothstep(1.2 * st.massR, 1.7 * st.massR, miss);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = vec2<f32>(u.config.z, u.config.w);
    if (f32(global_id.x) >= res.x || f32(global_id.y) >= res.y) { return; }

    var uv = (vec2<f32>(global_id.xy) - vec2<f32>(0.5) * res) / res.y;

    // Audio reactivity: mids feed volumetric fog, treble adds spec sparkle
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Mouse Interaction: Gravity well distortion (normalized UV)
    // Rescue R4: generative frames are presented y-up while the pointer is top-down, so the
    // well sat mirrored vertically. Flip mouse y only.
    var m = vec2<f32>((u.zoom_config.y - 0.5) * res.x / max(res.y, 1.0), 0.5 - u.zoom_config.z);
    let mDist = length(uv - m);
    if (mDist < 0.5) {
        let force = (0.5 - mDist) * 2.0 * u.zoom_params.w;
        uv += normalize(uv - m + vec2<f32>(1e-4)) * force * 0.1 * sin(u.config.x * 2.0);
    }

    // ── Rescue R1: HEAD flew `-8 + 2*time` forever — inside the solid at t≈3.5–4.7 and
    // permanently past it (blank) from t≈5. The dolly now breathes between HEAD's start
    // frame (z = -8 at t = 0) and a stand-off that scales with the density slider (the
    // crystal mass grows with density), so the camera never enters the solid.
    let dMin = max(7.0 * u.zoom_params.x, 0.8);
    let dolly = 0.5 + 0.5 * cos(u.config.x * 0.5);
    let ro = vec3<f32>(0.0, 0.0, -mix(dMin, 8.0, dolly));
    let rd = normalize(vec3<f32>(uv, 1.0));

    var dO = 0.0;
    var hit = false;
    var glow = 0.0;
    var seamGlow = vec3<f32>(0.0);
    var p = ro;

    let chroma = u.zoom_params.y;
    let fogInt = u.zoom_params.z;
    let strikeBlow = strikeSetup(u.config.x, u.zoom_params.x);

    for(var i = 0; i < MAX_STEPS; i++) {
        p = ro + rd * dO;
        let dS = mapSDF(p);

        // Volumetric Fog accumulation
        glow += 0.01 * fogInt / (1.0 + dS.x * dS.x * 100.0) * (1.0 + mids * 0.8);
        // Idea 3: seam fog glows by blackbody heat that cools with distance
        // from the forge front (the camera).
        let seamE = exp(-g_seam * 14.0);
        // ── Idea 5: the strike front lights the seam fog as it passes
        let strike = strikeHeat(p, strikeBlow);
        glow += 0.004 * fogInt * seamE * (1.0 + 1.0 * strike);
        seamGlow += blackbody(exp(-dO * 0.07) + 0.3 * strike) * 0.006 * fogInt * seamE * (1.0 + 1.0 * strike);

        if(dS.x < SURF_DIST) {
            hit = true;
            break;
        }
        if(dO > MAX_DIST) { break; }
        dO += dS.x * 0.8;
    }

    var col = vec3<f32>(0.0);
    var surfFresnel = 0.0;

    if(hit) {
        let nTaps = calcNormal(p);
        let n = nTaps.xyz;
        let hitMap = mapSDF(p);
        let l = normalize(vec3<f32>(1.0, 2.0, -3.0));
        let view = normalize(ro - p);
        let h = normalize(l + view);

        let diff = max(dot(n, l), 0.0);
        let spec = pow(max(dot(n, h), 0.0), 32.0) * (1.0 + treble * 1.5);
        let fresnel = pow(1.0 - max(dot(n, view), 0.0), 4.0);
        surfFresnel = fresnel;

        // Iridescent chromatic dispersion based on normals and time
        let baseCol = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(vec3<f32>(u.config.x) + p.xyz * 0.5 + vec3<f32>(0.0, 2.0, 4.0));
        let twinA = vec3<f32>(0.55, 0.85, 1.0);
        let twinB = vec3<f32>(1.0, 0.55, 0.35);
        let twinTint = mix(twinA, twinB, hitMap.y);
        col = mix(baseCol, twinTint, 0.45 * chroma) * diff + spec * vec3<f32>(1.0) + fresnel * twinTint * chroma;
        // ── Idea 5: weld seams flare at the hammer-strike front and cool behind it
        let strikeHit = strikeHeat(p, strikeBlow);
        let weld = exp(-g_seam * 24.0) * (1.0 + 0.7 * strikeHit);
        let weldPal = mix(vec3<f32>(1.0, 0.95, 0.75), vec3<f32>(0.55, 0.2, 1.0), fract(u.config.x * 0.15 + g_seam * 4.0));
        let weldHeat = blackbody(exp(-dO * 0.07) * (0.85 + treble * 0.3) + 0.3 * strikeHit);
        col += mix(weldPal, weldHeat * 1.3, 0.55) * weld * (0.8 + treble);

        // ── Idea 6: albite twin flash. Twin lamellae of a real crystal flash alternately
        // as it turns: tilt the half-vector ±δ about the facet's dominant axis by the twin
        // parity (R2), so the two twin domains catch the key light at different instants.
        let an = abs(n);
        let axX = f32(an.x >= max(an.y, an.z));
        let axY = (1.0 - axX) * f32(an.y >= an.z);
        let domAxis = vec3<f32>(axX, axY, 1.0 - axX - axY);
        let twinTilt = cross(n, domAxis) * (hitMap.y * 2.0 - 1.0) * 0.24;
        let hTwin = normalize(h + twinTilt);
        let twinFlash = pow(max(dot(n, hTwin), 0.0), 64.0) * (0.6 + treble * 1.2);
        col += twinTint * twinFlash * 0.9;

        // ── Idea 8 (§12.2E SDF curvature): Laplacian of the forge SDF from the six normal taps.
        // κ·e is ~ +0.45 on a crystal bead and negative in the pits between them. Pits hold the
        // forge heat and radiate like a blackbody cavity (hotter as a blow's front passes, bass
        // stokes them); the exposed arrises are quenched dark-edged and catch a cold rim.
        let curv = (nTaps.w - 6.0 * hitMap.x) / NORMAL_E;
        let cavity = smoothstep(0.05, 0.9, -curv);
        let arris = smoothstep(0.55, 1.1, curv);
        let pitHeat = 0.36 + 0.22 * plasmaBuffer[0].x + 0.5 * strikeHit
                    + 0.08 * sin(u.config.x * 1.7 + p.x * 2.3 + p.y * 1.9 + p.z * 2.9);
        col = col * (1.0 - 0.65 * cavity) + blackbody(pitHeat) * cavity * 1.5;
        let grazing = 1.0 - max(dot(n, view), 0.0);
        col += vec3<f32>(0.55, 0.8, 1.0) * arris * grazing * grazing * 0.8;

        // Idea 4: cleavage-plane glints — facets lying on the axis-aligned fold
        // planes flash a razor specular when they catch the light.
        let axisAlign = max(abs(n.x), max(abs(n.y), abs(n.z)));
        let cleave = pow(axisAlign, 24.0) * pow(max(dot(n, h), 0.0), 160.0);
        col += vec3<f32>(0.9, 0.97, 1.0) * cleave * (2.5 + treble * 4.0);

        // ── Idea 10: temper-colour bands behind the strike front. Struck steel that the heat
        // front has crossed cools through the oxide temper chart — straw, bronze, purple, blue —
        // in bands trailing the front (straw nearest it), lit by the key light so the facets keep
        // their shape; fades with the blow envelope like the front itself.
        let behind = strikeBlow.front - length(p - strikeBlow.at);
        let tx = behind / (0.9 * strikeBlow.massR + 0.05);
        if (tx > 0.0 && tx < 1.0 && strikeBlow.env > 0.0) {
            let temperW = smoothstep(0.0, 0.06, tx) * (1.0 - smoothstep(0.75, 1.0, tx)) * strikeBlow.env;
            col = mix(col, temperColour(tx) * (0.3 + 1.1 * diff) + spec * 0.6, 0.55 * temperW);
        }
    }

    // Add fog
    let fogCol = vec3<f32>(0.5) + vec3<f32>(0.5) * cos(vec3<f32>(u.config.x * 0.2) + vec3<f32>(0.0, 1.0, 2.0));
    col += vec3<f32>(glow) * fogCol + seamGlow;

    // Background fade
    let bgFade = smoothstep(0.0, MAX_DIST, dO);
    col = mix(col, vec3<f32>(0.05, 0.0, 0.1), bgFade);

    // ── Idea 7: sparks fly in front of the background fade, hidden by the mass
    // (a flake covers what is behind it, so it stays readable over the bright facets)
    let sparks = spall(ro, rd, select(MAX_DIST, dO, hit), strikeBlow, 1.0 / res.y);
    col = col * (1.0 - 0.75 * sparks.w) + sparks.xyz;

    // Alpha: crystal surface coverage + volumetric fog density + spark coverage, never flat 1.0
    let alpha = clamp(select(0.0, 0.4, hit) + surfFresnel * 0.4 + clamp(glow, 0.0, 1.0) * 0.4 + sparks.w * 0.8, 0.0, 1.0);
    // Rescue R5: clamp before ACES (the chroma tint mix extrapolates below zero at high settings)
    var disp = acesToneMap(max(col * 1.1, vec3<f32>(0.0)));

    // ── Idea 9: cooling spall streaks (THE READ). Hot scale keeps glowing after it has flown
    // on: inside this blow's spall reach, last frame's display colour (exact load) is held with
    // a blackbody per-channel lag — blue goes first, red embers last — wherever that history is
    // incandescent-warm (r over g over b). max() never darkens the present, so the steady
    // crystal is untouched; zero C is a no-op and foreign (non-warm) history is rejected.
    let reach = spallReach(ro, rd, strikeBlow) * select(1.0, 0.0, strikeBlow.ph >= 0.98);
    if (reach > 0.0) {
        let pc = clamp(vec2<i32>(global_id.xy), vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
        let prev = clamp(textureLoad(dataTextureC, pc, 0).rgb, vec3<f32>(0.0), vec3<f32>(1.0));
        let warm = smoothstep(0.04, 0.2, prev.r - prev.g) * smoothstep(0.02, 0.15, prev.g - prev.b);
        disp = max(disp, prev * vec3<f32>(0.90, 0.78, 0.58) * warm * reach);
    }
    let out = vec4<f32>(disp, alpha);
    let depth = select(0.0, clamp(1.0 - dO / MAX_DIST, 0.0, 1.0), hit);
    let coord = vec2<i32>(global_id.xy);
    textureStore(writeTexture, coord, out);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, out);
}
