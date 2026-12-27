// ═══════════════════════════════════════════════════════════════════
//  WoF Vinyl Groove Laser Read
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardAmount, segmentPhase, segmentDrop.
//           _gen_pointer.wgsl: genPointerUv, genRippleUv, genFlipY.
//  Ideas: etched picture disc (record grooves that bend round the cast like contour
//         lines, with quiet track gaps and rotating light wedges); laser tonearm (the
//         pointer sets the radius it reads; the groove it has read glows and turns away
//         with the record, kept in A); waveform sparks (the FFT stands up as bars either
//         side of the groove behind the stylus, crimson out, cyan in); needle drop (a
//         click throws a jagged electric crackle ring); scratch spin (the drop rocks the
//         disc back and forth while alternate tracks strobe in turn); beam dust (specks
//         turn with the record and flare only where the laser arm passes); groove wear
//         (with music, the inner rings go grey and lose their sheen in turning patches);
//         tonearm scrub (dragging while held turns the light on the disc and leaves a
//         short jagged crackle in the grooves behind the needle); backspin streaks (on
//         the drop each track throws a comet whose tail follows the scratch direction).
//  A packing: raw state. rgb = turning laser light (not tone-mapped), a = groove read heat 0..1.
//             Texel (0,0) = (last needle point xy, scrub turn, scrub speed) and texel
//             (1,0) = (music ease 0..1, held ease 0..1, was held, clock); no picture is
//             read from those two.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Groove Density  grooves across the disc
//    p2 Laser Power     stylus, sparks and read-out glow
//    p3 Etch Depth      how dark the disc is and how far grooves bend round the cast
//    p4 Face Guard      ellipse kept clear of the disc, default 0 = off
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const VGL_CRIMSON = vec3<f32>(1.0, 0.07, 0.14);
const VGL_CYAN = vec3<f32>(0.08, 0.85, 1.0);
const VGL_TAU: f32 = 6.2831853;
const VGL_RIM: f32 = 0.7;

fn vglLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn vglAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn vglHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p + vec2<f32>(0.0));
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = (x ^ (x >> 15u)) * 739982445u;
  x = (x ^ (x >> 13u)) * 2654435769u;
  return f32((x ^ (x >> 16u)) >> 8u) / 16777216.0;
}

fn vglNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(vglHash(i), vglHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(vglHash(i + vec2<f32>(0.0, 1.0)), vglHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn vglCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let ab = b - a;
  let h = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
  return length(p - a - ab * h) - r;
}

// True when a picture is bound. Nine spread taps, so one dark patch does not
// flip the shader into its stand-in scene.
fn vglHasSource() -> bool {
  var sum = 0.0;
  for (var i = 0; i < 9; i++) {
    let o = vec2<f32>(0.18 + 0.32 * f32(i % 3), 0.18 + 0.32 * f32(i / 3));
    sum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  return sum > 0.03;
}

// Stand-in cast: a DJ in headphones, one hand up. p is centred, y down.
fn vglFigure(p: vec2<f32>, t: f32) -> f32 {
  let q = p - vec2<f32>(0.01 * sin(t * 1.9), 0.008 * abs(sin(t * 1.9)));
  var d = length((q - vec2<f32>(0.0, -0.13)) * vec2<f32>(1.0, 0.86)) - 0.075;
  d = min(d, vglCapsule(q, vec2<f32>(-0.085, -0.135), vec2<f32>(-0.085, -0.1), 0.026));
  d = min(d, vglCapsule(q, vec2<f32>(0.085, -0.135), vec2<f32>(0.085, -0.1), 0.026));
  let band = abs(length(q - vec2<f32>(0.0, -0.125)) - 0.096) - 0.008;
  d = min(d, max(band, q.y + 0.125));
  d = min(d, vglCapsule(q, vec2<f32>(0.0, 0.0), vec2<f32>(0.0, 0.05), 0.04));
  d = min(d, vglCapsule(q, vec2<f32>(-0.09, 0.12), vec2<f32>(0.09, 0.12), 0.06));
  d = min(d, vglCapsule(q, vec2<f32>(0.0, 0.16), vec2<f32>(0.0, 0.55), 0.115));
  d = min(d, vglCapsule(q, vec2<f32>(0.13, 0.12), vec2<f32>(0.235, 0.02), 0.028));
  return min(d, vglCapsule(q, vec2<f32>(0.235, 0.02), vec2<f32>(0.215, -0.16), 0.023));
}

fn vglScene(scr: vec2<f32>, hasSource: bool, t: f32) -> vec3<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  }
  let dims = vec2<f32>(textureDimensions(writeTexture));
  let p = (scr - 0.5) * vec2<f32>(dims.x / max(dims.y, 1.0), 1.0);
  let l = p - vec2<f32>(-0.3, -0.15);
  let r = p - vec2<f32>(0.35, 0.05);
  let wall = vec3<f32>(0.05, 0.035, 0.07) + vec3<f32>(0.3, 0.05, 0.09) * exp(-dot(l, l) * 6.0) + vec3<f32>(0.03, 0.17, 0.24) * exp(-dot(r, r) * 6.0);
  let d = vglFigure(p, t);
  let rim = exp(-max(-d, 0.0) * 45.0);
  let skin = vec3<f32>(0.34, 0.23, 0.21) * (0.55 + 0.45 * smoothstep(0.2, -0.25, p.y))
           + rim * mix(vec3<f32>(0.55, 0.12, 0.16), vec3<f32>(0.1, 0.42, 0.52), smoothstep(-0.06, 0.08, p.x));
  return mix(wall, skin, 1.0 - smoothstep(-0.002, 0.003, d));
}

