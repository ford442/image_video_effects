// ═══════════════════════════════════════════════════════════════════
//  Laser Snake Edge Crawl
//  Category: generative
//  Features: hybrid, temporal, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, dropFromClicks, segmentBuild, segmentDrop. The bass onset and its
//           held envelope are local, because _wof.wgsl is stateless.
//  Ideas: edge-tangent snakes (a persistent energy field advected along Sobel contours, emitter cells feed long
//         streaks that cling to the picture's edges); cyan spill (snake light splashed onto nearby surfaces);
//         drop (click / bass onset / a 12 s build-hit-settle arc): snakes rear off the edge and fire fan beams;
//         face guard (hand-placed ellipse, default off) keeps a locked frame's faces untouched;
//         phosphor edge-spill trails (a slower, non-advected afterglow field in A.b: contours a snake
//         has crossed keep a fading teal burn); coil forks (on a bass drop each snake splits into a
//         braided double helix around its edge, in the counter colour); pointer beam lock-on (guard
//         off: hold the pointer, or click, and every snake in range fires a converging beam at it).
//  Hybrid: with an image or video bound the snakes crawl its edges; with none (Generative input) they crawl a
//          procedural night backyard (fence, porch lamp, moon, black cat).
//  A packing: raw sim state, never tone-mapped. Per texel r = snake energy, g = snake colour id (0..1),
//             b = phosphor afterglow (0..1), a = 0.
//             Texel (0,0) = (audio drop envelope, bass running average, init marker 1, guard centre x).
//             Texel (1,0) = (guard centre y, previous time, 0, 0). Those two texels carry no snake.
//             writeTexture = source + ACES(added light) - ACES(source): a source pixel with nothing added is unchanged.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

// ── hashing (integer PCG: identical on every GPU) ────────────────────
fn pcg(v: u32) -> u32 {
  let s = v * 747796405u + 2891336453u;
  let w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
  return (w >> 22u) ^ w;
}

fn hashCell(c: vec2<i32>, salt: u32) -> f32 {
  return f32(pcg(pcg(bitcast<u32>(c.x) ^ salt) ^ bitcast<u32>(c.y)) >> 8u) / 16777216.0;
}

// Audio drop, kept local: _wof.wgsl is stateless, and this shader holds its envelope in state texel (0,0).
fn snakeBassOnset(level: f32, floorLevel: f32, threshold: f32, knee: f32) -> f32 {
  return smoothstep(threshold, threshold + max(knee, 0.001), level - floorLevel);
}

