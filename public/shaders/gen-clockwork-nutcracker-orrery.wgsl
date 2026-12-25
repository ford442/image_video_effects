// ═══════════════════════════════════════════════════════════════════
//  Clockwork Nutcracker Orrery
//  Category: generative
//  Features: raymarched, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-24
//  Ideas (2026-12-24): ruby bearings (the hubs light as faceted jewels: the
//         view ray refracts in, bounces off the facets and glints on its way
//         out, over ruby's red fluorescence; mids, wind, chime); engraved
//         vernier rings on the drive gear's rim that gild where the turning
//         and the fixed scale coincide (treble, wind); a mainspring coiled
//         by the held pointer that unwinds into the flywheel on release; a
//         chime cascade (a click's chime runs round the drive gear's teeth,
//         over the mesh to the pinion, then to the escapement wheel)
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
//  A packing: texel (0,0) = (drive angle, angular velocity, previous bass,
//             signed mainspring wind -1..1);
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

// Ruby bearing at a hub: q = offset from the pivot in units of the jewel's
// radius, rd = view ray, spin = the jewel's turn with its gear. Returns the
// light it sends back. The dome refracts the ray in (n = 1.77), it bounces
// off one of eight pavilion facets, and glints where it leaves for the lamp.
fn orrRuby(q: vec2<f32>, rd: vec3<f32>, spin: f32, lamp: vec3<f32>) -> vec3<f32> {
  let r2 = min(dot(q, q), 1.0);
  let dome = normalize(vec3<f32>(q * 0.75, sqrt(max(1.0 - 0.5625 * r2, 0.05))));
  let into = refract(rd, dome, 1.0 / 1.77);
  // Where the refracted ray meets the pavilion, and which facet it finds.
  let hit = q + into.xy / max(-into.z, 0.2) * (0.9 - 0.5 * r2);
  let pav = orrRot(-spin) * hit;
  let sector = ORR_PI / 4.0;
  let fa = (floor(atan2(pav.y, pav.x) / sector) + 0.5) * sector;
  let girdle = step(0.62, length(pav));
  let tiltA = mix(0.62, 0.95, girdle);
  let fdir = orrRot(spin) * vec2<f32>(cos(fa + girdle * sector * 0.5), sin(fa + girdle * sector * 0.5));
  let facet = normalize(vec3<f32>(-fdir * sin(tiltA), cos(tiltA)));
  let back = reflect(into, facet);
  let out = normalize(back + dome * 0.35);
  let glint = pow(max(dot(out, lamp), 0.0), 14.0);
  let table = pow(max(dot(reflect(rd, dome), lamp), 0.0), 90.0);
  // Ruby glows deep red (694 nm) under the lamp whatever the facets do.
  let deep = vec3<f32>(0.5, 0.012, 0.035) * (0.35 + 0.65 * (1.0 - r2));
  let edge = abs(fract(atan2(pav.y, pav.x) / sector) - 0.5);
  let seam = smoothstep(0.42, 0.5, edge) * 0.25;
  return deep + vec3<f32>(1.0, 0.1, 0.12) * (glint * 2.2 + seam) + ORR_LAMP * table * 1.6;
}

