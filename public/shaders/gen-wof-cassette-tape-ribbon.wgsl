// ═══════════════════════════════════════════════════════════════════
//  WoF Cassette Tape Ribbon
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardAmount, segmentPhase, segmentDrop.
//           _gen_pointer.wgsl: genPointerUv, genRippleUv, genFlipY.
//  Ideas: unspooled tape (looping ribbons with an oxide-brown face and a glossy black
//         back that narrow as they twist, catching amber and cyan stage gels); curl-flow
//         trails (the gel light and the tape's shadow drift on a curl field in A);
//         snare flutter (a fast ripple runs along every ribbon); behind the cast (every
//         second ribbon passes behind the figure); snag (the pointer hooks the nearest
//         ribbon, holding it whips); fresh coil (a click snaps a new ribbon out both
//         ways from that spot); spool tangle (the drop bursts two reels of tape open);
//         oxide sheen (with music, a rust-gold band slides along the brown face and
//         follows each twist); snare wrinkles (treble crimps the tape: fine creases run
//         along it and pinch its width); recoil (a held loop springs back past where it
//         was let go and rings down); spool snarl (on the drop, crossing loops of tape
//         spill out of each reel, behind the cast and off the head).
//  A packing: raw state. rgb = drifting gel light (not tone-mapped), a = tape shadow 0..1.
//             Texel (0,0) = (release point xy, recoil, recoil speed) and texel (1,0) =
//             (music ease 0..1, 0, 0, clock); no picture is read from those two.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Tape Amount   how many ribbons are loose
//    p2 Curl Flow     how far and how long the trails drift
//    p3 Gel Gloss     strength of the amber and cyan highlights
//    p4 Face Guard    ellipse kept clear of tape, default 0 = off
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const CTR_AMBER = vec3<f32>(1.0, 0.56, 0.16);
const CTR_CYAN = vec3<f32>(0.12, 0.85, 1.0);
const CTR_STEP: f32 = 0.017;

struct CtrStrand {
  origin: vec2<f32>,
  angle: f32,
  seed: f32,
  loopX: f32,      // loop radius along the ribbon
  loopY: f32,      // loop radius across it
  reach: f32,      // drawn for |s| < reach
  width: f32,      // half width of the flat tape
  snag: f32,       // 0..1 pull toward the pointer
  recoil: f32,     // ringing pull toward (+) or away from (-) the release point
};

// What the music and the hand are doing to every ribbon this frame.
struct CtrFeel {
  hook: vec2<f32>, // where a held loop was let go
  play: f32,       // music ease 0..1
  crimp: f32,      // snare wrinkle strength 0..1
};

struct CtrInk {
  body: vec3<f32>,
  cover: f32,
  light: vec3<f32>,
};

fn ctrLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn ctrAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ctrHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p + vec2<f32>(0.0));
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = (x ^ (x >> 15u)) * 739982445u;
  x = (x ^ (x >> 13u)) * 2654435769u;
  return f32((x ^ (x >> 16u)) >> 8u) / 16777216.0;
}

fn ctrNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(ctrHash(i), ctrHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(ctrHash(i + vec2<f32>(0.0, 1.0)), ctrHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn ctrCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let ab = b - a;
  let h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - a - ab * h) - r;
}

