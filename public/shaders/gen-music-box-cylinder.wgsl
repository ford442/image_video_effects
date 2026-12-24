// ═══════════════════════════════════════════════════════════════════
//  Music Box Cylinder
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-24
//  Ideas (2026-12-24): a hand crank that folds out of the axle while the
//         pointer is held (drag down or up to turn the cylinder; it coasts,
//         plucks as it goes and bends the pitch); harmonic blur on driven
//         tines (the fan of the first cantilever mode, the still node of
//         the second, a warm glint running tip to root); snow dust that
//         flares gold in the light bounced off the cylinder's specular
//         line (treble, crank); a click arpeggio that sweeps outward
//         along the comb
//  Ideas: a rotating brass cylinder whose pins really pluck the tuned
//         steel comb (crossings found from the integrated cylinder angle
//         kept in A → C); each tine rings as a cantilever with its own
//         pitch and decay; audio peaks per band and clicks pluck tines
//         too (per-tine onset state in A → C); warm gold specular glints
//         on pins and at each pluck; drifting snow-dust motes lit by the
//         key light, swirled by the held pointer; crimson velvet with
//         sheen, soft shadows and gold click ripples
//  A packing: display RGBA (ACES), except storage row 0:
//             texel (0,0) = (cylinder angle, last time, 0, 1);
//             texel (1 + i, 0) = (tine i pluck time, pluck strength,
//             last band level, 1 + 0.4 x drive) for the 18 tines (drive
//             is 0 for a pin turned by the motor alone);
//             texel (19,0) = (crank speed, last pointer x, last pointer y,
//             -(1 + fold) button up, -(3 + fold) held)
// ═══════════════════════════════════════════════════════════════════
//
//  A Christmas music box with its lid open, seen from the front: a brass
//  cylinder studded with pins turns over a steel comb of eighteen tuned
//  tines, long bass tines on the left and short treble tines on the right,
//  laid on dark crimson velvet. As a pin passes the comb it plucks a tine,
//  which springs back and rings with a decaying vibration at its own
//  pitch, and the contact flashes a gold glint. The cylinder angle is
//  integrated in A → C with a measured frame time, so Tempo can change
//  without the cylinder jumping, and every pin crossing is exact.
//
//  Audio peaks pluck tines as well: low tines on bass, middle tines on
//  mids, high tines on treble, each with its own threshold so a peak
//  rolls across a few tines instead of all of them. A click plucks the
//  tine under it and sends a gold ripple across the velvet.
//
//  Sliders:
//    p1 Tempo   cylinder speed
//    p2 Ring    how long and how far the tines ring
//    p3 Glint   warm gold specular on brass, pins and plucks
//    p4 Snow    density of the drifting snow-dust motes
//  Holding the pointer moves the key light and swirls the motes around it;
//  dragging it down or up while held turns the hand crank.
//
//  Screen space is `scr` (y = 0 at the top); the generator stage shows
//  storage row 0 at the bottom, so scr.y = 1 − suv.y.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const MB_TAU = 6.2831853;
const MB_PI = 3.14159265;
const MB_TINES = 18;
const MB_SLOTS = 10;
const MB_CY = -0.13;        // cylinder axis (p space, y down)
const MB_R = 0.15;          // cylinder radius
const MB_CONTACT = 1.3;     // surface angle where pins meet the tines
const MB_TIP_Y = 0.012;     // tine tips
const MB_PLATE_Y = 0.34;    // bottom of the comb plate
const MB_BRASS = vec3<f32>(0.75, 0.48, 0.16);
const MB_CRANK_MAX = 7.0;   // fastest hand crank, radians per second
const MB_GOLD = vec3<f32>(1.0, 0.74, 0.32);
const MB_STEEL = vec3<f32>(0.6, 0.63, 0.68);
const MB_VELVET = vec3<f32>(0.2, 0.012, 0.03);