// Engraved scale line at angle a for n divisions; every m-th line is long.
// rr = position across the band 0..1, px = pixel size in the same units as arc.
fn orrTick(a: f32, n: f32, m: f32, rr: f32, arc: f32, px: f32) -> f32 {
  let x = a * n / (2.0 * ORR_PI);
  let i = floor(x + 0.5);
  let d = abs(x - i) * arc * 2.0 * ORR_PI / n;
  let long = step(abs(fract(i / m + 0.5 / m) * m - 0.5), 0.25);
  let reach = mix(0.55, 1.0, long);
  return (1.0 - smoothstep(0.0011, 0.0011 + px, d)) * step(0.0, rr) * step(rr, reach);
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
  // ── Idea 3: mainspring. Holding coils it (toward the side the pointer is
  // on); let go, it unwinds and pays its energy into the flywheel.
  var wind = clamp(st.w, -1.0, 1.0);
  if (down) {
    wind = mix(wind, clamp((mouse.x - 0.5) * 6.0, -1.0, 1.0), 0.018);
  } else {
    let paid = wind * 0.045;
    wind = select(wind - paid, 0.0, abs(wind) < 0.004);
    omega += paid * 2.6;
  }
  let windAmt = abs(wind);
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
    // ── Idea 4: chime cascade. The newest chimes run down the train: round
    // the drive gear's teeth from the far side to the mesh, over to the
    // pinion, on to the escapement wheel.
    let rel0 = p.xy - G0;
    let rel1 = p.xy - orrG1();
    let rel2 = p.xy - orrG2();
    let onGear = mat < 3.5 && abs(p.z) < 0.13;
    var ringing = vec3<f32>(0.0);
    var hubRing = vec3<f32>(0.0);
    if (onGear && n > 0u) {
      for (var k = 0u; k < min(n, 3u); k++) {
        let age = t - u.ripples[n - 1u - k].z;
        if (u.ripples[n - 1u - k].z <= 0.0 || age < 0.0 || age > 3.0) {
          continue;
        }
        let fade = exp(-age * 0.45) * (1.0 - smoothstep(2.5, 3.0, age));
        hubRing += vec3<f32>(exp(-age * 5.0), exp(-abs(age - 1.35) * 5.0), exp(-abs(age - 1.95) * 5.0)) * 0.9;
        // Angle left to run to the mesh (gears 0 and 1), or run from it (2).
        if (mat > 1.5 && mat < 2.5) {
          let left = acos(clamp(dot(normalize(rel0 + vec2<f32>(1e-5, 0.0)), vec2<f32>(cos(0.5), sin(0.5))), -1.0, 1.0));
          let x = (left - (ORR_PI - age * 3.1)) / 0.2;
          ringing.x += exp(-x * x) * smoothstep(0.7, 0.98, length(rel0) / R0) * fade;
        } else if (mat < 1.5 && length(rel1) < R1 * 1.2) {
          let went = acos(clamp(dot(normalize(rel1 + vec2<f32>(1e-5, 0.0)), -vec2<f32>(cos(0.5), sin(0.5))), -1.0, 1.0));
          let x = (went - (age - 1.0) * 4.6) / 0.35;
          ringing.y += exp(-x * x) * smoothstep(0.68, 0.98, length(rel1) / R1) * fade;
        } else if (mat > 2.5 && length(rel2) < R2 * 1.2) {
          let went = acos(clamp(dot(normalize(rel2 + vec2<f32>(1e-5, 0.0)), -vec2<f32>(cos(1.9), sin(1.9))), -1.0, 1.0));
          let x = (went - (age - 1.65) * 4.6) / 0.35;
          ringing.z += exp(-x * x) * smoothstep(0.68, 0.98, length(rel2) / R2) * fade;
        }
      }
      emis += mix(ORR_STAR, ORR_LAMP, 0.35) * ringing.x * 2.6 + ORR_STAR * (ringing.y * 2.2 + ringing.z * 2.6);
    }

    // ── Idea 2: engraved vernier rings on the drive gear's rim: 72 lines
    // turn with it past 73 fixed ones, and gild where the two coincide.
    let engrave = clamp(1.2 * treble + 0.9 * windAmt, 0.0, 1.0);
    var gild = vec3<f32>(0.0);
    if (engrave > 0.0 && mat > 1.5 && mat < 2.5 && nrm.z > 0.7) {
      let rr = length(rel0);
      let ang = atan2(rel0.y, rel0.x);
      let px = tm / (1.7 * dimsF.y);
      let outer = orrTick(ang - s.a0, 72.0, 6.0, (rr - 0.411) / 0.034, rr, px);
      let innerT = orrTick(ang, 73.0, 1000.0, (0.405 - rr) / 0.022, rr, px);
      let grooves = 1.0 - smoothstep(0.0009, 0.0009 + px, min(abs(rr - 0.408), min(abs(rr - 0.449), abs(rr - 0.378))));
      // Phase between the scales: 0 where a turning line meets a fixed one.
      let slip = ((ang - s.a0) * 72.0 - ang * 73.0) / (2.0 * ORR_PI);
      let meet = pow(0.5 + 0.5 * cos(2.0 * ORR_PI * slip), 24.0);
      let cut = clamp(outer + innerT + 0.7 * grooves, 0.0, 1.0) * engrave;
      let sweep = pow(0.5 + 0.5 * cos(ang - t * 0.7), 6.0);
      alb = mix(alb, ORR_BRASS * 0.75, cut * 0.85);
      metal = mix(metal, 0.8, cut);
      gild = ORR_LAMP * cut * (0.22 + 0.5 * sweep + 2.4 * meet) * mix(0.6, 1.5, glow);
    }

    let spec = pow(max(dot(nrm, hv), 0.0), shin) * mix(1.0, 3.0, glow);
    let diffuse = alb * (0.08 + dif * 0.9) * (1.0 - metal * 0.6);
    let specCol = mix(vec3<f32>(1.0), alb, metal) * ORR_LAMP;
    col = diffuse + specCol * spec + env * mix(alb, vec3<f32>(1.0), fres) * (metal * 0.6 + fres) + emis
        + ORR_STAR * pulse * 2.5;
    if (engrave > 0.0) {
      col += gild;
    }
    // ── Idea 1: ruby bearings at the three pivots.
    if (onGear) {
      let jewel = clamp(vec3<f32>(1.1 * mids + windAmt) + hubRing, vec3<f32>(0.0), vec3<f32>(1.0));
      let q0 = rel0 / 0.052;
      let q1 = rel1 / 0.032;
      let q2 = rel2 / 0.036;
      var q = q0;
      var lit = jewel.x;
      var spin = s.a0;
      if (dot(q1, q1) < 1.7) {
        q = q1;
        lit = jewel.y;
        spin = s.a1;
      } else if (dot(q2, q2) < 1.7) {
        q = q2;
        lit = jewel.z;
        spin = s.a2;
      }
      let rq = length(q);
      if (lit > 0.0 && rq < 1.3) {
        let e = 1.5 * tm / (1.7 * dimsF.y) / 0.036;
        // A gold chaton holds the stone.
        let setM = (1.0 - smoothstep(1.2 - e, 1.2 + e, rq)) * lit;
        let bevel = clamp(1.0 - abs(rq - 1.09) / 0.12, 0.0, 1.0);
        let gold = ORR_BRASS * (0.25 + 0.9 * bevel) * (0.6 + 0.6 * dot(q / max(rq, 1e-3), normalize(lampDir.xy)));
        let stone = 1.0 - smoothstep(0.98 - e, 0.98 + e, rq);
        col = mix(col, mix(gold, orrRuby(q, rd, spin, lampDir) * (0.8 + 0.5 * glow), stone), setM);
      }
    }
    // Soft fog with distance into the void.
    col = mix(col, orrWalnut(uv, t), smoothstep(2.0, 4.5, tm));
    coverage = 1.0;
    depth = clamp(1.0 - (tm - 1.2) / 2.5, 0.0, 1.0);
  }

  // The mainspring lies in the drive gear's open middle, behind the spokes:
  // wound, its coils draw in tight round the arbor; slack, they spread.
  if (windAmt > 0.0) {
    let tp = (-0.045 - ro.z) / min(rd.z, -1e-3);
    let sp = (ro + rd * tp).xy - G0;
    let rr = length(sp);
    if ((mat < 0.0 || tm > tp) && rr < R0 * 0.72) {
      let hand = select(-1.0, 1.0, wind > 0.0);
      let ang = (atan2(sp.y, sp.x) - s.a0 * 0.35) * hand / (2.0 * ORR_PI);
      let outerR = mix(0.33, 0.24, windAmt);
      let pitch = mix(0.052, 0.026, windAmt);
      let x = (rr - 0.055) / pitch - ang;
      let px = tp / (1.7 * dimsF.y);
      let d = abs(fract(x) - 0.5) * pitch;
      let halfW = mix(0.007, 0.0062, windAmt);
      let coil = (1.0 - smoothstep(halfW, halfW + 1.5 * px, d)) * smoothstep(0.05, 0.06, rr) * (1.0 - smoothstep(outerR, outerR + 0.01, rr));
      let bead = sqrt(max(1.0 - (d / halfW) * (d / halfW), 0.0));
      let sheen = pow(abs(dot(sp / max(rr, 1e-3), normalize(vec2<f32>(-0.6, 0.7)))), 8.0);
      let steel = vec3<f32>(0.3, 0.36, 0.46) * (0.25 + 0.5 * bead) + mix(ORR_LAMP, ORR_STAR, 0.4) * sheen * bead * mix(0.7, 1.8, glow);
      let show = coil * smoothstep(0.0, 0.25, windAmt);
      col = mix(col, steel, show);
      coverage = max(coverage, show);
      depth = mix(depth, clamp(1.0 - (tp - 1.2) / 2.5, 0.0, 1.0), show);
    }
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
    stored = vec4<f32>(angle % (2.0 * ORR_PI * 11.0 * 13.0), omega, bass, wind);
  }
  textureStore(dataTextureA, coord, stored);
}
