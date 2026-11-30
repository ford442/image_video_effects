// ═══════════════════════════════════════════════════════════════════
//  Topological Phase Weave
//  Category: generative
//  Features: mouse-driven, audio-reactive, temporal, upgraded-rgba,
//            topological-defects, phase-transition, euler-characteristic
//  Complexity: High
//  Created: 2026-05-31
//  Updated: 2026-06-07
//  Upgraded: 2026-10-18, 2026-11-30
//  Ideas: true line-integral convolution along the director; +1/2 comet / -1/2 trefoil glyphs; order parameter drives thread coherence; anisotropic Frank elasticity (K1 != K3 bends each core: theta = s(phi + eps sin 2(1-s)phi), mids soften bend); splay/bend energy decomposition (n x grad-theta splits the elastic energy into gold splay and violet bend birefringence); Kibble-Zurek defect pairs (+-1/2 born together, separate, annihilate on the square-root law with an elastic flash ring); isotropic-nematic coexistence (small melt droplets nucleate, grow and shrink away round the edge of the film; each lenses the weave into extinction behind a thin meniscus, threads anchor tangentially to the interface; bass and a held field re-order them)
//  A packing: (ACES display RGBA; C read back as linear trail via the inverse curve)
//  Rescue (2026-11-30): pointer defect was vertically mirrored in the presented view; angle lerp
//  toward the pointer and the nearest-defect tint switch drew hard straight seams; mids multiplied
//  absolute time in the defect orbit (late-session frames re-randomised); trail fed ACES back as linear
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ---- ACES TONE MAPPING ----
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Exact inverse of acesToneMap on [0,1] (the trail history holds display colour).
fn acesInverse(y: vec3<f32>) -> vec3<f32> {
  let yc = clamp(y, vec3<f32>(0.0), vec3<f32>(1.0));
  let qa = yc * 2.43 - 2.51;
  let qb = yc * 0.59 - 0.03;
  let qc = yc * 0.14;
  let disc = sqrt(max(qb * qb - 4.0 * qa * qc, vec3<f32>(0.0)));
  return max((-qb - disc) / (2.0 * qa), vec3<f32>(0.0));
}

// Blend director angle a toward b with weight w in doubled-angle space (n == -n). Returned as an
// offset from a, so w = 0 gives a exactly and a jump of pi in a stays a jump of pi.
fn nematicBlend(a: f32, b: f32, w: f32) -> f32 {
    // early out (offset < 0.1 degree; also at w == 0 the numerator can be -0.0, which
    // SwiftShader's atan2 turns into pi)
    if (w < 0.003) { return a; }
    let d = 2.0 * (b - a);
    return a + 0.5 * atan2(w * sin(d), (1.0 - w) + w * cos(d));
}

// ═══ Hash / Noise ═══
fn hash21(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
    let p3 = fract(vec3<f32>(p.x, p.y, p.x) * vec3<f32>(0.1031, 0.1030, 0.0973));
    let p4 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

fn noise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i + vec2<f32>(0.0, 0.0)), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
        u.y
    );
}

// ═══ Transient defect pairs (IDEA 6) ═══
// A quench nucleates a +1/2 / -1/2 pair at one point; the two separate, then their elastic
// attraction closes them on the nematic square-root law d ~ sqrt(t_a - t) until they annihilate.
// With zero separation the two charges cancel exactly, so birth and death leave no jump.
const PAIR_PERIOD: f32 = 11.0;
struct DefectPair {
    plusPos: vec2<f32>,
    minusPos: vec2<f32>,
    center: vec2<f32>,
    sep: f32,
    flashAge: f32,   // seconds since annihilation; negative while the pair lives
};

fn defectPair(k: f32, time: f32, aspect: f32) -> DefectPair {
    let clock = time / PAIR_PERIOD + k * 0.5 + 0.18;
    let age = fract(clock);
    let cyc = floor(clock);
    let center = vec2<f32>((hash21(vec2<f32>(cyc, k + 1.3)) - 0.5) * aspect * 1.4,
                           (hash21(vec2<f32>(cyc + 19.2, k + 4.7)) - 0.5) * 1.3);
    let axis = 6.28318 * hash21(vec2<f32>(cyc + 5.1, k + 9.9));
    let sep = 0.65 * smoothstep(0.0, 0.22, age) * sqrt(clamp((0.8 - age) / 0.55, 0.0, 1.0));
    let half = vec2<f32>(cos(axis), sin(axis)) * sep * 0.5;
    return DefectPair(center + half, center - half, center, sep, (age - 0.8) * PAIR_PERIOD);
}