// Soft matte for the cast. Against a bound picture it is a background key: how far
// the colour is from every tap along the frame edge, weighted toward the middle.
fn vglCastKey(scr: vec2<f32>, p: vec2<f32>, hasSource: bool, t: f32) -> f32 {
  if (!hasSource) {
    return 1.0 - smoothstep(-0.002, 0.004, vglFigure(p, t));
  }
  let o = vec2<f32>(0.004, 0.006);
  let c = 0.25 * (vglScene(scr + o, hasSource, t) + vglScene(scr - o, hasSource, t)
                + vglScene(scr + vec2<f32>(o.x, -o.y), hasSource, t) + vglScene(scr + vec2<f32>(-o.x, o.y), hasSource, t));
  var gap = 9.0;
  for (var i = 0; i < 6; i++) {
    let e = vec2<f32>(select(0.04, 0.96, (i & 1) == 1), 0.06 + 0.27 * f32(i / 2));
    gap = min(gap, distance(c, textureSampleLevel(readTexture, u_sampler, e, 0.0).rgb));
  }
  let x = (scr.x - 0.5) * 2.3;
  return smoothstep(0.1, 0.32, gap) * exp(-x * x * x * x);
}

// Wide blur of the picture's luma: the relief the grooves ride over.
fn vglRelief(scr: vec2<f32>, half: vec2<f32>, hasSource: bool, t: f32) -> f32 {
  var sum = 0.0;
  for (var i = 0; i < 12; i++) {
    let a = f32(i) * 2.39996;
    let r = 0.05 * sqrt((f32(i) + 0.5) / 12.0);
    sum += vglLuma(vglScene(scr + vec2<f32>(cos(a), sin(a)) * r / half, hasSource, t));
  }
  return sum / 12.0;
}

fn vglSobel(scr: vec2<f32>, texel: vec2<f32>, hasSource: bool, t: f32) -> f32 {
  var g = vec2<f32>(0.0);
  for (var y = -1; y <= 1; y++) {
    for (var x = -1; x <= 1; x++) {
      if (x == 0 && y == 0) {
        continue;
      }
      let l = vglLuma(vglScene(scr + vec2<f32>(f32(x), f32(y)) * texel, hasSource, t));
      g += l * vec2<f32>(f32(x) * (2.0 - f32(abs(y))), f32(y) * (2.0 - f32(abs(x))));
    }
  }
  return length(g);
}

// A's texels (0,0) and (1,0) carry state, so picture reads of them go to the next row.
fn vglTexel(i: vec2<i32>, dims: vec2<i32>) -> vec2<i32> {
  let c = clamp(i, vec2<i32>(0), dims - 1);
  return select(c, vec2<i32>(c.x, 1), c.y == 0 && c.x < 2);
}