// True when a picture is bound. Nine spread taps, so one dark patch does not
// flip the shader into its stand-in scene.
fn ctrHasSource() -> bool {
  var sum = 0.0;
  for (var i = 0; i < 9; i++) {
    let o = vec2<f32>(0.18 + 0.32 * f32(i % 3), 0.18 + 0.32 * f32(i / 3));
    sum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  return sum > 0.03;
}

// Stand-in cast: a singer with a boombox on the shoulder. p is centred, y down.
fn ctrFigure(p: vec2<f32>, t: f32) -> f32 {
  let q = p - vec2<f32>(0.012 * sin(t * 1.3), 0.006 * sin(t * 2.6));
  var d = length((q - vec2<f32>(0.0, -0.17)) * vec2<f32>(1.0, 0.85)) - 0.062;
  d = min(d, ctrCapsule(q, vec2<f32>(0.0, -0.05), vec2<f32>(0.0, 0.16), 0.085));
  d = min(d, ctrCapsule(q, vec2<f32>(-0.045, 0.2), vec2<f32>(-0.075, 0.6), 0.04));
  d = min(d, ctrCapsule(q, vec2<f32>(0.045, 0.2), vec2<f32>(0.085, 0.6), 0.04));
  d = min(d, ctrCapsule(q, vec2<f32>(0.08, -0.05), vec2<f32>(0.2, 0.03), 0.024));
  d = min(d, ctrCapsule(q, vec2<f32>(0.2, 0.03), vec2<f32>(0.19, -0.1), 0.02));
  d = min(d, ctrCapsule(q, vec2<f32>(-0.08, -0.04), vec2<f32>(-0.17, 0.12), 0.024));
  let box = abs(q - vec2<f32>(0.19, -0.18)) - vec2<f32>(0.1, 0.055);
  return min(d, length(max(box, vec2<f32>(0.0))) + min(max(box.x, box.y), 0.0) - 0.006);
}

fn ctrStage(p: vec2<f32>, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.035, 0.022, 0.06), vec3<f32>(0.09, 0.045, 0.04), smoothstep(-0.5, 0.5, p.y));
  col += vec3<f32>(0.34, 0.17, 0.08) * exp(-dot(p - vec2<f32>(-0.2, -0.05), p - vec2<f32>(-0.2, -0.05)) * 6.0);
  col += vec3<f32>(0.03, 0.15, 0.2) * exp(-dot(p - vec2<f32>(0.45, 0.0), p - vec2<f32>(0.45, 0.0)) * 7.0);
  col *= 0.85 + 0.15 * smoothstep(0.36, 0.37, p.y);
  let d = ctrFigure(p, t);
  let rim = exp(-max(-d, 0.0) * 55.0);
  var fig = vec3<f32>(0.05, 0.035, 0.045) + rim * mix(CTR_AMBER * 0.6, CTR_CYAN * 0.45, smoothstep(-0.05, 0.08, p.x));
  let sp = min(length(p - vec2<f32>(0.14, -0.18)), length(p - vec2<f32>(0.24, -0.18)));
  fig += vec3<f32>(0.3, 0.26, 0.24) * exp(-abs(sp - 0.036) * 300.0);
  return mix(col, fig, 1.0 - smoothstep(-0.002, 0.003, d));
}

fn ctrScene(scr: vec2<f32>, hasSource: bool, t: f32) -> vec3<f32> {
  return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
}

// Soft matte for the cast. Against a bound picture it is a background key: how far
// the colour is from every tap along the frame edge, weighted toward the middle.
fn ctrCastKey(scr: vec2<f32>, p: vec2<f32>, hasSource: bool, t: f32) -> f32 {
  if (!hasSource) {
    return 1.0 - smoothstep(-0.002, 0.004, ctrFigure(p, t));
  }
  let o = vec2<f32>(0.004, 0.006);
  let c = 0.25 * (ctrScene(scr + o, hasSource, t) + ctrScene(scr - o, hasSource, t)
                + ctrScene(scr + vec2<f32>(o.x, -o.y), hasSource, t) + ctrScene(scr + vec2<f32>(-o.x, o.y), hasSource, t));
  var gap = 9.0;
  for (var i = 0; i < 6; i++) {
    let e = vec2<f32>(select(0.04, 0.96, (i & 1) == 1), 0.06 + 0.27 * f32(i / 2));
    gap = min(gap, distance(c, textureSampleLevel(readTexture, u_sampler, e, 0.0).rgb));
  }
  let x = (scr.x - 0.5) * 2.3;
  return smoothstep(0.1, 0.32, gap) * exp(-x * x * x * x);
}

fn ctrLoopPhase(s: f32, seed: f32, t: f32) -> f32 {
  return s * 18.5 + seed * 2.1 + t * 0.55 + 0.7 * sin(s * 2.3 + seed + t * 0.31);
}

