// ═══════════════════════════════════════════════════════════════════
//  WoF Mirror Corridor Echo
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardAmount, segmentPhase, segmentDrop.
//           _gen_pointer.wgsl: genPointerUv, genRippleUv, genFlipY.
//  Ideas: mirror corridor (each frame hangs in a dressing-room mirror inside the last
//         one, shrunk and tilted, so the cast recedes without end and every reflection
//         is a frame older); vanity bulbs (a lit bulb frame with bokeh discs repeats down
//         the corridor and flickers on the treble); silhouette rims (Sobel outlines
//         carry a warm bulb rim and bleed cyan laser light sideways); vanishing point
//         (the pointer swings the hall); locked echo (a click freezes the corridor and it
//         rings while the cast moves on); hall lunge (the drop rolls the hall and flares
//         every bulb); mirror-age tarnish (with music, brown foxing eats in from the
//         glass edge, once per bounce, so far echoes darken more); travelling flicker (a
//         pulse of bulb light walks down the hall one mirror at a time on the treble);
//         damped vanishing point (the hall hangs on a spring, overshoots the pointer a
//         little and settles); hung echo (a click hangs a small framed echo of the locked
//         hall there; it drifts inward and fades, behind the cast and off the head).
//  A packing: rgb = the corridor picture (linear, not tone-mapped, 0..1.6),
//             a = live Sobel rim strength 0..1.
//             Texel (0,0) = (vanishing point xy, its speed xy) and texel (1,0) = (roll,
//             roll speed, music ease 0..1, clock); no picture is read from those two.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Echo Depth   how many reflections stay bright
//    p2 Vanity Glow  bulbs, bokeh and warm rim
//    p3 Laser Bleed  cyan light bleeding off the outlines
//    p4 Face Guard   ellipse kept clear, default 0 = off
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const MCE_WARM = vec3<f32>(1.0, 0.68, 0.34);
const MCE_CYAN = vec3<f32>(0.08, 0.88, 1.0);

fn mceLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn mceAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn mceHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p + vec2<f32>(0.0));
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = (x ^ (x >> 15u)) * 739982445u;
  x = (x ^ (x >> 13u)) * 2654435769u;
  return f32((x ^ (x >> 16u)) >> 8u) / 16777216.0;
}

fn mceNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(mceHash(i), mceHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(mceHash(i + vec2<f32>(0.0, 1.0)), mceHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn mceCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let ab = b - a;
  let h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - a - ab * h) - r;
}

// True when a picture is bound. Nine spread taps, so one dark patch does not
// flip the shader into its stand-in scene.
fn mceHasSource() -> bool {
  var sum = 0.0;
  for (var i = 0; i < 9; i++) {
    let o = vec2<f32>(0.18 + 0.32 * f32(i % 3), 0.18 + 0.32 * f32(i / 3));
    sum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  return sum > 0.03;
}

// Stand-in cast: a performer fixing an earring, hair up. p is centred, y down.
fn mceFigure(p: vec2<f32>, t: f32) -> f32 {
  let q = p - vec2<f32>(0.012 * sin(t * 0.9), 0.004 * sin(t * 1.8));
  var d = length((q - vec2<f32>(0.0, -0.12)) * vec2<f32>(1.0, 0.82)) - 0.07;
  d = min(d, length(q - vec2<f32>(0.02, -0.225)) - 0.042);
  d = min(d, mceCapsule(q, vec2<f32>(0.0, -0.05), vec2<f32>(0.0, 0.05), 0.026));
  d = min(d, mceCapsule(q, vec2<f32>(-0.09, 0.09), vec2<f32>(0.09, 0.09), 0.036));
  d = min(d, mceCapsule(q, vec2<f32>(0.0, 0.12), vec2<f32>(0.0, 0.26), 0.075));
  d = min(d, mceCapsule(q, vec2<f32>(0.0, 0.32), vec2<f32>(0.0, 0.6), 0.13));
  d = min(d, mceCapsule(q, vec2<f32>(0.11, 0.09), vec2<f32>(0.2, 0.15), 0.022));
  d = min(d, mceCapsule(q, vec2<f32>(0.2, 0.15), vec2<f32>(0.09, -0.07), 0.019));
  d = min(d, mceCapsule(q, vec2<f32>(-0.11, 0.09), vec2<f32>(-0.16, 0.24), 0.023));
  return min(d, mceCapsule(q, vec2<f32>(-0.16, 0.24), vec2<f32>(-0.1, 0.36), 0.02));
}

fn mceScene(scr: vec2<f32>, hasSource: bool, t: f32) -> vec3<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  }
  let dims = vec2<f32>(textureDimensions(writeTexture));
  let p = (scr - 0.5) * vec2<f32>(dims.x / max(dims.y, 1.0), 1.0);
  let panel = smoothstep(0.0, 0.05, abs(fract(p.x * 4.0) - 0.5));
  var wall = mix(vec3<f32>(0.10, 0.05, 0.065), vec3<f32>(0.05, 0.028, 0.045), scr.y) * (0.75 + 0.25 * panel);
  wall += vec3<f32>(0.2, 0.11, 0.055) * exp(-abs(p.y + 0.3) * 6.0);
  let d = mceFigure(p, t);
  let rim = exp(-max(-d, 0.0) * 40.0);
  let dress = smoothstep(0.08, 0.1, p.y);
  let fig = mix(vec3<f32>(0.42, 0.27, 0.2), vec3<f32>(0.16, 0.03, 0.09), dress) * (0.7 + 0.3 * smoothstep(0.12, -0.12, p.x))
          + rim * vec3<f32>(0.5, 0.32, 0.17);
  return mix(wall, fig, 1.0 - smoothstep(-0.002, 0.003, d));
}

