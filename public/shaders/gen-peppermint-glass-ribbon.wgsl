// ═══════════════════════════════════════════════════════════════════
//  Peppermint Glass Ribbon
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): seeds in the glass (mids: bubbles trapped in the core, longer
//         along the pull, each with a dark total-reflection rim and a warm crescent);
//         sugar on the bends (bass, click: frosted sugar settles on the rims where the
//         centre line turns hardest, spreads as it builds, dissolves slowly); molten
//         stretch (held: the held spot of the nearest ribbon glows, necks down and sags,
//         its stripes draw out, and it cools where it was left); stripe sparkle (treble:
//         a travelling sweep of sparkles along the edges of the enamel stripes).
//  Ideas: three pulled-glass candy ribbons, raymarched as twisted slabs in a space
//         warped by an ABC flow (its own curl, so the warp never pinches); colour
//         that lives inside the glass (the refracted ray is stepped through the
//         slab: milk enamel scatters, ruby and emerald cane absorb, and light that
//         crosses thin glass comes out saturated); studio soft boxes that give the
//         crisp Fresnel speculars; the pull (the nearest ribbon is drawn to the
//         pointer on a spring and wound up like taffy); a gloss pulse that runs
//         both ways from a click along the candy spiral.
//  A packing: rows 1 and up: rgb = glint halo (linear light 0..4, before tone
//             mapping), a = ribbon coverage 0..1.
//             Row 0 holds state texels (all values survive rgba16float):
//             (0) = (time fraction, magic, eased pointer x, y in world units);
//             (1 + k) = (pull, pull velocity, wind, wind velocity) for ribbon k;
//             (4) = (bass, mids, treble envelopes, held ease);
//             (5) = (heat of ribbons 0..2, sugar), all 0..1;
//             (6) = (heated x in world units, 0, 0, 0).
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Twist        how tightly the ribbons and their stripes are wound
//    p2 Undulation   size of the waves and of the space warp
//    p3 Gloss        soft-box reflections, glints and their halo
//    p4 Enamel       milk-white opacity against clear coloured glass
//  Pointer: draws the nearest ribbon toward it and twists it; hold to pull harder,
//  wind it up and melt it. Click: a glossy spiral pulse down the ribbons.
//  Audio: bass deepens the undulation (a bounded offset, never a clock speed), mids
//  light the glass from inside and show its bubbles, treble fires the glints and the
//  stripe sparkle, bass shakes sugar onto the bends.
//
//  Space: p = centred storage uv in frame heights, y up on screen (storage row 0 is
//  the bottom); world units are PM_SCALE times that on the plane z = 0.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const PM_TAU: f32 = 6.2831853;
const PM_MAGIC: f32 = 13.75;
const PM_CAM: f32 = 3.2;
const PM_SCALE: f32 = 2.4;
const PM_RIBBONS: i32 = 3;
const PM_CLICKS: u32 = 3u;
const PM_STEPS: i32 = 54;
const PM_WIDTH: f32 = 0.31;
const PM_THICK: f32 = 0.062;
const PM_KEY: vec3<f32> = vec3<f32>(-0.4745, 0.7117, 0.5180);

// Set once at the top of main, read by the distance field.
var<private> pmTime: f32;
var<private> pmTwist: f32;
var<private> pmWave: f32;
var<private> pmWarp: f32;
var<private> pmPointer: vec2<f32>;
var<private> pmPull: array<vec2<f32>, 3>;      // (pull, wind)
var<private> pmHeat: vec3<f32>;                // how molten each ribbon is, 0..1
var<private> pmHot: f32;                       // where along x it was heated
var<private> pmMolten: bool;
var<private> pmPulse: array<vec3<f32>, 3>;     // (origin x, front distance, strength)
var<private> pmPulses: i32;

fn pmAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn pmHash(p: vec2<f32>) -> f32 {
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

fn pmNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = pmHash(i);
  let b = pmHash(i + vec2<f32>(1.0, 0.0));
  let c = pmHash(i + vec2<f32>(0.0, 1.0));
  let d = pmHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn pmState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

// Centre line of ribbon k at x, before the pointer pulls on it: (y, z).
fn pmLine(k: i32, x: f32, t: f32, wave: f32) -> vec2<f32> {
  let fk = f32(k);
  let a = x * (0.95 + 0.17 * fk) + t * (0.33 - 0.06 * fk) + fk * 2.2;
  let b = x * (1.7 - 0.2 * fk) - t * 0.21 + fk * 4.1;
  return vec2<f32>((fk - 1.0) * 0.72 + wave * (sin(a) + 0.35 * sin(b)), wave * (1.1 * cos(a * 0.9 + 1.0) + 0.3 * sin(b)) - 0.12 * fk);
}

fn pmNear(x: f32) -> f32 {
  let d = (x - pmPointer.x) / 0.85;
  return exp(-d * d);
}

fn pmPulseAt(x: f32) -> f32 {
  var s = 0.0;
  for (var i = 0; i < pmPulses; i++) {
    let c = pmPulse[i];
    let d = (abs(x - c.x) - c.y) / 0.2;
    s += c.z * exp(-d * d);
  }
  return min(s, 1.5);
}

// How soft ribbon k is at x.
fn pmSoft(k: i32, x: f32) -> f32 {
  let d = (x - pmHot) / 0.42;
  return pmHeat[k] * exp(-d * d);
}

// ABC flow: a field equal to its own curl, used as a displacement.
fn pmCurl(p: vec3<f32>) -> vec3<f32> {
  let q = p * 1.35 + vec3<f32>(0.0, pmTime * 0.17, pmTime * 0.11);
  let s = sin(q);
  let c = cos(q);
  return p + pmWarp * vec3<f32>(s.z + c.y, s.x + c.z, s.y + c.x);
}

fn pmWind(k: i32, x: f32, near: f32) -> f32 {
  return x * pmTwist * (1.0 + 0.14 * f32(k)) + pmTime * 0.24 + f32(k) * 1.3 + pmPull[k].y * near;
}

// Point in the frame of ribbon k: (along, across, through), for a warped point q.
fn pmFrame(k: i32, q: vec3<f32>, near: f32) -> vec3<f32> {
  var c = pmLine(k, q.x, pmTime, pmWave);
  if (pmMolten) {
    c.x -= 0.13 * pmSoft(k, q.x);   // soft glass sags
  }
  let r = q.yz - c - vec2<f32>(pmPull[k].x * near, abs(pmPull[k].x) * near * 0.25);
  let w = pmWind(k, q.x, near);
  let cw = cos(w);
  let sw = sin(w);
  return vec3<f32>(q.x, r.x * cw + r.y * sw, r.y * cw - r.x * sw);
}

// Distance to the glass, and which ribbon is nearest.
fn pmMap(p: vec3<f32>) -> vec2<f32> {
  let q = pmCurl(p);
  let near = pmNear(q.x);
  let swell = 0.028 * pmPulseAt(q.x);
  var best = vec2<f32>(1e3, 0.0);
  for (var k = 0; k < PM_RIBBONS; k++) {
    let f = pmFrame(k, q, near);
    // Lens-shaped section: thicker down the middle, with fire-polished edges.
    let thick = PM_THICK * (1.0 - 0.35 * min(f.y * f.y / (PM_WIDTH * PM_WIDTH), 1.0)) + swell;
    var e = abs(f.yz) - vec2<f32>(PM_WIDTH - 0.05 + swell, max(thick - 0.045, 0.004));
    if (pmMolten) {
      // Pulled glass necks down: narrower, and a little thinner.
      let soft = pmSoft(k, q.x);
      let wide = PM_WIDTH * (1.0 - 0.5 * soft);
      let lean = PM_THICK * (1.0 - 0.2 * soft) * (1.0 - 0.35 * min(f.y * f.y / (wide * wide), 1.0)) + swell;
      e = abs(f.yz) - vec2<f32>(wide - 0.05 + swell, max(lean - 0.045, 0.004));
    }
    let d = length(max(e, vec2<f32>(0.0))) + min(max(e.x, e.y), 0.0) - 0.045;
    if (d < best.x) {
      best = vec2<f32>(d, f32(k));
    }
  }
  return best;
}

fn pmNormal(p: vec3<f32>, h: f32) -> vec3<f32> {
  let e = vec2<f32>(1.0, -1.0) * h;
  return normalize(e.xyy * pmMap(p + e.xyy).x + e.yyx * pmMap(p + e.yyx).x + e.yxy * pmMap(p + e.yxy).x + e.xxx * pmMap(p + e.xxx).x);
}

// The studio the glass mirrors: two soft boxes, a rim strip and a string of small lamps.
fn pmStudio(r: vec3<f32>, glint: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.012, 0.03, 0.03), vec3<f32>(0.04, 0.07, 0.12), smoothstep(-0.4, 0.9, r.y));
  let k = vec2<f32>(dot(r, vec3<f32>(0.80, 0.0, 0.6)), dot(r, vec3<f32>(-0.34, 0.83, 0.44)));
  let box1 = smoothstep(0.30, 0.25, abs(k.x + 0.25)) * smoothstep(0.62, 0.68, k.y) * smoothstep(0.008, 0.022, abs(k.x + 0.25));
  let box2 = smoothstep(0.13, 0.1, abs(r.x - 0.72)) * smoothstep(0.62, 0.55, abs(r.y - 0.12)) * step(0.0, r.z);
  let strip = smoothstep(0.07, 0.045, abs(r.y + 0.62)) * smoothstep(0.9, 0.7, abs(r.x));
  c += vec3<f32>(1.0, 0.97, 0.93) * 2.6 * box1 + vec3<f32>(0.72, 0.86, 1.0) * 1.1 * box2 + vec3<f32>(1.0, 0.55, 0.28) * 0.5 * strip;
  let a = atan2(r.x, r.z) * 2.5464791;
  let lamp = vec2<f32>(fract(a) - 0.5, (r.y - 0.18 - 0.05 * cos(floor(a) * 2.1)) * 2.6);
  c += vec3<f32>(1.0, 0.82, 0.5) * exp(-dot(lamp, lamp) / 0.004) * (1.2 + 3.5 * glint);
  return c;
}

