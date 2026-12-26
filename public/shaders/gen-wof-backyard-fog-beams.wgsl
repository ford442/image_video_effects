// ═══════════════════════════════════════════════════════════════════
//  WoF Backyard Fog Beams
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardMask, dropFromClicks,
//           dropLastHit, segmentPhase, segmentDrop.
//  Ideas: moving-head laser cones (three heads on the fence line, cyan, magenta and
//         a cyan-white key the pointer aims) cutting through suburban fog;
//         silhouette shadows (each beam is raymarched in 2D from its head to the
//         pixel, and Sobel subject edges along the way attenuate it, so the cast
//         throws real shadow wedges into the fog); curl-advected fog wisps kept in A
//         that catch the laser scatter and the warm porchlight spill; the drop
//         (a 10 s segment hit, a click or a bass slam locks every head onto one
//         point and strobes in sync); the flare (a click fires a fog-cutting
//         flare that blows a clear hole in the wisps); face guard (default off);
//         Tyndall motes (dust that only shows where a cone, shadow included, lights
//         it); porch back-rim (sodium light on the lamp side of every silhouette);
//         dual-head cross-sweep (hold: the fence heads scissor across the pointer);
//         shutter lock (on the drop the cones split into gobo prongs and throw a
//         slowly pulsing star at the lock point).
//  A packing: raw state. r = fog density, g = cyan scatter memory,
//             b = magenta scatter memory, a = warm porch memory.
//             Texel (0,0) = (held-pointer ease 0..1, 0, 0, 0) and carries no fog.
// ═══════════════════════════════════════════════════════════════════
//
//  Episode 3 backyard: a fence, a porch light, fog rolling across the lawn,
//  and three moving-head lasers. Sliders:
//    p1 Fog Density   how much fog the machine pumps in
//    p2 Beam Power    laser brightness and cone width
//    p3 Shadow Depth  how strongly silhouettes block the beams
//    p4 Face Radius   face guard, default 0 = off
//  Pointer: hover aims the key head; hold makes it a tight pin beam and brings the
//  two fence heads across it.
//  Click: a fog-cutting flare and a beam-lock strobe.
//  plasmaBuffer: bass sweeps beam angles and fog density, mids tint, treble strobe.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const FOG_CYAN = vec3<f32>(0.1, 0.9, 1.0);
const FOG_MAGENTA = vec3<f32>(1.0, 0.15, 0.75);
const FOG_PORCH = vec3<f32>(1.0, 0.62, 0.28);
const FOG_STEPS: i32 = 14;

fn fogLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn fogAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn fogHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  return f32(x >> 8u) / 16777216.0;
}