// A point on a ribbon: a looping trochoid that wanders, flutters and can be snagged.
fn ctrPoint(k: CtrStrand, s: f32, t: f32, flutter: f32, ptr: vec2<f32>, hook: vec2<f32>) -> vec2<f32> {
  let th = ctrLoopPhase(s, k.seed, t);
  let env = 0.78 + 0.22 * sin(s * 2.9 + k.seed * 5.0);
  let wander = 0.043 * sin(s * 2.1 + t * 0.21 + k.seed * 3.0) + 0.025 * sin(s * 4.7 - t * 0.17 + k.seed);
  let along = s + k.loopX * env * sin(th);
  let across = k.loopY * env * cos(th) + wander + flutter * sin(s * 52.0 - t * 24.0 + k.seed);
  let dir = vec2<f32>(cos(k.angle), sin(k.angle));
  var c = k.origin + dir * along + vec2<f32>(-dir.y, dir.x) * across;
  let d = ptr - c;
  c += d * k.snag * exp(-dot(d, d) * 22.0);
  // Recoil: the loop that was let go swings about its release point.
  if (k.recoil != 0.0) {
    let b = hook - c;
    c += b * k.recoil * exp(-dot(b, b) * 22.0);
  }
  return c;
}

// Paint one ribbon over what is already there. Only the stretch of tape that can
// reach this pixel is walked, on a fixed grid along s so the segments never crawl.
fn ctrRibbon(inkIn: CtrInk, k: CtrStrand, p: vec2<f32>, ptr: vec2<f32>, t: f32, flutter: f32, gloss: f32, px: f32, feel: CtrFeel) -> CtrInk {
  var ink = inkIn;
  if (k.width < 0.0004 || k.reach <= 0.0) {
    return ink;
  }
  let dir = vec2<f32>(cos(k.angle), sin(k.angle));
  let q = p - k.origin;
  let x = dot(q, dir);
  let y = dot(q, vec2<f32>(-dir.y, dir.x));
  let near = 1.0 - smoothstep(0.3, 0.42, distance(p, ptr));
  var slack = k.width + px + 0.1 * k.snag * near;
  if (k.recoil != 0.0) {
    slack += 0.1 * abs(k.recoil) * (1.0 - smoothstep(0.3, 0.42, distance(p, feel.hook)));
  }
  if (abs(y) > k.loopY + 0.07 + flutter + slack || abs(x) > k.reach + k.loopX + slack) {
    return ink;
  }
  let first = i32(floor((x - k.loopX - slack) / CTR_STEP));
  let count = min(i32(ceil(2.0 * (k.loopX + slack) / CTR_STEP)) + 1, 52);
  var a = ctrPoint(k, f32(first) * CTR_STEP, t, flutter, ptr, feel.hook);
  for (var i = 0; i < count; i++) {
    let s0 = f32(first + i) * CTR_STEP;
    let b = ctrPoint(k, s0 + CTR_STEP, t, flutter, ptr, feel.hook);
    let ab = b - a;
    let len2 = max(dot(ab, ab), 1e-9);
    let h = clamp(dot(p - a, ab) / len2, 0.0, 1.0);
    let off = p - a - ab * h;
    let s = s0 + CTR_STEP * h;
    let dist = length(off);
    if (dist < k.width + px && abs(s) < k.reach) {
      let tan = ab / sqrt(len2);
      let twist = 0.5 * ctrLoopPhase(s, k.seed, t) + 2.2 * s + 0.4 * sin(t * 0.7 + k.seed);
      let face = cos(twist);
      // Snare wrinkles come in packets that run along the tape and pinch its width.
      var packet = 0.0;
      var hw = k.width * (0.28 + 0.72 * abs(face));
      if (feel.crimp > 0.0) {
        packet = pow(0.5 + 0.5 * sin(s * 9.0 - t * 5.0 + k.seed * 2.0), 2.0) * feel.crimp;
        hw *= 1.0 - 0.3 * packet * (0.5 + 0.5 * sin(s * 190.0 - t * 14.0));
      }
      let v = clamp(dot(off, vec2<f32>(-tan.y, tan.x)) / hw, -1.0, 1.0);
      let cover = (1.0 - smoothstep(hw - px, hw + px * 0.5, dist)) * smoothstep(k.reach, k.reach - 0.05, abs(s));
      if (cover > 0.0) {
        // Brown oxide on one side, slick black backing on the other.
        let oxide = smoothstep(-0.15, 0.15, face);
        var crease = 0.0;
        if (packet > 0.0) {
          crease = sin(s * 190.0 + 2.6 * v - t * 14.0) * packet;
        }
        let bend = twist + 0.75 * v + 1.3 * tan.x + 0.95 * crease;
        let diffuse = 0.35 + 0.65 * abs(cos(bend - 0.4));
        let body = (mix(vec3<f32>(0.012, 0.012, 0.016), vec3<f32>(0.17, 0.082, 0.04), oxide) * diffuse
                 + vec3<f32>(0.10, 0.08, 0.07) * smoothstep(0.72, 0.95, abs(v)) * diffuse) * (1.0 - 0.6 * max(-crease, 0.0));
        let tight = mix(26.0, 12.0, oxide);
        let hotA = pow(max(cos(bend - 0.7), 0.0), tight);
        let hotC = pow(max(cos(bend - 0.7 - 2.5), 0.0), tight);
        // Oxide sheen: a rust-gold band on the brown face, sliding with the twist.
        var rust = vec3<f32>(0.0);
        if (feel.play > 0.0) {
          let slide = pow(0.5 + 0.5 * cos(2.0 * twist + 11.0 * s - t * 1.9 + 0.5 * v), 5.0);
          rust = mix(vec3<f32>(0.85, 0.2, 0.05), vec3<f32>(1.0, 0.6, 0.24), slide) * slide * oxide * (1.0 - 0.5 * v * v) * feel.play * 0.8;
        }
        let light = (CTR_AMBER * hotA * 2.4 + CTR_CYAN * hotC * 2.0) * gloss * mix(1.0, 0.55, oxide) + rust * gloss;
        ink.body = mix(ink.body, body, cover);
        ink.light = mix(ink.light, light, cover);
        ink.cover = ink.cover + (1.0 - ink.cover) * cover;
      }
    }
    a = b;
  }
  return ink;
}