// Where a point sits in the candy pattern, 0..1 across one repeat of the stripes.
fn pmStripe(f: vec3<f32>, k: i32) -> f32 {
  let u1 = f.y / PM_WIDTH;
  let v = f.z / PM_THICK;
  // Diagonal candy stripes, swirled a little through the depth and by the pull of the glass.
  let swirl = 0.06 * sin(f.x * 2.3 + u1 * 2.2) + 0.018 * sin(f.x * 6.1 - u1 * 4.0 + v * 1.5);
  return fract(f.x * (0.62 + 0.22 * pmTwist) + u1 * 0.42 + v * 0.05 + swirl + f32(k) * 0.37);
}

// The pattern rides on the glass: undo the necking, and draw the stripes out along the pull.
fn pmUnpull(f: vec3<f32>, k: i32) -> vec3<f32> {
  let soft = pmSoft(k, f.x);
  return vec3<f32>(f.x - 0.55 * soft * (f.x - pmHot), f.y / (1.0 - 0.5 * soft), f.z / (1.0 - 0.2 * soft));
}

// ── Idea 1: bubbles in the core, met by the ray f0 + d * s in the ribbon's frame.
// x = warm crescent, y = dark rim, z = hot spot.
fn pmSeeds(f0: vec3<f32>, d: vec3<f32>, key: vec2<f32>, k: i32) -> vec3<f32> {
  let cell = vec2<f32>(0.105, 0.066);
  let toMid = clamp(-f0.z / select(d.z, -1e-3, abs(d.z) < 1e-3), 0.0, 0.12);
  let g = (f0.xy + d.xy * toMid) / cell;
  let lo = floor(g - 0.5);
  var out = vec3<f32>(0.0);
  for (var j = 0; j < 4; j++) {
    let id = lo + vec2<f32>(f32(j & 1), f32(j >> 1));
    let h = pmHash(id + vec2<f32>(f32(k) * 57.0, 11.0));
    if (h < 0.58) {
      continue;
    }
    let h2 = pmHash(id + vec2<f32>(3.0, f32(k) * 23.0 + 90.0));
    let b = vec3<f32>((id + 0.18 + 0.64 * vec2<f32>(h2, fract(h * 17.0))) * cell, (fract(h2 * 13.0) - 0.5) * PM_THICK * 0.8);
    if (abs(b.y) > PM_WIDTH * 0.8) {
      continue;
    }
    let rad = 0.0075 + 0.013 * (h - 0.5) * (0.6 + h2);
    // Pulled glass draws its bubbles out along the ribbon.
    let m = vec3<f32>(0.42, 1.0, 1.0);
    let rel = (f0 - b) * m;
    let dm = d * m;
    let s = -dot(rel, dm) / max(dot(dm, dm), 1e-5);
    if (s <= 0.0) {
      continue;
    }
    let v = (rel + dm * s) / rad;
    let l = length(v);
    if (l < 1.25) {
      let inB = 1.0 - smoothstep(0.85, 1.25, l);
      let lit = dot(v.yz, key);
      out.x += inB * smoothstep(0.45, 0.95, l) * smoothstep(0.1, 0.8, -lit);
      out.y += inB * smoothstep(0.35, 0.95, l) * smoothstep(-0.2, 0.7, lit);
      let hot = v.yz - key * 0.5;
      out.z += inB * exp(-(dot(hot, hot) + v.x * v.x) / 0.09);
    }
  }
  return min(out, vec3<f32>(1.0));
}

