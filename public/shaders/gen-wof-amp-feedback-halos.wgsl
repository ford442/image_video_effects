// ═══════════════════════════════════════════════════════════════════
//  WoF Amp Feedback Halos
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardMask, dropFromClicks,
//           segmentPhase, segmentBuild, segmentDrop.
//  Ideas: standing-wave halos (three stage-monitor modes, one per plasmaBuffer band,
//         stand in place around every Sobel silhouette edge: amber for bass, magenta
//         for mids, cyan for treble); spring-damped echo (each texel's halo level is a
//         spring kept in A that rings when its target jumps, plus a slow echo tail);
//         the feedback surge (a 10 s build-hit-settle arc, a click or a bass slam
//         pushes the halos out and makes them howl); the feedback node (the pointer is
//         a microphone: halos near it get louder and it radiates its own howl rings;
//         a click fires a ring burst from there); face guard (default off);
//         tube overdrive (bass peaks clip the bass mode: squared rings, a second
//         harmonic between them, amber in the valleys); interference pearls (two
//         monitors at the stage lip bead the rings along hyperbolas); acoustic sweet
//         spot (hold or click: the modes lock in phase there, with a quiet null round
//         it); cabinet thump (the drop sends one pressure ring out of the amp that
//         bends the picture).
//  A packing: raw state, never tone-mapped. Per texel r = the nearest Sobel edge texel
//             it knows of, as row * width + column + 1 (0 = none yet), g = spring
//             position, b = spring velocity, a = echo tail.
//             Texel (0,0) = (0, 1 once the guard was parked, face centre x, face centre y)
//             and carries no halo.
// ═══════════════════════════════════════════════════════════════════
//
//  Cutaway for Weeks on Fire cast footage: the guitar amp and the stage monitors
//  start to feed back, and the howl shows up as standing-wave rings that hang
//  around everyone in frame. The silhouettes come from a Sobel pass on the
//  picture; a nearest-edge field grown across frames in A (each texel keeps the
//  position of the closest edge it has heard of) tells every pixel how far it is
//  from the nearest edge, and the rings are standing waves in that
//  distance: cos(k · d) · cos(ω · t), shown as (0.5 + 0.5 · wave)^2.5 so the rings
//  are thin. The mode clocks stay under 1 Hz, so the nodes and antinodes trade
//  places slowly and the overall light never strobes.
//
//  Sliders:
//    p1 Feedback     halo reach and loudness
//    p2 Hum          how hard the three bands drive their modes
//    p3 Edge Gate    Sobel threshold: higher keeps only strong outlines
//    p4 Face Radius  face guard from _wof.wgsl, default 0 = off. While it is on,
//                    holding the pointer parks the ellipse (kept in A texel (0,0)).
//  Pointer: hover moves the feedback node; hold (guard off) locks it into a howl;
//  click fires a ring burst from the click and a feedback surge, and leaves a sweet
//  spot there for a few seconds.
//
//  The source is relit, never tone-mapped: only the added light goes through ACES,
//  so inside the guard the output is the source exactly.
//
//  Screen space below is `scr` (y = 0 at the top of the screen). With a picture
//  bound this is the storage uv; with none (generator stage, row 0 shown at the
//  bottom) it is flipped and a procedural stage with a guitarist, an amp stack
//  and a monitor wedge stands in for the footage.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const AMP_AMBER = vec3<f32>(1.0, 0.52, 0.16);
const AMP_MAGENTA = vec3<f32>(1.0, 0.2, 0.72);
const AMP_CYAN = vec3<f32>(0.18, 0.86, 1.0);
const AMP_TAU: f32 = 6.2831853;
const AMP_BURSTS: u32 = 6u;