// A reel bursting open: a wobbling spiral of tape out to `reach`.
fn ctrReel(inkIn: CtrInk, p: vec2<f32>, centre: vec2<f32>, reach: f32, spin: f32, seed: f32, gloss: f32, px: f32) -> CtrInk {
  var ink = inkIn;
  let q = p - centre;
  let r0 = length(q);
  if (reach < 0.02 || r0 > reach + 0.06) {
    return ink;
  }
  let th = atan2(q.y, q.x);
  let r = r0 + 0.075 * (ctrNoise(q * 11.0 + vec2<f32>(seed, spin * 0.3)) - 0.5) * smoothstep(0.03, 0.2, r0)
        + 0.03 * (ctrNoise(q * 27.0 + vec2<f32>(seed * 3.0, 5.0)) - 0.5);
  let pitch = 0.026;
  // th jumps by one turn at the branch cut and so does the lap count: no seam.
  let v = fract(r / pitch - th / 6.2831853 - spin) * 2.0 - 1.0;
  let soft = clamp(2.0 * px / pitch, 0.02, 0.6);
  let cover = (1.0 - smoothstep(0.68 - soft, 0.68, abs(v))) * smoothstep(0.028, 0.034, r) * (1.0 - smoothstep(reach - 0.05, reach, r));
  let bend = 0.9 * v + 2.0 * th + 9.0 * (r - r0) * 6.0 + spin * 3.0;
  let hotA = pow(max(cos(bend), 0.0), 14.0);
  let hotC = pow(max(cos(bend - 2.6), 0.0), 14.0);
  let body = mix(vec3<f32>(0.015), vec3<f32>(0.16, 0.078, 0.04), 0.5 + 0.5 * cos(th * 3.0 + r * 40.0));
  ink.body = mix(ink.body, body, cover);
  ink.light = mix(ink.light, (CTR_AMBER * hotA * 2.2 + CTR_CYAN * hotC * 1.9) * gloss, cover);
  ink.cover = ink.cover + (1.0 - ink.cover) * cover;
  return ink;
}