// Cane colour inside the glass: rgb and how opaque it is. f = ribbon frame.
fn pmCane(f: vec3<f32>, k: i32, enamel: f32) -> vec4<f32> {
  let u1 = f.y / PM_WIDTH;
  let v = f.z / PM_THICK;
  let s = pmStripe(f, k);
  let soft = 0.022;
  let ruby = smoothstep(0.0, soft, s) * smoothstep(0.36, 0.36 - soft, s);
  let thin = smoothstep(0.80, 0.80 + soft, s) * smoothstep(0.835 + soft, 0.835, s);
  let mint = smoothstep(0.55, 0.55 + soft, s) * smoothstep(0.69, 0.69 - soft, s);
  // One ribbon in three is a wintergreen cane: the two dyes trade places.
  let green = f32(k == 1);
  let red = clamp(mix(ruby + thin, mint, green), 0.0, 1.0);
  let grn = clamp(mix(mint, ruby + thin, green), 0.0, 1.0);
  let milk = clamp(1.0 - red - grn, 0.0, 1.0);
  let streak = 0.93 + 0.07 * sin(u1 * 26.0 + 2.0 * sin(f.x * 1.7));
  let c = vec3<f32>(0.80, 0.012, 0.028) * red + vec3<f32>(0.006, 0.42, 0.17) * grn + vec3<f32>(0.90, 0.88, 0.83) * milk * streak;
  // The dye sits in a core; a clear skin and clear edges are left around it.
  let core = smoothstep(1.02, 0.7, abs(v)) * smoothstep(0.97, 0.86, abs(u1));
  let a = ((red + grn) * mix(0.14, 0.4, enamel) + milk * mix(0.05, 0.72, enamel)) * core;
  return vec4<f32>(c, a);
}