fn snakeEnvFollow(prevEnv: f32, dt: f32, trigger: f32, decay: f32) -> f32 {
  return max(clamp(trigger, 0.0, 1.0), clamp(prevEnv, 0.0, 1.0) * exp(-max(dt, 0.0) / max(decay, 0.02)));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn loadC(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

// The snake field lives in C everywhere except the two global-state texels (0,0) and (1,0).
fn fieldAt(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  let q = clamp(p, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.y == 0 && q.x < 2) {
    return vec4<f32>(0.0);
  }
  return textureLoad(dataTextureC, q, 0);
}

// Exact loads, bilinear by hand: C is rgba32float and must not go through a filtering sampler.
fn fieldBilerp(tp: vec2<f32>, dims: vec2<i32>) -> f32 {
  let p0 = floor(tp);
  let f = tp - p0;
  let i0 = vec2<i32>(p0);
  let a = fieldAt(i0, dims).r;
  let b = fieldAt(i0 + vec2<i32>(1, 0), dims).r;
  let c = fieldAt(i0 + vec2<i32>(0, 1), dims).r;
  let d = fieldAt(i0 + vec2<i32>(1, 1), dims).r;
  return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// ── procedural fallback: a suburban backyard at night (no source bound) ──
// sp: screen space, y down, 0..1. Values may exceed 1 (porch lamp); tone-mapped by the caller.
fn sdCapsule2(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.000001), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn backyard(sp: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  let a = vec2<f32>(sp.x * aspect, sp.y);
  var col = mix(vec3<f32>(0.020, 0.026, 0.075), vec3<f32>(0.075, 0.050, 0.130), sp.y);

  // stars
  let sc = floor(a * 70.0);
  let sh = hashCell(vec2<i32>(sc), 7u);
  let sd = length(fract(a * 70.0) - 0.5);
  col += vec3<f32>(0.8, 0.85, 1.0) * step(0.985, sh) * smoothstep(0.22, 0.0, sd) * 0.6 * (1.0 - sp.y);

  // moon
  let moonC = vec2<f32>(aspect * 0.82, 0.16);
  col += vec3<f32>(0.85, 0.9, 1.0) * smoothstep(0.058, 0.054, length(a - moonC)) * 1.1;

  // grass
  if (sp.y > 0.80) {
    col = mix(vec3<f32>(0.010, 0.026, 0.020), vec3<f32>(0.004, 0.012, 0.010), smoothstep(0.80, 1.0, sp.y));
  }

  // fence: slats with gaps, pointed tops, two rails, lit by the porch lamp
  let lamp = vec2<f32>(aspect * 0.14, 0.40);
  let slat = floor(a.x / 0.05);
  let fx = fract(a.x / 0.05);
  let sj = hashCell(vec2<i32>(i32(slat), 3), 19u);
  let top = 0.47 + 0.025 * sj - 0.016 * (1.0 - abs(2.0 * fx - 1.0));
  if (sp.y > top && sp.y < 0.80) {
    let gap = step(fx, 0.07) + step(0.93, fx);
    let rail = step(abs(sp.y - 0.56), 0.012) + step(abs(sp.y - 0.72), 0.012);
    let dl = length(a - lamp);
    let lit = 0.22 + 1.5 / (1.0 + pow(dl / 0.17, 2.0));
    var wood = vec3<f32>(0.17, 0.105, 0.07) * (0.55 + 0.45 * sj) * lit;
    wood = mix(wood, wood * 0.35, clamp(rail, 0.0, 1.0));
    col = mix(wood, vec3<f32>(0.004, 0.005, 0.01), clamp(gap, 0.0, 1.0));
  }

  // porch lamp bloom and lamp post
  let dl2 = length(a - lamp);
  col += vec3<f32>(1.0, 0.68, 0.32) * (2.4 * exp(-dl2 * dl2 / 0.0016) + 0.5 * exp(-dl2 * dl2 / 0.03));
  if (abs(a.x - lamp.x) < 0.006 && sp.y > lamp.y && sp.y < 0.80) {
    col = vec3<f32>(0.01, 0.008, 0.008);
  }

  // black cat sitting on the fence, tail curling
  let cc = vec2<f32>(aspect * 0.62, 0.43);
  let pe = (a - cc) / vec2<f32>(0.068, 0.042);
  let dBody = (length(pe) - 1.0) * 0.04;
  let hc = cc + vec2<f32>(0.072, -0.058);
  let dHead = length(a - hc) - 0.031;
  let dEar1 = sdCapsule2(a, hc + vec2<f32>(-0.016, -0.022), hc + vec2<f32>(-0.019, -0.048), 0.006);
  let dEar2 = sdCapsule2(a, hc + vec2<f32>(0.016, -0.022), hc + vec2<f32>(0.021, -0.046), 0.006);
  let dTail = min(
    sdCapsule2(a, cc + vec2<f32>(-0.066, 0.006), cc + vec2<f32>(-0.115, -0.015), 0.009),
    sdCapsule2(a, cc + vec2<f32>(-0.115, -0.015), cc + vec2<f32>(-0.128, -0.075), 0.009));
  let dCat = min(min(dBody, dHead), min(min(dEar1, dEar2), dTail));
  col = mix(col, vec3<f32>(0.002, 0.002, 0.003), smoothstep(0.002, -0.002, dCat));
  let eyes = smoothstep(0.0065, 0.003, length(a - hc - vec2<f32>(0.011, -0.004)))
           + smoothstep(0.0065, 0.003, length(a - hc - vec2<f32>(0.027, -0.004)));
  col += vec3<f32>(0.55, 1.0, 0.25) * eyes * 1.4;
  return col;
}

// Edges are taken on sqrt(luma): a dark fence edge counts as much as a bright one.
fn lift(l: f32) -> f32 {
  return sqrt(max(l, 0.0));
}

fn snakePalette(id: f32) -> vec3<f32> {
  let cyan = vec3<f32>(0.0, 0.95, 1.0);
  let magenta = vec3<f32>(1.0, 0.10, 0.80);
  let lime = vec3<f32>(0.35, 1.0, 0.20);
  return select(select(lime, magenta, id < 0.85), cyan, id < 0.6);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) {
    return;
  }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / dimsF.y;
  let t = u.config.x;
  let LUMA = vec3<f32>(0.2126, 0.7152, 0.0722);

  let pSpeed = u.zoom_params.x;
  let pDens = u.zoom_params.y;
  let pBeam = u.zoom_params.z;
  let pGuard = u.zoom_params.w;

  // ── Source present? (black in Generative input mode; an image slot presents row 0 at the top) ──
  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  // sp: screen space, y = 0 at the top, in both modes (the pointer is already in this space)
  let sp = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  // ── Global state (every invocation computes the same update; texels (0,0) and (1,0) store it) ──
  //   (0,0) = (audio drop envelope, bass running average, init marker, guard centre x)
  //   (1,0) = (guard centre y, previous time, 0, 0)
  let st0 = loadC(vec2<i32>(0, 0), dimsI);
  let st1 = loadC(vec2<i32>(1, 0), dimsI);
  let isInit = st0.z < 0.5;
  let dt = select(clamp(t - st1.y, 0.0, 0.1), 1.0 / 60.0, isInit);

  let bass = plasmaBuffer[0].x;
  let bassAvg = select(st0.y, bass, isInit);
  let avgNew = mix(bassAvg, bass, 1.0 - exp(-dt / 0.5));
  let eAudio = snakeEnvFollow(select(st0.x, 0.0, isInit), dt, snakeBassOnset(bass, bassAvg, 0.10, 0.30), 0.9);

  // Build → hit → settle inside one 12 s segment: tension rises to 72 %, the hit lands, calm follows.
  let SEG = 12.0;
  let HIT_AT = 0.72;
  let segPhase = segmentPhase(t, SEG, 0.0);
  let build = select(0.0, segmentBuild(segPhase, HIT_AT), segPhase < HIT_AT);   // snaps to 0 as the hit lands
  let segHit = segmentDrop(segPhase, HIT_AT, SEG, 0.05, 3.9);                   // ~1.3 s time constant

  // Face guard (default off). Hold the pointer on the face to place it; clicks then stop firing drops.
  let guardOn = smoothstep(0.0, 0.05, pGuard);
  var gc = select(vec2<f32>(st0.w, st1.x), vec2<f32>(0.5, 0.34), isInit);
  let mp = u.zoom_config.yz;
  if (u.zoom_config.w > 0.5 && guardOn > 0.5 && all(mp >= vec2<f32>(0.0)) && all(mp <= vec2<f32>(1.0))) {
    gc = mp;
  }
  let ry = 0.07 + 0.2 * pGuard;
  let fg = faceGuardAmount(sp, FaceGuard(gc, vec2<f32>(0.72 * ry / aspect, ry), 0.5 * ry), guardOn);

  let manual = dropFromClicks(t, 0.04, 3.6) * (1.0 - guardOn);   // ~1.2 s time constant
  let drop = max(max(eAudio, manual), segHit * 0.85);

  // ── Edge field from the picture (source, or the backyard) ──
  let e = 2.0;
  let ox = vec2<f32>(e / dimsF.x, 0.0);
  let oy = vec2<f32>(0.0, e / dimsF.y);
  var lc = 0.0;
  var lx1 = 0.0;
  var lx0 = 0.0;
  var ly1 = 0.0;
  var ly0 = 0.0;
  var base = vec3<f32>(0.0);
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, sp, 0.0).rgb;
    lc = lift(dot(base, LUMA));
    lx1 = lift(dot(textureSampleLevel(readTexture, u_sampler, clamp(sp + ox, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb, LUMA));
    lx0 = lift(dot(textureSampleLevel(readTexture, u_sampler, clamp(sp - ox, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb, LUMA));
    ly1 = lift(dot(textureSampleLevel(readTexture, u_sampler, clamp(sp + oy, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb, LUMA));
    ly0 = lift(dot(textureSampleLevel(readTexture, u_sampler, clamp(sp - oy, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb, LUMA));
  } else {
    base = backyard(sp, aspect, t);
    lc = lift(min(dot(base, LUMA), 1.0));
    lx1 = lift(min(dot(backyard(sp + ox, aspect, t), LUMA), 1.0));
    lx0 = lift(min(dot(backyard(sp - ox, aspect, t), LUMA), 1.0));
    ly1 = lift(min(dot(backyard(sp + oy, aspect, t), LUMA), 1.0));
    ly0 = lift(min(dot(backyard(sp - oy, aspect, t), LUMA), 1.0));
  }
  let g = vec2<f32>(lx1 - lx0, ly1 - ly0);
  let lap = abs(lx1 + lx0 + ly1 + ly0 - 4.0 * lc);
  let G = length(g) + 0.5 * lap;
  let mask = smoothstep(0.07, 0.26, G);
  let gd = g + vec2<f32>(0.0001, 0.0);
  let tang = normalize(vec2<f32>(-gd.y, gd.x));          // along the edge, in pixels

  // ── Snake field: advect along the edge tangent, decay, die off the edge, emit ──
  let speed = 0.30 * pSpeed * (1.0 + 0.9 * build) * (1.0 + 0.8 * drop);   // picture heights per second
  let shift = speed * dimsF.y * dt;                                          // pixels this frame
  let prevSp = sp - tang * shift / dimsF;
  let prevTexel = vec2<f32>(prevSp.x * dimsF.x - 0.5, select((1.0 - prevSp.y) * dimsF.y - 0.5, prevSp.y * dimsF.y - 0.5, hasSource));
  let sPrev = fieldBilerp(prevTexel, dimsI);
  let idPrev = fieldAt(vec2<i32>(round(prevTexel)), dimsI).g;

  let tau = 1.1 * (1.0 + 0.4 * build);
  var s = sPrev * exp(-dt / tau) * mix(exp(-dt / 0.08), 1.0, mask);

  // Emitter cells: a fixed hash picks which cells may fire; each fires for ~30 % of a 2–5 s period.
  let cell = vec2<i32>(floor(sp * vec2<f32>(aspect, 1.0) / 0.025));
  let hSel = hashCell(cell, 11u);
  let hPer = hashCell(cell, 23u);
  let hPha = hashCell(cell, 37u);
  let hId = hashCell(cell, 53u);
  let selProb = pDens * 0.28 * (1.0 + 0.6 * build);
  let ph = fract(t / (2.2 + 2.6 * hPer) + hPha);
  let on = step(hSel, selProb) * smoothstep(0.0, 0.06, ph) * (1.0 - smoothstep(0.22, 0.30, ph));
  let emit = on * smoothstep(0.45, 0.85, mask);
  let idNew = select(idPrev, hId, emit > s);
  s = clamp(max(s, emit), 0.0, 1.0) * fg;

  // Idea: phosphor trails. Not advected: the edge a snake crossed keeps a ~2.6 s
  // afterglow, with a slight 4-tap bleed so the burn softens as it fades.
  let phC = fieldAt(coord, dimsI).b;
  let phN = 0.25 * (fieldAt(coord + vec2<i32>(1, 0), dimsI).b + fieldAt(coord - vec2<i32>(1, 0), dimsI).b
                  + fieldAt(coord + vec2<i32>(0, 1), dimsI).b + fieldAt(coord - vec2<i32>(0, 1), dimsI).b);
  let phos = clamp(max(mix(phC, phN, 0.2) * exp(-dt / 2.6), 0.85 * s), 0.0, 1.0) * fg;

  // ── Display: halo + spill from last frame's neighbours (the current frame's are not readable) ──
  var ring3 = 0.0;
  var ring14 = 0.0;
  var ring30 = 0.0;
  for (var k = 0; k < 8; k++) {
    let a = f32(k) * 0.785398 + 0.3;
    let d = vec2<f32>(cos(a), sin(a));
    ring3 += fieldAt(coord + vec2<i32>(round(d * 3.0)), dimsI).r;
    ring14 += fieldAt(coord + vec2<i32>(round(d * 14.0)), dimsI).r;
    ring30 += fieldAt(coord + vec2<i32>(round(d * 30.0)), dimsI).r;
  }
  let vis = max(s, 0.8 * ring3 / 8.0) * fg;
  let spill = (0.6 * ring14 + 0.4 * ring30) / 8.0 * fg;

  let pal = snakePalette(idNew);
  var emis = pal * (2.4 * pow(vis, 1.4)) + vec3<f32>(1.0) * smoothstep(0.82, 1.0, s) * 1.3;
  emis += vec3<f32>(0.05, 0.85, 1.0) * spill * (0.35 + 0.65 * min(dot(base, LUMA), 1.0)) * 3.0 * pBeam * (1.0 + 0.5 * build);
  // Phosphor burn, drawn where the live snake is not.
  emis += vec3<f32>(0.2, 1.0, 0.6) * pow(phos, 1.3) * 0.75 * pBeam * (1.0 - smoothstep(0.25, 0.75, vis));

  // Idea: coil forks. On a bass drop (weaker on any drop) the snake splits into two
  // strands displaced across the edge normal by ±A·sin(arc phase): a braided helix.
  let forkAmt = clamp(max(eAudio, 0.55 * drop), 0.0, 1.0) * fg;
  if (forkAmt > 0.01) {
    let nrm = normalize(gd);
    let arc = dot(sp * dimsF, tang);
    let phase = arc * 0.2 + t * 7.0;
    let amp = (3.0 + 6.0 * forkAmt) * sin(phase);
    let near = smoothstep(0.03, 0.12, G);
    for (var k = 0; k < 2; k++) {
      let sgn = f32(k) * 2.0 - 1.0;
      let q = sp - nrm * (sgn * amp) / dimsF;
      let qT = vec2<f32>(q.x * dimsF.x - 0.5, select((1.0 - q.y) * dimsF.y - 0.5, q.y * dimsF.y - 0.5, hasSource));
      let strand = fieldBilerp(qT, dimsI);
      let sid = fieldAt(vec2<i32>(round(qT)), dimsI).g;
      emis += snakePalette(fract(sid + 0.45)) * pow(strand, 1.1) * 3.2 * forkAmt * near;
    }
  }

  // Idea: pointer beam lock-on (guard off). Hold the pointer, or click (for the
  // click's drop), and every snake within reach fires a beam that converges on it.
  // Samples run outward from the target through this pixel, so each beam is an
  // exact ray from a snake to the target and narrows into it.
  let lastHit = dropLastHit();
  var aim = mp;
  var lock = select(0.0, 1.0, u.zoom_config.w > 0.5) * (1.0 - guardOn);
  if (lock < 0.5 && lastHit.z >= 0.0) {
    aim = lastHit.xy;
    lock = manual;
  }
  let lockAmt = lock * (0.45 + 0.55 * drop) * fg;
  if (lockAmt > 0.01) {
    let fromT = (sp - aim) * vec2<f32>(aspect, 1.0);
    let dT = length(fromT);
    let dir = fromT / max(dT, 1e-4);
    var lb = 0.0;
    for (var k = 0; k < 20; k++) {
      let r = dT + f32(k) * 0.025;
      let a2 = dir * r;
      let q = aim + vec2<f32>(a2.x / aspect, a2.y);
      let qT = vec2<f32>(q.x * dimsF.x - 0.5, select((1.0 - q.y) * dimsF.y - 0.5, q.y * dimsF.y - 0.5, hasSource));
      lb += pow(fieldBilerp(qT, dimsI), 1.5) * exp(-f32(k) * 0.03);
    }
    let reticle = exp(-pow((dT - 0.028 - 0.006 * sin(t * 6.0)) / 0.004, 2.0)) + exp(-dT * dT / 0.00025);
    emis += vec3<f32>(1.0, 0.55, 1.0) * (lb * 1.1 * pBeam + reticle * 1.2) * lockAmt;
  }

  // Drop: snakes rear (a displaced copy lifts off the edge) and fire fan beams skyward.
  if (drop > 0.01) {
    let rise = drop * 0.05 * (0.6 + 0.4 * sin(sp.x * aspect * 23.0 + t * 3.0));
    let rs = vec2<f32>(sp.x, sp.y + rise);
    let rearT = vec2<f32>(rs.x * dimsF.x - 0.5, select((1.0 - rs.y) * dimsF.y - 0.5, rs.y * dimsF.y - 0.5, hasSource));
    emis += vec3<f32>(0.7, 1.0, 1.0) * pow(fieldBilerp(rearT, dimsI), 1.5) * 1.6 * drop * fg;

    let dir = normalize(vec2<f32>((sp.x - 0.5) * 0.55, -1.0));
    var beam = 0.0;
    for (var k = 0; k < 14; k++) {
      let off = dir * (f32(k) + 1.0) * 0.022;
      let q = vec2<f32>(sp.x - off.x / aspect, sp.y - off.y);
      let qT = vec2<f32>(q.x * dimsF.x - 0.5, select((1.0 - q.y) * dimsF.y - 0.5, q.y * dimsF.y - 0.5, hasSource));
      beam += pow(fieldBilerp(qT, dimsI), 3.0) * exp(-f32(k) * 0.16);
    }
    let shimmer = 0.75 + 0.25 * hashCell(vec2<i32>(i32(floor(sp.x * 90.0)), 0), 71u);
    emis += vec3<f32>(0.3, 1.0, 1.0) * beam * shimmer * 2.2 * drop * pBeam * fg;
  }
  emis = clamp(emis, vec3<f32>(0.0), vec3<f32>(8.0));

  // The source picture is never tone-mapped, only what is added to it (faces stay exactly as shot).
  // The backyard fallback has HDR lamps and is tone-mapped whole.
  let lit = aces(base + emis);
  var rgb = lit;
  if (hasSource) {
    rgb = clamp(base + lit - aces(base), vec3<f32>(0.0), vec3<f32>(1.0));
  }
  let glow = clamp(dot(emis, LUMA), 0.0, 1.0);
  let alpha = clamp(0.82 + 0.18 * glow, 0.0, 1.0);

  let d0 = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(mix(d0, 0.1, clamp(vis * 0.6, 0.0, 1.0)), 0.0, 0.0, 0.0));

  // ── State out ──
  var state = vec4<f32>(s, idNew, phos, 0.0);
  if (coord.x == 0 && coord.y == 0) {
    state = vec4<f32>(eAudio, avgNew, 1.0, gc.x);
  } else if (coord.x == 1 && coord.y == 0) {
    state = vec4<f32>(gc.y, t, 0.0, 0.0);
  }
  textureStore(dataTextureA, coord, state);
}
