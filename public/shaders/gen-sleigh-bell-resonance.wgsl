// ═══════════════════════════════════════════════════════════════════
//  Sleigh Bell Resonance
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): breath vapour (held, bass: warm breath from the pointer and puffs
//         from the slots drift in A.a, and each swinging bell drags them and curls them
//         round itself, as flow past a cylinder does); steel pea flash (snare and treble
//         transients: the polished pea catches the light, seen only through the slot,
//         and lights its lips); chime sweep (a held stroke lets go a gust that runs on
//         along the strap, combs the snow into streaks and rings each bell it passes);
//         harmonic chorus (click: strings of light between neighbours stand in 1 to 4
//         loops, and two fainter echoes ring the bells again).
//  Ideas: nine brass jingle bells on a red harness strap, each a real pendulum
//         (angle, speed, ring energy and strike time kept in A), with the crossed
//         slot, the pea inside, the raised girdle and engraved petals turning with
//         the swing; a wave field that every strike kicks at the bell's rim, so
//         concentric metal rings run out, cross and echo off the frame; golden
//         caustics where those waves focus the lantern light; hoarfrost that sits on
//         the crowns and jumps off a bell as it rings; six-point specular bursts.
//  A packing: raw state, never tone-mapped. Rows 1 and up: r = wave height,
//             g = wave velocity, b = caustic light 0..1, a = breath vapour 0..1.
//             Row 0 holds state texels (all values survive rgba16float):
//             (0) = (time fraction, magic, last pointer x, last pointer y);
//             (1 + i) = (angle, angular speed, ring energy 0..2, seconds since the
//             strike 0..4) for bell i;
//             (10) = (slow treble level, the floor a transient must beat; pea flash
//             0..1.5; 0; 0);
//             (11) = (gust x, gust speed, gust strength 0..1, gust height).
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Swing      how far strikes and the pointer swing the bells
//    p2 Resonance  how long the bells and the rings in the air last
//    p3 Caustics   golden light focused by the waves
//    p4 Frost      hoarfrost on the brass, frost in the air
//  Pointer: move through the bells to push and strike them; hold to gather the
//  nearest ones, keep them jingling and breathe on them; hold and sweep to send a gust
//  along the strap. Click: a jingle wave that rings every bell as
//  it passes.
//  Audio: snare and treble transients strike bells, treble feeds the bursts
//  and flashes the peas, bass rocks the strap and puffs vapour from the slots.
//
//  Space: p = centred storage uv in frame heights, y up on screen (storage row 0 is
//  the bottom). Pointer and clicks come from _gen_pointer.wgsl.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const SB_TAU: f32 = 6.2831853;
const SB_MAGIC: f32 = 14.25;
const SB_BELLS: i32 = 9;
const SB_CLICKS: u32 = 5u;
const SB_FRONT: f32 = 1.25;   // speed of the click's jingle wave, frame heights per second
const SB_BRASS: vec3<f32> = vec3<f32>(0.92, 0.55, 0.17);
const SB_GOLD: vec3<f32> = vec3<f32>(1.0, 0.66, 0.24);
// Cord lengths and bell radii, long and short alternating along the strap.
const SB_CORD: array<f32, 9> = array<f32, 9>(0.16, 0.37, 0.23, 0.48, 0.19, 0.43, 0.26, 0.34, 0.15);
const SB_SIZE: array<f32, 9> = array<f32, 9>(0.058, 0.074, 0.062, 0.082, 0.068, 0.078, 0.06, 0.072, 0.056);

fn sbAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn sbHash(p: vec2<f32>) -> f32 {
  // Integer avalanche hash on the float bits: no lattice period, same on every GPU.
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn sbNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = sbHash(i);
  let b = sbHash(i + vec2<f32>(1.0, 0.0));
  let c = sbHash(i + vec2<f32>(0.0, 1.0));
  let d = sbHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn sbState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

fn sbField(q: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(q, vec2<i32>(0, 1), dims - 1), 0);
}

// Last frame's vapour at a point in texels, bilinear by hand. Row 0 is state.
fn sbVapour(at: vec2<f32>, dims: vec2<i32>) -> f32 {
  let g = at - 0.5;
  let b = floor(g);
  let f = g - b;
  let i = vec2<i32>(b);
  let low = mix(sbField(i, dims).a, sbField(i + vec2<i32>(1, 0), dims).a, f.x);
  let high = mix(sbField(i + vec2<i32>(0, 1), dims).a, sbField(i + vec2<i32>(1, 1), dims).a, f.x);
  return clamp(mix(low, high, f.y), 0.0, 1.0);
}

// ── Harness geometry.
fn sbSpan(aspect: f32) -> f32 {
  return min(aspect * 0.94, 1.72);
}

fn sbStrap(x: f32, span: f32) -> f32 {
  let u1 = x / (0.5 * span);
  return 0.315 + 0.085 * u1 * u1;
}

fn sbAnchor(i: i32, span: f32) -> vec2<f32> {
  let x = (f32(i) - 0.5 * f32(SB_BELLS - 1)) * span / f32(SB_BELLS);
  return vec2<f32>(x, sbStrap(x, span) - 0.012);
}

fn sbRadius(i: i32, span: f32) -> f32 {
  return min(SB_SIZE[i], 0.47 * span / f32(SB_BELLS));
}

// Centre of bell i when its cord hangs at angle a (0 = straight down).
fn sbCentre(i: i32, a: f32, span: f32) -> vec2<f32> {
  return sbAnchor(i, span) + SB_CORD[i] * vec2<f32>(sin(a), -cos(a));
}

fn sbSegDist(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-8), 0.0, 1.0);
  return length(pa - ba * h);
}