// Winter evening behind the glass: pine dark, lamps far out of focus, slow snow.
fn pmBackdrop(p: vec2<f32>, t: f32, mids: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.010, 0.020, 0.024), vec3<f32>(0.004, 0.007, 0.020), smoothstep(-0.5, 0.5, p.y));
  c += vec3<f32>(0.030, 0.006, 0.012) * exp(-dot(p - vec2<f32>(-0.45, -0.2), p - vec2<f32>(-0.45, -0.2)) * 4.0);
  c += vec3<f32>(0.004, 0.026, 0.020) * exp(-dot(p - vec2<f32>(0.5, 0.18), p - vec2<f32>(0.5, 0.18)) * 4.0);
  for (var i = 0; i < 9; i++) {
    let fi = f32(i);
    let h = pmHash(vec2<f32>(fi, 4.2));
    let h2 = pmHash(vec2<f32>(fi, 8.9));
    let pos = vec2<f32>((fi - 4.0) * 0.23 + 0.1 * (h - 0.5), (h2 - 0.5) * 0.85) + 0.012 * vec2<f32>(sin(t * 0.2 + fi), cos(t * 0.17 + fi * 2.0));
    let rad = 0.03 + 0.045 * h;
    let d = length(p - pos);
    let disc = smoothstep(rad, rad * 0.88, d) * (0.55 + 0.45 * smoothstep(rad * 0.4, rad, d));
    let hue = mix(vec3<f32>(1.0, 0.55, 0.2), select(vec3<f32>(0.15, 0.8, 0.45), vec3<f32>(1.0, 0.12, 0.12), (i & 1) == 0), 0.75);
    c += hue * disc * (0.03 + 0.035 * h2) * (1.0 + 0.5 * mids);
  }
  for (var i = 0; i < 2; i++) {
    let fi = f32(i);
    let sc = 9.0 + 8.0 * fi;
    let g = p * sc + vec2<f32>(0.5 * sin(t * 0.3 + p.y * 3.0 + fi), t * (0.35 + 0.2 * fi));
    let id = floor(g);
    let h = pmHash(id + vec2<f32>(fi * 9.0, 1.0));
    let o = 0.3 + 0.4 * vec2<f32>(h, pmHash(id + vec2<f32>(3.0, 21.0)));
    let d = length(fract(g) - o);
    c += vec3<f32>(0.6, 0.75, 0.95) * smoothstep(0.1, 0.02, d) * step(0.45, h) * 0.05;
  }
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
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);
  let t = u.config.x;

  let twistAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let waveAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let gloss = clamp(u.zoom_params.z, 0.0, 1.0);
  let enamel = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let pointer = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0) * PM_SCALE;
  let down = u.zoom_config.w > 0.5;

  // ── State from last frame, eased for this one. Every pixel does the same small sum.
  let s0 = pmState(0);
  let live = abs(s0.y - PM_MAGIC) < 0.01;
  let dt = select(0.0, min(fract(fract(t) - s0.x + 1.0), 0.1), live);
  let s4 = select(vec4<f32>(0.0), clamp(pmState(4), vec4<f32>(0.0), vec4<f32>(2.0)), live);
  let rise = vec3<f32>(1.0) - exp(-dt * select(vec3<f32>(3.0, 3.0, 7.0), vec3<f32>(11.0, 11.0, 30.0), bands > s4.xyz));
  let env = s4.xyz + (bands - s4.xyz) * rise;
  let held = s4.w + (select(0.0, 1.0, down) - s4.w) * (1.0 - exp(-dt * 6.0));
  let eased = select(pointer, mix(clamp(s0.zw, vec2<f32>(-8.0), vec2<f32>(8.0)), pointer, 1.0 - exp(-dt * 9.0)), live);

  pmTime = t;
  pmTwist = mix(0.35, 2.6, twistAmt);
  pmWave = mix(0.06, 0.34, waveAmt) + 0.10 * min(env.x, 1.5);
  pmWarp = mix(0.02, 0.12, waveAmt);
  pmPointer = eased;

  // Which ribbon does the pointer own? The one whose unpulled line is closest.
  var owner = 0;
  var gap = 1e3;
  for (var k = 0; k < PM_RIBBONS; k++) {
    let g = abs(pointer.y - pmLine(k, pointer.x, t, pmWave).x);
    if (g < gap) {
      gap = g;
      owner = k;
    }
  }
  var springs: array<vec4<f32>, 3>;
  for (var k = 0; k < PM_RIBBONS; k++) {
    var s = select(vec4<f32>(0.0), clamp(pmState(k + 1), vec4<f32>(-12.0), vec4<f32>(12.0)), live);
    var goal = vec2<f32>(0.0);
    if (k == owner) {
      let reach = pointer.y - pmLine(k, pointer.x, t, pmWave).x;
      goal = vec2<f32>(clamp(reach, -1.0, 1.0) * mix(0.5, 0.95, held), mix(0.7, 2.6, held));
    }
    for (var h = 0; h < 2; h++) {
      s.y += ((goal.x - s.x) * 38.0 - s.y * 6.0) * dt * 0.5;
      s.x += s.y * dt * 0.5;
      s.w += ((goal.y - s.z) * 14.0 - s.w * 4.2) * dt * 0.5;
      s.z += s.w * dt * 0.5;
    }
    springs[k] = clamp(s, vec4<f32>(-1.4, -12.0, -3.2, -12.0), vec4<f32>(1.4, 12.0, 3.2, 12.0));
    pmPull[k] = springs[k].xz;
  }

  // Idea 3: the held spot of the pulled ribbon heats up, and cools slowly where it was left.
  let s5 = select(vec4<f32>(0.0), clamp(pmState(5), vec4<f32>(0.0), vec4<f32>(1.0)), live);
  var hotX = select(0.0, clamp(pmState(6).x, -8.0, 8.0), live);
  let anyHeat = max(s5.x, max(s5.y, s5.z));
  if (down && live) {
    hotX = select(mix(hotX, eased.x, 1.0 - exp(-dt * 3.5)), eased.x, anyHeat < 0.02);
  }
  pmHeat = max(s5.xyz * exp(-dt * 0.5) - 0.02 * dt, vec3<f32>(0.0));
  if (down && live) {
    pmHeat[owner] = min(s5[owner] + (1.0 - s5[owner]) * (1.0 - exp(-dt * 1.1)), 1.0);
  }
  pmHot = hotX;
  pmMolten = anyHeat > 0.0 || pmHeat[owner] > 0.0;
  // Idea 2: bass shakes sugar on, and so does a click; it dissolves over some ten seconds.
  var sugar = s5.w + (1.0 - s5.w) * (1.0 - exp(-dt * 0.7 * smoothstep(0.2, 1.0, env.x)));

  // Click pulses.
  pmPulses = 0;
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < min(n, PM_CLICKS); i++) {
    let ri = n - 1u - i;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start > 0.0 && age >= 0.0 && age < 3.2) {
      let cx = (genRippleUv(ri).x - 0.5) * aspect * PM_SCALE;
      pmPulse[pmPulses] = vec3<f32>(cx, age * 1.9, smoothstep(0.0, 0.08, age) * (1.0 - smoothstep(1.8, 3.2, age)));
      pmPulses += 1;
      sugar += (1.0 - sugar) * (1.0 - exp(-dt * 2.2 * (1.0 - smoothstep(0.2, 0.6, age))));
    }
  }

  sugar = max(sugar * exp(-dt * 0.08) - 0.012 * dt, 0.0);

  // ── March to the glass. `edge` keeps the closest pass in pixels, for a soft outline.
  let ro = vec3<f32>(0.0, 0.0, PM_CAM);
  let rd = normalize(vec3<f32>(p * PM_SCALE, -PM_CAM));
  let pix = PM_SCALE / (dimsF.y * PM_CAM);
  var dist = 1.7;
  var edge = 1e3;
  var edgeAt = dist;
  var hit = false;
  for (var i = 0; i < PM_STEPS; i++) {
    let m = pmMap(ro + rd * dist).x;
    let ratio = m / (pix * dist);
    if (ratio < edge) {
      edge = ratio;
      edgeAt = dist;
    }
    if (ratio < 0.4) {
      hit = true;
      break;
    }
    dist += max(m * 0.62, 0.004);
    if (dist > 5.4) {
      break;
    }
  }
  var cover = select(1.0 - smoothstep(0.4, 1.6, edge), 1.0, hit);
  let at = select(edgeAt, dist, hit);

  let back = pmBackdrop(p, t, env.y);
  var col = back;
  var glint = vec3<f32>(0.0);
  if (cover > 0.0) {
    let pos = ro + rd * at;
    let nrm = pmNormal(pos, max(pix * at, 0.0025));
    let q = pmCurl(pos);
    let near = pmNear(q.x);
    let k = i32(pmMap(pos).y);
    let ndv = clamp(-dot(nrm, rd), 0.0, 1.0);
    let pulse = pmPulseAt(q.x);
    // The pulse swells the slab; keep the cane pattern in step with the thicker glass.
    let squeeze = PM_THICK / (PM_THICK + 0.028 * pulse);

    // Light reaching this spot through the glass, and shade from the other ribbons.
    let thin = smoothstep(-0.05, 0.13, pmMap(pos - nrm * 0.05 + PM_KEY * 0.17).x);
    let open = smoothstep(-0.02, 0.22, pmMap(pos + nrm * 0.03 + PM_KEY * 0.28).x);
    let occ = clamp(0.35 + pmMap(pos + nrm * 0.16).x * 4.2, 0.0, 1.0);
    let diff = clamp(dot(nrm, PM_KEY) * 0.6 + 0.4, 0.0, 1.0) * mix(0.35, 1.0, open);
    let behind = pow(clamp(dot(rd, PM_KEY) * 0.5 + 0.62, 0.0, 1.0), 2.0) * thin;

    // Step the refracted ray through the slab.
    let inside = refract(rd, nrm, 0.67);
    var through = vec3<f32>(1.0);
    var body = vec3<f32>(0.0);
    let stepLen = 0.019;
    let jitter = fract(52.9829189 * fract(dot(vec2<f32>(coord), vec2<f32>(0.06711056, 0.00583715))));
    for (var i = 0; i < 7; i++) {
      let ip = pos + inside * (stepLen * (f32(i) + jitter));
      let iq = pmCurl(ip);
      var f = pmFrame(k, iq, pmNear(iq.x)) * vec3<f32>(1.0, 1.0, squeeze);
      var ember = 0.0;
      if (pmMolten) {
        ember = pmSoft(k, f.x);
        f = pmUnpull(f, k);
      }
      let into = PM_THICK * 1.15 - abs(f.z);
      if (into < 0.0) {
        break;
      }
      let c = pmCane(f, k, enamel);
      let deep = f32(i) / 7.0;
      // Scattered light turns warmer and more saturated the deeper it has been.
      let tint = pow(max(c.rgb, vec3<f32>(0.001)), vec3<f32>(1.0 + 0.5 * deep));
      let light = vec3<f32>(1.0, 0.96, 0.9) * diff * (1.0 - 0.4 * deep) * 1.15 + vec3<f32>(1.0, 0.8, 0.62) * behind * 0.9
                + vec3<f32>(0.14, 0.18, 0.25) * occ + vec3<f32>(1.0, 0.75, 0.55) * 0.35 * env.y;
      body += through * tint * light * c.a;
      if (ember > 0.0) {
        // Hot glass shines from its whole depth: dull red first, orange where it is hottest.
        body += through * mix(vec3<f32>(0.5, 0.05, 0.01), vec3<f32>(1.5, 0.5, 0.09), ember) * ember * ember * 0.5;
      }
      through *= 1.0 - c.a;
      through *= mix(vec3<f32>(1.0), clamp(c.rgb * 1.5 + 0.12, vec3<f32>(0.0), vec3<f32>(1.0)), 0.3);
    }
    // Bubbles in the core. Milk hides them, clear cane shows them best.
    var seedHot = vec3<f32>(0.0);
    let seedAmt = smoothstep(0.03, 0.5, env.y);
    if (seedAmt > 0.0) {
      let q1 = pmCurl(pos + inside * 0.08);
      let f0 = pmFrame(k, q, near) * vec3<f32>(1.0, 1.0, squeeze);
      let f1 = pmFrame(k, q1, pmNear(q1.x)) * vec3<f32>(1.0, 1.0, squeeze);
      let w = pmWind(k, q.x, near);
      let key = normalize(vec2<f32>(PM_KEY.y * cos(w) + PM_KEY.z * sin(w), PM_KEY.z * cos(w) - PM_KEY.y * sin(w)));
      let seed = pmSeeds(f0, (f1 - f0) / 0.08, key, k) * seedAmt * mix(0.45, 1.0, clamp(dot(through, vec3<f32>(0.33)) * 1.6, 0.0, 1.0));
      body *= 1.0 - 0.6 * seed.y;
      seedHot = vec3<f32>(1.0, 0.68, 0.32) * (seed.x * 0.9 + seed.z * 2.4) * (0.6 + 0.5 * min(env.y, 1.2));
      body += seedHot;
    }
    // What is left of the ray shows the evening, bent by the glass.
    let bent = pmBackdrop(p + inside.xy * 0.22 - rd.xy * 0.22, t, env.y);
    body += through * (bent * 1.8 + vec3<f32>(0.03, 0.05, 0.07) + vec3<f32>(0.25, 0.3, 0.34) * pow(1.0 - ndv, 2.0));

    // Clear coat.
    let fres = 0.045 + 0.955 * pow(1.0 - ndv, 4.5);
    let refl = reflect(rd, nrm);
    let g = gloss * (0.6 + 0.9 * min(env.z, 1.5));
    let mirror = pmStudio(refl, g) * mix(0.35, 1.0, open * 0.5 + occ * 0.5);
    let coat = mirror * (fres + 0.06) * mix(0.4, 4.2, gloss);
    // Second image from the far wall of the slab, dimmer and tinted.
    let deepRefl = pmStudio(reflect(rd, normalize(nrm + vec3<f32>(0.14, -0.2, 0.0))), 0.0) * through * 0.3 * gloss;
    let hot = pow(max(dot(refl, PM_KEY), 0.0), mix(60.0, 420.0, gloss)) * mix(0.3, 3.2, gloss) * mix(0.3, 1.0, open);
    var glass = body * (1.0 - fres) + coat + deepRefl + vec3<f32>(1.0, 0.98, 0.95) * hot * (1.0 + 1.4 * env.z);
    glint = vec3<f32>(1.0, 0.97, 0.92) * hot * (0.7 + 1.6 * env.z) + max(coat - vec3<f32>(0.55), vec3<f32>(0.0)) * 0.5;

    glint += seedHot * 0.25;

    // Idea 4: sparkles run along the edges of the enamel stripes.
    if (env.z > 0.0) {
      let f = pmUnpull(pmFrame(k, q, near), k);
      let st = pmStripe(f, k);
      let off = min(min(min(abs(st - 0.36), abs(st - 0.55)), min(abs(st - 0.69), abs(st - 0.8175))), min(st, 1.0 - st));
      let line = exp(-off * off / 0.00032);
      let sweep = pow(0.5 + 0.5 * cos((f.x * 0.42 - t * 0.62) * PM_TAU + f32(k) * 2.1), 5.0);
      let g = f.xy * 46.0;
      let id = floor(g);
      let h = pmHash(id + vec2<f32>(f32(k) * 31.0, 7.0));
      let o = fract(g) - 0.3 - 0.4 * vec2<f32>(h, fract(h * 23.0));
      // Never thinner than about a pixel, so they do not crawl.
      let size = max(0.0045, pix * at * 1.0) * 46.0;
      let tw = pow(0.5 + 0.5 * sin(t * (3.0 + 4.0 * h) + h * 80.0), 3.0);
      let ray = exp(-dot(o, o) / (size * size)) + 0.5 * (exp(-abs(o.x) / (size * 0.5)) * exp(-abs(o.y) / (size * 2.2)) + exp(-abs(o.y) / (size * 0.5)) * exp(-abs(o.x) / (size * 2.2)));
      let fire = line * (0.1 + sweep) * min(env.z, 1.5) * mix(0.5, 1.0, gloss);
      let sparkle = vec3<f32>(1.0, 0.95, 0.88) * fire * (ray * step(0.35, h) * tw * 3.0 + 0.22 * sweep);
      glass += sparkle;
      glint += sparkle * 0.8;
    }

    // Idea 2: sugar on the rims, first where the centre line bends hardest.
    if (sugar > 0.0) {
      let f = pmUnpull(pmFrame(k, q, near), k);
      let e = 0.25;
      let turn = length(pmLine(k, q.x + e, t, pmWave) + pmLine(k, q.x - e, t, pmWave) - 2.0 * pmLine(k, q.x, t, pmWave)) / (e * e);
      let rate = 0.95 + 0.17 * f32(k);
      let bend = turn / (pmWave * rate * rate);
      let rim = abs(f.y) / PM_WIDTH;
      let skin = vec2<f32>(f.x, f.y + f.z * 1.7);
      let clump = 0.6 * pmNoise(skin * 13.0) + 0.4 * pmNoise(skin * 41.0);
      let lay = smoothstep(0.0, 0.28, (bend - 1.0) * 0.6 + (rim - 1.0) * 1.0 + (clump - 0.5) * 0.7 + 0.5 * sugar - 0.05);
      let g = skin * 85.0;
      let h = pmHash(floor(g) + vec2<f32>(5.0, f32(k) * 13.0));
      let o = length(fract(g) - 0.36 - 0.28 * vec2<f32>(fract(h * 19.0), fract(h * 43.0)));
      // Loose grains at the border, a frosted crust where it is thick.
      let grain = clamp(lay * 1.7 - h * 0.9, 0.0, 1.0) * mix(smoothstep(0.55, 0.2, o), 1.0, lay * 0.35);
      let facet = pow(0.5 + 0.5 * sin(h * 90.0 + dot(refl, vec3<f32>(31.0, 23.0, 17.0))), 24.0);
      let sugarC = vec3<f32>(0.80, 0.86, 0.94) * (diff * (0.55 + 0.45 * h) + 0.22 * occ) + vec3<f32>(1.0, 0.98, 0.94) * facet * 1.5 * (0.3 + open);
      let crust = grain * min(sugar * 3.0, 1.0) * 0.85 * (1.0 - pmSoft(k, q.x));
      glass = mix(glass, sugarC, crust);
      glint = mix(glint, vec3<f32>(1.0, 0.98, 0.94) * facet * 0.4, crust);
    }

    // The click pulse: a bright turn of the candy spiral that slides along the ribbon.
    if (pulse > 0.002) {
      let f = pmFrame(k, q, near);
      let lead = 0.5 + 0.5 * cos((f.x * 3.4 + f.y / PM_WIDTH * 0.5 + sign(f.z) * 0.25) * PM_TAU - t * 5.0);
      let band = pulse * pow(lead, 3.0);
      let warm = mix(vec3<f32>(1.0, 0.93, 0.85), pmCane(f, k, 1.0).rgb * 2.2, 0.45);
      glass += warm * (band * 1.25 + pulse * 0.22);
      glint += warm * band * 0.55;
    }
    // Distance haze keeps the far turns behind the near ones.
    let haze = smoothstep(3.0, 4.6, at) * 0.45;
    glass = mix(glass, back * 1.5, haze);
    glint *= 1.0 - haze;
    col = mix(col, glass, cover);
    glint *= cover;
  }

  // ── Glint halo: highlights spread a little and fade, kept in A.
  let wide = max(i32(round(dimsF.y / 200.0)), 1);
  var halo = vec3<f32>(0.0);
  if (live) {
    let lo = vec2<i32>(0, 1);
    let hi = dimsI - 1;
    var ring = textureLoad(dataTextureC, clamp(coord + vec2<i32>(wide, 0), lo, hi), 0).rgb;
    ring += textureLoad(dataTextureC, clamp(coord - vec2<i32>(wide, 0), lo, hi), 0).rgb;
    ring += textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, wide), lo, hi), 0).rgb;
    ring += textureLoad(dataTextureC, clamp(coord - vec2<i32>(0, wide), lo, hi), 0).rgb;
    let self0 = textureLoad(dataTextureC, clamp(coord, lo, hi), 0).rgb;
    halo = clamp(mix(self0, ring * 0.25, 0.72), vec3<f32>(0.0), vec3<f32>(4.0)) * exp(-dt * 7.5);
  }
  halo = clamp(halo + min(glint, vec3<f32>(3.0)) * 0.16, vec3<f32>(0.0), vec3<f32>(4.0));
  col += halo * mix(0.1, 0.55, gloss);

  // ── Display.
  let hdr = min(col, vec3<f32>(6.0));
  let rgb = pmAces(hdr * 0.92);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(cover, 0.25 + 1.6 * lum), 0.0, 1.0);
  let depth = mix(0.04, clamp((5.4 - at) / 3.7, 0.1, 1.0), cover);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(halo, cover);
  if (coord.y == 0) {
    stored = vec4<f32>(0.0);
    if (coord.x == 0) {
      stored = vec4<f32>(fract(t), PM_MAGIC, eased);
    } else if (coord.x <= PM_RIBBONS) {
      stored = springs[coord.x - 1];
    } else if (coord.x == 4) {
      stored = vec4<f32>(env, held);
    } else if (coord.x == 5) {
      stored = vec4<f32>(pmHeat, sugar);
    } else if (coord.x == 6) {
      stored = vec4<f32>(hotX, 0.0, 0.0, 0.0);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