// Elastic energy released at annihilation, leaving as a thin ring.
fn annihilationFlash(p: vec2<f32>, pr: DefectPair) -> f32 {
    if (pr.flashAge < 0.0) { return 0.0; }
    let r = length(p - pr.center);
    let ring = (r - pr.flashAge * 0.45) / 0.03;
    let fade = exp(-pr.flashAge * 1.5) * (1.0 - smoothstep(1.7, 2.2, pr.flashAge));
    return (exp(-ring * ring) + 0.7 * exp(-r * r * 220.0) * exp(-pr.flashAge * 3.0)) * fade;
}

// ═══ Isotropic melt droplets (IDEA 7) ═══
// One droplet per cell of a warped, slowly drifting lattice, each on its own life cycle:
// it nucleates, grows, then shrinks away on the curvature-driven law R ~ sqrt(t_end - t).
const DROP_CELL: f32 = 0.7;
struct Droplet {
    sd: f32,          // signed distance to the interface (negative inside)
    rel: vec2<f32>,   // offset from the centre
    radius: f32,
    amount: f32,      // 0 while absent, so nothing is drawn around an empty point
};

fn meltDroplet(p: vec2<f32>, time: f32, aspect: f32, orderParam: f32, mp: vec2<f32>, held: f32) -> Droplet {
    let drift = vec2<f32>(time * 0.011, -time * 0.007);
    let q = p + drift + 0.12 * sin(p.yx * vec2<f32>(2.1, 1.7) + vec2<f32>(1.3, 4.2));
    let id = floor(q / DROP_CELL);
    let clock = time / (9.0 + 7.0 * hash21(id + 0.37)) + hash21(id + 11.1);
    let seed = id + floor(clock) * vec2<f32>(1.7, 2.3);
    let jit = vec2<f32>(hash21(seed + 3.1), hash21(seed + 5.9)) - 0.5;
    let age = fract(clock);
    let center = (id + 0.5 + jit * 0.14) * DROP_CELL;   // droplet + anchoring stay in the cell
    let onScreen = center - drift;
    var radius = mix(0.15, 0.23, hash21(seed + 8.3))
               * smoothstep(0.0, 0.28, age) * sqrt(clamp((0.97 - age) / 0.38, 0.0, 1.0));
    radius *= smoothstep(0.5, 0.8, length(onScreen / vec2<f32>(aspect, 1.0)));     // cores stay clear
    radius *= 1.0 - 0.7 * orderParam;                                             // bass re-orders
    radius *= 1.0 - held * (1.0 - smoothstep(0.3, 0.9, length(onScreen - mp)));   // so does a held field
    let rel = q - center;
    return Droplet(length(rel) - radius, rel, radius, smoothstep(0.015, 0.06, radius));
}

// ═══ Director Field (nematic angle) ═══
// Returns (angle, d angle/dx, d angle/dy). The gradient of atan2 is (-dy, dx)/r^2, so the
// LIC below gets a cheap local director (Taylor step) without re-running the 8 atan2s.
// IDEA 4: the plain charge * atan2 sum is the one-constant (K1 = K3) solution. With unequal
// splay/bend constants the first-order correction is theta = s * (phi + eps * sin(2(1-s)phi)):
// +1/2 comets close into a U, -1/2 trefoil arms curve. sin(2(1-s)phi) is continuous across the
// atan2 cut for s = +-1/2 (sin(phi), sin(3phi)), so no new seams.
fn frankTerm(charge: f32, ang: f32, eps: f32) -> vec2<f32> {
    let m = 2.0 * (1.0 - charge);
    // (theta contribution, d theta / d phi)
    return vec2<f32>(charge * (ang + eps * sin(m * ang)), charge * (1.0 + eps * m * cos(m * ang)));
}

