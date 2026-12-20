// ═══════════════════════════════════════════════════════════════════
//  Clockwork Nutcracker Orrery
//  Category: generative
//  Features: raymarched, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Ideas: meshed gear train (a crimson-enamel drive gear with brass spokes turns a
//         brass pinion, which drives a glowing starlight escapement wheel; every
//         ratio follows the tooth counts so the teeth really mesh); escapement
//         ticks (the starlight wheel advances in discrete ticks, and plasmaBuffer
//         bass transients kick an impulse through the train); orrery rings
//         (glass ornament planets — red, green, gold — orbit on tilted brass
//         rings, reflecting the warm workshop lamp); flywheel torque (holding the
//         pointer applies torque to the drive gear; the angular velocity is a
//         flywheel kept in A texel (0,0) and spins down by friction); starlight
//         chime (a click sends a pulse of starlight across the rings); brass dust
//         (tiny glints drift in the lamp beam, with a short trail kept in A).
//  A packing: texel (0,0) = (drive angle, angular velocity, previous bass, tick phase);
//             elsewhere rgb = brass-dust glint trail, a = coverage.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Gear Speed     base drive speed
//    p2 Tick Snap      how hard the escapement ticks and audio kicks land
//    p3 Brass Glow     warm specular and dust intensity
//    p4 Ornament Orbit planet orbit speed and ring tilt
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const ORR_PI: f32 = 3.14159265;
const ORR_BRASS = vec3<f32>(0.85, 0.62, 0.28);
const ORR_CRIMSON = vec3<f32>(0.62, 0.04, 0.06);
const ORR_STAR = vec3<f32>(0.75, 0.88, 1.0);
const ORR_LAMP = vec3<f32>(1.0, 0.78, 0.48);

// Per-invocation scene state, filled once in main.
struct OrrScene {
  a0: f32,
  a1: f32,
  a2: f32,
  orbit: f32,
  tilt: f32,
};

fn orrAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn orrHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x27d4eb2du;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  return f32(x >> 8u) / 16777216.0;
}