fn fogNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(fogHash(i), fogHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(fogHash(i + vec2<f32>(0.0, 1.0)), fogHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn fogFbm(p: vec2<f32>) -> f32 {
  var s = 0.0;
  var a = 0.5;
  var q = p;
  for (var i = 0; i < 4; i++) {
    s += a * fogNoise(q);
    q = q * 2.03 + vec2<f32>(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

// Curl of an fbm stream function: divergence-free swirl for the wisps.
fn fogCurl(p: vec2<f32>) -> vec2<f32> {
  let e = 0.05;
  let n1 = fogFbm(p + vec2<f32>(0.0, e));
  let n2 = fogFbm(p - vec2<f32>(0.0, e));
  let n3 = fogFbm(p + vec2<f32>(e, 0.0));
  let n4 = fogFbm(p - vec2<f32>(e, 0.0));
  return vec2<f32>(n1 - n2, -(n3 - n4)) / (2.0 * e);
}

fn fogCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

// Procedural backyard: night sky, picket fence, a porch on the left, two people
// standing on the lawn. scr y = 0 at the top.
fn fogYard(scr: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.03, 0.035, 0.07), vec3<f32>(0.01, 0.012, 0.02), scr.y);
  // Lawn.
  let lawn = smoothstep(0.62, 0.64, scr.y);
  col = mix(col, vec3<f32>(0.02, 0.045, 0.02) * (0.7 + 0.5 * fogNoise(scr * vec2<f32>(80.0, 20.0))), lawn);
  // Picket fence.
  let picket = step(0.5, fract(scr.x * 34.0)) * step(0.48 + 0.02 * abs(sin(scr.x * 107.0)), scr.y) * step(scr.y, 0.63);
  let rail = (1.0 - smoothstep(0.003, 0.006, abs(scr.y - 0.53))) * step(scr.y, 0.63);
  col = mix(col, vec3<f32>(0.08, 0.075, 0.07), max(picket, rail) * 0.9);
  // Porch: a wall block with a glowing lamp.
  if (scr.x < 0.16 && scr.y > 0.3) {
    col = vec3<f32>(0.05, 0.04, 0.035);
  }
  let lamp = exp(-length((scr - vec2<f32>(0.13, 0.38)) * vec2<f32>(aspect, 1.0)) * 90.0);
  col += FOG_PORCH * lamp * 3.0;
  // Two figures.
  for (var k = 0; k < 2; k++) {
    let fx = 0.45 + 0.22 * f32(k);
    let sway = 0.01 * sin(t * (1.3 + 0.4 * f32(k)));
    let p = vec2<f32>((scr.x - fx - sway) * aspect, scr.y - 0.62);
    var d = length(p - vec2<f32>(0.0, -0.33)) - 0.045;
    d = min(d, fogCapsule(p, vec2<f32>(0.0, -0.27), vec2<f32>(0.0, -0.08), 0.06));
    d = min(d, fogCapsule(p, vec2<f32>(-0.02, -0.08), vec2<f32>(-0.04, 0.12), 0.028));
    d = min(d, fogCapsule(p, vec2<f32>(0.02, -0.08), vec2<f32>(0.04, 0.12), 0.028));
    d = min(d, fogCapsule(p, vec2<f32>(0.04, -0.24), vec2<f32>(0.12 - 0.05 * f32(k), -0.36 + 0.03 * sin(t * 2.0)), 0.02));
    col = mix(col, vec3<f32>(0.01, 0.01, 0.012), 1.0 - smoothstep(0.0, 0.003, d));
  }
  return col;
}

fn fogSource(scr: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> vec3<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  }
  return fogYard(scr, aspect, t);
}

// Cheap 4-tap gradient magnitude: the silhouette occluder for the beam march.
fn fogEdge(scr: vec2<f32>, px: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> f32 {
  let l = fogLuma(fogSource(scr - vec2<f32>(px.x, 0.0), hasSource, aspect, t));
  let r = fogLuma(fogSource(scr + vec2<f32>(px.x, 0.0), hasSource, aspect, t));
  let a = fogLuma(fogSource(scr - vec2<f32>(0.0, px.y), hasSource, aspect, t));
  let b = fogLuma(fogSource(scr + vec2<f32>(0.0, px.y), hasSource, aspect, t));
  return length(vec2<f32>(r - l, b - a)) * 2.0;
}

// One moving-head cone: brightness at p from a head at h aiming along dir,
// with a 2D shadow march that dims the beam behind silhouette edges.
fn fogBeam(scr: vec2<f32>, head: vec2<f32>, aimAt: vec2<f32>, width: f32, shadowK: f32, gobo: f32,
           px: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> f32 {
  let a = vec2<f32>(aspect, 1.0);
  let toP = (scr - head) * a;
  let dir = normalize((aimAt - head) * a + vec2<f32>(1e-5, 0.0));
  let along = dot(toP, dir);
  if (along <= 0.0) {
    return 0.0;
  }
  let perp = abs(toP.x * dir.y - toP.y * dir.x);
  let across = perp / (width * (0.15 + along));
  // The gobo slides in on the lock: a centre prong and one either side.
  let prongs = mix(1.0, 0.12 + 1.15 * pow(0.5 + 0.5 * cos(across * 5.6), 2.0), gobo);
  let cone = exp(-pow(across, 2.0)) * prongs;
  if (cone < 0.01) {
    return 0.0;
  }
  // March from the head toward the pixel; edges along the way eat the beam.
  var occ = 0.0;
  for (var i = 1; i < FOG_STEPS; i++) {
    let s = f32(i) / f32(FOG_STEPS);
    let q = mix(head, scr, s);
    occ += fogEdge(q, px * 2.0, hasSource, aspect, t);
  }
  let trans = exp(-occ * shadowK / f32(FOG_STEPS) * 6.0);
  return cone * trans / (1.0 + along * 1.2);
}

// Dust hanging in the air: crisp motes on a drifting jittered grid, each turning
// over slowly so it glints and goes out.
fn fogMotes(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> f32 {
  var s = 0.0;
  for (var k = 0; k < 2; k++) {
    let fk = f32(k);
    let cell = 0.034 - 0.013 * fk;
    let p = (scr * vec2<f32>(aspect, 1.0) + vec2<f32>(t * (0.011 + 0.008 * fk), 0.006 * sin(t * 0.4 + fk * 2.0) - t * 0.004)) / cell;
    let id = floor(p);
    let h = fogHash(id + vec2<f32>(7.0 + 40.0 * fk, 3.0));
    if (h < 0.35) {
      continue;
    }
    let at = 0.25 + 0.5 * vec2<f32>(fogHash(id + vec2<f32>(11.0, 5.0)), fogHash(id + vec2<f32>(2.0, 19.0)));
    let d = length(p - id - at) * cell;
    let r = max(0.0012 * (0.7 + 0.7 * h), 0.7 * pxH);
    let turn = pow(0.5 + 0.5 * sin(t * (0.9 + 1.6 * h) + h * 80.0), 4.0);
    s += exp(-d * d / (r * r)) * (0.2 + turn);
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
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;
  let px = 1.0 / dimsF;

  let density = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = clamp(u.zoom_params.y, 0.0, 1.0);
  let shadow = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let down = u.zoom_config.w > 0.5;

  // Is a picture bound? Generator stage clears the source to black.
  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  // Pointer in screen space (mouse y = 0 at the top already).
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));

  let guard = faceGuardAmount(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(0.18 * faceRadius / aspect, 0.22 * faceRadius), 0.04), select(0.0, 1.0, faceRadius > 0.004));

  // ── Drop: segment hit, click or bass slam → beam lock + synced strobe.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let dropSeg = segmentDrop(seg, 0.75, SEGMENT_10S, 0.03, 1.2);
  let dropClick = dropFromClicks(t, 0.02, 1.4);
  let drop = clamp(max(max(dropSeg, dropClick), smoothstep(1.2, 1.8, bass)), 0.0, 1.0);
  let strobe = select(1.0, 0.25 + 0.75 * step(0.5, fract(t * 12.0)), drop > 0.15);

  // Held pointer, eased across frames in C texel (0,0).
  let holdWas = clamp(textureLoad(dataTextureC, vec2<i32>(0, 0), 0).r, 0.0, 1.0);
  let hold = mix(holdWas, select(0.0, 1.0, down), 0.12);

  // ── Heads on the fence line; bass sweeps their aim.
  let sweep = t * 0.35 + bass * 0.6;
  let h0 = vec2<f32>(0.22, 0.47);
  let h1 = vec2<f32>(0.82, 0.47);
  let h2 = vec2<f32>(0.52, 0.02);
  let lastHit = dropLastHit();
  let lockAt = select(vec2<f32>(0.5, 0.35), lastHit.xy, lastHit.z > 0.0);
  // Cross-sweep: held, the two fence heads scissor back and forth over the pointer.
  let scissor = vec2<f32>(0.2 * sin(t * 1.7), 0.05 * cos(t * 1.7));
  let idle0 = mix(vec2<f32>(0.55 + 0.35 * sin(sweep), 0.05), mouse + scissor, hold);
  let idle1 = mix(vec2<f32>(0.45 + 0.35 * sin(sweep * 1.3 + 2.0), 0.08), mouse - scissor, hold);
  let aim0 = mix(idle0, lockAt, drop);
  let aim1 = mix(idle1, lockAt, drop);
  let aim2 = mix(mouse, lockAt, drop * 0.5);
  let width = mix(0.04, 0.12, power) * select(1.0, 0.35, down);
  // The lock hardens the shadows, so the wedges print crisply.
  let shadowK = mix(0.2, 3.0, shadow) * (1.0 + 0.8 * drop);
  let b0 = fogBeam(scr, h0, aim0, width, shadowK, drop, px, hasSource, aspect, t);
  let b1 = fogBeam(scr, h1, aim1, width, shadowK, drop, px, hasSource, aspect, t);
  let b2 = fogBeam(scr, h2, aim2, width * 0.8, shadowK, drop, px, hasSource, aspect, t);

  // ── Fog: curl-advected density in A (exact loads from C).
  let fp = scr * vec2<f32>(aspect, 1.0) * 2.2 + vec2<f32>(t * 0.05, 0.0);
  let vel = fogCurl(fp) * 0.9 + vec2<f32>(0.35 + 0.3 * bass, -0.05);
  let back = clamp(vec2<f32>(coord) - vel, vec2<f32>(0.0), dimsF - 1.0);
  var tap = vec2<i32>(back);
  if (tap.x == 0 && tap.y == 0) {
    tap = vec2<i32>(1, 0);
  }
  let prev = textureLoad(dataTextureC, tap, 0);
  // Fog machine: more in the low lawn layer, pulsing with bass.
  let ground = smoothstep(0.25, 0.85, scr.y);
  let inject = (0.004 + 0.014 * density * (0.7 + 0.5 * bass)) * ground * fogFbm(fp * 1.7 + vec2<f32>(0.0, t * 0.1));
  var fog = prev.r * 0.992 + inject;
  // Flares: each recent click blows a hole that spreads out.
  var flare = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, 4u); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 2.5) {
      continue;
    }
    let rd = length((scr - rip.xy) * vec2<f32>(aspect, 1.0));
    let r = age * 0.4;
    flare += exp(-pow((rd - r) / (0.02 + 0.03 * age), 2.0)) * exp(-age * 1.5) + exp(-rd * 30.0) * exp(-age * 4.0) * 2.0;
    fog *= 1.0 - 0.25 * exp(-rd / max(r, 0.02)) * exp(-age);
  }
  fog = clamp(fog, 0.0, 1.5 * (0.3 + density));

  // Scatter memories: beam light caught by fog lingers as glowing wisps.
  let porchD = length((scr - vec2<f32>(0.13, 0.38)) * vec2<f32>(aspect, 1.0));
  let porch = exp(-porchD * 3.0);
  let cyanScat = max(prev.g * 0.93, (b0 + b2 * 0.6) * fog);
  let magScat = max(prev.b * 0.93, b1 * fog);
  let porchScat = max(prev.a * 0.95, porch * fog * 0.8);

  // ── Motes: lit by the shadowed cones, so a wedge stays dark. The power
  // under 1 lets dust at a cone's soft edge still catch.
  let moteGain = fogMotes(scr, aspect, t, px.y) * mix(1.3, 3.4, power) * (0.6 + 0.4 * density);
  let motes = (FOG_CYAN * pow(b0, 0.7) + FOG_MAGENTA * pow(b1, 0.7) + mix(FOG_CYAN, vec3<f32>(1.0), 0.6) * pow(b2, 0.7)) * moteGain;

  // ── Porch back-rim: relative contrast finds the outline even in the dark, and the
  // side of it that faces the lamp picks up the sodium light.
  let rp = px * clamp(dimsF.y / 720.0, 1.0, 3.0) * 1.5;
  let rl = fogLuma(fogSource(scr - vec2<f32>(rp.x, 0.0), hasSource, aspect, t));
  let rr = fogLuma(fogSource(scr + vec2<f32>(rp.x, 0.0), hasSource, aspect, t));
  let ru = fogLuma(fogSource(scr - vec2<f32>(0.0, rp.y), hasSource, aspect, t));
  let rb = fogLuma(fogSource(scr + vec2<f32>(0.0, rp.y), hasSource, aspect, t));
  let grad = vec2<f32>(rr - rl, rb - ru);
  let gradL = length(grad);
  let outline = smoothstep(0.35, 1.0, gradL / (0.25 * (rl + rr + ru + rb) + 0.012));
  let toLamp = (vec2<f32>(0.13, 0.38) - scr) * vec2<f32>(aspect, 1.0);
  let facing = max(dot(grad / max(gradL, 1e-5), toLamp / max(length(toLamp), 1e-4)), 0.0);
  let rim = outline * facing * exp(-porchD * 1.5) * smoothstep(0.05, 0.14, porchD) * (0.9 + 0.2 * mids);

  // ── Shutter lock: a six-armed gobo star where the heads meet, pulsing at 2 Hz.
  var star = vec3<f32>(0.0);
  if (drop > 0.01) {
    let sq = (scr - lockAt) * vec2<f32>(aspect, 1.0);
    let sr = length(sq);
    let sa = atan2(sq.y, sq.x) * 6.0 / 6.2831853 + 0.25;
    let gap = abs(fract(sa) - 0.5) * 6.2831853 / 6.0 * sr;
    let arm = exp(-pow(gap / (0.004 + 0.02 * sr), 2.0)) * exp(-sr * 6.5);
    let odd = fract(floor(sa) * 0.5) > 0.25;
    let beat = 0.45 + 0.55 * (0.5 + 0.5 * cos(t * 12.566));
    star = (mix(FOG_MAGENTA, FOG_CYAN, select(0.0, 1.0, odd)) * arm * 1.5 + vec3<f32>(0.9, 1.0, 1.0) * exp(-sr * 38.0))
         * drop * beat * mix(0.7, 1.6, power);
  }

  // ── Light.
  let gain = mix(0.6, 2.4, power) * strobe * (1.0 + 0.5 * drop);
  let tint = 1.0 + 0.3 * mids;
  var emissive = FOG_CYAN * (b0 * (0.15 + fog) + cyanScat * 0.8) * gain
               + FOG_MAGENTA * (b1 * (0.15 + fog) + magScat * 0.8) * gain * tint
               + mix(FOG_CYAN, vec3<f32>(1.0), 0.6) * b2 * (0.2 + fog) * gain * (1.0 + 0.4 * treble)
               + FOG_PORCH * (porchScat * 0.9 + porch * fog * 0.4)
               + vec3<f32>(1.0, 0.9, 0.8) * flare * 1.5
               + motes + FOG_PORCH * rim * 0.75 + star;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = fogAces(emissive);

  let src = fogSource(scr, hasSource, aspect, t);
  let veiled = mix(src, vec3<f32>(0.08, 0.09, 0.11), clamp(fog * 0.35, 0.0, 0.5));
  let lit = veiled + light * (vec3<f32>(1.0) - veiled);
  let outRgb = mix(src, lit, guard);
  let lightL = fogLuma(light) * guard;
  let alpha = clamp(select(0.35 + 0.65 * lightL + fog * 0.3, 1.0, hasSource), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.3 + 0.4 * fog + 0.3 * lightL, 0.0, 1.0), 0.0, 0.0, 0.0));
  var stored = vec4<f32>(fog, clamp(cyanScat, 0.0, 4.0), clamp(magScat, 0.0, 4.0), clamp(porchScat, 0.0, 4.0));
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(hold, 0.0, 0.0, 0.0);
  }
  textureStore(dataTextureA, coord, stored);
}