// IDEA 6: summed Frank field of one pair, (angle, gradient). Same law as frankTerm for +1/2 and
// -1/2, written with one atan2 (the angle difference; the director is pi-periodic) and the
// multiple-angle identities for the anisotropy terms.
fn pairTerm(p: vec2<f32>, pr: DefectPair, eps: f32) -> vec3<f32> {
    if (pr.sep <= 0.0) { return vec3<f32>(0.0); }   // annihilated: the charges cancel
    let e = eps * smoothstep(0.0, 0.15, pr.sep);
    let a = p - pr.plusPos;
    let b = p - pr.minusPos;
    let ra = max(dot(a, a), 1e-4);
    let rb = max(dot(b, b), 1e-4);
    let na = a * inverseSqrt(ra);
    let nb = b * inverseSqrt(rb);
    let diff = atan2(b.x * a.y - b.y * a.x + 1e-12, dot(a, b));          // phi_a - phi_b
    let sin3b = nb.y * (3.0 - 4.0 * nb.y * nb.y);
    let cos3b = nb.x * (4.0 * nb.x * nb.x - 3.0);
    let grad = 0.5 * (1.0 + e * na.x) * vec2<f32>(-a.y, a.x) / ra
             - 0.5 * (1.0 + 3.0 * e * cos3b) * vec2<f32>(-b.y, b.x) / rb;
    return vec3<f32>(0.5 * (diff + e * (na.y - sin3b)), grad);
}

fn directorFieldG(p: vec2<f32>, time: f32, defectDensity: f32, mobility: f32, kick: f32, mousePos: vec2<f32>, mouseDown: f32, eps: f32) -> vec3<f32> {
    var angle = 0.0;
    var grad = vec2<f32>(0.0);
    let numDefects = 8;

    for (var i: i32 = 0; i < numDefects; i++) {
        let fi = f32(i);
        // Defect positions orbit and wander (audio nudges the phase, it never scales time)
        let phase = fi * 0.7853 + (time * mobility + kick) * (0.3 + fi * 0.1);
        let radius = 0.3 + 0.2 * sin(time * 0.1 * (fi + 1.0));
        let defectPos = vec2<f32>(
            cos(phase) * radius + sin(time * 0.07 * (fi + 2.0)) * 0.15,
            sin(phase) * radius + cos(time * 0.09 * (fi + 1.5)) * 0.15
        ) * defectDensity;

        // Topological charge: alternate +1/2 and -1/2 defects
        let charge = select(-0.5, 0.5, i % 2 == 0);

        let dp = p - defectPos;
        let defectAngle = atan2(dp.y, dp.x);
        let ft = frankTerm(charge, defectAngle, eps);
        angle += ft.x;
        grad += ft.y * vec2<f32>(-dp.y, dp.x) / max(dot(dp, dp), 1e-4);
    }

    // Mouse creates topological defect when down
    if (mouseDown > 0.5) {
        let mdp = p - mousePos;
        let mouseAngle = atan2(mdp.y, mdp.x);
        angle += 0.5 * mouseAngle;
        grad += 0.5 * vec2<f32>(-mdp.y, mdp.x) / max(dot(mdp, mdp), 1e-4);
    }

    // Add smooth background field from noise
    angle += noise(p * 2.0 + time * 0.05) * 0.5;

    return vec3<f32>(angle, grad);
}

// IDEA 1: line-integral convolution. Integrates a noise texture along the streamline of the
// director (5 steps each way, triangle kernel). Each step's direction is jittered by
// (1 - cohere) so a disordered field smears into isotropic speckle (IDEA 3).
fn licConvolve(p: vec2<f32>, theta0: f32, g: vec2<f32>, cohere: f32, licScale: f32, time: f32) -> f32 {
    let ns = licScale * 3.0;
    let h = 0.9 / ns;
    let drift = vec2<f32>(time * 0.1, time * 0.07);
    var acc = noise(p * ns + drift);
    var wsum = 1.0;
    for (var s: i32 = 0; s < 2; s++) {
        let sgn = select(-1.0, 1.0, s == 1);
        var q = p;
        for (var k: i32 = 0; k < 5; k++) {
            let dth = clamp(dot(g, q - p), -1.4, 1.4);
            let jit = (hash21(q * ns * 1.7 + vec2<f32>(f32(k) * 3.1 + sgn, sgn)) - 0.5) * 3.1416 * (1.0 - cohere);
            let th = theta0 + dth + jit;
            q += vec2<f32>(cos(th), sin(th)) * h * sgn;
            let w = 1.0 - f32(k + 1) / 6.0;
            acc += noise(q * ns + drift) * w;
            wsum += w;
        }
    }
    return acc / wsum;
}