// Soft matte for the cast. Against a bound picture it is a background key: how far
// the colour is from every tap along the frame edge, weighted toward the middle.
fn mceCastKey(scr: vec2<f32>, p: vec2<f32>, hasSource: bool, t: f32) -> f32 {
  if (!hasSource) {
    return 1.0 - smoothstep(-0.002, 0.004, mceFigure(p, t));
  }
  let o = vec2<f32>(0.004, 0.006);
  let c = 0.25 * (mceScene(scr + o, hasSource, t) + mceScene(scr - o, hasSource, t)
                + mceScene(scr + vec2<f32>(o.x, -o.y), hasSource, t) + mceScene(scr + vec2<f32>(-o.x, o.y), hasSource, t));
  var gap = 9.0;
  for (var i = 0; i < 6; i++) {
    let e = vec2<f32>(select(0.04, 0.96, (i & 1) == 1), 0.06 + 0.27 * f32(i / 2));
    gap = min(gap, distance(c, textureSampleLevel(readTexture, u_sampler, e, 0.0).rgb));
  }
  let x = (scr.x - 0.5) * 2.3;
  return smoothstep(0.1, 0.32, gap) * exp(-x * x * x * x);
}

fn mceSobel(scr: vec2<f32>, texel: vec2<f32>, hasSource: bool, t: f32) -> f32 {
  var g = vec2<f32>(0.0);
  for (var y = -1; y <= 1; y++) {
    for (var x = -1; x <= 1; x++) {
      if (x == 0 && y == 0) {
        continue;
      }
      let l = mceLuma(mceScene(scr + vec2<f32>(f32(x), f32(y)) * texel, hasSource, t));
      g += l * vec2<f32>(f32(x) * (2.0 - f32(abs(y))), f32(y) * (2.0 - f32(abs(x))));
    }
  }
  return length(g);
}

// A's texels (0,0) and (1,0) carry state, so picture reads of them go to the next row.
fn mceTexel(i: vec2<i32>, dims: vec2<i32>) -> vec2<i32> {
  let c = clamp(i, vec2<i32>(0), dims - 1);
  return select(c, vec2<i32>(c.x, 1), c.y == 0 && c.x < 2);
}

// Seconds since last frame, from the clock kept in state (fract(t) + 1, 0 = never written).
fn mceStep(clock: f32, t: f32) -> f32 {
  if (clock < 0.999 || clock > 2.001) {
    return 0.0;
  }
  return min(fract(fract(t) - clock + 2.0), 0.05);
}

// Loudness eased across frames: wakes in about half a second, settles over a few.
fn mcePlay(was: f32, bass: f32, mids: f32, treble: f32, dt: f32) -> f32 {
  let loud = smoothstep(0.04, 0.4, max(bass, max(mids, treble)));
  let now = clamp(was, 0.0, 1.0);
  let next = now + (loud - now) * (1.0 - exp(-dt * select(0.7, 4.0, loud > now)));
  return select(next, 0.0, next < 0.002);
}

