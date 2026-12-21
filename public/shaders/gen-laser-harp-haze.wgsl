// ═══════════════════════════════════════════════════════════════════════════════
//  gen-laser-harp-haze
//
//  Category: generative
//  Created: 2026-12-13
//  Upgraded: 2026-12-13, 2026-12-21
//  Ideas: travelling pluck; per-third bass / mids / treble; click and segment strum; held-pointer pick;
//         decaying haze smear; plucked standing wave (each string is drawn along its displaced curve, two
//         modes weighted by the pluck point, a fundamental per string that rises an octave across the harp,
//         a 1.4 s ring-down and a glow that swells into the blurred spindle; a click or the segment hit
//         strums the harp left to right, a pointer cutting a beam plucks that string where it crosses, and
//         neighbours pick up a delayed share of the second mode); haze-pocket scatter beads (a drifting
//         dense-haze field lights beads on the beam where a pocket crosses it, each a white-hot core with a
//         thin chromatic diffraction ring); bass billow (the fog read is advected along a rising, curling
//         field, and bass blooms the haze inside the pockets)
//
//  A laser harp in haze. Strings fan from a neck to a wide bridge. A pluck
//  travels each string on a fixed clock; bass, mids, and treble brighten
//  every third string, and a click or the 10 s segment hit strums them all.
//  The fog is the previous frame's glow, decayed, so a pluck leaves a smear.
//  With no picture bound, the harp stands on a dark stage. Face Radius
//  defaults to 0 and only the beams obey it.
//
//  A packing (pre-ACES): rgb is the haze smear, not tone-mapped. a is 1 on fog texels.
//  Texel (0,0) = (face centre, 1, 0). Texel (1,0) = (previous pointer x, y, down, tag 0.4217).
//  Texels (2..10,0) = (pluck time, amplitude, pluck point, tag 0.4217), one per string. Those eleven
//  texels carry no fog (a single row at the frame edge).
//  Display on writeTexture is ACES'd. Silence still has the traveling pluck.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const TAU: f32 = 6.2831853;
const PLUCK_TAG: f32 = 0.4217;
const PLUCK_NONE: f32 = -1000.0;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn distSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let ab = b - a;
  let s = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - (a + ab * s));
}

fn alongSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let ab = b - a;
  return clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
}

fn stage(p: vec2<f32>) -> vec3<f32> {
  var col = mix(vec3<f32>(0.01, 0.012, 0.03), vec3<f32>(0.04, 0.02, 0.015), smoothstep(0.2, 0.95, p.y));
  if (p.y > 0.78) {
    let board = 0.85 + 0.15 * sin(p.x * 40.0);
    col = vec3<f32>(0.07, 0.045, 0.03) * board;
  }
  let spot = exp(-length((p - vec2<f32>(0.5, 0.42)) * vec2<f32>(1.1, 1.6)) * 2.4);
  col += vec3<f32>(0.18, 0.1, 0.05) * spot;
  return col;
}

// Dense-haze pockets, 0..1: a slow drifting, domain-warped sine field (cheap, and smooth enough for blobs
// that drift). Bass is a bounded offset to the drift, not a multiplier on time.
fn pockets(p: vec2<f32>, t: f32, bass: f32) -> f32 {
  let q = p * vec2<f32>(3.2, 4.4) + vec2<f32>(t * 0.03 + 0.35 * bass, -t * 0.045 - 0.25 * bass);
  let n = 0.5 + 0.28 * sin(q.x * 1.9 + 1.7 * sin(q.y * 1.1 + 0.4)) + 0.22 * sin(q.y * 2.3 + 1.3 * sin(q.x * 1.7 + 2.1));
  return smoothstep(0.42, 0.85, n);
}

// Fog from last frame. The eleven state texels on row 0 carry no fog.
fn fogAt(p: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let c = clamp(p, vec2<i32>(0), dims - vec2<i32>(1));
  let isState = c.y == 0 && c.x <= 10;
  return select(textureLoad(dataTextureC, c, 0).rgb, vec3<f32>(0.0), isState);
}

