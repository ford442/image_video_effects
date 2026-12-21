// ═══════════════════════════════════════════════════════════════════
//  Oil-Slick Lake Dancers
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-21
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day, bridge idea)
//  Ideas: thin-film rainbow oil slick on a dusk lake; a line of dancing
//         lady silhouettes on the far bank; their broken reflections in
//         the slick; bass rolls the film colours, mids drive the dance
//  Ideas (2026-12-21): mids rotate the film's interference phase and treble
//         adds capillary micro-bands; a Kelvin wake behind the dragged
//         pointer; a concentric oil sheen front from each click
//  A packing: display RGBA, except texel (0,0) = pointer state for the
//         wake: x pointer x + 2 (the + 2 marks it initialised), y pointer y,
//         zw smoothed pointer velocity on the lake plane
// ═══════════════════════════════════════════════════════════════════
//
//  A dusk lake. The water is covered in drifting patches of oil, and
//  every patch shows the banded rainbow of a thin film. On the far bank,
//  black against the afterglow, a line of women dance: hips swaying,
//  skirts flaring, arms waving overhead. Their reflections stretch down
//  into the slick and break up on the swell.
//
//  Sliders:
//    p1 Slick     how much of the lake is covered in oil, and how
//                 strong its rainbow is (clean dark water at 0)
//    p2 Dancers   how many dancers: two at 0, seven at 1
//    p3 Dance     how big the moves are: a gentle sway at 0, arms
//                 overhead and twirling skirts at 1
//    p4 Waves     swell on the lake, which breaks up the reflections
//
//  Pointer: holding swirls the oil around the pointer, and dragging it
//  across the water leaves a V-shaped wake that tilts the reflections and
//  pulls the film colours along. A click drops a stone: rings spread
//  through the slick and shake the reflections, and the oil answers with
//  a faster sheen front that leaves fresh colour orders behind it.
//  Audio: bass rolls the film colours and lifts the swell, mids push
//  the dancers' steps and turn the film's colours toward their
//  complements, treble twinkles the stars, glints the water and raises
//  fine capillary bands on the film.
//  Every audio term is a bounded offset on a fixed clock.
//
//  Screen space below is `scr` (y = 0 at the top). This is a pure
//  generator, so storage row 0 is shown at the bottom and `scr` flips
//  the storage uv. The pointer and clicks arrive in screen space.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.2831853;
const HORIZON: f32 = 0.56;
const MAX_DANCERS: i32 = 7;