fn ampLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn ampAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ampHash(p: vec2<f32>) -> f32 {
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

fn ampNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = ampHash(i);
  let b = ampHash(i + vec2<f32>(1.0, 0.0));
  let c = ampHash(i + vec2<f32>(0.0, 1.0));
  let d = ampHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn ampCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn ampBox(p: vec2<f32>, c: vec2<f32>, halfSize: vec2<f32>) -> f32 {
  let d = abs(p - c) - halfSize;
  return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}

// Procedural stand-in for the footage: a club stage. A guitarist stands in
// warm backlit haze, an amp stack glows on the right, a monitor wedge sits on
// the lip of the stage. `scr` has y = 0 at the top.
fn ampStage(scr: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  // Back wall and haze, brightest behind the player so the outline reads.
  let hp = (scr - vec2<f32>(0.42, 0.42)) * vec2<f32>(aspect, 1.0);
  var col = vec3<f32>(0.02, 0.018, 0.03) + vec3<f32>(0.36, 0.2, 0.12) * exp(-dot(hp, hp) * 3.2);
  col += vec3<f32>(0.05, 0.04, 0.09) * ampNoise(scr * vec2<f32>(5.0, 3.0) + vec2<f32>(t * 0.05, 0.0));
  // Stage floor.
  let floorMask = smoothstep(0.86, 0.865, scr.y);
  col = mix(col, vec3<f32>(0.05, 0.04, 0.035) * (0.8 + 0.4 * ampNoise(scr * vec2<f32>(40.0, 8.0))), floorMask);

  // Amp stack: two cabinets and a head, grille cloth, a red power lamp.
  let ampX = 0.8;
  let cab = ampBox(scr, vec2<f32>(ampX, 0.7), vec2<f32>(0.1, 0.16));
  let ampHead = ampBox(scr, vec2<f32>(ampX, 0.49), vec2<f32>(0.1, 0.045));
  let grille = 0.5 + 0.5 * sin(scr.x * 900.0) * sin(scr.y * 900.0);
  let cabSeam = 1.0 - smoothstep(0.002, 0.004, abs(scr.y - 0.7));
  if (cab < 0.0) {
    col = vec3<f32>(0.035, 0.03, 0.03) + vec3<f32>(0.02) * grille - vec3<f32>(0.02) * cabSeam;
  }
  if (ampHead < 0.0) {
    col = vec3<f32>(0.05, 0.045, 0.04);
  }
  let powerLamp = exp(-length((scr - vec2<f32>(ampX + 0.07, 0.49)) * vec2<f32>(aspect, 1.0)) * 300.0);
  col += vec3<f32>(1.0, 0.1, 0.05) * powerLamp * 2.0;

  // Monitor wedge on the stage lip.
  let wq = scr - vec2<f32>(0.5, 0.875);
  let wedge = max(abs(wq.x) - 0.09 + wq.y * 0.4, abs(wq.y) - 0.03);
  if (wedge < 0.0) {
    col = vec3<f32>(0.03, 0.03, 0.035);
  }

  // The guitarist, a near-black silhouette in units of screen height.
  let bob = 0.008 * sin(t * 2.1);
  let p = vec2<f32>((scr.x - 0.4) * aspect, scr.y - 0.58 - bob);
  var fig = length(p - vec2<f32>(0.0, -0.33)) - 0.05;                                      // head
  fig = min(fig, ampCapsule(p, vec2<f32>(0.0, -0.26), vec2<f32>(0.0, -0.02), 0.065));     // torso
  fig = min(fig, ampCapsule(p, vec2<f32>(-0.02, 0.0), vec2<f32>(-0.08, 0.28), 0.032));    // legs
  fig = min(fig, ampCapsule(p, vec2<f32>(0.03, 0.0), vec2<f32>(0.09, 0.28), 0.032));
  fig = min(fig, ampCapsule(p, vec2<f32>(0.03, -0.21), vec2<f32>(0.13, -0.06), 0.022));   // strum arm
  fig = min(fig, ampCapsule(p, vec2<f32>(-0.03, -0.21), vec2<f32>(-0.16, -0.13), 0.022)); // fret arm
  // Guitar: body ellipse, neck and headstock angled up to the left.
  let gq = p - vec2<f32>(0.06, -0.04);
  let gr = vec2<f32>(gq.x * 0.85 + gq.y * 0.52, -gq.x * 0.52 + gq.y * 0.85);
  fig = min(fig, length(gr / vec2<f32>(0.1, 0.065)) * 0.065 - 0.065);
  fig = min(fig, ampCapsule(p, vec2<f32>(0.03, -0.06), vec2<f32>(-0.26, -0.2), 0.011));
  fig = min(fig, ampCapsule(p, vec2<f32>(-0.26, -0.2), vec2<f32>(-0.31, -0.225), 0.018));
  let figMask = 1.0 - smoothstep(0.0, 0.003, fig);
  col = mix(col, vec3<f32>(0.012, 0.01, 0.014), figMask);
  return col;
}

// The footage at a screen point, or the stage when nothing is bound.
fn ampSource(scr: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> vec4<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
  }
  return vec4<f32>(ampStage(scr, aspect, t), 1.0);
}