// ═══ Defect proximity (singularity detector) ═══
struct DefectInfo {
    minDist: f32,
    charge: f32,
    totalCharge: f32,
    eulerChar: f32,
    rel: vec2<f32>,
    secondDist: f32,
};

fn defectProximity(p: vec2<f32>, time: f32, defectDensity: f32, mobility: f32, kick: f32, mousePos: vec2<f32>, mouseDown: f32, pairA: DefectPair, pairB: DefectPair) -> DefectInfo {
    var minDist = 100.0;
    var secondDist = 100.0;
    var charge = 0.0;
    var totalCharge = 0.0;
    var rel = vec2<f32>(0.0);
    let numDefects = 8;

    for (var i: i32 = 0; i < numDefects; i++) {
        let fi = f32(i);
        let phase = fi * 0.7853 + (time * mobility + kick) * (0.3 + fi * 0.1);
        let radius = 0.3 + 0.2 * sin(time * 0.1 * (fi + 1.0));
        let defectPos = vec2<f32>(
            cos(phase) * radius + sin(time * 0.07 * (fi + 2.0)) * 0.15,
            sin(phase) * radius + cos(time * 0.09 * (fi + 1.5)) * 0.15
        ) * defectDensity;

        let dist = length(p - defectPos);
        if (dist < minDist) {
            secondDist = minDist;
            minDist = dist;
            rel = p - defectPos;
            charge = select(-0.5, 0.5, i % 2 == 0);
        } else {
            secondDist = min(secondDist, dist);
        }
        totalCharge += select(-0.5, 0.5, i % 2 == 0);
    }

    // Mouse defect contributes +1/2 charge
    if (mouseDown > 0.5) {
        let mouseDist = length(p - mousePos);
        if (mouseDist < minDist) {
            secondDist = minDist;
            minDist = mouseDist;
            rel = p - mousePos;
            charge = 0.5;
        } else {
            secondDist = min(secondDist, mouseDist);
        }
        totalCharge += 0.5;
    }

    // IDEA 6: the transient pairs are cores too; they recede to "far" as the separation closes
    // (net charge zero, so the Euler count is unchanged).
    // four distances at once, then keep the two smallest
    let dA = 4.0 * (1.0 - smoothstep(0.0, 0.05, pairA.sep));
    let dB = 4.0 * (1.0 - smoothstep(0.0, 0.05, pairB.sep));
    let r0 = p - pairA.plusPos;
    let r1 = p - pairA.minusPos;
    let r2 = p - pairB.plusPos;
    let r3 = p - pairB.minusPos;
    let d4 = sqrt(vec4<f32>(dot(r0, r0), dot(r1, r1), dot(r2, r2), dot(r3, r3))) + vec4<f32>(dA, dA, dB, dB);
    let useA = min(d4.x, d4.y) <= min(d4.z, d4.w);
    let plusA = d4.x <= d4.y;
    let plusB = d4.z <= d4.w;
    let m = min(min(d4.x, d4.y), min(d4.z, d4.w));
    let m2 = min(max(min(d4.x, d4.y), min(d4.z, d4.w)),
                 select(select(d4.z, d4.w, plusB), select(d4.x, d4.y, plusA), useA));
    if (m < minDist) {
        secondDist = min(minDist, m2);
        minDist = m;
        rel = select(select(r3, r2, plusB), select(r1, r0, plusA), useA);
        charge = select(select(-0.5, 0.5, plusB), select(-0.5, 0.5, plusA), useA);
    } else {
        secondDist = min(secondDist, m);
    }

    // Euler characteristic: chi = 2 * totalCharge (for nematic defects)
    // Torus: chi = 0, Sphere: chi = 2
    let eulerChar = totalCharge * 2.0;

    return DefectInfo(minDist, charge, totalCharge, eulerChar, rel, secondDist);
}