// The evening the brass mirrors: snow below, blue dusk above, a lantern and a string of lamps.
fn sbDusk(r: vec3<f32>, t: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.16, 0.21, 0.34), vec3<f32>(0.018, 0.035, 0.10), smoothstep(-0.05, 0.12, r.y));
  c = mix(c, vec3<f32>(0.05, 0.04, 0.06), smoothstep(-0.35, -0.95, r.y));
  // Tree line where the snow meets the sky.
  let a = atan2(r.x, r.z);
  let trees = 0.10 + 0.09 * abs(fract(a * 3.4) - 0.5) + 0.05 * sin(a * 5.0);
  c *= 1.0 - 0.75 * smoothstep(-0.03, 0.0, r.y) * smoothstep(trees + 0.03, trees, r.y);
  // Lantern: a warm window with a crossbar.
  let l = vec2<f32>(dot(r, vec3<f32>(0.82, 0.0, 0.57)) + 0.28, dot(r, vec3<f32>(-0.2, 0.86, 0.46)) - 0.86);
  let pane = smoothstep(0.24, 0.2, abs(l.x)) * smoothstep(0.13, 0.1, abs(l.y)) * smoothstep(0.008, 0.02, abs(l.x));
  c += vec3<f32>(1.0, 0.74, 0.42) * 3.0 * pane;
  c += vec3<f32>(0.6, 0.78, 1.0) * 0.9 * smoothstep(0.86, 0.96, dot(r, normalize(vec3<f32>(0.75, 0.25, 0.6))));
  let k = a * 3.1830989;
  let q = vec2<f32>(fract(k) - 0.5, (r.y - 0.4 + 0.12 * cos(k * 2.0)) * 3.0);
  c += vec3<f32>(1.0, 0.5, 0.18) * exp(-dot(q, q) / 0.006) * (1.6 + 0.5 * sin(t * 1.7 + floor(k) * 2.0));
  return c;
}