fn osHash(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn osNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = osHash(i);
  let b = osHash(i + vec2<f32>(1.0, 0.0));
  let c = osHash(i + vec2<f32>(0.0, 1.0));
  let d = osHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn osFbm(p0: vec2<f32>) -> f32 {
  var p = p0;
  var v = 0.0;
  var amp = 0.5;
  for (var i = 0; i < 4; i++) {
    v += amp * osNoise(p);
    p = mat2x2<f32>(1.6, 1.2, -1.2, 1.6) * p + vec2<f32>(3.1, 1.7);
    amp *= 0.5;
  }
  return v;
}

fn osLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn osAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Thin-film interference: a film of `thick` nanometres seen at cos(angle) `ct`.
// Two-beam approximation, one cosine per wavelength (R, G, B).
// `phase` turns the half-wave term: 0 is the plain film.
fn thinFilm(thick: f32, ct: f32, phase: f32) -> vec3<f32> {
  let opd = 2.0 * 1.45 * thick * ct;
  let lambda = vec3<f32>(650.0, 532.0, 450.0);
  return 0.5 + 0.5 * cos(TAU * opd / lambda + vec3<f32>(3.14159 + phase));
}

fn sdCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

// One dancing woman, feet at the origin, y up, about 1 unit tall.
// ph = dance phase (radians), energy 0..1, style picks the arm routine.
fn dancerSdf(q0: vec2<f32>, ph: f32, energy: f32, style: f32) -> f32 {
  // Twirl: a dancer turning narrows her outline, like a spinning card.
  let spin = 0.5 + 0.5 * cos(ph * 0.5 + style * TAU);
  let twirl = mix(1.0, 0.55 + 0.45 * spin, energy * step(0.66, style));
  var q = vec2<f32>(q0.x / max(twirl, 0.3), q0.y);

  let sway = sin(ph) * (0.02 + 0.05 * energy);
  let bob = abs(sin(ph)) * 0.02 * energy;
  let hip = vec2<f32>(sway, 0.47 + bob);
  let waist = vec2<f32>(sway * 0.6, 0.56 + bob);
  let shoulder = vec2<f32>(sway * 0.25, 0.79 + bob);
  let headC = vec2<f32>(sway * 0.15 + 0.01 * sin(ph * 2.0), 0.895 + bob);

  // Legs: weight shifts from foot to foot with the beat.
  let step0 = sin(ph) * 0.035 * (0.4 + energy);
  let footL = vec2<f32>(-0.05 + step0, 0.0);
  let footR = vec2<f32>(0.05 + step0 * 0.4, 0.02 * max(sin(ph + 1.57), 0.0) * energy);
  var d = sdCapsule(q, hip + vec2<f32>(-0.03, 0.0), footL, 0.022);
  d = min(d, sdCapsule(q, hip + vec2<f32>(0.03, 0.0), footR, 0.022));

  // Skirt: a bell from the waist that flares out and swings with the hips.
  let flare = 0.15 + 0.09 * energy * (0.5 + 0.5 * sin(ph * 2.0));
  let hemY = 0.25 - 0.02 * energy;
  let sy = clamp((waist.y - q.y) / max(waist.y - hemY, 1e-3), 0.0, 1.0);
  let swingX = waist.x + sway * 1.4 * sy * sy;
  let halfW = mix(0.06, flare, sy * sy * (3.0 - 2.0 * sy));
  // Scalloped hem so it reads as cloth, not a cone.
  let scallop = 0.012 * sin((q.x - swingX) * 70.0 + ph * 2.0) * energy;
  let skirtX = abs(q.x - swingX) - halfW;
  let skirtY = max(q.y - waist.y, hemY + scallop - q.y);
  let skirt = length(max(vec2<f32>(skirtX, skirtY), vec2<f32>(0.0))) + min(max(skirtX, skirtY), 0.0);
  d = smin(d, skirt, 0.015);

  // Torso and head, with a ponytail that lags behind the sway.
  d = smin(d, sdCapsule(q, waist, shoulder, 0.045), 0.03);
  d = smin(d, sdCapsule(q, waist + vec2<f32>(-0.03, -0.02), waist + vec2<f32>(0.03, -0.02), 0.05), 0.02);
  d = smin(d, sdCapsule(q, shoulder, headC - vec2<f32>(0.0, 0.05), 0.02), 0.02);
  d = min(d, length(q - headC) - 0.058);
  let tail = headC + vec2<f32>(-0.07 - sway * 1.2, -0.04 + 0.02 * sin(ph * 2.0 + 1.0));
  d = smin(d, sdCapsule(q, headC + vec2<f32>(-0.04, 0.01), tail, 0.02), 0.02);

  // Arms: style 0..1 picks a routine. Low: hands on hips swaying.
  // Middle: alternate waves overhead. High: both arms up for the twirl.
  let lift = mix(0.25, 1.0, energy);
  for (var side = 0; side < 2; side++) {
    let s = select(-1.0, 1.0, side == 1);
    let sh = shoulder + vec2<f32>(0.05 * s, -0.01);
    var up: f32;
    if (style < 0.33) {
      up = -0.9 + 0.35 * sin(ph + s);
    } else if (style < 0.66) {
      up = mix(-0.6, 1.25, lift) * (0.5 + 0.5 * sin(ph + s * 1.57)) - 0.4;
    } else {
      up = mix(0.1, 1.35, lift) + 0.15 * sin(ph * 2.0 + s);
    }
    let a1 = vec2<f32>(s * cos(up), sin(up));
    let elbow = sh + a1 * 0.14;
    let bend = up + s * (0.6 + 0.5 * sin(ph * 2.0 + s)) * select(1.0, -1.0, style < 0.33);
    let a2 = vec2<f32>(s * cos(bend), sin(bend));
    let hand = elbow + a2 * 0.13;
    d = min(d, sdCapsule(q, sh, elbow, 0.017));
    d = min(d, sdCapsule(q, elbow, hand, 0.014));
  }
  return d * twirl;
}

// Signed distance to the nearest dancer, in screen-height units.
// Dancers stand on the far bank with their feet on the horizon.
fn danceLine(p: vec2<f32>, aspect: f32, count: f32, ph0: f32, energy: f32) -> f32 {
  let height = 0.23;
  var d = 1e3;
  let n = i32(round(count));
  for (var i = 0; i < MAX_DANCERS; i++) {
    if (i >= n) {
      break;
    }
    let fi = f32(i);
    let h = osHash(vec2<f32>(fi, 3.7));
    let slot = (fi + 0.5) / f32(n);
    let x0 = aspect * (0.1 + 0.8 * slot + (h - 0.5) * 0.4 / f32(n));
    let hgt = height * (0.9 + 0.2 * h);
    let q = (p - vec2<f32>(x0, HORIZON - 0.004)) / hgt;
    let qq = vec2<f32>(q.x, -q.y);
    if (abs(qq.x) > 0.6 || qq.y < -0.1 || qq.y > 1.25) {
      continue;
    }
    // Each dancer is a little off the beat of the next, and some face left.
    let face = select(1.0, -1.0, h > 0.5);
    let ph = ph0 + h * 2.2 + fi * 0.45;
    let style = fract(h * 7.31 + fi * 0.37);
    d = min(d, dancerSdf(vec2<f32>(qq.x * face, qq.y), ph, energy, style) * hgt);
  }
  return d;
}

// Everything above the water: dusk sky, stars, low hills, the dancers.
// Returns rgb and, in .w, how much of the pixel is dancer.
fn aboveWater(p: vec2<f32>, aspect: f32, t: f32, count: f32, ph0: f32,
              energy: f32, treble: f32, px: f32) -> vec4<f32> {
  let y = p.y;
  let up = clamp((HORIZON - y) / HORIZON, 0.0, 1.0);
  // Afterglow: orange at the horizon, rose, then deep violet overhead.
  var sky = mix(vec3<f32>(0.85, 0.28, 0.08), vec3<f32>(0.42, 0.08, 0.2), smoothstep(0.0, 0.25, up));
  sky = mix(sky, vec3<f32>(0.025, 0.012, 0.07), smoothstep(0.2, 0.85, up));
  // A low sun just under the bank, centre-left.
  let sunP = vec2<f32>(aspect * 0.38, HORIZON + 0.02);
  let sunD = length((p - sunP) * vec2<f32>(0.7, 1.0));
  sky += vec3<f32>(1.0, 0.55, 0.22) * exp(-sunD * 6.0) * 0.7;
  // Stars, twinkling with the treble.
  let sg = p * 90.0;
  let sc = floor(sg);
  let sh = osHash(sc);
  let sf = fract(sg) - 0.5 - (vec2<f32>(osHash(sc + 3.1), osHash(sc + 7.7)) - 0.5) * 0.6;
  let tw = 0.6 + 0.4 * sin(t * (1.5 + 3.0 * sh) + sh * TAU) + 0.8 * treble * sh;
  sky += vec3<f32>(0.9, 0.9, 1.0) * step(0.975, sh) * exp(-dot(sf, sf) * 90.0) * tw * smoothstep(0.3, 0.7, up);

  // Far bank: low wooded hills, dark against the glow.
  let hillY = HORIZON - 0.03 - 0.035 * osFbm(vec2<f32>(p.x * 3.0, 1.0)) - 0.02 * sin(p.x * 1.7 + 1.0);
  let hill = smoothstep(hillY - px, hillY + px, y);
  var col = mix(sky, vec3<f32>(0.004, 0.003, 0.008) + sky * 0.035, hill);

  // The dancers, with a thin warm rim from the afterglow behind them.
  let d = danceLine(p, aspect, count, ph0, energy);
  let body = smoothstep(px, -px, d);
  let rim = smoothstep(px * 3.0, 0.0, abs(d)) * (1.0 - body) * 0.6;
  col = mix(col, vec3<f32>(0.01, 0.008, 0.015), body);
  col += vec3<f32>(1.0, 0.55, 0.3) * rim * (1.0 - smoothstep(0.0, 0.15, HORIZON - y));
  return vec4<f32>(col, body);
}

// Lake height in world space: swell, stone rings and the pointer swirl.
fn lakeHeight(w: vec2<f32>, t: f32, waves: f32, rings: f32) -> f32 {
  var h = 0.0;
  h += sin(w.x * 1.3 + w.y * 0.7 + t * 1.1) * 0.5;
  h += sin(w.x * -0.8 + w.y * 1.7 + t * 1.6) * 0.3;
  h += (osNoise(w * 2.5 + vec2<f32>(t * 0.4, -t * 0.3)) - 0.5) * 0.6;
  return h * waves * 0.06 + rings;
}

// Stones: rings spreading from each click, fading over four seconds.
// w is the lake point in world space; clicks arrive in screen space.
fn stoneRings(w: vec2<f32>, t: f32, aspect: f32, camH: f32) -> f32 {
  var rings = 0.0;
  let nRip = min(u32(u.config.y), 50u);
  for (var i = 0u; i < nRip; i++) {
    let r = u.ripples[i];
    if (r.z <= 0.0) {
      continue;
    }
    let age = t - r.z;
    let ry = r.y - HORIZON;
    if (age < 0.0 || age > 4.0 || ry <= 0.002) {
      continue;
    }
    let rz = camH / ry;
    let rw = vec2<f32>((r.x * aspect - aspect * 0.5) * rz, rz);
    let dd = length(w - rw);
    let front = age * 0.45;
    rings += 0.03 * sin((dd - front) * 30.0) * exp(-abs(dd - front) * 9.0) * exp(-age * 0.8);
  }
  return rings;
}

// Lake-plane point under a screen-space point below the horizon.
fn lakePoint(sp: vec2<f32>, aspect: f32, camH: f32) -> vec2<f32> {
  let z = camH / max(sp.y - HORIZON, 1e-3);
  return vec2<f32>((sp.x * aspect - aspect * 0.5) * z, z);
}

// Kelvin wake behind a pointer at `mw` moving with `vel` on the lake plane:
// two crest arms at the classic narrow angle, and transverse waves between.
fn pointerWake(w: vec2<f32>, mw: vec2<f32>, vel: vec2<f32>, amt: f32, t: f32) -> f32 {
  if (amt <= 0.0) {
    return 0.0;
  }
  let dir = vel / max(length(vel), 1e-5);
  let rel = w - mw;
  let along = -dot(rel, dir);
  let across = abs(dot(rel, vec2<f32>(-dir.y, dir.x)));
  let behind = smoothstep(0.0, 0.05, along);
  let la = max(along, 0.0);
  let armX = (across - 0.35 * la) / (0.02 + 0.06 * la);
  let arms = exp(-armX * armX) * sin(la * 38.0 - t * 5.0);
  let inner = smoothstep(0.35 * la, 0.1 * la, across) * 0.35 * cos(la * 24.0 - t * 4.0);
  return 0.025 * amt * (arms + inner) * exp(-la * 1.6) * behind;
}

// Oil sheen from each click: a front that outruns the water rings.
// x = film pushed up behind the front, y = the bright line at the front.
fn sheenWave(w: vec2<f32>, t: f32, aspect: f32, camH: f32) -> vec2<f32> {
  var s = vec2<f32>(0.0);
  let nRip = min(u32(u.config.y), 50u);
  for (var i = 0u; i < nRip; i++) {
    let r = u.ripples[i];
    let age = t - r.z;
    if (r.z <= 0.0 || age < 0.0 || age > 4.0 || r.y - HORIZON <= 0.002) {
      continue;
    }
    let x = age * 0.75 - length(w - lakePoint(r.xy, aspect, camH));
    let lineX = x / 0.025;
    s += vec2<f32>(
      smoothstep(-0.02, 0.02, x) * exp(-max(x, 0.0) * 3.5) * exp(-age * 0.7),
      exp(-lineX * lineX) * exp(-age));
  }
  return s;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;
  let px = 1.0 / max(dimsF.y, 1.0);

  let slick = clamp(u.zoom_params.x, 0.0, 1.0);
  let count = mix(2.0, 7.0, clamp(u.zoom_params.y, 0.0, 1.0));
  let energy = clamp(u.zoom_params.z, 0.0, 1.0);
  let waves = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  // Pointer state for the wake, kept in texel (0,0). Velocity is measured
  // on the lake plane while the button is down, and decays after release.
  let camH = 0.12;
  let stw = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let seeded = stw.x > 1.5 && stw.x < 3.5;
  let prevM = vec2<f32>(stw.x - 2.0, stw.y);
  let mw = lakePoint(mouse, aspect, camH);
  var vel = vec2<f32>(0.0);
  if (seeded) {
    vel = stw.zw * 0.92;
    if (down && mouse.y > HORIZON + 0.01 && prevM.y > HORIZON + 0.01) {
      var dW = mw - lakePoint(prevM, aspect, camH);
      let dl = length(dW);
      if (dl > 0.25) {
        dW = dW * (0.25 / dl);
      }
      vel = mix(stw.zw, dW, 0.3);
    }
  }
  let wakeAmt = smoothstep(0.003, 0.04, length(vel));

  // Pure generator: storage row 0 is presented at the bottom.
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  let p = scr * vec2<f32>(aspect, 1.0);

  // Fixed dance clock; mids push the step forward as a bounded offset.
  let ph0 = t * 3.0 + 0.9 * mids;
  let danceEnergy = clamp(energy + 0.25 * mids, 0.0, 1.0);

  var col: vec3<f32>;
  var depth: f32;
  var alpha: f32;
  var glow = vec3<f32>(0.0);

  if (p.y < HORIZON) {
    let a = aboveWater(p, aspect, t, count, ph0, danceEnergy, treble, px);
    col = a.rgb;
    depth = mix(0.05, 0.3, a.w);
    alpha = clamp(0.7 + 0.3 * max(a.w, osLuma(a.rgb)), 0.0, 1.0);
  } else {
    // ── Project the pixel onto the lake plane.
    let below = max(p.y - HORIZON, 1e-3);
    let wz = camH / below;
    let wx = (p.x - aspect * 0.5) * wz;
    var w = vec2<f32>(wx, wz);

    // Swell plus bass; normal from the height field by finite differences.
    let swell = waves + 0.35 * bass;
    let e = 0.02 * max(wz, 0.3);
    let wX = w + vec2<f32>(e, 0.0);
    let wZ = w + vec2<f32>(0.0, e);
    let rings = stoneRings(w, t, aspect, camH) + pointerWake(w, mw, vel, wakeAmt, t);
    let h0 = lakeHeight(w, t, swell, rings);
    let hx = lakeHeight(wX, t, swell, stoneRings(wX, t, aspect, camH) + pointerWake(wX, mw, vel, wakeAmt, t));
    let hz = lakeHeight(wZ, t, swell, stoneRings(wZ, t, aspect, camH) + pointerWake(wZ, mw, vel, wakeAmt, t));
    let slope = vec2<f32>(hx - h0, hz - h0) / e;
    // Far water flattens, as it does when you look across a lake.
    let flat0 = 1.0 / (1.0 + wz * 0.35);
    let nrm = slope * flat0;

    // ── Oil film. The patches drift on a fixed clock; holding the
    // pointer swirls them around it.
    var fw = w * vec2<f32>(0.9, 0.45);
    if (down && mouse.y > HORIZON) {
      let mf = mw * vec2<f32>(0.9, 0.45);
      let dv = fw - mf;
      let ang = 1.6 * exp(-dot(dv, dv) * 1.5);
      let cs = cos(ang);
      let sn = sin(ang);
      fw = mf + vec2<f32>(cs * dv.x - sn * dv.y, sn * dv.x + cs * dv.y);
    }
    let drift = vec2<f32>(t * 0.05, t * 0.02);
    let warp = vec2<f32>(osFbm(fw * 0.8 + drift), osFbm(fw * 0.8 - drift + 5.2));
    let field = osFbm(fw * 1.1 + warp * 1.8 + vec2<f32>(0.0, t * 0.03));
    // Coverage: oil sits in patches; the slider grows them.
    // A click's sheen front spreads the film outward past the patch edges.
    let sheen = sheenWave(w, t, aspect, camH);
    let cover = clamp(smoothstep(0.62 - 0.4 * slick, 0.7 - 0.4 * slick, field) + 0.8 * sheen.x, 0.0, 1.0)
      * step(0.001, slick);
    // Film thickness in nanometres: thick in the patch middles, thin at
    // the edges, where the brightest bands sit. Bass rolls the bands.
    let thick = 180.0 + 900.0 * smoothstep(0.5 - 0.4 * slick, 1.0, field) + 140.0 * warp.x
      + 90.0 * bass + rings * 4000.0
      // Behind a sheen front the film is thicker: fresh colour orders.
      + 650.0 * sheen.x
      // Treble raises capillary micro-bands on the film (fixed clock).
      + 45.0 * treble * sin(field * 46.0 + warp.y * 20.0 + t * 1.7);
    let ct = clamp(0.25 + below * 2.2, 0.1, 1.0);
    // Far off the bands get finer than a pixel; let them settle to their
    // average there instead of aliasing into stripes along the horizon.
    let farFade = 1.0 - exp(-wz * 0.12);
    // Mids turn the half-wave phase: bands lean toward their complements.
    let film = mix(thinFilm(thick, ct, 1.3 * mids), vec3<f32>(0.5), farFade);

    // ── Reflection of the scene above, mirrored about the horizon and
    // broken up by the surface normal.
    let mirY = HORIZON - below * 1.0 + nrm.y * 0.05;
    let mirX = p.x + nrm.x * 0.04;
    let refl = aboveWater(vec2<f32>(mirX, mirY), aspect, t, count, ph0, danceEnergy, treble, px * 2.0);
    let fres = 0.25 + 0.75 * pow(1.0 - ct, 3.0);

    // Clean water: dark, a little blue. The oil tints and brightens the
    // reflection and shows its own banded colour even where little is lit.
    let deep = vec3<f32>(0.012, 0.02, 0.035);
    let reflClean = refl.rgb * fres;
    let oilTint = mix(vec3<f32>(1.0), film * 1.6, 0.8);
    let reflOil = refl.rgb * oilTint * (fres + 0.15) + film * (0.12 + 0.18 * slick) * (0.6 + 0.4 * osLuma(refl.rgb));
    col = deep + mix(reflClean, reflOil, cover * (0.45 + 0.55 * slick));
    // Slopes that tilt toward the low sun catch its warmth, the others
    // fall into shadow, so the swell and the stone rings read even where
    // the mirrored sky is flat.
    let tiltLit = clamp(nrm.y * 1.4 - nrm.x * 0.3, -1.0, 1.0);
    col *= 1.0 + 0.45 * tiltLit;
    col += vec3<f32>(0.5, 0.28, 0.14) * 0.12 * max(tiltLit, 0.0) * smoothstep(0.5, 0.0, below);

    // Glints: the sun's path on the water, sharpened by treble.
    let sunX = aspect * 0.38;
    let pathW = 0.05 + 0.12 * below;
    let path = exp(-pow((p.x + nrm.x * 0.3 - sunX) / pathW, 2.0)) * smoothstep(0.45, 0.0, below);
    let glint = pow(clamp(0.5 + nrm.y * 2.5 + 0.5 * osNoise(w * 9.0 + t * 0.6), 0.0, 1.0), 10.0);
    glow = vec3<f32>(1.0, 0.65, 0.35) * path * glint * (0.8 + 1.5 * treble);
    glow += film * cover * glint * 0.35 * slick;
    glow += film * sheen.y * 0.45 * slick;
    depth = clamp(0.35 + 0.6 * smoothstep(0.0, 0.45, below), 0.0, 1.0);
    alpha = 1.0;
  }

  // Emissive light (glints) through ACES, added over the base.
  let light = osAces(min(glow, vec3<f32>(8.0)));
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);
  let outColor = vec4<f32>(lit, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  var store = outColor;
  if (coord.x == 0 && coord.y == 0) {
    store = vec4<f32>(mouse.x + 2.0, mouse.y, vel);
  }
  textureStore(dataTextureA, coord, store);
}