fn mbHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn mbNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(mbHash(i), mbHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(mbHash(i + vec2<f32>(0.0, 1.0)), mbHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn mbAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn mbWrapPi(a: f32) -> f32 {
  return a - MB_TAU * floor((a + MB_PI) / MB_TAU);
}

// Half-width of the cylinder (and comb) in p space.
fn mbHalfLen(aspect: f32) -> f32 {
  return min(0.62, 0.43 * aspect);
}

fn mbTineX(i: i32, halfW: f32) -> f32 {
  return -halfW + (f32(i) + 0.5) * (2.0 * halfW / f32(MB_TINES));
}

fn mbRootY(i: i32) -> f32 {
  return 0.19 + 0.1 * (1.0 - f32(i) / f32(MB_TINES - 1));
}

// Pin k of column i: x = present (0/1), y = angle on the cylinder.
fn mbPin(i: i32, k: i32) -> vec2<f32> {
  let h = mbHash(vec2<f32>(f32(i) * 1.37 + 0.11, f32(k) * 2.71 + 0.53));
  let h2 = mbHash(vec2<f32>(f32(k) * 3.1 + 7.0, f32(i) * 0.7 + 1.9));
  // A melody: neighbouring columns share rhythm so runs and chords appear.
  let present = select(0.0, 1.0, h < 0.42);
  return vec2<f32>(present, (f32(k) + 0.35 * h2) / f32(MB_SLOTS) * MB_TAU);
}

// Band level that drives tine i: bass low, mids middle, treble high.
fn mbTineBand(i: i32, bands: vec3<f32>) -> f32 {
  let s = f32(i) / f32(MB_TINES - 1);
  let wl = 1.0 - smoothstep(0.2, 0.45, s);
  let wh = smoothstep(0.55, 0.8, s);
  let wm = clamp(1.0 - wl - wh, 0.0, 1.0);
  return bands.x * wl + bands.y * wm + bands.z * wh;
}

fn mbTineState(i: i32) -> vec4<f32> {
  let s = textureLoad(dataTextureC, vec2<i32>(1 + i, 0), 0);
  if (s.w < 0.5 || s.w > 1.5) {
    return vec4<f32>(0.0, 0.0, 0.0, 0.0);
  }
  return s;
}

// Second mode of a cantilever (root s = 0, tip s = 1), 1 at the tip. Its
// frequency is 6.27 times the first and it stands still at s = 0.783.
fn mbMode2(s: f32) -> f32 {
  let b = 4.6941 * clamp(s, 0.0, 1.0);
  let e = exp(b);
  let ch = 0.5 * (e + 1.0 / e);
  let sh = 0.5 * (e - 1.0 / e);
  return -0.5 * (ch - cos(b) - 1.01847 * (sh - sin(b)));
}

// Rough distance to the mechanism's outline, for soft shadows.
fn mbOccluder(p: vec2<f32>, halfL: f32, halfW: f32) -> f32 {
  let cyl = max(abs(p.x) - halfL, abs(p.y - MB_CY) - MB_R);
  let axle = max(abs(p.x) - (halfL + 0.09), abs(p.y - MB_CY) - 0.015);
  let comb = max(abs(p.x) - (halfW + 0.02), max(MB_TIP_Y - p.y, p.y - MB_PLATE_Y));
  return min(min(cyl, axle), comb);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;

  let tempo = clamp(u.zoom_params.x, 0.0, 1.0);
  let ring = clamp(u.zoom_params.y, 0.0, 1.0);
  let glintAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let snow = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
  let mouseScr = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // p space: centred, aspect-correct, y down.
  let p = vec2<f32>((scr.x - 0.5) * aspect, scr.y - 0.5);
  let mouseP = vec2<f32>((mouseScr.x - 0.5) * aspect, mouseScr.y - 0.5);
  let halfL = mbHalfLen(aspect);
  let halfW = halfL * 0.9;
  let spacing = 2.0 * halfW / f32(MB_TINES);
  let tineW = spacing * 0.36;

  // ── Cylinder angle, integrated with the measured frame time.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = s0.w > 0.5 && s0.w < 1.5;
  let rotOld = select(0.0, s0.x, inited);
  let dt = select(0.0, clamp(t - s0.y, 0.0, 0.1), inited);
  let omega = mix(0.22, 1.1, tempo);

  // ── Idea 1: hand crank. The held pointer pushes the brass: its vertical
  // travel over the cylinder radius is the turn. Released, it coasts.
  let k0 = textureLoad(dataTextureC, vec2<i32>(MB_TINES + 1, 0), 0);
  let crankInit = k0.w < -0.5 && k0.w > -4.5;
  let wasHeld = k0.w < -2.5 && crankInit;
  let foldOld = select(0.0, clamp(-k0.w - select(1.0, 3.0, wasHeld), 0.0, 1.0), crankInit);
  var crank = select(0.0, clamp(k0.x, -MB_CRANK_MAX, MB_CRANK_MAX), crankInit);
  if (down && wasHeld && dt > 0.0) {
    let push = clamp((mouseScr.y - k0.z) / (MB_R * dt), -MB_CRANK_MAX, MB_CRANK_MAX);
    crank = mix(crank, push, 1.0 - exp(-dt * 14.0));
  } else {
    crank *= exp(-dt * 1.3);
  }
  crank = select(crank, 0.0, abs(crank) < 0.02);
  let crankAmt = clamp(abs(crank) / 4.0, 0.0, 1.0);
  let foldTo = select(0.0, 1.0, down || crankAmt > 0.05);
  var crankFold = mix(foldOld, foldTo, 1.0 - exp(-dt * select(4.0, 10.0, down)));
  crankFold = select(crankFold, 0.0, crankFold < 0.004);
  let bend = 1.0 + 0.25 * crank / MB_CRANK_MAX;

  let rotNew = rotOld + (omega + crank) * dt;

  // ── Tine state texels: pins, audio peaks.
  let isState = coord.y == 0 && coord.x >= 1 && coord.x <= MB_TINES;
  var stateOut = vec4<f32>(0.0);
  if (isState) {
    let i = coord.x - 1;
    var st = mbTineState(i);
    // A pin crossing the contact angle this frame.
    for (var k = 0; k < MB_SLOTS; k++) {
      let pin = mbPin(i, k);
      if (pin.x > 0.5) {
        let before = floor((pin.y + rotOld - MB_CONTACT) / MB_TAU);
        let after = floor((pin.y + rotNew - MB_CONTACT) / MB_TAU);
        // Cranked backwards, the pins pluck from the other side.
        if (after != before && dt > 0.0) {
          st = vec4<f32>(t, 0.75 + 0.25 * mbHash(vec2<f32>(f32(i), f32(k))), st.z, 1.0 + 0.4 * crankAmt);
        }
      }
    }
    // A rising audio peak on this tine's band.
    let band = mbTineBand(i, bands);
    let thr = 0.42 + 0.3 * mbHash(vec2<f32>(f32(i) * 5.3, 2.2));
    if (band > thr && st.z <= thr && inited) {
      st = vec4<f32>(t, 0.6 + 0.6 * band, st.z, 1.0 + 0.4 * band);
    }
    stateOut = vec4<f32>(st.x, st.y, band, clamp(st.w, 1.0, 1.4));
  }

  // ── Key light: upper left, or the held pointer.
  let lightXY = select(vec2<f32>(-0.38 * aspect * 0.6, -0.42), mouseP, down);
  let lightPos = vec3<f32>(lightXY, 0.55);

  // ── Velvet.
  let fold = mbNoise(p * vec2<f32>(3.0, 4.5) + vec2<f32>(3.1, 0.0)) + 0.35 * sin(p.x * 7.0 + 2.0 * mbNoise(p * 2.0));
  let fe = 0.01;
  let fdx = mbNoise((p + vec2<f32>(fe, 0.0)) * vec2<f32>(3.0, 4.5) + vec2<f32>(3.1, 0.0)) + 0.35 * sin((p.x + fe) * 7.0 + 2.0 * mbNoise((p + vec2<f32>(fe, 0.0)) * 2.0)) - fold;
  let fdy = mbNoise((p + vec2<f32>(0.0, fe)) * vec2<f32>(3.0, 4.5) + vec2<f32>(3.1, 0.0)) + 0.35 * sin(p.x * 7.0 + 2.0 * mbNoise((p + vec2<f32>(0.0, fe)) * 2.0)) - fold;
  let vn = normalize(vec3<f32>(-fdx / fe * 0.12, -fdy / fe * 0.12, 1.0));
  let toLv = lightPos - vec3<f32>(p, -0.05);
  let ldv = normalize(toLv);
  let fall = 1.0 / (1.0 + 2.5 * dot(toLv.xy, toLv.xy));
  let sheen = pow(clamp(1.0 - vn.z, 0.0, 1.0), 0.6) * pow(max(dot(vn.xy, ldv.xy) * 0.5 + 0.5, 0.0), 2.0);
  let fibre = 0.85 + 0.3 * mbHash(floor(p * 900.0));
  var col = MB_VELVET * fibre * (0.12 + 0.55 * max(dot(vn, ldv), 0.0) * fall) + vec3<f32>(0.5, 0.08, 0.12) * sheen * fall * 0.22;
  // Soft shadow of the mechanism, cast away from the light.
  let shOff = -normalize(lightXY + vec2<f32>(1e-4, 0.0)) * 0.035;
  let occ = mbOccluder(p - shOff, halfL, halfW);
  col *= 0.35 + 0.65 * smoothstep(-0.01, 0.045, occ);

  // Gold ripples on the velvet from clicks; the tine under a click rings.
  let n = min(u32(u.config.y), 50u);
  var clickAge = vec2<f32>(1e3, -1.0);   // (age, tine)
  for (var k = 0u; k < 8u; k++) {
    if (k >= n) {
      break;
    }
    let r = u.ripples[n - 1u - k];
    let age = t - r.z;
    if (r.z <= 0.0 || age < 0.0 || age > 4.0) {
      continue;
    }
    let cp = vec2<f32>((r.x - 0.5) * aspect, r.y - 0.5);
    let rr = length(p - cp) - age * 0.32;
    let glitter = step(0.55, mbHash(floor(p * 260.0) + vec2<f32>(f32(k), 0.0)));
    col += MB_GOLD * exp(-rr * rr / 0.00006) * exp(-age * 1.6) * (0.25 + 1.2 * glitter) * (0.3 + 0.7 * glintAmt);
    let ti = clamp(i32(floor((cp.x + halfW) / spacing)), 0, MB_TINES - 1);
    // The newest click under the column wins.
    let tx = clamp(i32(floor((p.x + halfW) / spacing)), 0, MB_TINES - 1);
    if (abs(ti - tx) <= 1 && age < clickAge.x && abs(cp.x) < halfW + spacing) {
      clickAge = vec2<f32>(age, f32(ti));
    }
  }

  var cover = 0.0;
  var depth = 0.15;
  var glow = vec3<f32>(0.0);

  // ── Comb plate and tines.
  let decay = mix(3.8, 0.7, ring);
  let ampScale = mix(0.18, 0.5, ring) * spacing;
  let rootLine = 0.19 + 0.1 * clamp(0.5 - p.x / (2.0 * halfW), 0.0, 1.0);
  let inPlateX = abs(p.x) < halfW + 0.02;
  if (inPlateX && p.y > rootLine && p.y < MB_PLATE_Y) {
    // Brushed steel plate, two screws.
    let brushed = 0.85 + 0.15 * mbNoise(vec2<f32>(p.x * 900.0, p.y * 12.0));
    let screwD = min(length(p - vec2<f32>(-halfW * 0.7, 0.3)), length(p - vec2<f32>(halfW * 0.7, 0.3)));
    let screw = 1.0 - smoothstep(0.012, 0.012 + pxH, screwD);
    let slot = (1.0 - smoothstep(0.002, 0.002 + pxH, abs(p.y - 0.3))) * screw;
    let toL = normalize(lightPos - vec3<f32>(p, 0.0));
    let hv = normalize(toL + vec3<f32>(0.0, 0.0, 1.0));
    let spec = pow(max(hv.z, 0.0), 30.0);
    col = MB_STEEL * brushed * (0.1 + 0.3 * toL.z) + vec3<f32>(spec * 0.35);
    col = mix(col, MB_STEEL * 0.5, screw * 0.6);
    col = mix(col, vec3<f32>(0.04), slot);
    cover = 1.0;
    depth = 0.55;
  }
  // Tines: check this column and its neighbours (a ringing tine sways).
  let col0 = i32(floor((p.x + halfW) / spacing));
  for (var dj = -1; dj <= 1; dj++) {
    let j = col0 + dj;
    if (j < 0 || j >= MB_TINES) {
      continue;
    }
    let root = mbRootY(j);
    if (p.y < MB_TIP_Y - 0.01 || p.y > root + 0.005) {
      continue;
    }
    let len = root - MB_TIP_Y;
    let sAlong = clamp((root - p.y) / len, 0.0, 1.0);
    let ts = mbTineState(j);
    var age = select(1e3, t - ts.x, ts.w > 0.5 && ts.x > 0.0);
    var amp = ts.y;
    var drive = clamp((ts.w - 1.0) * 2.5, 0.0, 1.0);
    if (i32(clickAge.y) == j && clickAge.x < age) {
      age = clickAge.x;
      amp = 1.0;
      drive = 1.0;
    }
    // ── Idea 4: arpeggio. The click's pluck runs outward along the comb,
    // one tine every 55 ms, a little softer each time.
    for (var k = 0u; k < 6u; k++) {
      if (k >= n) {
        break;
      }
      let r = u.ripples[n - 1u - k];
      let cx0 = (r.x - 0.5) * aspect;
      let ti = clamp(i32(floor((cx0 + halfW) / spacing)), 0, MB_TINES - 1);
      let away = f32(abs(ti - j));
      let runAge = t - r.z - 0.055 * away;
      if (r.z > 0.0 && away > 0.5 && runAge >= 0.0 && runAge < min(age, 4.0) && abs(cx0) < halfW + spacing) {
        age = runAge;
        amp = 1.0 - 0.028 * away;
        drive = 1.0;
      }
    }
    let pitch = MB_TAU * (4.5 + 8.0 * f32(j) / f32(MB_TINES - 1)) * bend;
    let env = amp * exp(-max(age, 0.0) * decay);
    let wave = sin(age * pitch);
    let disp = ampScale * env * wave * sAlong * sAlong;
    let slope = ampScale * env * wave * 2.0 * sAlong / len;
    let cx = mbTineX(j, halfW) + disp;
    let dx = abs(p.x - cx) - tineW;
    let tipD = MB_TIP_Y - p.y;
    let d = max(dx, tipD);
    let m = 1.0 - smoothstep(0.0, pxH * 1.2, d);
    if (m > 0.0) {
      // Rounded cross-section; the ringing tilt moves the highlight.
      let u2 = clamp((p.x - cx) / tineW, -1.0, 1.0);
      let nrm = normalize(vec3<f32>(u2 * 0.8 + slope * 0.6, -0.15, sqrt(max(1.0 - u2 * u2, 0.05))));
      let toL = normalize(lightPos - vec3<f32>(p, 0.02));
      let hv = normalize(toL + vec3<f32>(0.0, 0.0, 1.0));
      let spec = pow(max(dot(nrm, hv), 0.0), 60.0);
      let tineCol = MB_STEEL * (0.06 + 0.42 * max(dot(nrm, toL), 0.0)) + vec3<f32>(0.95, 0.97, 1.0) * spec * (0.7 + 1.2 * env);
      col = mix(col, tineCol, m);
      cover = max(cover, m);
      depth = max(depth, 0.6 * m);
    }
    // ── Idea 2: harmonic blur. A driven tine shows the fan the eye sees:
    // bright edges where it turns round, plus the faster second mode, which
    // stands still at its node. A warm glint runs from the tip to the root.
    let hum = drive * env;
    if (hum > 0.004) {
      let lat = abs(p.x - mbTineX(j, halfW));
      let swing1 = ampScale * hum * sAlong * sAlong;
      let mode2 = abs(mbMode2(sAlong));
      let swing2 = 0.45 * ampScale * hum * exp(-age * decay) * mode2;
      let reach = swing1 + swing2;
      let edgeW = max(tineW * 0.22, 0.8 * pxH);
      let ed = (lat - reach - tineW * 0.85) / edgeW;
      let edge = exp(-ed * ed) * smoothstep(0.0, 0.5 * tineW, reach);
      let fan = (1.0 - smoothstep(reach, reach + tineW, lat)) * smoothstep(0.0, tineW, reach);
      let node = exp(-pow((sAlong - 0.783) / 0.022, 2.0)) * (1.0 - smoothstep(tineW * 0.7, tineW, lat));
      let run = (sAlong - (1.0 - age * 2.4)) / 0.06;
      // Sharp ahead, a fading streak behind it, along the tine's ridge.
      let streak = select(exp(-3.0 * run * run), exp(-0.45 * run), run > 0.0);
      let gx = (p.x - cx) / (tineW * 0.38);
      let glide = streak * exp(-gx * gx) * exp(-age * 1.5);
      let warm = mix(vec3<f32>(0.9, 0.93, 1.0), MB_GOLD, 0.35 + 0.5 * glintAmt);
      let along = smoothstep(0.0, 0.004, p.y - MB_TIP_Y);
      glow += along * hum * (warm * (0.75 * edge + 0.16 * fan) + MB_GOLD * node * 0.8 * exp(-age * decay));
      glow += along * drive * amp * MB_GOLD * glide * (0.35 + 1.1 * glintAmt);
    }
    // Gold glint where the pin left the tine.
    let tipP = vec2<f32>(mbTineX(j, halfW) + disp, MB_TIP_Y - 0.004);
    let gq = p - tipP;
    let flash = amp * exp(-max(age, 0.0) * 9.0);
    let star = exp(-length(gq) / 0.004) + 0.5 * exp(-abs(gq.y) / 0.0015) * exp(-abs(gq.x) / 0.03) + 0.35 * exp(-abs(gq.x) / 0.0015) * exp(-abs(gq.y) / 0.02);
    glow += MB_GOLD * star * flash * (0.6 + 2.4 * glintAmt);
  }
  // Lead weights under the three bass tines.
  if (p.y > mbRootY(0) - 0.01 && p.y < mbRootY(0) + 0.02 && p.x < mbTineX(2, halfW) + spacing * 0.5 && p.x > -halfW) {
    let w = 1.0 - smoothstep(0.0, pxH, abs(p.y - mbRootY(0) - 0.006) - 0.008);
    col = mix(col, vec3<f32>(0.18, 0.18, 0.2), w * 0.8);
  }

  // ── Axle, bearings and the brass cylinder.
  let toL3 = lightPos;
  if (abs(p.y - MB_CY) < 0.015 && abs(p.x) < halfL + 0.09 && abs(p.x) > halfL) {
    let a = clamp((p.y - MB_CY) / 0.015, -1.0, 1.0);
    let nrm = vec3<f32>(0.0, a, sqrt(1.0 - a * a));
    let toL = normalize(toL3 - vec3<f32>(p, 0.0));
    col = MB_STEEL * (0.2 + 0.7 * max(dot(nrm, toL), 0.0)) + vec3<f32>(pow(max(dot(nrm, normalize(toL + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 40.0));
    cover = 1.0;
  }
  // The crank arm turns with the shaft in the plane across the axle, so it
  // is seen edge on: its height is the sine of the turn.
  if (crankFold > 0.0) {
    let ca = rotNew + 0.6;
    let armY = 0.115 * crankFold * sin(ca);
    let front = cos(ca);
    let armX = halfL + 0.1;
    let q = p - vec2<f32>(armX, MB_CY);
    let shaft = max(abs(q.x + 0.006) - 0.012, abs(q.y) - 0.013);
    let arm = max(abs(q.x) - 0.007, abs(q.y - 0.5 * armY) - 0.5 * abs(armY) - 0.008);
    let knobQ = abs(q - vec2<f32>(0.036, armY)) - vec2<f32>(0.022, 0.006);
    let knob = length(max(knobQ, vec2<f32>(0.0))) + min(max(knobQ.x, knobQ.y), 0.0) - 0.007 * crankFold;
    let toL = normalize(toL3 - vec3<f32>(p, 0.115 * front));
    let near = 0.65 + 0.35 * smoothstep(-1.0, 1.0, front);
    let metalD = min(shaft, arm);
    let mm = (1.0 - smoothstep(0.0, pxH * 1.2, metalD)) * smoothstep(0.0, 0.25, crankFold);
    let round = clamp(q.x / 0.007, -1.0, 1.0);
    let brass = MB_BRASS * near * (0.2 + 0.7 * toL.z * (1.0 - 0.4 * round * round)) + MB_GOLD * pow(max(1.0 - abs(round + 0.3), 0.0), 6.0) * (0.2 + 0.8 * glintAmt) * toL.z;
    col = mix(col, brass, mm);
    let km = (1.0 - smoothstep(0.0, pxH * 1.2, knob)) * smoothstep(0.0, 0.25, crankFold);
    let ky = clamp((q.y - armY) / 0.013, -1.0, 1.0);
    let kn = vec3<f32>(0.0, ky, sqrt(max(1.0 - ky * ky, 0.0)));
    let kspec = pow(max(dot(kn, normalize(toL + vec3<f32>(0.0, 0.0, 1.0))), 0.0), 40.0);
    let wood = vec3<f32>(0.34, 0.13, 0.05) * near * (0.2 + 0.9 * max(dot(kn, toL), 0.0)) * (0.8 + 0.3 * mbNoise(vec2<f32>(p.x * 90.0, (q.y - armY) * 500.0)));
    col = mix(col, wood + vec3<f32>(kspec * 0.5), km);
    cover = max(cover, max(mm, km));
    depth = mix(depth, 0.7 + 0.15 * front, max(mm, km));
  }
  let bearX = halfL + 0.07;
  if (abs(abs(p.x) - bearX) < 0.02 && p.y > MB_CY - 0.04 && p.y < MB_PLATE_Y) {
    let toL = normalize(toL3 - vec3<f32>(p, 0.0));
    col = MB_BRASS * 0.55 * (0.35 + 0.65 * toL.z) * (0.85 + 0.15 * mbNoise(p * vec2<f32>(40.0, 200.0)));
    cover = 1.0;
    depth = 0.6;
  }
  let cyl = abs(p.y - MB_CY) < MB_R && abs(p.x) < halfL;
  if (cyl) {
    let sy = clamp((p.y - MB_CY) / MB_R, -1.0, 1.0);
    let th = asin(sy);
    let cz = MB_R * cos(th);
    let nrm = vec3<f32>(0.0, sy, cos(th));
    let pos3 = vec3<f32>(p, cz);
    let toL = normalize(toL3 - pos3);
    let hv = normalize(toL + vec3<f32>(0.0, 0.0, 1.0));
    // Brushed around the circumference; the grain travels with the turn.
    let phi = th - rotNew;
    let grain = 0.85 + 0.15 * mbNoise(vec2<f32>(p.x * 700.0, phi * 4.0));
    let flange = 1.0 - smoothstep(0.006, 0.006 + pxH, halfL - abs(p.x));
    let spec = pow(max(dot(nrm, hv), 0.0), 55.0);
    var cc = MB_BRASS * grain * (0.06 + 0.7 * max(dot(nrm, toL), 0.0));
    cc += MB_GOLD * spec * (0.5 + 2.0 * glintAmt);
    cc *= 1.0 - 0.35 * flange;
    // Pins on this column.
    let j = clamp(i32(floor((p.x + halfW) / spacing)), 0, MB_TINES - 1);
    let px = mbTineX(j, halfW);
    if (abs(p.x) < halfW) {
      for (var k = 0; k < MB_SLOTS; k++) {
        let pin = mbPin(j, k);
        if (pin.x < 0.5) {
          continue;
        }
        let ang = mbWrapPi(pin.y + rotNew);
        if (abs(ang) > MB_PI * 0.5) {
          continue;
        }
        let pc = vec2<f32>(px, MB_CY + MB_R * sin(ang));
        let rp = 0.0062;
        let q = (p - pc) / vec2<f32>(rp, rp * max(cos(ang), 0.25));
        let rq = dot(q, q);
        if (rq < 1.0) {
          let pn = normalize(vec3<f32>(q.x, q.y * 0.6 + sin(ang) * 0.8, sqrt(1.0 - rq) + cos(ang) * 0.5));
          let pspec = pow(max(dot(pn, hv), 0.0), 40.0);
          cc = MB_BRASS * 0.9 * (0.2 + 0.8 * max(dot(pn, toL), 0.0)) + MB_GOLD * pspec * (1.0 + 3.0 * glintAmt);
        }
        // Small shadow below each pin, away from the light.
        let sq = (p - pc - vec2<f32>(0.0, 0.006)) / vec2<f32>(rp, rp * 1.6);
        cc *= 1.0 - 0.35 * (1.0 - smoothstep(0.6, 1.0, length(sq))) * step(1.0, rq);
      }
    }
    // Ambient occlusion at the top and bottom edges.
    cc *= 0.55 + 0.45 * smoothstep(0.0, 0.45, cos(th));
    col = cc;
    cover = 1.0;
    depth = 0.8;
  }

  // ── Snow-dust motes, three depths, lit by the key light.
  var motes = vec3<f32>(0.0);
  // ── Idea 3: the cylinder's specular line throws a sheet of light back into
  // the room. Where it stands on this column, and how bright it is there:
  let catchAmt = clamp(1.2 * bands.z + 0.8 * crankAmt, 0.0, 1.2);
  let hvC = normalize(normalize(toL3 - vec3<f32>(p.x, MB_CY, MB_R)) + vec3<f32>(0.0, 0.0, 1.0));
  let radial = max(length(hvC.yz), 1e-3);
  let specY = MB_CY + MB_R * hvC.y / radial;
  let sheetD = (p.y - specY) / 0.085;
  let sheet = exp(-sheetD * sheetD) * pow(radial, 14.0) * (1.0 - smoothstep(halfL * 0.95, halfL * 1.1, abs(p.x)));
  for (var layer = 0; layer < 3; layer++) {
    let lf = f32(layer);
    let cellSize = 0.05 + 0.045 * lf;
    let fallV = 0.012 + 0.01 * lf;
    var mp = p;
    if (down) {
      // Swirl around the held pointer.
      let dm = mp - mouseP;
      let sw = 1.2 * exp(-dot(dm, dm) / 0.03);
      let cs = cos(sw);
      let sn = sin(sw);
      mp = mouseP + vec2<f32>(dm.x * cs - dm.y * sn, dm.x * sn + dm.y * cs);
    }
    mp.y -= t * fallV;
    let cell = floor(mp / cellSize);
    let f = mp / cellSize - cell;
    let h = mbHash(cell + vec2<f32>(lf * 13.1, 0.0));
    if (h < snow * 0.85) {
      let h2 = mbHash(cell + vec2<f32>(5.7, lf * 3.3));
      let h3 = mbHash(cell + vec2<f32>(lf, 9.1));
      let c = vec2<f32>(0.2 + 0.6 * h2 + 0.12 * sin(t * (0.4 + h3) + h * 6.0), 0.2 + 0.6 * h3);
      let d = length((f - c) * cellSize);
      let size = 0.0012 + 0.0025 * lf;
      let beam = 1.0 / (1.0 + 6.0 * dot(p - lightXY, p - lightXY));
      let twinkle = 0.7 + 0.3 * sin(t * 1.3 + h * 40.0);
      motes += vec3<f32>(1.0, 0.92, 0.82) * exp(-d * d / (size * size)) * (0.25 + 1.4 * beam) * twinkle * (0.5 + 0.25 * lf);
      if (catchAmt > 0.0) {
        let md = abs(f - c) * cellSize;
        let flare = exp(-d / (size * 1.6)) + 0.6 * exp(-md.y / (size * 0.35)) * exp(-md.x / (size * 4.0));
        let turn = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(t * 3.1 + h * 90.0), 3.0);
        motes += MB_GOLD * flare * sheet * catchAmt * turn * (1.0 + 2.4 * glintAmt);
      }
    }
  }

  var hdr = col + glow + motes;
  hdr = min(hdr, vec3<f32>(8.0));
  let display = mbAces(hdr * 1.15);
  let glowA = clamp(dot(glow + motes, vec3<f32>(0.33)), 0.0, 1.0);
  let alpha = clamp(mix(0.92, 1.0, cover) + glowA, 0.0, 1.0);
  let outColor = vec4<f32>(display, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = outColor;
  if (coord.x == 0 && coord.y == 0) {
    let rw = rotNew - MB_TAU * floor(rotNew / MB_TAU);
    stored = vec4<f32>(rw, t, 0.0, 1.0);
  } else if (isState) {
    stored = stateOut;
  } else if (coord.y == 0 && coord.x == MB_TINES + 1) {
    stored = vec4<f32>(crank, mouseScr, -(select(1.0, 3.0, down) + crankFold));
  }
  textureStore(dataTextureA, coord, stored);
}