// The head's place in frame. New overlays stay off it even with Face Guard at 0.
fn mceHeadClear(scr: vec2<f32>, aspect: f32, faceRadius: f32) -> f32 {
  return faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(max(0.14, 0.2 * faceRadius) / aspect, max(0.18, 0.24 * faceRadius)), 0.05));
}

fn mceHistory(pos: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let b = floor(pos);
  let f = pos - b;
  let i = vec2<i32>(b);
  let c00 = textureLoad(dataTextureC, mceTexel(i, dims), 0);
  let c10 = textureLoad(dataTextureC, mceTexel(i + vec2<i32>(1, 0), dims), 0);
  let c01 = textureLoad(dataTextureC, mceTexel(i + vec2<i32>(0, 1), dims), 0);
  let c11 = textureLoad(dataTextureC, mceTexel(i + vec2<i32>(1, 1), dims), 0);
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

// One bulb: distance to it and its brightness. Bulbs flicker each on its own slot,
// harder with treble, and never all at once.
fn mceBulb(cell: vec2<f32>, t: f32, treble: f32) -> f32 {
  let clock = t * 7.0 + mceHash(cell + 3.5) * 40.0;
  let slot = floor(clock);
  let a = mceHash(cell * 1.7 + vec2<f32>(slot % 1021.0, 5.0));
  let b = mceHash(cell * 1.7 + vec2<f32>((slot + 1.0) % 1021.0, 5.0));
  let dip = smoothstep(0.86 - 0.35 * clamp(treble, 0.0, 1.2), 1.0, mix(a, b, smoothstep(0.0, 1.0, fract(clock))));
  return 1.0 - 0.8 * dip;
}

// Signed distance to the glass edge of a mirror, in that mirror's own coordinates.
fn mceRim(m: vec2<f32>, half: vec2<f32>) -> f32 {
  let over = abs(m) - half * 0.5;
  return length(max(over, vec2<f32>(0.0))) + min(max(over.x, over.y), 0.0);
}

// The flicker pulse as it passes mirror number k of the corridor.
fn mceWalk(k: f32, t: f32) -> f32 {
  return pow(0.5 + 0.5 * cos(6.2831853 * (t * 0.9 - k * 0.15)), 4.0);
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
  let hasSource = mceHasSource();
  let flip = select(-1.0, 1.0, hasSource);
  let scr = select(genFlipY(suv), suv, hasSource);
  let half = vec2<f32>(aspect, 1.0);
  let p = (scr - 0.5) * half;
  let ptr = (genFlipY(genPointerUv()) - 0.5) * half;
  let held = u.zoom_config.w > 0.5;
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let guard = faceGuardAmount(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(0.2 * faceRadius / aspect, 0.24 * faceRadius), 0.04), select(0.0, 1.0, faceRadius > 0.004));
  let depth = clamp(u.zoom_params.x, 0.0, 1.0);
  let vanity = mix(0.1, 1.5, clamp(u.zoom_params.y, 0.0, 1.0));
  let bleedAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let dimsI = vec2<i32>(dims);

  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let drop = max(segmentDrop(seg, 0.6, SEGMENT_10S, 0.12, 2.0), smoothstep(1.3, 1.9, bass));

  let live = mceScene(scr, hasSource, t);
  let srcA = select(0.0, textureSampleLevel(readTexture, u_sampler, scr, 0.0).a, hasSource);
  let figureKey = mceCastKey(scr, p, hasSource, t);
  let edge = smoothstep(0.35, 1.5, mceSobel(scr, vec2<f32>(max(1.0, dimsF.y / 720.0)) / dimsF, hasSource, t));

  // Eased state from last frame.
  let wasA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let wasB = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let dt = mceStep(wasB.w, t);
  let play = mcePlay(wasB.z, bass, mids, treble, dt);
  // Damped vanishing point: spring toward the place and roll the pointer asks for.
  let goal = ptr * select(0.3, 0.52, held);
  let goalRoll = ptr.x * select(0.1, 0.2, held);
  var sprung = goal;
  var sprungV = vec2<f32>(0.0);
  var lean = goalRoll;
  var leanV = 0.0;
  if (dt > 0.0) {
    sprungV = clamp(wasA.zw, vec2<f32>(-20.0), vec2<f32>(20.0));
    sprungV += ((goal - wasA.xy) * 60.0 - sprungV * 6.2) * dt;
    sprung = clamp(wasA.xy + sprungV * dt, -half, half);
    leanV = clamp(wasB.y, -10.0, 10.0);
    leanV += ((goalRoll - wasB.x) * 48.0 - leanV * 4.6) * dt;
    lean = clamp(wasB.x + leanV * dt, -0.6, 0.6);
  }
  let stateA = vec4<f32>(sprung, sprungV);
  let stateB = vec4<f32>(lean, leanV, play, fract(t) + 1.0);

  // ── Locked echo: a click holds the corridor for a moment and sets it ringing.
  var lock = 0.0;
  var ringing = vec2<f32>(0.0);
  var lockRim = 0.0;
  var hungAge = -1.0;
  var hungAt = vec2<f32>(0.0);
  let clicks = min(u32(u.config.y), 50u);
  if (clicks > 0u && u.ripples[clicks - 1u].z > 0.0) {
    let age = t - u.ripples[clicks - 1u].z;
    if (age >= 0.0 && age < 3.0) {
      lock = smoothstep(0.0, 0.05, age) * (1.0 - smoothstep(1.6, 2.4, age));
      hungAge = age;
      hungAt = (genFlipY(genRippleUv(clicks - 1u)) - 0.5) * half;
      let d = p - hungAt;
      let r = length(d);
      let env = exp(-age * 1.5) * smoothstep(3.0, 2.2, age);
      ringing = d / max(r, 1e-4) * sin(r * 42.0 - age * 13.0) * 0.011 * env * exp(-r * 1.6);
      lockRim = exp(-pow((r - age * 0.8) * 60.0, 2.0)) * env;
    }
  }

  // ── The hall. The next mirror sits at the vanishing point, smaller and rolled.
  let vp = sprung + vec2<f32>(0.012 * sin(t * 0.31), 0.008 * sin(t * 0.43));
  let zoom = clamp(mix(0.66, 0.82, depth) - 0.035 * bass - 0.07 * drop * (0.5 + 0.5 * cos(t * 3.0)), 0.5, 0.9);
  // The scaled mirror must stay inside the frame, or its rim leaves the screen.
  let room = half * 0.5 * (1.0 - zoom) - 0.02;
  let centre = clamp(vp, -room, room);
  let roll = lean + 0.02 * sin(t * 0.37) + 0.13 * drop * sin(t * 2.6);
  let q = p - centre;
  let m = vec2<f32>(q.x * cos(roll) + q.y * sin(roll), -q.x * sin(roll) + q.y * cos(roll)) / zoom;
  let rimD = mceRim(m, half);
  let px = 1.0 / (dimsF.y * zoom);
  let inside = 1.0 - smoothstep(-px, px, rimD);

  let backPos = vec2<f32>(m.x + ringing.x, (m.y + ringing.y) * flip) * dimsF.y + dimsF * 0.5 - 0.5;
  let prev = mceHistory(backPos, dimsI);
  let gain = clamp(mix(0.55, 0.93, depth) + 0.05 * mids + 0.05 * drop, 0.0, 0.97);
  // Old silvering: every bounce loses a little red and gains a little green.
  // Mirror-age tarnish: foxing creeps in from the glass edge and spots the middle. It is
  // paid once per bounce, so the far echoes carry it many times over.
  let fox = 0.6 * mceNoise(m * 7.0 + 50.0) + 0.4 * mceNoise(m * 21.0 + 90.0);
  let age = play * (0.045 + 0.34 * smoothstep(0.15, 0.0, -rimD + (fox - 0.45) * 0.3) + 0.16 * smoothstep(0.62, 0.78, fox));
  let glass = clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.6)) * gain * vec3<f32>(0.965, 1.0, 0.985) * (1.0 - age * vec3<f32>(0.7, 1.0, 1.35));

  // ── Mirror moulding and its bulbs, in the mirror's own coordinates.
  let width = 0.05;
  let moulding = smoothstep(-px, px, rimD) * (1.0 - smoothstep(width - px, width + px, rimD));
  let bevel = 0.35 + 0.65 * abs(sin(clamp(rimD / width, 0.0, 1.0) * 3.1415927));
  let wood = vec3<f32>(0.15, 0.085, 0.045) * bevel;
  let frameHalf = half * 0.5 + width * 0.5;
  let countX = floor(frameHalf.x * 2.0 / 0.13);
  let countY = floor(frameHalf.y * 2.0 / 0.13);
  let pitch = frameHalf * 2.0 / vec2<f32>(countX, countY);
  let cellX = clamp(round((m.x + frameHalf.x) / pitch.x), 0.0, countX);
  let cellY = clamp(round((m.y + frameHalf.y) / pitch.y), 0.0, countY);
  let onRow = vec2<f32>(cellX * pitch.x - frameHalf.x, select(-frameHalf.y, frameHalf.y, m.y > 0.0));
  let onCol = vec2<f32>(select(-frameHalf.x, frameHalf.x, m.x > 0.0), cellY * pitch.y - frameHalf.y);
  let dRow = distance(m, onRow);
  let dCol = distance(m, onCol);
  let rowId = vec2<f32>(cellX + 0.5, select(1.0, 2.0, m.y > 0.0));
  let colId = vec2<f32>(cellY + 0.5, select(3.0, 4.0, m.x > 0.0));
  let flare = vanity * (0.8 + 0.35 * bass + 1.1 * drop);
  var bulbs = vec3<f32>(0.0);
  var glassHot = 0.0;
  for (var i = 0; i < 2; i++) {
    let d = select(dRow, dCol, i == 1);
    let lit = mceBulb(select(rowId, colId, i == 1), t, treble);
    let core = 1.0 - smoothstep(0.0135, 0.0165, d);
    glassHot = max(glassHot, core * lit);
    // Out-of-focus disc: flat with a brighter edge, as a wide lens draws it.
    let size = 0.05;
    let bokeh = (1.0 - smoothstep(size - 0.004, size, d)) * (0.45 + 0.55 * smoothstep(size * 0.55, size * 0.95, d));
    bulbs += MCE_WARM * lit * (exp(-d * 34.0) * 0.5 + bokeh * 0.13);
  }
  bulbs = (bulbs + vec3<f32>(1.0, 0.88, 0.68) * glassHot * 1.9) * flare;

  // ── Travelling flicker: find which mirror of the corridor this pixel's moulding belongs
  // to, then light mirror after mirror. Shown only, never fed back, or every echo would
  // light at once.
  let walk = smoothstep(0.08, 0.8, treble + 0.25 * mids);
  var walking = vec3<f32>(0.0);
  if (walk > 0.0) {
    walking = bulbs * 0.7 * mceWalk(0.0, t);
    var at = m;
    var rimAt = rimD;
    for (var k = 1; k <= 9; k++) {
      if (rimAt > 0.0) {
        break;
      }
      let rel = at - centre;
      at = vec2<f32>(rel.x * cos(roll) + rel.y * sin(roll), -rel.x * sin(roll) + rel.y * cos(roll)) / zoom;
      rimAt = mceRim(at, half);
      if (rimAt > 0.0 && rimAt < width) {
        // Only round that mirror's bulbs, so the echoed cast is not banded with light.
        let slot = (at + frameHalf) / pitch;
        let miss = abs(slot - round(slot)) * pitch;
        let side = abs(abs(at) - frameHalf);
        let near = 1.0 - smoothstep(0.02, 0.045, min(length(vec2<f32>(miss.x, side.y)), length(vec2<f32>(side.x, miss.y))));
        let seen = clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.6));
        walking = (seen * (0.4 + 3.2 * mceLuma(seen)) + 0.015) * vec3<f32>(1.0, 0.76, 0.45) * mceWalk(f32(k), t) * vanity * near;
      }
    }
    walking *= walk;
  }

  // ── Outline light. The warm rim follows the bulbs; the cyan is gathered sideways
  // from last frame's outlines, held in alpha.
  var bleed = 0.0;
  let stride = max(1.0, dimsF.y / 200.0);
  for (var i = 1; i <= 5; i++) {
    let o = vec2<i32>(i32(round(stride * f32(i) * (0.6 + 0.4 * f32(i)))), 0);
    let wgt = 1.0 / (1.0 + 0.7 * f32(i));
    bleed += wgt * (textureLoad(dataTextureC, mceTexel(coord + o, dimsI), 0).a
                  + textureLoad(dataTextureC, mceTexel(coord - o, dimsI), 0).a);
  }
  bleed = clamp(bleed * 0.4, 0.0, 1.0);
  let warmRim = MCE_WARM * edge * 0.55 * flare * (0.6 + 0.4 * smoothstep(0.4, -0.4, p.y));
  let laser = MCE_CYAN * bleedAmt * (edge * 0.9 + bleed * (0.9 + 0.7 * treble + 0.8 * drop));

  // ── The picture: live wall outside the mirror, the hall inside it, and the cast
  // standing in front of both.
  let front = clamp(figureKey + 0.55 * edge, 0.0, 1.0);
  var room3 = mix(live * 0.8, glass, inside);
  room3 = mix(room3, wood, moulding);
  var pic = mix(room3, live, front);
  let behind = 1.0 - figureKey;
  let emissive = clamp(bulbs * behind + warmRim + laser * (1.0 - 0.45 * figureKey) + MCE_CYAN * lockRim * 0.7 * behind, vec3<f32>(0.0), vec3<f32>(6.0));

  // What the next mirror will show. While locked, the hall keeps its old picture.
  let toGlass = clamp(pic + emissive * 0.55, vec3<f32>(0.0), vec3<f32>(1.6));
  let held3 = clamp(textureLoad(dataTextureC, mceTexel(coord, dimsI), 0).rgb, vec3<f32>(0.0), vec3<f32>(1.6));
  let corridor = mix(toGlass, held3, 0.985 * lock);

  // ── Hung echo: a small framed print of the locked hall, shown but not fed back. It
  // drifts toward the vanishing point and goes when the lock lets go.
  var shown = pic;
  var shownLight = emissive + walking * (1.0 - front);
  if (hungAge >= 0.0) {
    let drift = 1.0 - exp(-hungAge * 0.55);
    let e = p - mix(hungAt, centre, 0.5 * drift);
    let tilt = 0.09 * sin(hungAge * 4.0 + 1.0) * exp(-hungAge * 1.1);
    let size = mix(0.34, 0.2, drift);
    let em = vec2<f32>(e.x * cos(tilt) + e.y * sin(tilt), -e.x * sin(tilt) + e.y * cos(tilt)) / size;
    let eRim = mceRim(em, half);
    let ePx = 1.0 / (dimsF.y * size);
    let fade = smoothstep(0.0, 0.12, hungAge) * (1.0 - smoothstep(1.5, 2.5, hungAge)) * behind * mceHeadClear(scr, aspect, faceRadius);
    let eFrame = 1.0 - smoothstep(width - ePx, width + ePx, eRim);
    if (fade * eFrame > 0.0) {
      let ePos = vec2<f32>(em.x, em.y * flip) * dimsF.y + dimsF * 0.5 - 0.5;
      let inGlass = 1.0 - smoothstep(-ePx, ePx, eRim);
      let print = clamp(mceHistory(ePos, dimsI).rgb, vec3<f32>(0.0), vec3<f32>(1.6)) * vec3<f32>(0.9, 1.0, 0.98);
      let lip = 0.35 + 0.65 * abs(sin(clamp(eRim / width, 0.0, 1.0) * 3.1415927));
      let gilt = vec3<f32>(0.42, 0.24, 0.1) * lip;
      shown = mix(shown, mix(gilt, print, inGlass), fade * eFrame);
      shownLight = mix(shownLight, MCE_WARM * 0.25 * vanity * lip * (1.0 - inGlass), fade * eFrame);
    }
  }
  shownLight = clamp(shownLight, vec3<f32>(0.0), vec3<f32>(6.0));

  let glow = mceAces(shownLight);
  let base = clamp(shown, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = mix(live, base + glow * (1.0 - base), guard);

  // Alpha: cast, moulding and light are solid, deep reflections thin out with their
  // brightness; a bound picture keeps its own coverage.
  let solid = clamp(max(max(figureKey, moulding), max(mceLuma(glow) * 1.2, inside * smoothstep(0.0, 0.35, mceLuma(glass)))), 0.0, 1.0) * guard;
  let under = select(0.3, srcA, hasSource);
  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let ground = select(0.3 + 0.45 * figureKey, depthIn, hasSource);
  let hall = mix(ground, ground * 0.4, inside * (1.0 - front) * guard);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, clamp(under + (1.0 - under) * solid, 0.0, 1.0)));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(hall, 0.0, 1.0), 0.0, 0.0, 0.0));
  var keepA = vec4<f32>(corridor, edge);
  if (coord.y == 0 && coord.x < 2) {
    keepA = select(stateB, stateA, coord.x == 0);
  }
  textureStore(dataTextureA, coord, keepA);
}
