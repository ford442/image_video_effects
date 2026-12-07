// ═══════════════════════════════════════════════════════════════════
//  Symbiotic Cyber-Mycelium
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-13, 2026-10-25, 2026-11-29, 2026-12-07
//  Ideas: axis-aligned data packets along nearest cylinder; infection quarantine rim; refractory node firing (tactic 3: promoted cell id + material); in-scatter fibre halo (tactic 2: bioluminescent medium); anastomosis scar; hyphal septa; cytoplasmic afterglow (C read: packet excitation held on the fibre, reprojected through the real-dt camera move with a depth gate, decays in real time; only the fading tail glows); clamp connections (amber hook beside each septum on a hashed side)
//  A packing: writeTexture = ACES display RGBA (+ afterglow). A = state, not colour: r = frame clock (time mod 8 s),
//              g = hit distance t, b = 0, a = -57 - 0.98*e (held packet excitation e 0..1; C.a in (-58,-57] = ours)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: .x = Data Speed, .y = Network Density, .z = Growth Twist, .w = Infection Bloom

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn rot(a: f32) -> mat2x2<f32> {
    let c = cos(a);
    let s = sin(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
    var q = vec3<f32>(dot(p, vec3<f32>(127.1, 311.7, 74.7)),
                      dot(p, vec3<f32>(269.5, 183.3, 246.1)),
                      dot(p, vec3<f32>(113.5, 271.9, 124.6)));
    return fract(sin(q) * 43758.5453123);
}

fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.00, 0.33, 0.67);
    return a + b * cos(TAU * (c * t + d));
}

fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let uu = f * f * (vec3<f32>(3.0) - vec3<f32>(2.0) * f);
    return mix(mix(mix(dot(hash3(i + vec3<f32>(0.0, 0.0, 0.0)), f - vec3<f32>(0.0, 0.0, 0.0)),
                       dot(hash3(i + vec3<f32>(1.0, 0.0, 0.0)), f - vec3<f32>(1.0, 0.0, 0.0)), uu.x),
                   mix(dot(hash3(i + vec3<f32>(0.0, 1.0, 0.0)), f - vec3<f32>(0.0, 1.0, 0.0)),
                       dot(hash3(i + vec3<f32>(1.0, 1.0, 0.0)), f - vec3<f32>(1.0, 1.0, 0.0)), uu.x), uu.y),
               mix(mix(dot(hash3(i + vec3<f32>(0.0, 0.0, 1.0)), f - vec3<f32>(0.0, 0.0, 1.0)),
                       dot(hash3(i + vec3<f32>(1.0, 0.0, 1.0)), f - vec3<f32>(1.0, 0.0, 1.0)), uu.x),
                   mix(dot(hash3(i + vec3<f32>(0.0, 1.0, 1.0)), f - vec3<f32>(0.0, 1.0, 1.0)),
                       dot(hash3(i + vec3<f32>(1.0, 1.0, 1.0)), f - vec3<f32>(1.0, 1.0, 1.0)), uu.x), uu.y), uu.z);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / max(k, 0.001), 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn opRep(p: vec3<f32>, c: vec3<f32>) -> vec3<f32> {
    return p - c * round(p / c);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// returns (sdf, mat, alongAxis, infectionFalloff)
fn map(p: vec3<f32>) -> vec4<f32> {
    var pos = p;

    let audioBass = plasmaBuffer[0].x;
    let densityMod = 1.0 + audioBass * 0.5;

    let aspect = u.config.z / max(u.config.w, 1.0);
    let mousePos = vec2<f32>((u.zoom_config.y * 2.0 - 1.0) * aspect, -(u.zoom_config.z * 2.0 - 1.0));
    let infectionCenter = vec3<f32>(mousePos.x * 3.0, mousePos.y * 3.0, p.z);

    let distToMouse = length(p.xy - infectionCenter.xy);
    let infectionStr = u.zoom_params.w * max(0.0, 1.0 - distToMouse / 2.0);
    let falloff = clamp(1.0 - distToMouse / 2.0, 0.0, 1.0);

    let twistFactor = u.zoom_params.z;
    let twr = rot(pos.z * twistFactor * 0.1);
    let pxy = twr * pos.xy;
    pos = vec3<f32>(pxy.x, pxy.y, pos.z);

    let cellSpace = 4.0 / max(u.zoom_params.y * densityMod, 0.001);
    let q = opRep(pos, vec3<f32>(cellSpace));

    let cylRadius = 0.05 + noise(pos * 5.0) * 0.02 + infectionStr * 0.05;

    let dCylX = length(q.yz) - cylRadius;
    let dCylY = length(q.xz) - cylRadius;
    let dCylZ = length(q.xy) - cylRadius;

    var dCyl = smin(dCylX, dCylY, 0.2);
    dCyl = smin(dCyl, dCylZ, 0.2);

    let dSphere = length(q) - (0.15 + infectionStr * 0.1);
    let d = smin(dCyl, dSphere, 0.3);
    let finalD = d + noise(pos * 2.0) * 0.05;

    let mat = select(1.0, 2.0, dSphere < dCyl + 0.1);

    let alongZ = select(q.z, q.y, dCylY < dCylZ);
    let alongAxis = select(alongZ, q.x, (dCylX < dCylY) && (dCylX < dCylZ));

    return vec4<f32>(finalD, mat, alongAxis, falloff);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(1.0, -1.0) * 0.5773 * 0.0005;
    return normalize(e.xyy * map(p + e.xyy).x +
                     e.yyx * map(p + e.yyx).x +
                     e.yxy * map(p + e.yxy).x +
                     e.xxx * map(p + e.xxx).x);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dimensions = vec2<i32>(textureDimensions(writeTexture));
    let coord = vec2<i32>(global_id.xy);

    if (coord.x >= dimensions.x || coord.y >= dimensions.y) {
        return;
    }

    let resolution = vec2<f32>(f32(dimensions.x), f32(dimensions.y));
    // HEAD fix: flip y so the y-up scene, light and mouse mapping agree
    let uv0 = (vec2<f32>(coord) - 0.5 * resolution) / resolution.y;
    let uv = vec2<f32>(uv0.x, -uv0.y);

    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let time = u.config.x;
    let dataSpeed = u.zoom_params.x * (1.0 + treble * 0.6);

    // HEAD fix: the old origin sat exactly on the z-axis cylinder (q.xy = 0), so every ray
    // started inside the SDF and the frame was one pale wash. Park the eye inside a lattice cell.
    let cellSpaceEye = 4.0 / max(u.zoom_params.y, 0.001);
    let ro = vec3<f32>(cellSpaceEye * 0.27, cellSpaceEye * 0.21, time * 2.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    var t = 0.0;
    var hitMap = vec4<f32>(-1.0);
    var d = 0.0;
    // Idea 2: in-scatter fibre halo — the SDF distance each march step already computes
    // is integrated into a glow: bioluminescent fibres light the spore haze around them.
    var halo = 0.0;

    for (var i = 0; i < 100; i++) {
        let p = ro + rd * t;
        hitMap = map(p);
        d = hitMap.x;
        halo += 0.014 * exp(-max(d, 0.0) * 7.0) / (1.0 + t * 0.15);
        if (d < 0.001 || t > 20.0) { break; }
        t += d * 0.7;
    }

    var col = vec3<f32>(0.0, 0.02, 0.05);
    var packet = 0.0;
    var rim = 0.0;
    var afterglow = vec3<f32>(0.0);
    var eHeld = 0.0;
    // Frame clock from any texel of last frame's A: real dt, no 60 fps assumption.
    let clockC = textureLoad(dataTextureC, coord, 0);
    let dtC = fract((time - clockC.r) / 8.0) * 8.0;
    let hit = t < 20.0;

    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p);
        hitMap = map(p);

        let lig = normalize(vec3<f32>(0.5, 0.8, -0.2));
        let dif = clamp(dot(n, lig), 0.0, 1.0);
        let amb = 0.5 + 0.5 * dot(n, vec3<f32>(0.0, 1.0, 0.0));

        let sssDist = 0.1;
        let sssVal = map(p + n * sssDist).x;
        let sss = smoothstep(0.0, sssDist, sssVal);

        var baseCol = vec3<f32>(0.05, 0.15, 0.2);
        if (hitMap.y > 1.5) {
            baseCol = vec3<f32>(0.2, 0.1, 0.3);
        }

        col = baseCol * (dif * 0.5 + amb * 0.5) + vec3<f32>(0.0, 0.5, 0.2) * (1.0 - sss) * 2.0;

        // Idea 1 — packets travel along the nearest cylinder axis in q
        let pulsePhase = fract(hitMap.z * 4.0 - time * dataSpeed);
        packet = smoothstep(0.78, 1.0, pulsePhase) * smoothstep(1.0, 0.82, pulsePhase + 0.08);

        let aspect = u.config.z / max(u.config.w, 1.0);
        let mousePos = vec2<f32>((u.zoom_config.y * 2.0 - 1.0) * aspect, -(u.zoom_config.z * 2.0 - 1.0));
        let distToMouseHit = length(p.xy - mousePos * 3.0);
        let hitInfectionStr = u.zoom_params.w * max(0.0, 1.0 - distToMouseHit / 2.0);

        // Idea 2 — quarantine rim at the infection falloff edge (not a disk fill)
        let falloff = hitMap.w;
        rim = smoothstep(0.0, 0.12, falloff) * smoothstep(0.42, 0.18, falloff) * u.zoom_params.w;

        let glowColor = palette(hitMap.z * 0.1 - time * 0.1 + hitInfectionStr * 0.5);
        let emissionStr = (packet * 5.0 + hitInfectionStr * 1.2) * select(1.0, 2.0, hitMap.y > 1.5);
        col += glowColor * emissionStr;

        // ── Idea 7: cytoplasmic afterglow (THE READ) ────────────────
        // Hyphae stream their cytoplasm: the stretch of fibre a packet has just passed keeps glowing
        // for a moment. The hit point is reprojected into LAST frame's camera (it moved +z at 2 u/s, by
        // the real dt), last frame's held excitation is read there, and a depth gate (last frame's hit
        // distance must match) rejects disocclusions. Only the deficit (held - now) is drawn: a fading
        // tail behind each packet. A zero, foreign (tag) or stale C reads as nothing.
        let roPrev = ro - vec3<f32>(0.0, 0.0, 2.0 * dtC);
        let toP = p - roPrev;
        let tPrev = length(toP);
        let uvPrev = toP.xy / max(toP.z, 1e-3);
        let cPrev = vec2<i32>(floor(vec2<f32>(uvPrev.x, -uvPrev.y) * resolution.y + 0.5 * resolution));
        let inView = toP.z > 1e-3 && all(cPrev >= vec2<i32>(0)) && all(cPrev < dimensions);
        let prevA = textureLoad(dataTextureC, clamp(cPrev, vec2<i32>(0), dimensions - vec2<i32>(1)), 0);
        let oursA = inView && prevA.a <= -57.0 && prevA.a > -58.0 && dtC > 0.0 && dtC <= 0.5
                    && abs(prevA.g - tPrev) < 0.04 * tPrev + 0.05;
        let ePrev = select(0.0, clamp((-57.0 - prevA.a) / 0.98, 0.0, 1.0), oursA);
        eHeld = max(packet, ePrev * exp(-dtC / 0.30));
        afterglow = glowColor * (eHeld - packet) * select(1.0, 1.4, hitMap.y > 1.5) * exp(-0.05 * t);
        col += vec3<f32>(0.2, 1.0, 0.55) * rim * (2.2 + mids);

        // ── Idea 1: refractory node firing — the packet-carrying nodes flash when their
        // cell is excited, then dip below resting glow before recharging (action-potential
        // shape). Cell id is the twisted-lattice round() the SDF already used.
        let twr = rot(p.z * u.zoom_params.z * 0.1);
        let pxy = twr * p.xy;
        let cellSz = 4.0 / max(u.zoom_params.y * (1.0 + bass * 0.5), 0.001);
        let cellId = round(vec3<f32>(pxy.x, pxy.y, p.z) / cellSz);
        let nodeHash = hash3(cellId).x;
        let cyc = fract(time * dataSpeed * 0.2 + nodeHash);
        let fire = exp(-cyc * 7.0) - 0.15 * smoothstep(0.15, 0.4, cyc) * (1.0 - smoothstep(0.4, 0.8, cyc));
        let isNode = select(0.0, 1.0, hitMap.y > 1.5);
        col += vec3<f32>(0.55, 1.0, 0.8) * max(fire, -0.15) * 2.5 * isNode;

        // ── Idea 1: anastomosis scar ────────────────────────────────
        // A warm joint where two hyphal axes are the same distance and
        // both are near the fibre. Network Density brightens the joint.
        let qPos = vec3<f32>(pxy.x, pxy.y, p.z);
        let q = qPos - vec3<f32>(cellSz) * round(qPos / max(cellSz, 0.001));
        let ax = length(q.yz);
        let ay = length(q.xz);
        let az = length(q.xy);
        let scar = max(max(
            exp(-abs(ax - ay) * 26.0) * exp(-min(ax, ay) * 5.0),
            exp(-abs(ax - az) * 26.0) * exp(-min(ax, az) * 5.0)),
            exp(-abs(ay - az) * 26.0) * exp(-min(ay, az) * 5.0));
        col += vec3<f32>(0.95, 0.78, 0.35) * scar * (0.35 + 0.65 * clamp(u.zoom_params.y / 3.0, 0.0, 1.0));

        // ── Idea 2: hyphal septa ────────────────────────────────────
        // Cross-walls along the axis the packets already travel. Nodes
        // are junctions, not barred tubes.
        let septum = exp(-abs(fract(hitMap.z * 2.5) - 0.5) * 40.0) * (1.0 - isNode);
        col = col * (1.0 - septum * 0.5) + vec3<f32>(0.55, 0.95, 0.7) * septum * 0.25;

        // ── Idea 8: clamp connections ───────────────────────────────
        // Basidiomycete hyphae carry a small hooked bypass beside every septum. Around each septum, on
        // one hashed side of the fibre (angle about the fibre axis), a short amber hook bulges just
        // past the wall. The fibre axis is the nearest of the three lattice axes the scar already measured.
        let radial = select(select(q.xy, q.xz, ay < az), q.yz, ax < min(ay, az));
        let sepIdx = floor(hitMap.z * 2.5);
        let clampAng = hash3(cellId * 1.7 + vec3<f32>(sepIdx, sepIdx * 0.37, 3.1)).y * TAU;
        let side = dot(normalize(radial + vec2<f32>(1e-5, 0.0)), vec2<f32>(cos(clampAng), sin(clampAng)));
        let sAx = fract(hitMap.z * 2.5) - 0.5;
        let hookAlong = exp(-pow((sAx - 0.05) / 0.045, 2.0));
        let clampHook = smoothstep(0.75, 0.95, side) * hookAlong * (1.0 - isNode);
        col += vec3<f32>(1.0, 0.6, 0.2) * clampHook * 0.55;

        col = mix(col, vec3<f32>(0.0, 0.02, 0.05), 1.0 - exp(-0.05 * t));
    }

    // Idea 2 (cont.): halo colour drifts along the existing palette; fades with fog so deep rays stay dark
    col += mix(vec3<f32>(0.0, 0.55, 0.3), palette(time * 0.05 + halo * 0.4), 0.35) * halo * (0.6 + mids * 0.5);

    let display = min(acesToneMap(max(col, vec3<f32>(0.0))) + afterglow * 0.7, vec3<f32>(1.0));
    let alpha = clamp(select(0.08, 0.4, hit) + packet * 0.35 + rim * 0.4 + halo * 0.15, 0.04, 1.0);
    let depth = select(0.0, clamp(1.0 - t / 20.0, 0.0, 1.0), hit);
    let outColor = vec4<f32>(display, alpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(time - 8.0 * floor(time / 8.0), select(20.0, t, hit), 0.0,
                                                -57.0 - 0.98 * clamp(eHeld, 0.0, 1.0)));
}