// Exact loads, bilinear by hand (no filtering on the float history). pf is in pixels.
fn fogBilinear(pf: vec2<f32>, dims: vec2<i32>) -> vec3<f32> {
  let q = pf - vec2<f32>(0.5);
  let i0 = vec2<i32>(floor(q));
  let fr = q - floor(q);
  let a = mix(fogAt(i0, dims), fogAt(i0 + vec2<i32>(1, 0), dims), fr.x);
  let b = mix(fogAt(i0 + vec2<i32>(0, 1), dims), fogAt(i0 + vec2<i32>(1, 1), dims), fr.x);
  return mix(a, b, fr.y);
}

// Two modes of a plucked string: x = displacement, y = its envelope, in screen units. v is the position
// along the string (0 neck .. 1 bridge), vm the pluck point, f1 the fundamental in Hz. The pluck point sets
// the mode weights (sin(n pi vm) / n^2); mode 1 rings 0.9 s, mode 2 rings 0.56 s. mode1 = 0 leaves only the
// second mode (sympathetic pick-up). tau is the time since the pluck; before it (tau < 0) nothing moves.
fn stringWave(v: f32, tau: f32, a0: f32, vm: f32, f1: f32, mode1: f32) -> vec2<f32> {
  // not yet plucked, or rung out (the slower mode is under 0.4 % after 5 s): nothing moves
  if (tau < 0.0 || tau > 5.0 || a0 <= 0.0) {
    return vec2<f32>(0.0);
  }
  let tt = max(tau, 0.0);
  let on = smoothstep(0.0, 0.02, tau);
  let w1 = sin(3.14159265 * vm) * mode1;
  let w2 = 0.25 * sin(TAU * vm);
  let e1 = exp(-tt / 0.9);
  let e2 = exp(-tt / 0.56);
  let s1 = sin(3.14159265 * v);
  let s2 = sin(TAU * v);
  let disp = w1 * s1 * cos(TAU * f1 * tt) * e1 + w2 * s2 * cos(TAU * 2.0 * f1 * tt) * e2;
  let env = abs(w1) * s1 * e1 + abs(w2) * abs(s2) * e2;
  return a0 * on * vec2<f32>(disp, env);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;
  let strings = u.zoom_params.x;
  let hazeAmt = u.zoom_params.y;
  let strum = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let screen = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  var base: vec3<f32>;
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, clamp(suv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb * 0.72;
  } else {
    base = stage(screen);
  }

  let phase = segmentPhase(t, SEGMENT_10S, 0.0);
  let hit = max(
    dropFromClicks(t, 0.025, mix(0.2, 1.2, strum)),
    segmentDrop(phase, 0.7, SEGMENT_10S, 0.03, mix(0.25, 0.8, strum)),
  );
  let nStrings = 5 + i32(clamp(strings, 0.0, 1.0) * 4.0);
  let coreW = mix(0.0016, 0.0045, strum);
  let fogW = mix(0.008, 0.028, hazeAmt);

  // ── Idea 1 (state): when each string was last plucked by the pointer ──
  // The pointer cutting a beam is a laser harp's own gesture. A (1,0) keeps last frame's pointer and
  // (2..10,0) one pluck record per string; every invocation advances them the same way and only its own
  // texel stores. A click and the segment hit strum all strings (ages below), no state needed.
  let lastHit = dropLastHit();
  let clickAge = select(1000.0, t - lastHit.z, lastHit.z >= 0.0);
  let strumAge = min(clickAge, fract(phase - 0.7) * SEGMENT_10S);
  let strumA0 = 0.012 + 0.03 * strum;
  let pm = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let pmOk = abs(pm.a - PLUCK_TAG) < 0.001;
  let m0 = select(mouse, pm.xy, pmOk);
  let mvec = mouse - m0;
  let mspeed = length(mvec);
  var plT: array<f32, 9>;
  var plA: array<f32, 9>;
  var plV: array<f32, 9>;
  for (var s = 0; s < 9; s++) {
    let rec = textureLoad(dataTextureC, vec2<i32>(2 + s, 0), 0);
    let ok = abs(rec.a - PLUCK_TAG) < 0.001;
    var pt = select(PLUCK_NONE, rec.x, ok);
    var pa = select(0.0, rec.y, ok);
    var pv = select(0.5, rec.z, ok);
    if (s < nStrings) {
      let uf = (f32(s) + 0.5) / f32(nStrings);
      let top = vec2<f32>(mix(0.36, 0.64, uf), 0.14);
      let bot = vec2<f32>(mix(0.1, 0.9, uf), 0.9);
      let slope = (bot.x - top.x) / (bot.y - top.y);
      let side0 = m0.x - (top.x + slope * (m0.y - top.y));
      let side1 = mouse.x - (top.x + slope * (mouse.y - top.y));
      let den = side0 - side1;
      let yc = m0.y + mvec.y * side0 / select(den, 1e-6, abs(den) < 1e-6);
      let vc = (yc - top.y) / (bot.y - top.y);
      let crossed = side0 * side1 < 0.0 && mspeed > 1e-5 && mspeed < 0.35 && vc > 0.03 && vc < 0.97;
      pt = select(pt, t, crossed);
      pa = select(pa, clamp(0.5 + mspeed * 20.0, 0.5, 1.0), crossed);
      pv = select(pv, vc, crossed);
    }
    plT[s] = pt;
    plA[s] = pa;
    plV[s] = pv;
  }

  var beams = vec3<f32>(0.0);
  var glow = vec3<f32>(0.0);
  for (var s = 0; s < 9; s++) {
    if (s < nStrings) {
      let uS = (f32(s) + 0.5) / f32(nStrings);
      let top = vec2<f32>(mix(0.36, 0.64, uS), 0.14);
      let bot = vec2<f32>(mix(0.1, 0.9, uS), 0.9);
      let ab = bot - top;
      let slen = length(ab);
      let dirv = ab / slen;
      let nrm = vec2<f32>(-dirv.y, dirv.x);
      let rel = screen - top;
      let along = dot(rel, dirv);
      let off = dot(rel, nrm);
      let over = max(max(-along, along - slen), 0.0);
      let d = sqrt(off * off + over * over);                 // distance to the resting string
      let v = clamp(along / slen, 0.0, 1.0);

      // ── Idea 1: plucked standing wave ──
      // The beam is drawn along the displaced curve. Strum: the whole harp, left to right with a 35 ms
      // stagger. Pointer: this string, from where it was cut. Sympathetic: a neighbour's pluck, delayed,
      // second mode only. The fundamental rises an octave across the harp (3 to 6 Hz).
      let f1 = 3.0 * exp2(f32(s) * 0.125);
      var wv = stringWave(v, strumAge - 0.035 * f32(s), strumA0, 0.3 + 0.1 * sin(f32(s) * 2.1), f1, 1.0);
      wv += stringWave(v, t - plT[s], plA[s] * 0.03, plV[s], f1, 1.0);
      if (s > 0) {
        wv += stringWave(v, t - plT[max(s - 1, 0)] - 0.045, plA[max(s - 1, 0)] * 0.0066, plV[max(s - 1, 0)], f1, 0.0);
      }
      if (s + 1 < nStrings) {
        wv += stringWave(v, t - plT[min(s + 1, 8)] - 0.045, plA[min(s + 1, 8)] * 0.0066, plV[min(s + 1, 8)], f1, 0.0);
      }
      let dd = sqrt((off - wv.x) * (off - wv.x) + over * over);   // distance to the displaced string
      let fogWs = fogW + 1.1 * wv.y;                               // the blurred spindle

      let travel = fract(t * 0.11 + f32(s) * 0.137);
      let q = v - travel;
      let pluck = exp(-q * q / 0.004);
      var band = bass;
      if (s % 3 == 1) { band = mids; } else if (s % 3 == 2) { band = treble; }
      let pick = select(0.0, exp(-abs(mouse.x - bot.x) * 14.0), down);
      let lit = (0.28 + 0.72 * pluck) * (0.4 + band * 1.1) + hit * 0.85 + pick * 0.7;
      var tint = vec3<f32>(0.35, 1.15, 1.35);
      if (s % 3 == 1) { tint = vec3<f32>(1.2, 0.45, 0.95); } else if (s % 3 == 2) { tint = vec3<f32>(1.3, 0.85, 0.45); }
      beams += tint * exp(-dd * dd / max(coreW * coreW, 1e-8)) * lit * (1.0 + 2.0 * wv.y / 0.03 * 0.25);
      glow += tint * exp(-d * d / max(fogWs * fogWs, 1e-8)) * lit * 0.22 * (fogW / fogWs);

      // ── Idea 2: haze-pocket scatter beads ──
      // Beams read as beads where the haze particles are dense (forward scatter). Each string has four
      // candidate nodes, one per quarter, jittered inside their quarter so a pixel only ever needs the node
      // of its own quarter. A node lights only while a dense pocket sits on it: a white-hot core and a thin
      // diffraction ring whose R / G / B radii differ.
      if (d < 0.04) {
        let kk = clamp(floor(v * 4.0), 0.0, 3.0);
        let vk = (kk + 0.5 + 0.5 * (fract(f32(s) * 0.618 + kk * 0.382) - 0.5)) / 4.0;
        let node = top + ab * vk;
        let dn = length(screen - node);
        if (dn < 0.034) {
          let dens = pockets(node, t, bass);
          let bead = dens * (0.35 + band * 0.9 + hit * 0.6) * (0.5 + 0.5 * dens);
          let r0 = 0.012 + 0.006 * dens;
          let ringsW = vec3<f32>(r0 * 1.14, r0, r0 * 0.86);
          let ringD = (vec3<f32>(dn) - ringsW) / 0.0035;
          let core = exp(-dn * dn / 0.00003);
          let halo = exp(-dn * dn / 0.00022);
          let qn = screen - node;
          let spikes = exp(-abs(qn.y) / 0.0012) * exp(-abs(qn.x) / 0.022) + exp(-abs(qn.x) / 0.0012) * exp(-abs(qn.y) / 0.022);
          beams += (vec3<f32>(1.0, 0.95, 0.9) * core * 1.6 + tint * halo * 0.9 + exp(-ringD * ringD) * 0.3 + vec3<f32>(0.9, 0.95, 1.0) * spikes * 0.5) * bead;
        }
      }
    }
  }

  let mark = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var faceC = vec2<f32>(0.5, 0.38);
  if (mark.z > 0.5) { faceC = mark.xy; }
  if (down) { faceC = mouse; }
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(screen, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.25), 0.03));

  // ── Idea 3: bass billow ──
  // The fog is last frame's glow; here its read is advected along a rising, curling field, so the smear
  // lifts off the beams in billows. Speed is a constant 0.012 screen heights per second plus a bounded push
  // from bass, per frame at 60 fps (no delta time is uploaded); bass also blooms the haze inside the
  // dense pockets. In silence this is a gentle rise.
  let bassC = clamp(bass, 0.0, 1.0);
  let swirl = 0.5 * vec2<f32>(sin(screen.y * 5.1 + t * 0.31) * cos(screen.x * 3.7 - t * 0.23), cos(screen.x * 4.3 + t * 0.27) * sin(screen.y * 3.1 - t * 0.19));
  let liftSpeed = (0.012 + 0.18 * bassC) * 0.0167;
  let velScreen = vec2<f32>(swirl.x * 0.5, -1.0 + swirl.y * 0.4) * liftSpeed;
  let velTex = vec2<f32>(velScreen.x, velScreen.y * select(-1.0, 1.0, hasSource));
  let isStateTexel = coord.y == 0 && coord.x <= 10;
  var prevFog = fogBilinear(vec2<f32>(coord) + vec2<f32>(0.5) - velTex * dimsF, dimsI);
  if (isStateTexel) { prevFog = vec3<f32>(0.0); }
  var pocketHere = 0.0;
  if (bassC > 0.01) { pocketHere = pockets(screen, t, bass); }
  let fog = min(prevFog * (0.9 + 0.06 * hazeAmt) + glow * (1.0 + 1.2 * bassC * pocketHere) * guard, vec3<f32>(3.0));

  var col = base + (beams + fog) * guard;
  if (faceR > 0.004) {
    let ed = length((screen - faceC) / vec2<f32>(faceR, faceR * 1.25));
    col += vec3<f32>(0.5, 0.8, 0.85) * smoothstep(0.07, 0.0, abs(ed - 1.0)) * 0.28;
  }
  col = clamp(col, vec3<f32>(0.0), vec3<f32>(10.0));
  let alpha = clamp(0.2 + 0.8 * max(luma(base), luma(beams + fog) * guard), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(0.3 + 0.5 * clamp(luma(beams), 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(fog, 1.0);
  if (coord.y == 0) {
    if (coord.x == 0) {
      stored = vec4<f32>(faceC, 1.0, 0.0);
    } else if (coord.x == 1) {
      stored = vec4<f32>(mouse, select(0.0, 1.0, down), PLUCK_TAG);
    } else if (coord.x <= 10) {
      let si = coord.x - 2;
      stored = vec4<f32>(plT[si], plA[si], plV[si], PLUCK_TAG);
    }
  }
  textureStore(dataTextureA, coord, stored);
}