// Spool snarl: three closed loops of tape, each with its own number of lobes, spilling
// out of a reel and crossing one another. `clear` keeps them off the head.
fn ctrSnarl(inkIn: CtrInk, p: vec2<f32>, centre: vec2<f32>, reach: f32, spin: f32, seed: f32, gloss: f32, px: f32, clear: f32) -> CtrInk {
  var ink = inkIn;
  let q = p - centre;
  let r0 = length(q);
  if (reach < 0.04 || r0 > reach * 1.2 + 0.03 || clear <= 0.0) {
    return ink;
  }
  let th = atan2(q.y, q.x);
  let sag = 0.05 * (ctrNoise(q * 6.0 + vec2<f32>(seed + 20.0, 40.0)) - 0.5);
  for (var i = 0; i < 3; i++) {
    let n = f32(i) + 3.0;
    let turn = spin * (0.5 + 0.25 * f32(i)) * select(1.0, -1.0, i == 1) + seed * n;
    // Whole lobes only, so the loop closes across the atan2 cut.
    let loopR = reach * (0.68 + 0.36 * cos(n * th + turn));
    let slope = -reach * 0.36 * n * sin(n * th + turn) / max(r0, 0.05);
    let off = (r0 + sag - loopR) / sqrt(1.0 + slope * slope);
    let twist = th * (n - 1.0) + turn * 1.7;
    let face = cos(twist);
    let hw = 0.0115 * (0.3 + 0.7 * abs(face));
    let v = clamp(off / hw, -1.0, 1.0);
    let cover = (1.0 - smoothstep(hw - px, hw + px * 0.5, abs(off))) * smoothstep(0.03, 0.06, r0) * clear;
    if (cover <= 0.0) {
      continue;
    }
    // A dark lip under each strand lifts it off the winding below.
    let oxide = smoothstep(-0.15, 0.15, face);
    let bend = twist + 0.8 * v;
    let light = (CTR_AMBER * pow(max(cos(bend - 0.7), 0.0), 14.0) * 2.4 + CTR_CYAN * pow(max(cos(bend + 1.9), 0.0), 14.0) * 2.0) * gloss;
    ink.body = mix(ink.body, mix(vec3<f32>(0.012, 0.012, 0.016), vec3<f32>(0.2, 0.09, 0.04), oxide) * (0.4 + 0.6 * abs(cos(bend))), cover);
    ink.light = mix(ink.light, light, cover);
    ink.cover = ink.cover + (1.0 - ink.cover) * cover;
  }
  return ink;
}

fn ctrPotential(p: vec2<f32>, t: f32) -> f32 {
  return ctrNoise(p * 2.6 + vec2<f32>(20.0 + t * 0.07, 31.0)) + 0.45 * ctrNoise(p * 6.1 + vec2<f32>(50.0, 17.0 - t * 0.09));
}

// A's texels (0,0) and (1,0) carry state, so picture reads of them go to the next row.
fn ctrTexel(i: vec2<i32>, dims: vec2<i32>) -> vec2<i32> {
  let c = clamp(i, vec2<i32>(0), dims - 1);
  return select(c, vec2<i32>(c.x, 1), c.y == 0 && c.x < 2);
}

// Seconds since last frame, from the clock kept in state (fract(t) + 1, 0 = never written).
fn ctrStep(clock: f32, t: f32) -> f32 {
  if (clock < 0.999 || clock > 2.001) {
    return 0.0;
  }
  return min(fract(fract(t) - clock + 2.0), 0.05);
}

// Loudness eased across frames: wakes in about half a second, settles over a few.
fn ctrPlay(was: f32, bass: f32, mids: f32, treble: f32, dt: f32) -> f32 {
  let loud = smoothstep(0.04, 0.4, max(bass, max(mids, treble)));
  let now = clamp(was, 0.0, 1.0);
  let next = now + (loud - now) * (1.0 - exp(-dt * select(0.7, 4.0, loud > now)));
  return select(next, 0.0, next < 0.002);
}

// The head's place in frame. New overlays stay off it even with Face Guard at 0.
fn ctrHeadClear(scr: vec2<f32>, aspect: f32, faceRadius: f32) -> f32 {
  return faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(max(0.14, 0.2 * faceRadius) / aspect, max(0.18, 0.24 * faceRadius)), 0.05));
}