// ═══ Iridescent color mapping (oil-slick) ═══
fn iridescent(angle: f32, proximity: f32, time: f32) -> vec3<f32> {
    let t = angle * 0.3183 + time * 0.05; // normalize angle to [0,1]-ish range
    let film = proximity * 6.0 + t;

    // Thin-film interference colors
    let r = 0.5 + 0.5 * cos(6.2832 * (film + 0.0));
    let g = 0.5 + 0.5 * cos(6.2832 * (film + 0.33));
    let b = 0.5 + 0.5 * cos(6.2832 * (film + 0.67));

    return vec3<f32>(r, g, b);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    let coord = vec2<i32>(i32(gid.x), i32(gid.y));
    let uv = vec2<f32>(gid.xy) / res;
    let time = u.config.x;

    // Audio input
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Parameters
    let defectDensity = mix(0.5, 2.0, u.zoom_params.x);     // Bass increases density
    let mobility = mix(0.2, 1.5, u.zoom_params.y);           // Mids control mobility
    let perturbation = mix(0.0, 1.0, u.zoom_params.z);       // Treble perturbation
    let colorSaturation = mix(0.3, 1.5, u.zoom_params.w);

    // Mouse: creates topological defect
    let mousePos = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    // Stateless: HEAD's extraBuffer[0] "prevBass" was the raw uploaded bass (smoothing was a no-op
    // and thread (0,0) raced the audio slot), so the effective value was always bass itself.
    let smoothBass = bass;

    // Phase transition order parameter: 0 = disordered, 1 = ordered
    let orderParam = smoothstep(0.2, 0.8, smoothBass);

    // Aspect ratio
    let aspect = res.x / res.y;
    let p = (uv - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;

    // Audio-modulated parameters
    let dynDensity = defectDensity * (1.0 + smoothBass * 0.5);
    let midsKick = mids * 0.6;   // bounded orbit nudge (mids * time re-randomised late frames)
    let dynPerturb = perturbation + treble * 0.3;

    // Mouse influence position in normalized space. Generative present is y-up: the shader row
    // under the cursor is 1 - mouse.y.
    let mp = (vec2<f32>(mousePos.x, 1.0 - mousePos.y) - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;

    // IDEA 6: two transient pairs, half a period apart
    let pairA = defectPair(0.0, time, aspect);
    let pairB = defectPair(1.0, time, aspect);

    // IDEA 7: isotropic-nematic coexistence. Inside a droplet the film is seen through a small
    // lens, so the weave arrives magnified (w = p everywhere outside the interface).
    let drop = meltDroplet(p, time, aspect, orderParam, mp, mouseDown);
    let rr = clamp(length(drop.rel) / max(drop.radius, 1e-3), 0.0, 1.0);
    let w = p - drop.rel * (0.45 * (1.0 - rr * rr) * drop.amount);

    // ═══ DIRECTOR FIELD COMPUTATION ═══
    // Elastic anisotropy: a constant splay-soft offset plus mids, so it reads at audio = 0.
    let frankEps = 0.22 + mids * 0.12;
    let dfg = directorFieldG(w, time, dynDensity, mobility, midsKick, mp, mouseDown, frankEps)
            + pairTerm(w, pairA, frankEps) + pairTerm(w, pairB, frankEps);
    let angle = dfg.x;

    // Add high-frequency treble perturbation
    let perturbAngle = angle + noise(w * 10.0 + time * 2.0) * dynPerturb * 0.5;

    // Mouse pins the local field (nematic blend: a plain angle lerp tore block seams)
    let mouseAttract = exp(-length(w - mp) * 4.0) * 0.8;
    let pinnedAngle = nematicBlend(perturbAngle, atan2(w.y - mp.y, w.x - mp.x), mouseAttract);

    // IDEA 7: the nematic anchors tangentially on each interface, so the threads wrap round it.
    let domain = noise(w * 1.3 + vec2<f32>(time * 0.03, -time * 0.02));
    let anchor = 0.85 * (1.0 - smoothstep(0.0, 0.07, abs(drop.sd))) * drop.amount;
    var finalAngle = pinnedAngle;
    // order left after blending the two directors: it vanishes where they are crossed and equally
    // weighted, which is where the anchoring forces a point defect on the droplet
    var blendOrder = 1.0;
    if (anchor >= 1e-4) {
        let tangent = atan2(drop.rel.x, -drop.rel.y);
        let td = 2.0 * (tangent - pinnedAngle);
        let q = vec2<f32>(1.0 - anchor + anchor * cos(td), anchor * sin(td));
        finalAngle = pinnedAngle + 0.5 * atan2(q.y, q.x);
        blendOrder = length(q);
    }

    // ═══ DEFECT VISUALIZATION ═══
    let defect = defectProximity(w, time, dynDensity, mobility, midsKick, mp, mouseDown, pairA, pairB);
    let defectDist = defect.minDist;
    let defectCharge = defect.charge;
    let totalCharge = defect.totalCharge;
    let eulerChar = defect.eulerChar;

    // ═══ FIELD VISUALIZATION ═══
    // Director vector
    let director = vec2<f32>(cos(finalAngle), sin(finalAngle));

    // IDEA 3: order parameter -> director coherence. Autonomous breathing domains keep it
    // visible at audio = 0; bass (orderParam), the mouse pin and distance from cores raise it.
    let breath = 0.5 + 0.5 * sin(time * 0.2 + domain * 5.0);
    let autoOrder = 0.15 + 0.7 * smoothstep(0.25, 0.75, breath);
    var cohere = mix(autoOrder, 1.0, orderParam);
    cohere = max(cohere, mouseAttract);
    cohere *= mix(0.55, 1.0, smoothstep(0.0, 0.3, defectDist));
    cohere = clamp(cohere, 0.0, 1.0);

    // IDEA 1: true LIC along the streamline (Taylor director from the analytic gradient)
    let licScale = 8.0 + dynPerturb * 4.0;
    let mrel = w - mp;
    let gPin = vec2<f32>(-mrel.y, mrel.x) / max(dot(mrel, mrel), 1e-4);
    // the anchored director circles the droplet, turning once per turn of the interface
    let gDrop = vec2<f32>(-drop.rel.y, drop.rel.x) / max(dot(drop.rel, drop.rel), 1e-4);
    let gEff = mix(mix(dfg.yz, gPin, mouseAttract), gDrop, anchor);
    let lic = licConvolve(w, finalAngle, gEff, cohere, licScale, time);
    let fieldVis = clamp(0.5 + (lic - 0.5) * mix(2.2, 3.4, cohere), 0.0, 1.0);

    // Singularity glow, faded out where two cores are equally near (the tint switches there)
    let owner = smoothstep(0.0, 0.12, defect.secondDist - defectDist);
    let singularityGlow = exp(-defectDist * 15.0) * 1.5 * owner;

    // Defect type coloring: +1/2 warm (comet), -1/2 cool (trefoil)
    let positiveCol = vec3<f32>(1.0, 0.6, 0.2); // warm amber
    let negativeCol = vec3<f32>(0.2, 0.5, 1.0); // cool blue
    let defectCol = mix(negativeCol, positiveCol, step(0.0, defectCharge)) * singularityGlow;

    // ═══ COLOR MAPPING ═══
    // Iridescent base from director angle
    let iridescentBase = iridescent(finalAngle, defectDist, time);

    // Brush-stroke pattern from field
    let brushHalf = mix(0.3, 0.16, cohere);   // crisp threads when ordered, soft speckle when not
    let brushIntensity = smoothstep(0.5 - brushHalf, 0.5 + brushHalf, fieldVis);

    // Phase transition color shift:
    // Disordered (low bass) = warm colors (high entropy)
    // Ordered (high bass) = cool crystal colors
    let disorderedCol = vec3<f32>(1.0, 0.35, 0.1);  // warm amber-red
    let orderedCol = vec3<f32>(0.2, 0.7, 1.0);      // cool cyan-crystal
    let phaseCol = mix(disorderedCol, orderedCol, orderParam);

    // Compose final color with phase transition influence
    var col = iridescentBase * brushIntensity * colorSaturation;
    col = mix(col, col * phaseCol * 2.0, orderParam * 0.6 + 0.2);

    // IDEA 5: splay / bend decomposition of the Frank energy. With n = (cos t, sin t),
    // div n = n_perp . grad(t) (splay) and |curl n| = n . grad(t) (bend). The comet head and the
    // gaps between trefoil arms are splay, comet tails and arm flanks bend. Energy saturates
    // ~0.1 from a core; the tint is a birefringence colour shift, scaled multiplicatively so the
    // dark background stays dark.
    let gradT = gEff;
    let splayE = dot(vec2<f32>(-director.y, director.x), gradT);
    let bendE = dot(director, gradT);
    let elastic = dot(gradT, gradT);
    let strain = elastic / (elastic + 25.0);
    let splayFrac = splayE * splayE / (splayE * splayE + bendE * bendE + 1e-5);
    let splayCol = vec3<f32>(1.25, 0.95, 0.35);   // gold
    let bendCol = vec3<f32>(0.75, 0.45, 1.35);    // violet
    col *= mix(vec3<f32>(1.0), mix(bendCol, splayCol, splayFrac), strain * 0.7);

    // Add defect singularity highlights
    col += defectCol;

    // Nematic order parameter visualization: darker near defect cores
    let localOrder = smoothstep(0.0, 0.15, defectDist);
    col *= localOrder * 0.8 + 0.2;

    // IDEA 2: defect glyphs. Radial alignment cos^2(theta - phi) about the nearest core is one
    // wedge for a +1/2 (comet tail; theta-phi = c - phi/2) and three lobes for a -1/2 (trefoil;
    // theta-phi = c - 3phi/2). Warm comet, cool trefoil, drawn after the core darkening.
    let isPos = defectCharge > 0.0;
    let dphi = atan2(defect.rel.y, defect.rel.x);
    let radial = cos(angle - dphi);
    let radial2 = radial * radial;
    let glyphShape = select(pow(radial2, 5.0) * exp(-defectDist * 8.0) * (1.0 - smoothstep(0.2, 0.35, defectDist)),
                            pow(radial2, 6.0) * exp(-defectDist * 5.0) * (1.0 - smoothstep(0.3, 0.5, defectDist)),
                            isPos);
    let glyph = glyphShape * smoothstep(0.0, 0.04, defectDist) * owner;
    col += select(negativeCol, positiveCol, isPos) * glyph * (0.4 + 0.6 * colorSaturation) * (0.7 + 0.6 * fieldVis);

    // Background: very dark with subtle field texture
    let bgField = fieldVis * 0.08;
    col = max(col, vec3<f32>(bgField));

    // Audio pulse on defect regions
    col += defectCol * smoothBass * 0.4;

    // Euler characteristic visible as color change
    // Torus (chi=0): neutral, Sphere-like (chi>0): golden tint
    let eulerTint = vec3<f32>(1.0, 0.8, 0.3) * eulerChar * 0.25;
    col += eulerTint * brushIntensity;

    // IDEA 7: anchoring defects get a soft dark core (low order). The melt is optically
    // isotropic: between the polarisers the lensed weave fades into extinction toward the centre,
    // behind a hair-thin meniscus.
    col *= mix(0.3, 1.0, smoothstep(0.0, 0.45, blendOrder));
    let aa = 2.0 / res.y;
    let inside = (1.0 - smoothstep(-aa, aa, drop.sd)) * drop.amount;
    col *= mix(1.0, mix(0.03, 0.7, smoothstep(0.2, 1.0, rr * rr)), inside);
    let edge = drop.sd / (0.004 + 0.5 * aa);
    col += mix(vec3<f32>(0.6, 0.85, 1.0), phaseCol, 0.4) * exp(-edge * edge) * 0.2 * drop.amount;

    // IDEA 6: annihilation flash ring
    col += vec3<f32>(1.0, 0.9, 0.68) * 1.5 * (annihilationFlash(p, pairA) + annihilationFlash(p, pairB));

    // Temporal feedback for trail persistence (history decoded back to linear)
    let prev = acesInverse(textureLoad(dataTextureC, coord, 0).rgb) / 1.1;
    col = mix(col, max(col, prev * 0.88), 0.3);

    // Vignette
    let vignette = 1.0 - length(uv - 0.5) * 0.5;
    col *= vignette;

    // Chromatic aberration
    let caStr = 0.003 * (1.0 + bass);
    col = max(vec3<f32>(col.r + caStr, col.g, col.b - caStr * 0.5), vec3<f32>(0.0));

    // ACES tone mapping
    col = acesToneMap(col * 1.1);

    // Semantic alpha
    let alpha = clamp(length(col) * 1.2, 0.2, 0.95);

    textureStore(dataTextureA, coord, vec4<f32>(col, alpha));
    textureStore(writeTexture, coord, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(1.0 - localOrder, 0.0, 0.0, 0.0));
}