// Seconds since last frame, from the clock kept in state (fract(t) + 1, 0 = never written).
fn vglStep(clock: f32, t: f32) -> f32 {
  if (clock < 0.999 || clock > 2.001) {
    return 0.0;
  }
  return min(fract(fract(t) - clock + 2.0), 0.05);
}

// Loudness eased across frames: wakes in about half a second, settles over a few.
fn vglPlay(was: f32, bass: f32, mids: f32, treble: f32, dt: f32) -> f32 {
  let loud = smoothstep(0.04, 0.4, max(bass, max(mids, treble)));
  let now = clamp(was, 0.0, 1.0);
  let next = now + (loud - now) * (1.0 - exp(-dt * select(0.7, 4.0, loud > now)));
  return select(next, 0.0, next < 0.002);
}

// The head's place in frame. New overlays stay off it even with Face Guard at 0.
fn vglHeadClear(scr: vec2<f32>, aspect: f32, faceRadius: f32) -> f32 {
  return faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(max(0.14, 0.2 * faceRadius) / aspect, max(0.18, 0.24 * faceRadius)), 0.05));
}

fn vglHistory(pos: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let b = floor(pos);
  let f = pos - b;
  let i = vec2<i32>(b);
  let c00 = textureLoad(dataTextureC, vglTexel(i, dims), 0);
  let c10 = textureLoad(dataTextureC, vglTexel(i + vec2<i32>(1, 0), dims), 0);
  let c01 = textureLoad(dataTextureC, vglTexel(i + vec2<i32>(0, 1), dims), 0);
  let c11 = textureLoad(dataTextureC, vglTexel(i + vec2<i32>(1, 1), dims), 0);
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
  let hasSource = vglHasSource();
  let flip = select(-1.0, 1.0, hasSource);
  let scr = select(genFlipY(suv), suv, hasSource);
  let half = vec2<f32>(aspect, 1.0);
  let p = (scr - 0.5) * half;
  let ptr = (genFlipY(genPointerUv()) - 0.5) * half;
  let held = u.zoom_config.w > 0.5;
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let guard = faceGuardAmount(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(0.2 * faceRadius / aspect, 0.24 * faceRadius), 0.04), select(0.0, 1.0, faceRadius > 0.004));
  let density = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = mix(0.15, 1.6, clamp(u.zoom_params.y, 0.0, 1.0));
  let etch = clamp(u.zoom_params.z, 0.0, 1.0);

  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let drop = max(segmentDrop(seg, 0.65, SEGMENT_10S, 0.04, 1.7), smoothstep(1.3, 1.9, bass));
  let rock = drop * sin(t * 11.0);

  // Eased state from last frame.
  let wasA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let wasB = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let dt = vglStep(wasB.w, t);
  let play = vglPlay(wasB.x, bass, mids, treble, dt);
  var grip = clamp(wasB.y, 0.0, 1.0);
  grip += (select(0.0, 1.0, held) - grip) * (1.0 - exp(-dt * 6.0));
  grip = select(grip, 0.0, grip < 0.002);
  let scrubTurn = clamp(wasA.z, -3.0, 3.0);
  let headClear = vglHeadClear(scr, aspect, faceRadius);

  let r = length(p);
  let th = atan2(p.y, p.x);
  let radial = p / max(r, 1e-4);
  let swirl = vec2<f32>(-radial.y, radial.x);
  let disc = smoothstep(0.1, 0.17, r) * (1.0 - smoothstep(VGL_RIM - 0.004, VGL_RIM, r));

  let figureKey = vglCastKey(scr, p, hasSource, t);
  // Scratching drags the picture with the disc, but never the cast.
  let drag = swirl * rock * 0.03 * disc * (1.0 - figureKey);
  let src = select(vec4<f32>(0.0), textureSampleLevel(readTexture, u_sampler, scr, 0.0), hasSource);
  let plain = vglScene(scr, hasSource, t);
  let pic = vglScene(scr + drag / half, hasSource, t);

  // ── Grooves. The blurred luma lifts and sinks the spiral, so the lines crowd and
  // bend where the cast stands, as contour lines do.
  let relief = vglRelief(scr, half, hasSource, t);
  let edge = smoothstep(0.35, 1.3, vglSobel(scr, vec2<f32>(1.5) / dimsF, hasSource, t));
  // Finest pitch the frame can resolve; the slider spans the range below it.
  let finest = min(120.0, dimsF.y / 5.0);
  let lines = finest * mix(0.3, 1.0, density);
  let rho = r + (relief - 0.3) * 0.15 * etch - th / VGL_TAU / lines;
  let g = rho * lines;
  let ridge = 0.5 + 0.5 * cos(g * VGL_TAU);
  let trackPos = rho * 9.0;
  let gap = 1.0 - smoothstep(0.03, 0.06, abs(fract(trackPos) - 0.5));
  let track = floor(trackPos + 0.5);
  let groove = mix(ridge, 0.15, gap);

  // Vinyl darkens the picture; the cast keeps most of its light and takes finer lines.
  let press = disc * mix(0.45, 1.0, etch) * (1.0 - 0.86 * figureKey);
  var body = pic * (1.0 - press * (0.62 + 0.3 * (1.0 - groove)));
  body *= 1.0 - 0.13 * etch * disc * figureKey * (1.0 - ridge);
  body *= 1.0 - 0.6 * edge * etch * disc * (1.0 - ridge);

  // Two light wedges on the grooves. Each groove is cut a little differently, so
  // the wedges break up into threads that turn with the record.
  let spin = t * 0.9 + rock * 0.55 + scrubTurn;
  let onDisc = vec2<f32>(cos(th - spin), sin(th - spin)) * r;
  let grain = vglNoise(vec2<f32>(cos(th - spin), sin(th - spin)) * 5.0 + vec2<f32>(floor(g) * 7.31 + 40.0, 90.0));
  let wedgeA = pow(abs(cos(th + 0.72 - 0.12 * sin(t * 0.4) - rock * 0.2)), 22.0);
  let wedgeB = pow(abs(cos(th - 0.62 + 0.1 * sin(t * 0.33) - rock * 0.2)), 34.0);
  let sheen = (vec3<f32>(1.0, 0.42, 0.4) * wedgeA + vec3<f32>(0.4, 0.85, 1.0) * wedgeB) * (0.25 + 0.75 * ridge) * (0.35 + 0.9 * grain) + vec3<f32>(0.25, 0.2, 0.24) * gap * 0.5 * (wedgeA + wedgeB);
  // Groove wear: inner grooves run slowest and wear first. Worn patches turn with the
  // disc, go grey and stop catching the light.
  let inner = 1.0 - smoothstep(0.2, 0.52, r);
  let worn = play * disc * (1.0 - figureKey) * inner * smoothstep(0.3, 0.75, vglNoise(onDisc * 9.0 + vec2<f32>(40.0, 70.0)) + 0.4 * inner);
  body = mix(body, vec3<f32>(vglLuma(body) * 0.9 + 0.045), 0.75 * worn);
  var emissive = sheen * press * (0.75 + 0.3 * mids) * (1.0 - 0.72 * worn);

  // Strobe marks on the platter rim: they stand still until the scratch rocks them.
  let marks = smoothstep(0.35, 0.5, cos(th * 90.0 - rock * 14.0)) * (1.0 - smoothstep(0.008, 0.011, abs(r - VGL_RIM - 0.02)));
  let platter = smoothstep(VGL_RIM, VGL_RIM + 0.003, r) * (1.0 - smoothstep(VGL_RIM + 0.037, VGL_RIM + 0.04, r));
  body = mix(body, vec3<f32>(0.06, 0.06, 0.07), platter * 0.85);
  emissive += VGL_CRIMSON * marks * (0.55 + 0.7 * bass) + vec3<f32>(0.3) * platter * wedgeA;

  // ── Laser tonearm. The pointer sets the reading radius; at rest it wanders.
  let ptrR = length(ptr);
  let steer = smoothstep(0.015, 0.06, ptrR);
  let restDir = vec2<f32>(cos(-0.5), sin(-0.5));
  let aimRaw = mix(restDir, ptr / max(ptrR, 1e-4), steer);
  let aim = aimRaw / max(length(aimRaw), 1e-3);
  let readR = clamp(mix(0.34 + 0.09 * sin(t * 0.21), ptrR, steer), 0.13, VGL_RIM - 0.01);
  let tip = aim * readR;
  let pivot = vec2<f32>(aspect * 0.5 - 0.05, -0.45);
  let armD = vglCapsule(p, pivot, tip, 0.0);
  let armOn = 1.0 - smoothstep(0.0035, 0.0055, armD);
  let hub = 1.0 - smoothstep(0.03, 0.033, distance(p, pivot));
  body = mix(body, vec3<f32>(0.16, 0.16, 0.18), max(armOn, hub) * 0.9);
  let hot = select(1.0, 1.7, held);
  emissive += VGL_CRIMSON * exp(-armD * armD * 26000.0) * 0.8 * power * hot;
  let tipD = distance(p, tip);
  emissive += (vec3<f32>(1.0, 0.75, 0.8) * exp(-tipD * tipD * 9000.0) * 3.0
            + mix(VGL_CRIMSON, VGL_CYAN, 0.5 + 0.5 * sin(t * 2.3)) * exp(-tipD * 26.0) * 0.6) * power * hot;

  // Beam dust: specks fixed to the record, dark until the arm's light crosses them.
  let lift = max(play, grip);
  if (lift > 0.0) {
    let lane = onDisc * 34.0;
    let speck = floor(lane) + 60.0;
    let at = vec2<f32>(vglHash(speck), vglHash(speck + 137.0)) * 0.5 + 0.25;
    let size = 0.09 + 0.13 * vglHash(speck + 291.0);
    let mote = (1.0 - smoothstep(size * 0.45, size, distance(fract(lane), at))) * step(0.5, vglHash(speck + 411.0));
    let beam = exp(-armD * armD * 700.0) + 0.7 * exp(-tipD * 13.0);
    emissive += mix(vec3<f32>(1.0, 0.86, 0.8), VGL_CRIMSON, 0.25) * mote * beam * lift * 2.2 * power * disc * (1.0 - 0.7 * figureKey);
  }

  // The ring being read, thin and bright.
  let off = r - readR;
  let ring = exp(-off * off * 60000.0);
  emissive += mix(VGL_CRIMSON, VGL_CYAN, 0.5 + 0.5 * cos(th - spin)) * ring * 0.35 * power * disc * (1.0 - 0.6 * figureKey);

  // ── Waveform sparks: behind the stylus the spectrum stands on the groove. Bass is
  // nearest the needle. The plasma bands scale the bins, so it moves without an FFT too.
  let since = fract((th - atan2(aim.y, aim.x)) / VGL_TAU) * VGL_TAU;
  let wx = since / 3.4;
  if (wx < 1.0 && abs(off) < 0.2) {
    let cell = floor(wx * 72.0);
    let bin = clamp(extraBuffer[5u + u32(cell * cell * 0.018)], 0.0, 1.5);
    let band = mix(mix(bass, mids, smoothstep(0.0, 0.45, wx)), treble, smoothstep(0.45, 1.0, wx));
    let tick = floor(t * 11.0) % 997.0;
    let live = mix(vglHash(vec2<f32>(cell + 0.5, tick)), vglHash(vec2<f32>(cell + 0.5, tick + 1.0)), fract(t * 11.0));
    let level = clamp(0.07 + band * (0.2 + 0.8 * live) * 0.75 + bin * 0.8, 0.0, 1.6) * (1.0 - wx) * (0.6 + 0.4 * (1.0 - wx));
    let tall = 0.004 + 0.105 * level;
    let bar = 1.0 - smoothstep(0.24, 0.38, abs(fract(wx * 72.0) - 0.5));
    let reachIn = abs(off) / tall;
    let glow = bar * (1.0 - smoothstep(0.85, 1.0, reachIn)) * (0.35 + 0.65 * reachIn);
    emissive += select(VGL_CYAN, VGL_CRIMSON, off > 0.0) * glow * (0.5 + level) * 1.25 * power * (1.0 - 0.65 * figureKey);
  }

  // ── What has been read turns away with the record: rotate the history back.
  let turn = 0.017 + 0.05 * drop * cos(t * 11.0);
  let back = vec2<f32>(p.x * cos(turn) + p.y * sin(turn), -p.x * sin(turn) + p.y * cos(turn)) * 0.9992;
  let backPos = vec2<f32>(back.x, back.y * flip) * dimsF.y + dimsF * 0.5 - 0.5;
  let prev = vglHistory(backPos, vec2<i32>(dims));
  let inject = exp(-tipD * tipD * 7000.0) * power * hot;
  // Sparks spit off the needle in a fan of grains that change a few times a second.
  let grit = floor((p - tip) * 210.0);
  let spit = step(0.955 - 0.05 * treble, vglHash(grit + vec2<f32>(floor(t * 9.0) % 512.0 * 3.0, 17.0))) * exp(-tipD * 22.0) * (0.25 + 0.9 * treble + drop);
  // Tonearm scrub: the needle's path since last frame rips static out of the grooves it
  // crossed. The read-out turns and fades it, so the trail stays short.
  let lastTip = clamp(wasA.xy, -half, half);
  let gripped = held && wasB.z > 0.5 && dt > 0.0;
  let moved = distance(tip, lastTip) / max(dt, 0.004);
  let scrubV = select(0.0, clamp(mix(wasA.w, moved, 0.5), 0.0, 8.0), gripped);
  let scrub = smoothstep(0.08, 0.7, scrubV);
  var ripped = 0.0;
  if (scrub > 0.0) {
    let path = max(vglCapsule(p, lastTip, tip, 0.0), 0.0);
    // Scratches belong to the disc, so they build up as jags and not as a blur.
    let nick = fract((th - spin) / VGL_TAU + 0.004 * vglHash(vec2<f32>(floor(g) + 80.0, 11.0)));
    ripped = step(0.74, vglHash(vec2<f32>(floor(g) + 80.0, floor(nick * 170.0) + 200.0))) * (0.35 + 0.65 * ridge) * exp(-path * path * 420.0) * scrub;
  }
  let sweepRaw = (atan2(tip.y, tip.x) - atan2(lastTip.y, lastTip.x)) / VGL_TAU;
  let sweep = clamp((sweepRaw - round(sweepRaw)) * VGL_TAU, -0.6, 0.6);
  let turnNow = clamp((scrubTurn + select(0.0, sweep, gripped)) * exp(-dt * 1.3), -3.0, 3.0);
  let stateA = vec4<f32>(tip, select(turnNow, 0.0, abs(turnNow) < 0.001), scrubV);
  let stateB = vec4<f32>(play, grip, select(0.0, 1.0, held), fract(t) + 1.0);
  emissive += mix(vec3<f32>(1.0), VGL_CYAN, 0.35) * ripped * 2.2 * power * disc * (1.0 - 0.6 * figureKey);
  let light = clamp(prev.rgb * 0.984 + mix(vec3<f32>(1.0), VGL_CYAN, 0.5) * ripped * 0.8 * power + mix(VGL_CRIMSON, VGL_CYAN, 0.5 + 0.5 * sin(t * 0.9)) * inject * 0.32 + vec3<f32>(1.0, 0.7, 0.55) * spit * 0.35 * power, vec3<f32>(0.0), vec3<f32>(5.0));
  let heat = clamp(max(prev.a * 0.988, inject), 0.0, 1.0);
  emissive += light * (0.25 + 1.15 * ridge) * disc * (1.0 - 0.6 * figureKey) + vec3<f32>(1.0, 0.5, 0.4) * heat * heat * ridge * 0.25 * disc * (1.0 - figureKey);
  emissive += vec3<f32>(1.0, 0.8, 0.7) * spit * 1.4 * power;

  // ── Needle drop: a jagged crackle ring from each recent click.
  let clicks = min(u32(u.config.y), 50u);
  for (var j = 0u; j < min(clicks, 4u); j++) {
    let id = clicks - 1u - j;
    let start = u.ripples[id].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 1.6) {
      continue;
    }
    let d = p - (genFlipY(genRippleUv(id)) - 0.5) * half;
    let dr = length(d);
    let dir = d / max(dr, 1e-4);
    let step12 = floor(age * 14.0) + fract(start) * 50.0;
    let jag = vglNoise(dir * 5.0 + vec2<f32>(step12 * 3.1 + 30.0, 30.0)) - 0.5 + 0.55 * (vglNoise(dir * 15.0 + vec2<f32>(60.0, step12 * 1.7 + 60.0)) - 0.5);
    let grow = 0.03 + 0.62 * (1.0 - exp(-age * 2.0));
    let arc = abs(dr - grow - jag * (0.035 + 0.1 * grow));
    let fork = abs(dr - grow * 0.9 + jag * (0.05 + 0.12 * grow));
    let env = exp(-age * 2.4) * smoothstep(1.6, 1.2, age);
    emissive += (mix(vec3<f32>(1.0), VGL_CYAN, 0.45) * exp(-arc * 330.0) * 2.6 + VGL_CYAN * exp(-arc * 42.0) * 0.45
              + VGL_CRIMSON * exp(-fork * 240.0) * 1.5) * env;
    emissive += vec3<f32>(1.0, 0.9, 0.85) * exp(-dr * dr * 900.0) * exp(-age * 9.0) * 3.0;
  }

  // ── Scratch strobe: odd and even tracks trade places, so half the disc is lit at
  // any time and the frame's overall brightness holds while the tracks flash.
  if (drop > 0.01) {
    let swing = smoothstep(-0.25, 0.25, sin(t * 17.0));
    let odd = abs(track - 2.0 * floor(track * 0.5));
    let lit = mix(1.0 - odd, odd, swing);
    let spokes = 0.35 + 0.65 * smoothstep(0.1, 0.5, cos(th * 24.0 - rock * 9.0));
    emissive += mix(VGL_CRIMSON, VGL_CYAN, odd) * lit * spokes * (0.2 + 0.8 * ridge) * (1.0 - gap) * drop * 0.6 * power * disc * (1.0 - 0.85 * figureKey);
  }

  // ── Backspin streaks: one comet per track. The tail trails the scratch, so it swaps
  // sides as the disc changes direction.
  if (drop > 0.01) {
    let head = vglHash(vec2<f32>(track + 5.0, 23.0)) * VGL_TAU + spin * 0.5 + rock * 1.4;
    let lag = fract((head - th) / VGL_TAU);
    let tailA = exp(-lag * 8.0) * smoothstep(0.0, 0.006, lag);
    let tailB = exp(-(1.0 - lag) * 8.0) * smoothstep(0.0, 0.006, 1.0 - lag);
    let streak = mix(tailB, tailA, smoothstep(-0.5, 0.5, cos(t * 11.0)));
    let lane = 1.0 - smoothstep(0.12, 0.4, abs(fract(trackPos + 0.5) - 0.5));
    let odd = abs(track - 2.0 * floor(track * 0.5));
    emissive += (mix(VGL_CYAN, VGL_CRIMSON, odd) * streak * 1.5 + vec3<f32>(1.0, 0.9, 0.85) * pow(streak, 6.0) * 1.4)
              * lane * (0.3 + 0.7 * ridge) * drop * power * disc * (1.0 - 0.92 * figureKey) * headClear;
  }

  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(6.0));
  let glowOut = vglAces(emissive);
  let base = clamp(body, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = mix(plain, base + glowOut * (1.0 - base), guard);

  // Alpha: pressed vinyl and laser light are solid; a bound picture keeps its own.
  let solid = clamp(max(press * 0.8, vglLuma(glowOut) * 1.3), 0.0, 1.0) * guard;
  let under = select(0.3 + 0.6 * figureKey, src.a, hasSource);
  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let ground = select(0.25 + 0.45 * figureKey, depthIn, hasSource);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, clamp(under + (1.0 - under) * solid, 0.0, 1.0)));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(ground + 0.03 * (ridge - 0.5) * press * guard, 0.0, 1.0), 0.0, 0.0, 0.0));
  var keepA = vec4<f32>(light, heat);
  if (coord.y == 0 && coord.x < 2) {
    keepA = select(stateB, stateA, coord.x == 0);
  }
  textureStore(dataTextureA, coord, keepA);
}