fn ctrHistory(pos: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let b = floor(pos);
  let f = pos - b;
  let i = vec2<i32>(b);
  let c00 = textureLoad(dataTextureC, ctrTexel(i, dims), 0);
  let c10 = textureLoad(dataTextureC, ctrTexel(i + vec2<i32>(1, 0), dims), 0);
  let c01 = textureLoad(dataTextureC, ctrTexel(i + vec2<i32>(0, 1), dims), 0);
  let c11 = textureLoad(dataTextureC, ctrTexel(i + vec2<i32>(1, 1), dims), 0);
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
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
  let t = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);

  // scr is the screen, y = 0 at the top. Storage row 0 is the bottom of the screen in
  // Generative input and the top with a picture bound (docs/BINDING_CONTRACT.md).
  // genPointerUv / genRippleUv give generative storage uv; genFlipY takes them to scr,
  // so the pointer lands under the cursor both ways.
  let hasSource = ctrHasSource();
  let flip = select(-1.0, 1.0, hasSource);
  let scr = select(genFlipY(suv), suv, hasSource);
  let half = vec2<f32>(aspect, 1.0);
  let p = (scr - 0.5) * half;
  let ptr = (genFlipY(genPointerUv()) - 0.5) * half;
  let held = u.zoom_config.w > 0.5;
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let guard = faceGuardAmount(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(0.2 * faceRadius / aspect, 0.24 * faceRadius), 0.04), select(0.0, 1.0, faceRadius > 0.004));
  let amount = clamp(u.zoom_params.x, 0.0, 1.0);
  let flow = clamp(u.zoom_params.y, 0.0, 1.0);
  let gloss = mix(0.15, 1.5, clamp(u.zoom_params.z, 0.0, 1.0)) * (1.0 + 0.35 * mids);
  let px = 1.0 / dimsF.y;

  // Snare: the treble band carries it, the mids thicken it.
  let snare = smoothstep(0.25, 1.1, treble + 0.25 * mids);
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let drop = max(segmentDrop(seg, 0.7, SEGMENT_10S, 0.08, 1.8), smoothstep(1.3, 1.9, bass));

  // Eased state from last frame.
  let wasA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let wasB = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let dt = ctrStep(wasB.w, t);
  let play = ctrPlay(wasB.x, bass, mids, treble, dt);
  // Recoil spring: pulled taut while held, let go to ring down about zero.
  var hook = clamp(wasA.xy, -half, half);
  var recoil = clamp(wasA.z, -1.5, 1.5);
  var recoilV = clamp(wasA.w, -30.0, 30.0);
  if (held) {
    hook = ptr;
    recoil += (1.0 - recoil) * (1.0 - exp(-dt * 12.0));
    recoilV = 0.0;
  } else {
    recoilV += (-225.0 * recoil - 4.2 * recoilV) * dt;
    recoil += recoilV * dt;
    if (abs(recoil) + abs(recoilV) * 0.07 < 0.004) {
      recoil = 0.0;
      recoilV = 0.0;
    }
  }
  let stateA = vec4<f32>(hook, recoil, recoilV);
  let stateB = vec4<f32>(play, 0.0, 0.0, fract(t) + 1.0);
  let feel = CtrFeel(hook, play, snare);

  var src = vec4<f32>(ctrStage(p, t), 0.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, scr, 0.0);
  }
  let figureKey = ctrCastKey(scr, p, hasSource, t);

  // ── Loose ribbons. Two run high and low, the rest cross at the sides.
  let flutter = 0.011 * snare;
  let loops = 1.0 + 0.2 * bass + 0.45 * drop;
  let alive = 1.2 + 4.8 * amount;
  var strands: array<CtrStrand, 6>;
  var nearest = 9.0;
  var nearestHook = 9.0;
  for (var i = 0; i < 6; i++) {
    let fi = f32(i);
    let side = select(-1.0, 1.0, (i & 1) == 1);
    let lane = i / 2;
    var ang = 0.13 * side + 0.05 * sin(t * 0.23 + fi);
    var org = vec2<f32>(0.0, 0.33 * side);
    if (lane == 1) {
      ang = 1.25 + 0.55 * f32(i & 1) + 0.06 * sin(t * 0.19 + fi);
      org = vec2<f32>(0.36 * aspect * side, 0.0);
    } else if (lane == 2) {
      ang = 0.75 * side + 0.05 * sin(t * 0.27 + fi);
      org = vec2<f32>(0.12 * side, 0.08);
    }
    let on = smoothstep(0.25, 1.0, alive - fi);
    strands[i] = CtrStrand(org, ang, fi * 1.7 + 0.4, 0.095 * loops, 0.08 * loops, 4.0, 0.0125 * on, 0.0, 0.0);
    let away = abs(dot(ptr - org, vec2<f32>(-sin(ang), cos(ang)))) + 4.0 * (1.0 - on);
    nearest = min(nearest, away);
    nearestHook = min(nearestHook, abs(dot(hook - org, vec2<f32>(-sin(ang), cos(ang)))) + 4.0 * (1.0 - on));
  }
  // Snag: the ribbon whose line passes closest to the pointer is hooked. A held
  // pointer hooks harder and whips the loop back and forth.
  let whip = select(0.5, 0.88 + 0.1 * sin(t * 17.0), held);
  for (var i = 0; i < 6; i++) {
    let k = strands[i];
    let away = abs(dot(ptr - k.origin, vec2<f32>(-sin(k.angle), cos(k.angle)))) + select(0.0, 4.0, k.width < 0.001);
    strands[i].snag = whip * exp(-(away - nearest) * 22.0) * (1.0 - smoothstep(0.35, 0.6, away));
    // The ribbon that was let go throws hardest on the swing away from the hook.
    if (!held && recoil != 0.0) {
      let gone = abs(dot(hook - k.origin, vec2<f32>(-sin(k.angle), cos(k.angle)))) + select(0.0, 4.0, k.width < 0.001);
      strands[i].recoil = select(1.3, 0.75, recoil > 0.0) * recoil * exp(-(gone - nearestHook) * 22.0) * (1.0 - smoothstep(0.35, 0.6, gone));
    }
  }

  var back = CtrInk(vec3<f32>(0.0), 0.0, vec3<f32>(0.0));
  var front = back;

  // ── Spool tangle: the drop bursts a reel open at each side, behind the cast.
  let reelC = vec2<f32>(0.27 * aspect, 0.02);
  if (drop > 0.02) {
    let reach = 0.44 * sqrt(clamp(drop, 0.0, 1.0));
    back = ctrReel(back, p, -reelC, reach, t * 1.1, 3.0, gloss, px);
    back = ctrReel(back, p, reelC, reach, -t * 0.9, 8.0, gloss, px);
    let clear = ctrHeadClear(scr, aspect, faceRadius) * smoothstep(0.02, 0.15, drop);
    back = ctrSnarl(back, p, -reelC, reach, t * 1.1, 3.0, gloss, px, clear);
    back = ctrSnarl(back, p, reelC, reach, -t * 0.9, 8.0, gloss, px, clear);
  }
  for (var i = 0; i < 6; i++) {
    if ((i & 1) == 0) {
      back = ctrRibbon(back, strands[i], p, ptr, t, flutter, gloss, px, feel);
    } else {
      front = ctrRibbon(front, strands[i], p, ptr, t, flutter, gloss, px, feel);
    }
  }

  // ── Fresh coil: a click snaps a new ribbon out both ways, loops overshooting
  // and settling, then it slips away. The two newest clicks are drawn.
  var snap = vec3<f32>(0.0);
  let clicks = min(u32(u.config.y), 50u);
  for (var j = 0u; j < min(clicks, 2u); j++) {
    let id = clicks - 1u - j;
    let start = u.ripples[id].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 2.6) {
      continue;
    }
    let at = (genFlipY(genRippleUv(id)) - 0.5) * half;
    let spring = 1.0 + 0.9 * exp(-age * 3.2) * cos(age * 15.0);
    let ang = (ctrHash(vec2<f32>(start, 4.0)) - 0.5) * 1.6;
    let thin = 0.016 * (1.0 - smoothstep(1.7, 2.6, age));
    let coil = CtrStrand(at, ang, 11.0 + 5.0 * ctrHash(vec2<f32>(start, 7.0)), 0.09 * spring, 0.1 * spring, age * 3.4, thin, 0.0, 0.0);
    front = ctrRibbon(front, coil, p, ptr, t, flutter + 0.012 * exp(-age * 3.0), gloss * 1.25, px, feel);
    let r = distance(p, at);
    snap += mix(CTR_AMBER, vec3<f32>(1.0), 0.4) * exp(-r * r * 260.0) * exp(-age * 7.0) * 2.0;
  }

  // The cast stands between the back ribbons and the front ones.
  back.cover *= 1.0 - figureKey;
  back.light *= back.cover;
  front.light *= front.cover;

  // ── Curl-flow trails. Step along the curl of a drifting potential; a held pointer
  // stirs the air round it.
  let e = 0.02;
  let base = ctrPotential(p, t);
  let curl = vec2<f32>(ctrPotential(p + vec2<f32>(0.0, e), t) - base, base - ctrPotential(p + vec2<f32>(e, 0.0), t)) / e;
  var vel = curl * mix(0.0004, 0.0021, flow) * (1.0 + 0.6 * snare + drop);
  if (held) {
    let d = p - ptr;
    vel += vec2<f32>(-d.y, d.x) * 0.09 * exp(-dot(d, d) * 30.0);
  }
  let backPos = vec2<f32>(coord) - vec2<f32>(vel.x, vel.y * flip) * dimsF.y;
  let prev = ctrHistory(backPos, vec2<i32>(dims));
  let keep = mix(0.86, 0.972, flow);
  let lightNow = front.light + back.light * (1.0 - front.cover);
  let coverNow = front.cover + back.cover * (1.0 - front.cover);
  let trail = clamp(prev.rgb * keep + (lightNow * 1.5 + snap) * (1.0 - keep), vec3<f32>(0.0), vec3<f32>(6.0));
  let shade = clamp(prev.a * keep + coverNow * (1.0 - keep) * 1.4, 0.0, 1.0);

  // ── Composite: shadowed picture, back tape, front tape, then the light.
  let behind = 1.0 - 0.75 * figureKey;
  var pic = src.rgb * (1.0 - 0.6 * shade * mix(1.0, behind, 0.6));
  pic = mix(pic, back.body, back.cover);
  pic = mix(pic, front.body, front.cover);
  var emissive = lightNow + trail * 1.5 * behind * (1.0 - 0.5 * coverNow) + snap;
  // Drop flare: each reel throws amber and cyan rays past the cast.
  if (drop > 0.02) {
    for (var i = 0; i < 2; i++) {
      let sgn = f32(i) * 2.0 - 1.0;
      let d = p - reelC * sgn;
      let r = length(d);
      let a = atan2(d.y, d.x);
      let rays = pow(0.5 + 0.5 * cos(a * 9.0 + sgn * t * 0.8), 6.0) + 0.6 * pow(0.5 + 0.5 * cos(a * 14.0 - sgn * t * 0.5), 10.0);
      emissive += mix(CTR_AMBER, CTR_CYAN, f32(i)) * (0.7 * rays * exp(-r * 4.2) + 0.5 * exp(-r * 11.0)) * drop * behind * min(gloss, 1.2);
    }
  }
  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(6.0));
  let glow = ctrAces(emissive);
  let lit = clamp(pic, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = mix(src.rgb, lit + glow * (1.0 - lit), guard);

  // Alpha: tape and its light are solid, the stand-in stage is thin; a bound
  // picture keeps its own coverage underneath.
  let solid = clamp(max(coverNow, ctrLuma(glow) * 1.2), 0.0, 1.0) * guard;
  let under = select(0.35 + 0.5 * figureKey, src.a, hasSource);
  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let ground = select(0.2 + 0.35 * figureKey, depthIn, hasSource);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, clamp(under + (1.0 - under) * solid, 0.0, 1.0)));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(ground, 0.85, front.cover * guard), 0.0, 1.0), 0.0, 0.0, 0.0));
  var keepA = vec4<f32>(trail, shade);
  if (coord.y == 0 && coord.x < 2) {
    keepA = select(stateB, stateA, coord.x == 0);
  }
  textureStore(dataTextureA, coord, keepA);
}