// Nearest-edge seed stored in C as a texel index + 1 (0 = none yet), as a pixel
// position, or (-1, -1) when the texel holds none.
fn ampStoredSeed(q: vec2<i32>, dims: vec2<i32>) -> vec2<f32> {
  if (q.x < 0 || q.y < 0 || q.x >= dims.x || q.y >= dims.y) {
    return vec2<f32>(-1.0);
  }
  let raw = textureLoad(dataTextureC, q, 0).r;
  if (raw < 0.5) {
    return vec2<f32>(-1.0);
  }
  let idx = raw - 1.0;
  let w = f32(dims.x);
  let sy = floor((idx + 0.5) / w);
  return vec2<f32>(idx - sy * w, sy);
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
  let minDim = max(min(dimsF.x, dimsF.y), 1.0);
  let t = u.config.x;

  let feedbackAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let hum = clamp(u.zoom_params.y, 0.0, 1.0);
  let gate = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  // Is a picture bound? The binding contract has no flag for it, so this follows the
  // hybrids' convention (gen-wof-porchlight-laser-duel): the generator stage clears
  // the source to exact black. A 5 × 5 grid of probes, so only footage that is black
  // at all 25 points counts as "none".
  var probe = 0.0;
  for (var i = 0; i < 25; i++) {
    let o = vec2<f32>(0.1 + 0.2 * f32(i % 5), 0.1 + 0.2 * f32(i / 5));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.002;
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  // ── Face guard: centre in C texel (0,0) (g = 1 once parked), moved by holding the
  // pointer while the guard is on.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var faceC = vec2<f32>(0.5, 0.34);
  var faceSet = st.g > 0.5;
  if (faceSet) {
    faceC = clamp(st.zw, vec2<f32>(0.0), vec2<f32>(1.0));
  }
  let guardOn = faceRadius > 0.004;
  if (guardOn && down) {
    faceC = mouse;
    faceSet = true;
  }
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(faceC, vec2<f32>(faceR / aspect, faceR * 1.25), 0.04));

  // ── Footage and its Sobel edges.
  let src = ampSource(scr, hasSource, aspect, t);
  let px = 1.0 / dimsF;
  let l00 = ampLuma(ampSource(scr + vec2<f32>(-px.x, -px.y), hasSource, aspect, t).rgb);
  let l10 = ampLuma(ampSource(scr + vec2<f32>(0.0, -px.y), hasSource, aspect, t).rgb);
  let l20 = ampLuma(ampSource(scr + vec2<f32>(px.x, -px.y), hasSource, aspect, t).rgb);
  let l01 = ampLuma(ampSource(scr + vec2<f32>(-px.x, 0.0), hasSource, aspect, t).rgb);
  let l21 = ampLuma(ampSource(scr + vec2<f32>(px.x, 0.0), hasSource, aspect, t).rgb);
  let l02 = ampLuma(ampSource(scr + vec2<f32>(-px.x, px.y), hasSource, aspect, t).rgb);
  let l12 = ampLuma(ampSource(scr + vec2<f32>(0.0, px.y), hasSource, aspect, t).rgb);
  let l22 = ampLuma(ampSource(scr + vec2<f32>(px.x, px.y), hasSource, aspect, t).rgb);
  let gx = (l20 + 2.0 * l21 + l22) - (l00 + 2.0 * l01 + l02);
  let gy = (l02 + 2.0 * l12 + l22) - (l00 + 2.0 * l10 + l20);
  let sobel = length(vec2<f32>(gx, gy));
  let edgeThr = mix(0.08, 0.9, gate);
  let edge = smoothstep(edgeThr, edgeThr * 1.6 + 0.02, sobel);

  // ── Nearest edge: seed propagation on last frame's field (jump-flood style, one
  // round per frame over strides 1, 3, 9 and 27). Each texel keeps the position of the
  // nearest Sobel edge it has heard of, so the rings are round, not chamfer octagons.
  let here = vec2<f32>(coord);
  var seed = ampStoredSeed(coord, dimsI);
  var dist = select(1e9, length(seed - here), seed.x >= 0.0);
  for (var s = 0; s < 4; s++) {
    let stride = i32(round(pow(3.0, f32(s))));
    for (var dy = -1; dy <= 1; dy++) {
      for (var dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) {
          continue;
        }
        let cand = ampStoredSeed(coord + vec2<i32>(dx, dy) * stride, dimsI);
        if (cand.x >= 0.0) {
          let cd = length(cand - here);
          if (cd < dist) {
            dist = cd;
            seed = cand;
          }
        }
      }
    }
  }
  if (edge > 0.5) {
    seed = here;
    dist = 0.0;
  } else if (seed.x >= 0.0) {
    // Let go of a seed with no edge left near it (the subject moved away). The probe
    // spans a few pixels either side, so a subject that sways keeps its halo.
    let sScr = vec2<f32>((seed.x + 0.5) / dimsF.x, select(1.0 - (seed.y + 0.5) / dimsF.y, (seed.y + 0.5) / dimsF.y, hasSource));
    let reachPx = px * max(2.0, 0.006 * minDim);
    let sL = ampLuma(ampSource(sScr - vec2<f32>(reachPx.x, 0.0), hasSource, aspect, t).rgb);
    let sR = ampLuma(ampSource(sScr + vec2<f32>(reachPx.x, 0.0), hasSource, aspect, t).rgb);
    let sU = ampLuma(ampSource(sScr - vec2<f32>(0.0, reachPx.y), hasSource, aspect, t).rgb);
    let sD = ampLuma(ampSource(sScr + vec2<f32>(0.0, reachPx.y), hasSource, aspect, t).rgb);
    if (max(abs(sR - sL), abs(sD - sU)) * 4.0 < edgeThr * 0.7) {
      seed = vec2<f32>(-1.0);
    }
  }
  let farPx = minDim * 0.6;
  dist = select(farPx, min(dist, farPx), seed.x >= 0.0);
  let dn = dist / minDim;

  // ── The surge: 10 s build-hit-settle, a click, or a bass slam.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let build = segmentBuild(seg, 0.7);
  let surgeSeg = segmentDrop(seg, 0.7, SEGMENT_10S, 0.04, 1.4);
  let surgeClick = dropFromClicks(t, 0.03, 1.2);
  let surgeBass = smoothstep(1.1, 1.7, bass);
  let surge = clamp(max(max(surgeSeg, surgeClick), surgeBass), 0.0, 1.0);

  // ── The feedback node under the pointer.
  let toNode = (scr - mouse) * vec2<f32>(aspect, 1.0);
  let nodeD = length(toNode);
  let nodeLock = select(0.0, 1.0, down && !guardOn);
  let nodeGain = 1.0 + (1.3 + 1.5 * nodeLock) * exp(-nodeD * 3.0);

  // ── The sweet spot: under a held pointer, or where the last click landed for a few
  // seconds. Inside it the three mode clocks lock, so the rings stand still.
  let lastHit = dropLastHit();
  let hitAge = select(-1.0, t - lastHit.z, lastHit.z > 0.0);
  let placed = select(0.0, smoothstep(0.0, 0.35, hitAge) * (1.0 - smoothstep(1.5, 6.0, hitAge)), hitAge >= 0.0);
  let sweetAt = select(lastHit.xy, mouse, nodeLock > 0.5);
  let sweetAmt = max(placed, nodeLock);
  let sd = length((scr - sweetAt) * vec2<f32>(aspect, 1.0));
  let sweet = sweetAmt * (1.0 - smoothstep(0.12, 0.19, sd));
  let nullX = (sd - 0.225) / 0.035;
  let hush = sweetAmt * exp(-nullX * nullX);

  // ── Interference pearls: two monitors at the stage lip drive the same rings. Their
  // path difference decides where a ring swells into a bead and where it thins.
  let monL = length((scr - vec2<f32>(0.2, 1.04)) * vec2<f32>(aspect, 1.0));
  let monR = length((scr - vec2<f32>(0.8, 1.04)) * vec2<f32>(aspect, 1.0));
  let pearl1 = pow(0.5 + 0.5 * cos((monL - monR) * AMP_TAU / 0.13), 3.0) * 3.2;
  let pearl2 = pow(0.5 + 0.5 * cos((monL - monR) * AMP_TAU / 0.065), 3.0) * 3.2;
  let beadK = clamp(0.08 + 0.5 * (0.6 * mids + 0.4 * treble) * hum + 0.25 * surge, 0.0, 0.8);

  // ── Standing waves in the distance field, one mode per band.
  let reach = mix(0.03, 0.2, feedbackAmt) * (1.0 + 0.9 * surge + 0.35 * build);
  let env = exp(-dn / reach);
  let drive = mix(0.35, 1.25, hum);
  let a1 = 0.35 + 0.8 * bass * drive;
  let a2 = 0.25 + 0.7 * mids * drive;
  let a3 = 0.2 + 0.6 * treble * drive;
  // The surge shifts the bass and treble modes outward (a bounded phase offset).
  let w1 = cos(dn * AMP_TAU / 0.07 - 2.2 * surge) * mix(cos(t * AMP_TAU * 0.35), 1.0, sweet);
  let w2 = cos(dn * AMP_TAU / 0.032 + 0.7) * mix(cos(t * AMP_TAU * 0.6 + 1.1), 1.0, sweet);
  let w3 = cos(dn * AMP_TAU / 0.014 + 1.9 - 3.0 * surge) * mix(cos(t * AMP_TAU * 0.95 + 2.3), 1.0, sweet);
  // Tube overdrive: past the clip point the bass wave flattens on one side, which
  // squares its rings and lets the second harmonic through between them.
  let od = smoothstep(0.55, 1.2, bass) * mix(0.5, 1.0, hum);
  let c1 = 0.5 + 0.5 * w1;
  let second = pow(0.5 + 0.5 * cos(dn * AMP_TAU / 0.035 - 4.4 * surge), 6.0);
  let clipped = 0.8 * smoothstep(0.35, 0.65, c1) + 0.4 * second * (1.0 - c1);
  let m1 = a1 * mix(pow(c1, 2.5), clipped, od) * env * mix(1.0, pearl1, beadK);
  let m2 = a2 * pow(0.5 + 0.5 * w2, 2.5) * mix(1.0, pearl2, beadK) * env * exp(-dn / (reach * 0.7));
  let m3 = a3 * pow(0.5 + 0.5 * w3, 2.5) * env * exp(-dn / (reach * 0.45));
  var tgt = (m1 + m2 + m3) * nodeGain * mix(0.35, 1.0, feedbackAmt) * (0.7 + 1.1 * surge);
  tgt *= 1.0 + 0.35 * sweet - 0.85 * hush;

  // ── Ring bursts from recent clicks.
  var burst = 0.0;
  let n = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(n, AMP_BURSTS); k++) {
    let rip = u.ripples[n - 1u - k];
    let age = t - rip.z;
    if (rip.z <= 0.0 || age < 0.0 || age > 3.0) {
      continue;
    }
    let bd = length((scr - rip.xy) * vec2<f32>(aspect, 1.0));
    let fade = exp(-age * 1.4);
    for (var e = 0; e < 3; e++) {
      let rr = age * (0.55 - 0.14 * f32(e));
      let rw = 0.008 + 0.01 * age;
      let x = (bd - rr) / rw;
      burst += exp(-x * x) * fade * (1.0 - 0.3 * f32(e));
    }
  }
  tgt += burst * 1.4;

  // ── The spring and the echo, kept in A across frames.
  let prev = textureLoad(dataTextureC, coord, 0);
  var springX = prev.g;
  var springV = prev.b;
  var prevEcho = prev.a;
  if (coord.x == 0 && coord.y == 0) {
    springX = 0.0;
    springV = 0.0;
    prevEcho = 0.0;
  }
  springV = springV * 0.82 + 0.22 * (tgt - springX);
  springV = clamp(springV, -4.0, 4.0);
  springX = clamp(springX + springV, -1.0, 12.0);
  let echo = clamp(max(prevEcho * 0.955, max(springX, 0.0) * 0.6), 0.0, 12.0);
  let halo = max(springX, 0.0) + 0.45 * echo;

  // Colour: each mode keeps its gel colour; the node howls white-cyan.
  let wsum = max(m1 + m2 + m3, 1e-4);
  let gel = (AMP_AMBER * m1 + AMP_MAGENTA * m2 + AMP_CYAN * m3) / wsum;
  let tubeGlow = AMP_AMBER * od * env * (1.0 - 0.75 * c1) * 0.32 * mix(0.35, 1.0, feedbackAmt);

  // ── Cabinet thump: one pressure ring from the amp cabinet per drop. The newer of
  // the segment hit and the last click owns it.
  let segAge = (seg - 0.7) * SEGMENT_10S;
  let thumpAge = select(segAge, hitAge, hitAge >= 0.0 && (segAge < 0.0 || hitAge < segAge));
  var thumpLit = 0.0;
  var shown = src.rgb;
  if (thumpAge >= 0.0 && thumpAge < 1.8) {
    let cab = (scr - vec2<f32>(0.8, 0.7)) * vec2<f32>(aspect, 1.0);
    let cabD = length(cab);
    let x = (cabD - thumpAge * 1.15) / (0.035 + 0.04 * thumpAge);
    let shock = exp(-x * x) * exp(-thumpAge * 1.5) * smoothstep(1.8, 1.4, thumpAge);
    if (shock > 0.002) {
      let bend = cab / max(cabD, 1e-4) * x * shock * 0.035;
      shown = ampSource(scr - bend / vec2<f32>(aspect, 1.0), hasSource, aspect, t).rgb;
      let lip = (x - 0.4) * 2.6;
      thumpLit = exp(-lip * lip) * shock;
    }
  }
  let howlRings = (0.5 + 0.5 * cos(nodeD * 70.0 - t * AMP_TAU * 1.3)) * exp(-nodeD * 5.0);
  let howl = (exp(-nodeD * 60.0) * 1.6 + howlRings * 0.35) * (0.5 + 0.8 * nodeLock + 0.4 * surge);
  let rim = edge * (0.25 + 1.2 * surge) * mix(0.4, 1.0, feedbackAmt);
  var emissive = gel * halo * 0.9
               + vec3<f32>(1.0, 0.95, 0.9) * rim
               + mix(AMP_CYAN, vec3<f32>(1.0), 0.5) * howl
               + vec3<f32>(1.0, 0.85, 0.95) * burst * 0.6
               + tubeGlow
               + mix(AMP_AMBER, vec3<f32>(1.0), 0.3) * thumpLit * 1.1;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = ampAces(emissive);

  // ── Compose. The footage is dimmed a touch toward the stage wash and tinted by
  // the halos (it stays the footage); the added light is screened on top.
  let wash = vec3<f32>(0.82) + gel * min(halo, 2.0) * 0.18;
  let relit = clamp(shown * wash, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = relit + light * (vec3<f32>(1.0) - relit);
  let outRgb = mix(src.rgb, lit, guard);
  let lightL = ampLuma(light) * guard;
  let alpha = clamp(max(src.a, lightL), 0.0, 1.0);
  let outColor = vec4<f32>(outRgb, alpha);
  textureStore(writeTexture, coord, outColor);
  let srcL = ampLuma(src.rgb);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.3 + 0.35 * srcL + 0.35 * lightL, 0.0, 1.0), 0.0, 0.0, 0.0));

  let seedRaw = select(0.0, seed.y * dimsF.x + seed.x + 1.0, seed.x >= 0.0);
  var stored = vec4<f32>(seedRaw, springX, springV, echo);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(0.0, select(0.0, 1.0, faceSet), faceC);
  }
  textureStore(dataTextureA, coord, stored);
}