// Blue frost air, a lantern low behind the bells, two rows of pines and drifting snow.
fn sbAir(p: vec2<f32>, t: f32, frost: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.030, 0.042, 0.085), vec3<f32>(0.004, 0.009, 0.030), smoothstep(-0.42, 0.42, p.y));
  let lamp = p - vec2<f32>(0.12, -0.3);
  c += vec3<f32>(0.34, 0.13, 0.03) * exp(-dot(lamp * vec2<f32>(0.75, 1.3), lamp * vec2<f32>(0.75, 1.3)) * 7.0) * 0.55;
  for (var k = 0; k < 2; k++) {
    let fk = f32(k);
    let sc = 6.5 - 2.6 * fk;
    let g = p.x * sc + fk * 0.37 + 11.0;
    let id = floor(g);
    let h = sbHash(vec2<f32>(id, fk + 2.0));
    let x = abs(fract(g) - 0.5) * 2.0;
    let top = -0.30 - 0.07 * fk + (0.15 + 0.10 * h) * (1.0 + 0.35 * fk);
    let boughs = 0.022 * (1.0 - abs(fract((p.y - top) * (24.0 - 7.0 * fk)) * 2.0 - 1.0));
    let edge = top - (x * 0.24 + boughs) * (1.0 + 0.4 * fk);
    let m = smoothstep(-0.006, 0.006, edge - p.y);
    c = mix(c, mix(vec3<f32>(0.013, 0.022, 0.042), vec3<f32>(0.005, 0.009, 0.018), fk) + c * 0.25, m * 0.85);
  }
  let snow = smoothstep(0.012, -0.012, p.y + 0.405 + 0.02 * sin(p.x * 3.7 + 0.6) + 0.008 * sin(p.x * 11.0));
  c = mix(c, vec3<f32>(0.085, 0.12, 0.21) + vec3<f32>(0.30, 0.13, 0.04) * exp(-lamp.x * lamp.x * 9.0), snow);
  c += vec3<f32>(0.03, 0.045, 0.08) * frost * sbNoise(p * 3.0 + vec2<f32>(t * 0.05, 0.0)) * smoothstep(0.4, -0.4, p.y);
  return c;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let px = 1.0 / dimsF.y;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);
  let t = u.config.x;

  let swingAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let resAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let caustAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let frostAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let pointer = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let down = u.zoom_config.w > 0.5;
  let span = sbSpan(aspect);
  let nClicks = min(u32(u.config.y), 50u);

  let s0 = sbState(0);
  let live = abs(s0.y - SB_MAGIC) < 0.01;
  let dtRaw = select(0.0, fract(fract(t) - s0.x + 1.0), live);
  let dt = min(dtRaw, 0.1);

  // ── State row.
  if (coord.y == 0) {
    var st = vec4<f32>(0.0);
    let i = coord.x - 1;
    // A snare lives in the mids and the treble; a hit is a jump over the slow level.
    let snap = treble + 0.35 * mids;
    let slow = select(snap, clamp(sbState(SB_BELLS + 1).x, 0.0, 4.0), live);
    if (coord.x == 0) {
      st = vec4<f32>(fract(t), SB_MAGIC, pointer);
    } else if (coord.x == SB_BELLS + 1) {
      // Idea 2: a transient throws the peas; the flash is over in a third of a second.
      let old = select(0.0, clamp(sbState(coord.x).y, 0.0, 1.5), live);
      let flash = max(max(old * exp(-dt * 7.0) - 0.05 * dt, clamp((snap - slow * 1.2 - 0.07) * 1.6, 0.0, 1.5)), 0.0);
      st = vec4<f32>(slow + (snap - slow) * (1.0 - exp(-dt * 5.0)), flash, 0.0, 0.0);
    } else if (coord.x == SB_BELLS + 2 && live) {
      // Idea 3: the gust rides with a held stroke and runs on when the pointer stops.
      let old = clamp(sbState(coord.x), vec4<f32>(-4.0, -3.0, 0.0, -1.0), vec4<f32>(4.0, 3.0, 1.0, 1.0));
      var gx = old.x + old.y * dt;
      var gv = old.y * exp(-dt * 0.25);
      var gs = max(old.z * exp(-dt * 0.45) - 0.05 * dt, 0.0);
      var gy = old.w;
      let sweep = clamp((pointer.x - s0.z) / max(dtRaw, 1e-3), -6.0, 6.0);
      if (down && dt > 0.0 && abs(sweep) > 0.45) {
        gx = pointer.x;
        gv = sign(sweep) * clamp(abs(sweep) * 0.8, 0.65, 1.7);
        gs = min(gs + dt * 6.0 * min(abs(sweep), 1.5), 1.0);
        gy = pointer.y;
      }
      if (abs(gx) > 0.5 * aspect + 0.3 || gs <= 0.0) {
        gx = 0.0;
        gv = 0.0;
        gs = 0.0;
        gy = 0.0;
      }
      st = vec4<f32>(gx, gv, gs, gy);    } else if (i < SB_BELLS) {
      let old = select(vec4<f32>(0.0, 0.0, 0.0, 4.0), sbState(coord.x), live);
      var ang = clamp(old.x, -1.3, 1.3);
      var vel = clamp(old.y, -9.0, 9.0);
      var energy = clamp(old.z, 0.0, 2.0) * exp(-dt * mix(3.2, 0.75, resAmt));
      var since = min(old.w + dt, 4.0);
      let cord = SB_CORD[i];
      let rad = sbRadius(i, span);
      let c = sbCentre(i, ang, span);
      let kick = mix(0.25, 1.15, swingAmt);
      let fi = f32(i);
      if (live && dt > 0.0) {
        // Transient: a different handful of bells answers each hit.
        let jump = snap - slow * 1.2 - 0.07;
        let pick = sbHash(vec2<f32>(fi, floor(t * 6.0)));
        if (jump > 0.0 && since > 0.16 && pick < 0.3 + 0.5 * jump) {
          energy = max(energy, clamp(0.55 + 0.9 * jump, 0.0, 1.5));
          vel += (pick * 6.0 - 1.0) * kick * clamp(0.4 + jump, 0.0, 1.2);
          since = 0.0;
        }
        // Left alone, the wind finds a bell now and then.
        let gust = floor(t * 0.9);
        if (since > 1.6 && sbHash(vec2<f32>(fi + 3.0, gust)) < 0.16 && fract(t * 0.9) > sbHash(vec2<f32>(gust, fi))) {
          energy = max(energy, 0.5);
          vel += 0.8 * kick * (sbHash(vec2<f32>(gust + 5.0, fi)) - 0.35);
          since = 0.0;
        }
        // Pointer: the stroke since last frame pushes air, and strikes what it touches.
        let was = s0.zw;
        let stroke = pointer - was;
        let speed = min(length(stroke) / max(dtRaw, 1e-3), 6.0);
        let tang = vec2<f32>(cos(ang), sin(ang));
        let d = sbSegDist(c, was, pointer);
        let near = exp(-max(d - rad, 0.0) * max(d - rad, 0.0) / 0.012);
        let push = clamp(dot(stroke, tang) / max(dtRaw, 1e-3), -5.0, 5.0);
        vel += push * near * kick * dt * 6.0;
        if (d < rad * 1.1 && speed > 0.12 && since > 0.14) {
          energy = max(energy, clamp(0.6 + 0.35 * speed, 0.0, 1.7));
          vel += sign(push) * clamp(0.5 + 0.6 * abs(push), 0.0, 2.2) * kick;
          since = 0.0;
        }
        // Held: nearby bells lean in to the pointer and keep jingling.
        if (down) {
          let to = pointer - c;
          let grip = exp(-dot(to, to) / 0.045);
          vel += clamp(dot(to, tang) / cord, -1.5, 1.5) * grip * 26.0 * kick * dt;
          if (grip > 0.35 && since > 0.24 + 0.16 * sbHash(vec2<f32>(fi, floor(t * 3.0)))) {
            energy = max(energy, 0.9 * grip + 0.2);
            vel += (sbHash(vec2<f32>(floor(t * 5.0), fi)) - 0.5) * 2.4 * kick * grip;
            since = 0.0;
          }
        }
        // The gust rings each bell as it passes, one after another.
        let gust1 = sbState(SB_BELLS + 2);
        if (gust1.z > 0.0) {
          let hang = sbAnchor(i, span).x;
          let next = gust1.x + gust1.y * dt;
          let g = clamp(gust1.z, 0.0, 1.0);
          vel += sign(gust1.y) * exp(-(hang - next) * (hang - next) / 0.008) * g * 9.0 * kick * dt;
          if ((hang - gust1.x) * (hang - next) <= 0.0 && since > 0.1) {
            energy = max(energy, 0.45 + 0.8 * g);
            vel += sign(gust1.y) * (0.5 + 1.1 * g) * kick;
            since = 0.0;
          }
        }
        // Click: the jingle wave rings each bell once, as its front goes by.
        for (var k = 0u; k < min(nClicks, SB_CLICKS); k++) {
          let ri = nClicks - 1u - k;
          let start = u.ripples[ri].z;
          let cp = (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
          let age = t - start - distance(cp, sbCentre(i, 0.0, span)) / SB_FRONT;
          if (start > 0.0 && age >= 0.0 && age < dtRaw + 5e-4) {
            energy = max(energy, 1.7);
            vel += select(-1.0, 1.0, c.x >= cp.x) * 2.6 * kick;
            since = 0.0;
          }
          // Idea 4: the chorus answers twice more, fainter each time.
          for (var e = 1; e <= 2; e++) {
            let fe = f32(e);
            let back = age - 0.7 * fe;
            if (start > 0.0 && back >= 0.0 && back < dtRaw + 5e-4) {
              energy = max(energy, 1.3 - 0.4 * fe);
              vel += select(-1.0, 1.0, (i & 1) == (e & 1)) * (1.1 - 0.3 * fe) * kick;
              since = 0.0;
            }
          }
        }
      }
      // Damped pendulum; bass rocks the strap it hangs from.
      let rock = 0.9 * min(bass, 1.5) * sin(t * 2.6 + fi * 0.35) * kick;
      for (var k = 0; k < 3; k++) {
        vel += (-(3.6 / cord) * sin(ang) - 0.85 * vel + rock) * dt / 3.0;
        ang += vel * dt / 3.0;
      }
      st = vec4<f32>(clamp(ang, -1.3, 1.3), vel, energy, since);
    }
    textureStore(dataTextureA, coord, st);
  }

  // ── All bells: who covers this pixel, how much gold they leak, how they kick the air.
  var front = -1;
  var frontD = 1e3;
  var cordGap = 1e3;
  var cordAt = 0.0;
  var halo = vec3<f32>(0.0);
  var burst = vec3<f32>(0.0);
  var force = 0.0;
  let peaFlash = select(0.0, clamp(sbState(SB_BELLS + 1).y, 0.0, 1.5), live);
  for (var i = 0; i < SB_BELLS; i++) {
    let st = select(vec4<f32>(0.0, 0.0, 0.0, 4.0), sbState(i + 1), live);
    let ang = clamp(st.x, -1.3, 1.3);
    let energy = clamp(st.z, 0.0, 2.0);
    let rad = sbRadius(i, span);
    let fi = f32(i);
    let c = sbCentre(i, ang, span) + vec2<f32>(0.0016 * energy * sin(st.w * 61.0 + fi), 0.0);
    let q = p - c;
    let d = length(q);
    // Longer cords hang in front.
    if (d < rad + px && (front < 0 || SB_CORD[i] > SB_CORD[front])) {
      front = i;
      frontD = d;
    }
    let top = c + vec2<f32>(-sin(ang), cos(ang)) * rad * 1.1;
    let cd = sbSegDist(p, sbAnchor(i, span), top);
    if (cd < cordGap) {
      cordGap = cd;
      cordAt = p.x - mix(top.x, sbAnchor(i, span).x, clamp((p.y - top.y) / max(sbAnchor(i, span).y - top.y, 1e-3), 0.0, 1.0));
    }
    let out = max(d - rad, 0.0);
    halo += SB_GOLD * energy * exp(-out / 0.045) * 0.10 * smoothstep(rad * 0.9, rad * 1.1, d);
    // Strike: a short, hard ring at the rim. The wave equation carries it out.
    let kickT = exp(-st.w * 7.0) * sin(st.w * mix(46.0, 34.0, rad * 12.0)) * step(st.w, 0.9);
    force += energy * kickT * exp(-(d - rad) * (d - rad) / 0.00011);
    // The pea's glint escapes through the slot as a small cold star.
    if (peaFlash > 0.0) {
      let pw = peaFlash * min(energy, 1.2) * exp(-st.w * 8.0);
      // Which arm of the crossed slot faces us, from the same slow turn the shell uses.
      let yaw = 0.35 * sin(t * 0.37 + fi * 1.9) + 0.6 * ang + fi * 0.8;
      let arm = select(-sign(sin(yaw)) * cos(yaw), sign(cos(yaw)) * sin(yaw), abs(cos(yaw)) > abs(sin(yaw))) * 0.84;
      let low = -0.5 + 0.12 * sin(st.w * 23.0);
      let pq = q - rad * vec2<f32>(arm * cos(ang) - low * sin(ang), low * cos(ang) + arm * sin(ang));
      let ps = 0.0007 + 0.55 * px;
      burst += vec3<f32>(0.8, 0.92, 1.0) * pw * (exp(-dot(pq, pq) / (rad * rad * 0.006)) * 1.6
             + exp(-abs(pq.x) / ps) * exp(-abs(pq.y) / (rad * 0.3)) + exp(-abs(pq.y) / ps) * exp(-abs(pq.x) / (rad * 0.45)));
    }
    // Specular burst: six thin rays from the hottest point of the brass.
    let hot = q - rad * vec2<f32>(-0.36, 0.44);
    let flare = energy * exp(-st.w * 2.2) * (0.75 + 0.8 * min(treble, 1.5)) + 0.06;
    let reach = rad * (0.5 + 1.5 * min(flare, 1.6));
    let hd = length(hot);
    if (hd < reach * 5.0) {
      var rays = 0.0;
      for (var k = 0; k < 3; k++) {
        let a = f32(k) * 1.0471976 + 0.26 + 0.25 * ang;
        let ax = vec2<f32>(cos(a), sin(a));
        rays += exp(-abs(hot.x * ax.y - hot.y * ax.x) / (0.0008 + 0.6 * px)) * exp(-abs(dot(hot, ax)) / (reach * 0.55));
      }
      burst += vec3<f32>(1.0, 0.86, 0.6) * min(flare, 1.8) * (rays * 0.7 + 0.8 * exp(-hd * hd / (rad * rad * 0.02)) + 0.22 * exp(-hd / (rad * 0.4)));
      // A thin diffraction ring, red outside and blue inside.
      let ring = vec3<f32>(hd) - reach * vec3<f32>(1.06, 1.0, 0.94);
      burst += exp(-ring * ring / 0.000022) * min(flare, 1.5) * 0.07;
    }
  }

  // The click itself taps the air.
  for (var k = 0u; k < min(nClicks, SB_CLICKS); k++) {
    let ri = nClicks - 1u - k;
    let age = t - u.ripples[ri].z;
    if (u.ripples[ri].z <= 0.0 || age < 0.0 || age > 2.5) {
      continue;
    }
    let d = distance(p, (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0));
    force += 1.6 * exp(-age * 7.0) * sin(age * 38.0) * exp(-(d - 0.02) * (d - 0.02) / 0.0001) * step(age, 0.9);
    // The jingle front, a thin line of gold dust.
    let f = d - age * SB_FRONT;
    halo += SB_GOLD * exp(-f * f / 0.00025) * exp(-age * 1.3) * (0.12 + 0.35 * sbNoise(p * 130.0));
  }

  // ── The air as a wave field.
  let stride = max(i32(round(dimsF.y / 170.0)), 1);
  let here = select(vec4<f32>(0.0), sbField(coord, dimsI), live);
  let e1 = sbField(coord + vec2<i32>(stride, 0), dimsI);
  let w1 = sbField(coord - vec2<i32>(stride, 0), dimsI);
  let n1 = sbField(coord + vec2<i32>(0, stride), dimsI);
  let s1 = sbField(coord - vec2<i32>(0, stride), dimsI);
  let mean = select(0.0, 0.25 * (e1.r + w1.r + n1.r + s1.r), live);
  let bow = mean - here.r;
  var airV = (clamp(here.g, -2.0, 2.0) + 1.5 * bow + clamp(force, -3.0, 3.0) * 0.16 * min(dt * 30.0, 2.0)) * mix(0.955, 0.991, resAmt);
  let airH = clamp((here.r + airV) * 0.997, -2.0, 2.0);
  airV = select(airV, 0.0, abs(airV) < 1e-5);
  let grad = select(vec2<f32>(0.0), vec2<f32>(e1.r - w1.r, n1.r - s1.r), live);
  // Curvature focuses the lantern light: bright where the bent wavefront folds.
  let fold = 1.0 + bow * mix(6.0, 22.0, caustAmt);
  let focus = clamp(1.0 / max(abs(fold), 0.16) - 1.0, 0.0, 5.0);
  let causticMean = select(0.0, 0.25 * (e1.b + w1.b + n1.b + s1.b), live);
  let caustic = clamp(mix(mix(here.b, causticMean, 0.25), clamp(focus * 0.4, 0.0, 1.0), 0.28), 0.0, 1.0);

  // ── Idea 1: breath vapour, carried by the air the bells push about.
  let gust = select(vec4<f32>(0.0), clamp(sbState(SB_BELLS + 2), vec4<f32>(-4.0, -3.0, 0.0, -1.0), vec4<f32>(4.0, 3.0, 1.0, 1.0)), live);
  let nearby = select(0.0, here.a + e1.a + w1.a + n1.a + s1.a, live);
  let puff = smoothstep(0.12, 1.0, bass);
  var vapour = 0.0;
  if (live && (down || puff > 0.0 || nearby > 0.0)) {
    // Warm air climbs and wanders.
    let sw = p * 6.0 + vec2<f32>(0.0, -t * 0.22);
    let n0 = sbNoise(sw);
    var air = vec2<f32>(0.0, 0.05) + vec2<f32>(sbNoise(sw + vec2<f32>(0.0, 0.25)) - n0, n0 - sbNoise(sw + vec2<f32>(0.25, 0.0))) * 0.32;
    var slots = 0.0;
    for (var i = 0; i < SB_BELLS; i++) {
      let st = sbState(i + 1);
      let ang = clamp(st.x, -1.3, 1.3);
      let rad = sbRadius(i, span);
      let q = p - sbCentre(i, ang, span);
      let d2 = max(dot(q, q), rad * rad);
      let run = SB_CORD[i] * clamp(st.y, -5.0, 5.0) * vec2<f32>(cos(ang), sin(ang));
      // Flow past a cylinder, seen from the still air: pushed ahead, curling back at the sides.
      let flow = rad * rad / d2 * (2.0 * dot(run, q) * q / d2 - run);
      air += select(flow, run, dot(q, q) < rad * rad) * exp(-d2 / 0.03);
      let mouth = q + vec2<f32>(-sin(ang), cos(ang)) * rad * 1.15;
      slots += exp(-dot(mouth, mouth) / (rad * rad * 0.16));
    }
    let gx = (p.x - gust.x) / 0.13;
    let gy = (p.y - gust.w) / 0.2;
    air.x += gust.y * gust.z * 0.35 * exp(-gx * gx - gy * gy);
    air *= min(1.0, 0.45 / max(length(air), 1e-4));
    let was = p - air * dt;
    vapour = max(sbVapour((was / vec2<f32>(aspect, 1.0) + 0.5) * dimsF, dimsI) * exp(-dt * 0.42) - 0.035 * dt, 0.0);
    let to = p - pointer;
    let breath = select(0.0, exp(-dot(to, to) / 0.0011) * (1.4 + 1.8 * pow(0.5 + 0.5 * sin(t * 2.2), 2.0)), down);
    vapour = min(vapour + (breath + slots * puff * 2.2) * dt, 1.0);
  }

  // ── Picture.
  let refr = clamp(grad * 0.10, vec2<f32>(-0.05), vec2<f32>(0.05));
  var col = sbAir(p + refr, t, frostAmt);
  let lampFall = 0.35 + 1.1 * exp(-dot(p - vec2<f32>(0.05, -0.12), p - vec2<f32>(0.05, -0.12)) * 3.2);
  col += SB_GOLD * vec3<f32>(1.0, 0.86, 0.66) * caustic * lampFall * mix(0.0, 2.6, caustAmt);
  col += vec3<f32>(0.9, 0.82, 0.7) * clamp(dot(grad, vec2<f32>(-0.5, 0.85)) * 1.7, 0.0, 1.0) * 0.26;
  col += vec3<f32>(0.10, 0.17, 0.32) * clamp(dot(grad, vec2<f32>(0.5, -0.85)) * 1.7, 0.0, 1.0) * 0.5;
  col += halo;

  if (vapour > 0.0) {
    // Lit by the lantern below and by whatever is ringing, with its folds shaded.
    let wisp = clamp(vapour * (0.55 + 0.9 * sbNoise(p * 21.0 + vec2<f32>(0.0, -t * 0.5))), 0.0, 1.0);
    let lee = clamp((e1.a - w1.a) * 0.6 - (n1.a - s1.a) * 0.8, -0.5, 0.5);
    let vc = vec3<f32>(0.25, 0.32, 0.47) * (1.0 + 0.7 * lee) + vec3<f32>(0.34, 0.17, 0.06) * lampFall * 0.45 + halo * 0.5 + SB_GOLD * caustic * caustAmt * 0.35;
    col = mix(col, vc, 0.8 * wisp / (0.35 + wisp));
  }

  // Idea 3, seen: the gust combs the snow into long streaks behind its front.
  if (gust.z > 0.0) {
    let behind = (gust.x - p.x) * sign(gust.y);
    let trail = smoothstep(-0.05, 0.02, behind) * exp(-max(behind, 0.0) / 0.3);
    let y = p.y - gust.w + 0.022 * sin(p.x * 8.0 + gust.x * 3.0);
    let comb = sbNoise(vec2<f32>((p.x - gust.x) * 7.0, y * 95.0)) * sbNoise(vec2<f32>((p.x - gust.x) * 17.0 + 5.0, y * 210.0));
    let streak = smoothstep(0.34, 0.72, comb) + 0.12 * smoothstep(0.15, 0.6, comb);
    col += vec3<f32>(0.55, 0.72, 1.0) * streak * trail * exp(-y * y / 0.02) * gust.z * 0.75;
  }

  // Idea 4, seen: strings of light between neighbouring bells, standing in whole loops.
  for (var k = 0u; k < min(nClicks, 2u); k++) {
    let ri = nClicks - 1u - k;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (!live || start <= 0.0 || age < 0.0 || age > 4.6) {
      continue;
    }
    let cp = (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    for (var i = 0; i < SB_BELLS - 1; i++) {
      let a = sbCentre(i, clamp(sbState(i + 1).x, -1.3, 1.3), span);
      let b = sbCentre(i + 1, clamp(sbState(i + 2).x, -1.3, 1.3), span);
      let ab = b - a;
      let len = max(length(ab), 1e-3);
      let along = dot(p - a, ab) / (len * len);
      let off = ((p.y - a.y) * ab.x - (p.x - a.x) * ab.y) / len;
      if (along < 0.0 || along > 1.0 || abs(off) > 0.07) {
        continue;
      }
      let tau = age - distance(cp, 0.5 * (a + b)) / SB_FRONT;
      let amp = smoothstep(0.0, 0.3, tau) * exp(-max(tau, 0.0) * 0.8) * (1.0 - smoothstep(2.4, 3.6, tau));
      if (amp <= 0.0) {
        continue;
      }
      let loops = 1.0 + f32((i * 3) % 4);
      let shape = sin(along * loops * 0.5 * SB_TAU);
      let hang = 0.036 / sqrt(loops);
      let y = off - amp * hang * shape * sin(tau * (7.0 + 2.0 * loops));
      let w = 0.0009 + 0.6 * px;
      let tone = mix(SB_GOLD, vec3<f32>(0.62, 0.8, 1.0), (loops - 1.0) * 0.22);
      // The moving string, the blur of its loops, and a bead at every node.
      let env = amp * hang * abs(shape);
      col += tone * amp * (exp(-y * y / (w * w)) * 1.1 + 0.2 * exp(-abs(y) / 0.006)
           + 0.16 * smoothstep(env + 0.002, env - 0.002, abs(off)) + exp(-(off * off + shape * shape * 0.0004) / 0.000012) * 0.9);
    }
  }

  // Frost dust, stirred by the waves; near flakes are larger and softer.
  for (var k = 0; k < 3; k++) {
    let fk = f32(k);
    let sc = 24.0 - 7.5 * fk;
    let g = (p + refr * 0.6) * sc + vec2<f32>(0.7 * sin(t * 0.23 + fk * 2.0) + t * 0.11, t * (0.32 + 0.16 * fk));
    let id = floor(g);
    let h = sbHash(id + vec2<f32>(fk * 17.0, 4.0));
    let o = 0.25 + 0.5 * vec2<f32>(h, sbHash(id + vec2<f32>(2.0, 31.0)));
    let d = length(fract(g) - o) / sc;
    let size = 0.0013 + 0.0011 * fk;
    let tw = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(t * (1.0 + 2.0 * h) + h * 50.0), 3.0);
    let lit = vec3<f32>(0.62, 0.76, 1.0) * 0.5 + SB_GOLD * (caustic * 1.6 + 2.0 * dot(halo, vec3<f32>(0.33)));
    col += lit * step(0.35 - 0.3 * frostAmt, h) * tw * smoothstep(size + px, size * 0.4, d) * mix(0.25, 0.75, frostAmt);
  }

  var cover = 0.0;
  var z = 0.06 + 0.1 * clamp(caustic, 0.0, 1.0);

  // Cords: braided red leather.
  let cw = 0.0048;
  let cm = 1.0 - smoothstep(cw - 0.6 * px, cw + 0.6 * px, cordGap);
  if (cm > 0.0) {
    let side = clamp(cordAt / cw, -1.0, 1.0);
    let braid = 0.7 + 0.3 * sin((p.y * 420.0 + side * 1.6));
    let cc = vec3<f32>(0.34, 0.022, 0.026) * (0.25 + 0.75 * sqrt(max(1.0 - side * side, 0.0))) * braid + vec3<f32>(0.18, 0.12, 0.1) * pow(max(1.0 - abs(side + 0.35) * 1.6, 0.0), 3.0);
    col = mix(col, cc, cm);
    cover = max(cover, cm);
    z = mix(z, 0.55, cm);
  }

  // The bell in front, shaded once.
  if (front >= 0) {
    let st = select(vec4<f32>(0.0, 0.0, 0.0, 4.0), sbState(front + 1), live);
    let fi = f32(front);
    let ang = clamp(st.x, -1.3, 1.3);
    let energy = clamp(st.z, 0.0, 2.0);
    let rad = sbRadius(front, span);
    let c = sbCentre(front, ang, span) + vec2<f32>(0.0016 * energy * sin(st.w * 61.0 + fi), 0.0);
    let q = (p - c) / rad;
    let m = 1.0 - smoothstep(rad - 0.8 * px, rad + 0.4 * px, frontD);
    let nz = sqrt(max(1.0 - dot(q, q), 0.0));
    var n = vec3<f32>(q, nz);
    // Into the bell's own frame: undo the swing, then its slow turn on the cord.
    let ca = cos(ang);
    let sa = sin(ang);
    let l1 = vec3<f32>(q.x * ca + q.y * sa, q.y * ca - q.x * sa, nz);
    let yaw = 0.35 * sin(t * 0.37 + fi * 1.9) + 0.6 * ang + fi * 0.8;
    let cy = cos(yaw);
    let sy = sin(yaw);
    let l = vec3<f32>(l1.x * cy - l1.z * sy, l1.y, l1.x * sy + l1.z * cy);
    let foot = px / rad / max(nz, 0.25);

    // Girdle: two beads around the equator, turned into the normal.
    let up = vec3<f32>(-sa, ca, 0.0);
    let g1 = (l.y - 0.075) / 0.05;
    let g2 = (l.y + 0.075) / 0.05;
    let bead = -g1 * exp(-g1 * g1) - g2 * exp(-g2 * g2);
    n = normalize(n - up * bead * 1.1);
    // Engraved petals on the upper shell.
    let turn = atan2(l.x, l.z);
    let petal = abs(sin(turn * 4.0));
    let curve = l.y - (0.24 + 0.42 * petal);
    let cut = (1.0 - smoothstep(0.012, 0.012 + 1.6 * foot, abs(curve))) * step(0.16, l.y);
    // Hammer marks keep the reflections alive.
    let ham = vec2<f32>(sbNoise(vec2<f32>(turn * 5.0 + fi, l.y * 9.0)), sbNoise(vec2<f32>(l.y * 9.0 + 7.0, turn * 5.0 - fi))) - 0.5;
    n = normalize(n + vec3<f32>(ham * 0.09, 0.0) + vec3<f32>(0.0, -0.18 * cut, 0.0));

    // Crossed slot in the lower shell, a round hole at the end of each arm.
    let arm = min(abs(l.x), abs(l.z));
    let reachY = -0.2;
    let polar = length(vec2<f32>(arm, max(l.y - reachY, 0.0)));
    let hole = length(vec2<f32>(arm, l.y - reachY)) - 0.105;
    let slot = min(max(polar - 0.045, l.y - reachY), hole);
    let open = 1.0 - smoothstep(-0.5 * foot, foot, slot);
    let lip = exp(-max(slot, 0.0) / 0.035);

    let v = vec3<f32>(0.0, 0.0, 1.0);
    let ndv = max(n.z, 0.0);
    let refl = reflect(-v, n);
    let fres = SB_BRASS + (vec3<f32>(1.0) - SB_BRASS) * pow(1.0 - ndv, 5.0);
    var brass = sbDusk(refl, t) * fres * 1.05;
    // Reflected neighbours darken the sides; the bell's own light warms the brass.
    brass *= 0.55 + 0.45 * smoothstep(0.0, 0.55, ndv);
    brass += SB_BRASS * vec3<f32>(0.10, 0.055, 0.02) * (0.6 + 0.8 * max(n.y, 0.0));
    let key = normalize(vec3<f32>(-0.42, 0.52, 0.74));
    let half1 = normalize(key + v);
    let spec = pow(max(dot(n, half1), 0.0), 110.0);
    brass += vec3<f32>(1.0, 0.85, 0.6) * spec * (1.1 + 1.6 * energy + 0.7 * treble);
    // Lantern light from below right, stronger where the caustics play.
    brass += SB_BRASS * vec3<f32>(1.0, 0.6, 0.25) * max(dot(n, normalize(vec3<f32>(0.35, -0.75, 0.45))), 0.0) * (0.25 + 1.4 * caustic * caustAmt + 0.35 * energy);
    // The ring runs over the shell as fine bright bands.
    let shiver = 0.5 + 0.5 * sin(l.y * 34.0 - st.w * 30.0);
    brass += SB_GOLD * pow(shiver, 4.0) * energy * exp(-st.w * 2.4) * 0.4;
    brass *= 1.0 - 0.55 * cut;
    brass *= 1.0 - 0.45 * lip * (1.0 - open);
    // Hoarfrost on the crown; a hard ring shakes it loose for a moment.
    let grain = sbNoise(vec2<f32>(turn * 9.0 + fi * 5.0, l.y * 24.0)) * 0.6 + sbNoise(q * 34.0 + fi) * 0.4;
    let sit = smoothstep(0.18, 0.95, l1.y + 0.5 * (grain - 0.5)) * frostAmt * 1.35;
    let stay = 1.0 - 0.6 * clamp(energy, 0.0, 1.0) * exp(-st.w * 1.2);
    let rime = clamp(sit * smoothstep(0.25, 0.62, grain + 0.35 * sit) * stay, 0.0, 0.95);
    let frostC = mix(vec3<f32>(0.20, 0.28, 0.44), vec3<f32>(0.62, 0.73, 0.92), clamp(dot(n, key), 0.0, 1.0)) + vec3<f32>(0.8, 0.9, 1.0) * step(0.93, sbHash(floor(q * 40.0) + fi)) * 0.5;
    brass = mix(brass, frostC, rime);
    // Inside: dark, with the iron pea rattling behind the slot.
    let pea = l.xz * vec2<f32>(1.0, 1.0) - 0.32 * energy * vec2<f32>(sin(st.w * 23.0), cos(st.w * 19.0));
    let peaD = length(vec2<f32>(pea.x, l.y + 0.62));
    let dark = vec3<f32>(0.010, 0.006, 0.004) + vec3<f32>(0.5, 0.36, 0.2) * exp(-peaD * peaD / 0.03) * 0.35 + SB_GOLD * energy * 0.22;
    var inner = dark;
    if (peaFlash > 0.0) {
      // Polished steel: a cold ball with one hard glint, and light on the lips of the slot.
      let throwIt = peaFlash * min(energy, 1.3);
      let bq = vec2<f32>(pea.x, l.y + 0.58 - 0.1 * energy * sin(st.w * 31.0)) / 0.24;
      let b2 = dot(bq, bq);
      let ball = smoothstep(1.05, 0.9, b2);
      let hot = bq - vec2<f32>(-0.3, 0.35);
      inner += vec3<f32>(0.55, 0.66, 0.82) * ball * sqrt(max(1.0 - b2, 0.0)) * throwIt * 0.9;
      inner += vec3<f32>(0.9, 0.96, 1.0) * (exp(-dot(hot, hot) / 0.05) * 3.5 + 0.25) * throwIt;
      brass += vec3<f32>(0.75, 0.86, 1.0) * exp(-max(slot, 0.0) / 0.05) * throwIt * exp(-st.w * 8.0) * 0.8;
    }
    let shell = mix(brass, inner, open);
    col = mix(col, shell, m);
    cover = max(cover, m);
    z = mix(z, 0.62 + 0.3 * nz, m);
    // A little of the vapour passes in front.
    col = mix(col, vec3<f32>(0.30, 0.34, 0.44), m * 0.3 * vapour);
  }

  // Crown loops, drawn over the shells they belong to.
  for (var i = 0; i < SB_BELLS; i++) {
    let ang = select(0.0, clamp(sbState(i + 1).x, -1.3, 1.3), live);
    let rad = sbRadius(i, span);
    let q = p - sbCentre(i, ang, span) - vec2<f32>(-sin(ang), cos(ang)) * rad * 1.09;
    let d = abs(length(q) - rad * 0.13) - rad * 0.045;
    if (d < 2.0 * px) {
      let m = 1.0 - smoothstep(-0.6 * px, 0.6 * px, d);
      let tone = 0.3 + 0.7 * clamp(dot(normalize(q + vec2<f32>(1e-5, 0.0)), vec2<f32>(-0.6, 0.8)), 0.0, 1.0);
      col = mix(col, SB_BRASS * tone * 0.62, m);
      cover = max(cover, m);
      z = mix(z, 0.7, m);
    }
  }

  // ── The strap: red harness leather, gold stitching, a stud over every bell, snow on top.
  let sy0 = sbStrap(p.x, span) + 0.006 * min(bass, 1.5) * sin(t * 2.6 + p.x * 3.0);
  let off = (p.y - sy0) / 0.021;
  let bank = 1.0 + 0.55 * frostAmt * (0.55 + 0.9 * sbNoise(vec2<f32>(p.x * 21.0, 2.0)));
  if (abs(off) < 2.4) {
    let em = 0.021 * (1.0 - abs(off));
    let sm = smoothstep(-0.6 * px, 0.6 * px, em);
    let round1 = sqrt(max(1.0 - off * off * 0.8, 0.0));
    var strap = vec3<f32>(0.36, 0.016, 0.024) * (0.3 + 0.7 * round1) * (0.82 + 0.36 * sbNoise(p * vec2<f32>(90.0, 220.0)));
    strap += vec3<f32>(0.26, 0.15, 0.13) * exp(-(off - 0.35) * (off - 0.35) / 0.035);
    let stitch = smoothstep(0.24, 0.16, abs(abs(off) - 0.72) * 2.0) * smoothstep(0.42, 0.34, abs(fract(p.x * 46.0) - 0.5));
    strap = mix(strap, vec3<f32>(0.85, 0.52, 0.18) * 0.8, stitch * 0.85);
    let cell = span / f32(SB_BELLS);
    let sx = (fract(p.x / cell + 0.5) - 0.5) * cell;
    let sd = length(vec2<f32>(sx, p.y - sy0)) / 0.0125;
    if (sd < 1.15 && abs(p.x) < 0.5 * span) {
      let sn = normalize(vec3<f32>(sx / 0.0125, (p.y - sy0) / 0.0125, sqrt(max(1.0 - sd * sd, 0.0)) + 0.05));
      let stud = sbDusk(reflect(vec3<f32>(0.0, 0.0, -1.0), sn), t) * SB_BRASS + SB_BRASS * 0.12;
      strap = mix(strap, stud, smoothstep(1.08, 0.95, sd));
    }
    let ridge = smoothstep(0.55, 0.8, off) * (1.0 - smoothstep(bank - 0.12, bank + 0.05, off));
    let snow = mix(vec3<f32>(0.20, 0.28, 0.46), vec3<f32>(0.60, 0.70, 0.88), smoothstep(0.55, bank, off));
    let frosted = ridge * smoothstep(0.02, 0.2, frostAmt);
    let am = max(sm, frosted);
    col = mix(col, mix(strap, snow, frosted), am);
    cover = max(cover, am);
    z = mix(z, 0.68, am);
  }
  col += burst;

  // ── Display.
  let hdr = min(col, vec3<f32>(6.0));
  let rgb = sbAces(hdr);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(cover, 0.3 + 1.5 * lum), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(z, 0.0, 1.0), 0.0, 0.0, 0.0));
  if (coord.y > 0) {
    textureStore(dataTextureA, coord, vec4<f32>(airH, airV, caustic, vapour));
  }
}