fn orrNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(orrHash(i), orrHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(orrHash(i + vec2<f32>(0.0, 1.0)), orrHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

// A spur gear facing the camera: radius r, n teeth, rotated by ang, half-thick h.
fn orrGear(p: vec3<f32>, c: vec2<f32>, r: f32, n: f32, ang: f32, h: f32, spokes: f32) -> f32 {
  let q = p.xy - c;
  let rr = length(q);
  let a = atan2(q.y, q.x) - ang;
  let tooth = clamp(cos(a * n) * 2.0, -1.0, 1.0) * 0.5 + 0.5;
  let toothH = 1.6 * r / n;
  var d = rr - (r + toothH * (tooth - 0.5));
  // Rim + spokes cut-out.
  let inner = r * 0.72;
  let hub = r * 0.18;
  let spokeA = abs(fract(a * spokes / (2.0 * ORR_PI)) - 0.5) * 2.0 * ORR_PI / spokes * rr;
  let window = max(max(rr - inner, hub - rr), r * 0.06 - spokeA);
  d = max(d, -window);
  d = max(d, -(rr - r * 0.05)); // axle hole
  return max(d, abs(p.z) - h);
}

fn orrRot(a: f32) -> mat2x2<f32> {
  let c = cos(a);
  let s = sin(a);
  return mat2x2<f32>(c, s, -s, c);
}

// Gear layout (shared with main for the chime pulse centre).
const G0 = vec2<f32>(-0.35, -0.15);
const R0: f32 = 0.48;
const R1: f32 = 0.22;
const R2: f32 = 0.26;

fn orrG1() -> vec2<f32> {
  return G0 + (R0 + R1 + 0.005) * vec2<f32>(cos(0.5), sin(0.5));
}

fn orrG2() -> vec2<f32> {
  return orrG1() + (R1 + R2 + 0.005) * vec2<f32>(cos(1.9), sin(1.9));
}

// Scene SDF: returns (distance, material id).
fn orrMap(p: vec3<f32>, s: OrrScene) -> vec2<f32> {
  var res = vec2<f32>(orrGear(p, G0, R0, 24.0, s.a0, 0.05, 5.0), 2.0);
  let g1 = orrGear(p - vec3<f32>(0.0, 0.0, 0.0), orrG1(), R1, 11.0, s.a1, 0.06, 4.0);
  if (g1 < res.x) { res = vec2<f32>(g1, 1.0); }
  let g2 = orrGear(p - vec3<f32>(0.0, 0.0, -0.01), orrG2(), R2, 13.0, s.a2, 0.035, 6.0);
  if (g2 < res.x) { res = vec2<f32>(g2, 3.0); }
  // Axles.
  let ax0 = max(length(p.xy - G0) - 0.03, abs(p.z) - 0.12);
  if (ax0 < res.x) { res = vec2<f32>(ax0, 1.0); }
  // Orrery: tilted rings centred above the drive gear with ornaments on them.
  let oc = vec3<f32>(0.25, 0.32, -0.25);
  var q = p - oc;
  let tq = orrRot(s.tilt) * q.yz;
  q = vec3<f32>(q.x, tq.x, tq.y);
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let rr = 0.3 + 0.17 * fk;
    let ring = length(vec2<f32>(length(q.xz) - rr, q.y)) - 0.008;
    if (ring < res.x) { res = vec2<f32>(ring, 1.0); }
    let oa = s.orbit * (1.4 - 0.35 * fk) + fk * 2.1;
    let op = vec3<f32>(cos(oa) * rr, 0.0, sin(oa) * rr);
    let orn = length(q - op) - (0.055 + 0.012 * fk);
    if (orn < res.x) { res = vec2<f32>(orn, 4.0 + fk); }
    // Ornament cap.
    let cap = length(q - op - vec3<f32>(0.0, 0.065 + 0.012 * fk, 0.0)) - 0.014;
    if (cap < res.x) { res = vec2<f32>(cap, 1.0); }
  }
  let sun = length(q) - 0.07;
  if (sun < res.x) { res = vec2<f32>(sun, 3.0); }
  return res;
}

fn orrNormal(p: vec3<f32>, s: OrrScene) -> vec3<f32> {
  let e = vec2<f32>(0.0015, 0.0);
  return normalize(vec3<f32>(
    orrMap(p + e.xyy, s).x - orrMap(p - e.xyy, s).x,
    orrMap(p + e.yxy, s).x - orrMap(p - e.yxy, s).x,
    orrMap(p + e.yyx, s).x - orrMap(p - e.yyx, s).x));
}

// Walnut workshop void: dark wood grain with a lamp pool.
fn orrWalnut(uv: vec2<f32>, t: f32) -> vec3<f32> {
  let grain = orrNoise(vec2<f32>(uv.x * 3.0, uv.y * 40.0 + orrNoise(uv * 4.0) * 6.0));
  let base = mix(vec3<f32>(0.035, 0.018, 0.01), vec3<f32>(0.09, 0.045, 0.022), grain);
  let pool = exp(-dot(uv - vec2<f32>(0.1, 0.25), uv - vec2<f32>(0.1, 0.25)) * 1.5);
  return base * (0.35 + 0.9 * pool);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let t = u.config.x;
  let speed = clamp(u.zoom_params.x, 0.0, 1.0);
  let snap = clamp(u.zoom_params.y, 0.0, 1.0);
  let glow = clamp(u.zoom_params.z, 0.0, 1.0);
  let orbitAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  // Generative: storage row 0 is shown at the bottom, so the pointer acts at 1 - y.
  let mouse = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let down = u.zoom_config.w > 0.5;

  // ── Flywheel state in texel (0,0) (exact load from C).
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let transient = max(bass - st.z, 0.0);
  var omega = st.y;
  let baseOmega = mix(0.05, 0.6, speed);
  omega = mix(omega, baseOmega, 0.02);                               // friction toward base
  omega += transient * mix(0.2, 1.4, snap);                          // audio impulse
  omega += select(0.0, (mouse.x - 0.5) * 0.12, down);                // pointer torque
  omega = clamp(omega, -4.0, 4.0);
  let angle = st.x + omega / 60.0;
  // Escapement: the starlight wheel advances in ticks paced by the train.
  let tickPhase = angle * 13.0 / (2.0 * ORR_PI) * 2.0;
  let tickFrac = fract(tickPhase);
  let tick = floor(tickPhase) + smoothstep(0.0, mix(0.5, 0.08, snap), tickFrac);
  let tickFlash = exp(-tickFrac * 12.0) * (0.3 + snap);

  var s: OrrScene;
  s.a0 = angle;
  s.a1 = -angle * 24.0 / 11.0 + 0.14;
  s.a2 = tick * 2.0 * ORR_PI / 13.0 / 2.0 + 0.12;
  s.orbit = t * mix(0.1, 0.8, orbitAmt) + angle * 0.3;
  s.tilt = 0.4 + 0.5 * orbitAmt + 0.05 * sin(t * 0.3);

  // ── Camera.
  let uv = (vec2<f32>(coord) + 0.5 - 0.5 * dimsF) / dimsF.y;
  let hover = (mouse - 0.5) * 0.25;
  let ro = vec3<f32>(hover.x * 1.5, hover.y * 1.5, 2.2);
  let ta = vec3<f32>(0.0, 0.0, 0.0);
  let fw = normalize(ta - ro);
  let rt = normalize(cross(fw, vec3<f32>(0.0, 1.0, 0.0)));
  let up = cross(rt, fw);
  let rd = normalize(fw * 1.7 + rt * uv.x + up * uv.y);

  var tm = 0.0;
  var mat = -1.0;
  for (var i = 0; i < 90; i++) {
    let h = orrMap(ro + rd * tm, s);
    if (h.x < 0.0008) {
      mat = h.y;
      break;
    }
    tm += h.x * 0.85;
    if (tm > 5.0) {
      break;
    }
  }

  // Starlight chime: click pulses radiate from the orrery sun.
  var chime = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, 4u); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 3.0) {
      continue;
    }
    chime += exp(-age * 1.2) * (1.0 + 0.5 * f32(k == 0u));
  }

  let lampDir = normalize(vec3<f32>(-0.6, 0.7, 0.8));
  var col = orrWalnut(uv, t);
  var coverage = 0.6;
  var depth = 0.1;
  if (mat > 0.0) {
    let p = ro + rd * tm;
    let nrm = orrNormal(p, s);
    let dif = max(dot(nrm, lampDir), 0.0);
    let hv = normalize(lampDir - rd);
    let fres = pow(1.0 - max(dot(nrm, -rd), 0.0), 4.0);
    let refl = reflect(rd, nrm);
    let env = mix(vec3<f32>(0.05, 0.025, 0.012), ORR_LAMP * 1.2, smoothstep(-0.2, 0.8, dot(refl, lampDir)));
    var alb = ORR_BRASS;
    var shin = 48.0;
    var emis = vec3<f32>(0.0);
    var metal = 0.85;
    // Chime pulse ring travelling outward from the sun across the rings.
    let sunD = length(p - vec3<f32>(0.25, 0.32, -0.25));
    let chimeAge = select(9.0, t - u.ripples[max(n, 1u) - 1u].z, n > 0u);
    let pulse = exp(-pow((sunD - chimeAge * 0.6) * 12.0, 2.0)) * chime;
    if (mat < 1.5) {
      alb = ORR_BRASS;
    } else if (mat < 2.5) {
      alb = ORR_CRIMSON;
      shin = 90.0;
      metal = 0.25;
    } else if (mat < 3.5) {
      alb = ORR_STAR * 0.5;
      emis = ORR_STAR * (0.6 + 2.0 * tickFlash + 0.5 * treble);
      metal = 0.4;
    } else {
      let k = mat - 4.0;
      alb = select(select(vec3<f32>(0.9, 0.65, 0.15), vec3<f32>(0.05, 0.5, 0.15), k > 0.5), vec3<f32>(0.75, 0.03, 0.05), k > 1.5);
      shin = 160.0;
      metal = 0.1;
      emis = alb * 0.15 * (1.0 + mids);
    }
    let spec = pow(max(dot(nrm, hv), 0.0), shin) * mix(1.0, 3.0, glow);
    let diffuse = alb * (0.08 + dif * 0.9) * (1.0 - metal * 0.6);
    let specCol = mix(vec3<f32>(1.0), alb, metal) * ORR_LAMP;
    col = diffuse + specCol * spec + env * mix(alb, vec3<f32>(1.0), fres) * (metal * 0.6 + fres) + emis
        + ORR_STAR * pulse * 2.5;
    // Soft fog with distance into the void.
    col = mix(col, orrWalnut(uv, t), smoothstep(2.0, 4.5, tm));
    coverage = 1.0;
    depth = clamp(1.0 - (tm - 1.2) / 2.5, 0.0, 1.0);
  }

  // ── Brass dust glints in the lamp beam (feedback trail in A).
  let cell = floor(uv * 60.0 + vec2<f32>(t * 0.3, -t * 0.6));
  let rnd = orrHash(cell);
  let tw = pow(0.5 + 0.5 * sin(t * (2.0 + 6.0 * rnd) + rnd * 40.0), 12.0);
  let beam = exp(-pow(dot(uv - vec2<f32>(-0.2, 0.2), normalize(vec2<f32>(0.7, 0.7))) * 2.5, 2.0));
  let fp = fract(uv * 60.0 + vec2<f32>(t * 0.3, -t * 0.6)) - 0.5;
  let dust = step(0.93, rnd) * tw * exp(-dot(fp, fp) * 60.0) * beam * mix(0.4, 2.5, glow) * (1.0 + 0.6 * bass);
  let prevA = textureLoad(dataTextureC, coord, 0);
  let trail = clamp(max(prevA.rgb * 0.82, ORR_LAMP * dust), vec3<f32>(0.0), vec3<f32>(4.0));

  var emissive = col * (0.9 + 0.35 * bass * snap) + trail + ORR_STAR * chime * 0.05;
  emissive = min(emissive, vec3<f32>(8.0));
  let outRgb = orrAces(emissive * 1.2);
  let alpha = clamp(max(coverage, dot(trail, vec3<f32>(0.33))), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  var stored = vec4<f32>(trail, alpha);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(angle % (2.0 * ORR_PI * 11.0 * 13.0), omega, bass, tickFrac);
  }
  textureStore(dataTextureA, coord, stored);
}
