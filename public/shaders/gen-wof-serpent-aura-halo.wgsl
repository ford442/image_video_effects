// ═══════════════════════════════════════════════════════════════════
//  WoF Serpent Aura Halo
//  Category: generative
//  Features: hybrid, temporal, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-13, 2026-12-21
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardAmount, dropFromClicks, segmentPhase,
//           segmentBuild, segmentDrop. The bass onset and its held envelope are local, because _wof.wgsl is
//           stateless.
//  Ideas: whole-body aura (a distance field grown outward from the cast's silhouette, kept in A across
//         frames, lights a soft gold → rose → violet halo with flame tongues rising off it); braided
//         serpents (two scaled snakes coil around the entire figure on that halo, crossing over and under
//         each other); silhouette backlight (a thin continuous rim just outside the outline); the drop (click,
//         bass onset or a 10 s build-hit-settle arc): the coil tightens, the heads strike outward and a halo
//         shell bursts off the body; face guard (hand-placed ellipse, default off);
//         counter-rotating scale filaments (two dashed neon threads wrap the halo against the strands, five
//         swells per lap); ionized afterglow wake (each strand leaves a decaying trail in A.b / A.a, white-hot
//         then relaxing to its colour); strike arc (a click, or a held pointer with the guard off, sends a
//         serpent from the body toward that point); drop corona (radial streamers off the halo on the drop).
//  Not the edge crawl: gen-laser-snake-edge-crawl runs streaks along every Sobel edge inside the picture
//         (fence slats, porch, cat). This shader never looks at inner edges: it finds the body as one shape
//         and lights only the space around it, so the figure reads as haloed, not traced.
//  Hybrid: with an image or video bound the body is the near depth or, when the depth map is flat, the
//          dark shapes (Threshold sets the cut, as in gen-wof-silhouette-laser-cage). With none (Generative
//          input) a dancer in a black-lace dress sways on a night porch.
//  A packing: raw state, never tone-mapped. Per texel r = distance from the body in pixels (0 inside),
//             g = body mask (0..1), b = afterglow wake of strand A, a = wake of strand B (0..1).
//             Texel (0,0) = (body centre x, body centre y, bass running average, audio drop envelope).
//             Texel (1,0) = (previous time, init marker, guard centre x, guard centre y).
//             Those two texels carry no distance and no wake. writeTexture = source + ACES(added light) - ACES(source):
//             a source pixel with nothing added is unchanged.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const HALO_INIT_MARK: f32 = 0.73519;
const HALO_FAR: f32 = 100000.0;
const TAU: f32 = 6.2831853;

// ── hashing and noise (integer PCG: identical on every GPU) ──────────
fn haloPcg(v: u32) -> u32 {
  let s = v * 747796405u + 2891336453u;
  let w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
  return (w >> 22u) ^ w;
}

fn haloHash(c: vec2<i32>, salt: u32) -> f32 {
  return f32(haloPcg(haloPcg(bitcast<u32>(c.x) ^ salt) ^ bitcast<u32>(c.y)) >> 8u) / 16777216.0;
}

fn haloNoise(p: vec2<f32>) -> f32 {
  let i = vec2<i32>(floor(p));
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = haloHash(i, 5u);
  let b = haloHash(i + vec2<i32>(1, 0), 5u);
  let c = haloHash(i + vec2<i32>(0, 1), 5u);
  let d = haloHash(i + vec2<i32>(1, 1), 5u);
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn haloFbm(p: vec2<f32>) -> f32 {
  return 0.55 * haloNoise(p) + 0.3 * haloNoise(p * 2.07 + vec2<f32>(3.1, 1.7)) + 0.15 * haloNoise(p * 4.13 + vec2<f32>(7.3, 5.9));
}

// Audio drop, kept local: _wof.wgsl is stateless, and this shader holds its envelope in state texel (0,0).
fn haloBassOnset(level: f32, floorLevel: f32, threshold: f32, knee: f32) -> f32 {
  return smoothstep(threshold, threshold + max(knee, 0.001), level - floorLevel);
}

fn haloEnvFollow(prevEnv: f32, dt: f32, trigger: f32, decay: f32) -> f32 {
  return max(clamp(trigger, 0.0, 1.0), clamp(prevEnv, 0.0, 1.0) * exp(-max(dt, 0.0) / max(decay, 0.02)));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn loadC(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

// ── procedural fallback: a dancer in a black-lace dress on a night porch ──
// a: aspect-corrected screen space (x * aspect, y), y down. Negative inside the figure.
fn sdSeg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.000001), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn dancerSd(a: vec2<f32>, aspect: f32, t: f32) -> f32 {
  let sway = sin(t * 1.3);
  let cx = aspect * 0.5 + 0.015 * sway;
  let hip = vec2<f32>(cx, 0.56);
  let neck = vec2<f32>(cx + 0.012 * sway, 0.37);
  var d = sdSeg(a, hip, neck, 0.045);
  d = min(d, length(a - (neck + vec2<f32>(0.004 * sway, -0.065))) - 0.047);
  // arms raised over the head, wrists almost meeting
  let lift = 0.02 * sin(t * 1.9);
  let shL = neck + vec2<f32>(-0.05, 0.02);
  let shR = neck + vec2<f32>(0.05, 0.02);
  let elL = neck + vec2<f32>(-0.13, -0.08 + lift);
  let elR = neck + vec2<f32>(0.13, -0.08 - lift);
  let haL = neck + vec2<f32>(-0.035, -0.2 + lift);
  let haR = neck + vec2<f32>(0.035, -0.2 - lift);
  d = min(d, min(sdSeg(a, shL, elL, 0.017), sdSeg(a, elL, haL, 0.014)));
  d = min(d, min(sdSeg(a, shR, elR, 0.017), sdSeg(a, elR, haR, 0.014)));
  // flared skirt, its hem swinging against the sway
  let y0 = 0.5;
  let y1 = 0.86;
  let k = clamp((a.y - y0) / (y1 - y0), 0.0, 1.0);
  let hw = mix(0.055, 0.17, k * k);
  let sx = a.x - hip.x + 0.03 * sway * k * k;
  let hem = 0.012 * sin(a.x * 90.0 + t * 2.0);
  let skirt = max(abs(sx) - hw, max(y0 - a.y, a.y - (y1 + hem))) * 0.8;
  d = min(d, skirt);
  d = min(d, sdSeg(a, vec2<f32>(cx - 0.035, 0.84), vec2<f32>(cx - 0.04, 0.95), 0.016));
  d = min(d, sdSeg(a, vec2<f32>(cx + 0.035, 0.84), vec2<f32>(cx + 0.045, 0.95), 0.016));
  return d;
}

fn porch(sp: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  let a = vec2<f32>(sp.x * aspect, sp.y);
  var col = mix(vec3<f32>(0.018, 0.02, 0.05), vec3<f32>(0.06, 0.035, 0.07), sp.y);
  // clapboard siding, lit from the lamp on the left
  let lamp = vec2<f32>(aspect * 0.12, 0.3);
  let dl = length(a - lamp);
  let board = 0.75 + 0.25 * smoothstep(0.0, 0.08, fract(sp.y * 22.0));
  if (sp.y < 0.9) {
    col = vec3<f32>(0.08, 0.06, 0.07) * board * (0.35 + 1.4 / (1.0 + pow(dl / 0.25, 2.0)));
  }
  // porch floor
  if (sp.y >= 0.9) {
    col = vec3<f32>(0.05, 0.03, 0.02) * (0.8 + 0.2 * step(0.5, fract(a.x * 9.0)));
  }
  col += vec3<f32>(1.0, 0.66, 0.3) * (2.2 * exp(-dl * dl / 0.0012) + 0.4 * exp(-dl * dl / 0.03));
  // the figure, black lace with a faint sheen
  let dd = dancerSd(a, aspect, t);
  let lace = 0.5 + 0.5 * sin(a.x * 260.0) * sin(a.y * 260.0);
  col = mix(col, vec3<f32>(0.006, 0.005, 0.008) + vec3<f32>(0.02, 0.015, 0.02) * lace, smoothstep(0.002, -0.002, dd));
  return col;
}

// Body coverage at sp (0..1). Source: near depth, or dark shapes when the depth map is flat.
fn bodyAt(sp: vec2<f32>, hasSource: bool, useDepth: bool, thr: f32, aspect: f32, t: f32) -> f32 {
  if (hasSource) {
    var key: f32;
    if (useDepth) {
      key = 1.0 - textureSampleLevel(readDepthTexture, non_filtering_sampler, sp, 0.0).r;
    } else {
      key = 1.0 - luma(textureSampleLevel(readTexture, u_sampler, sp, 0.0).rgb);
    }
    return smoothstep(thr - 0.035, thr + 0.035, key);
  }
  return smoothstep(0.002, -0.002, dancerSd(vec2<f32>(sp.x * aspect, sp.y), aspect, t));
}

// One serpent: its body as (cover, core, scale outline, eyes), all 0..1.
// phi: angle around the body centre in turns; dU: distance from the body in frame heights.
fn serpent(phi: f32, dU: f32, orbit: f32, width: f32, headLen: f32, phase: f32, strike: f32) -> vec4<f32> {
  let s = fract(phi - phase);              // 0 at the tail, headLen at the head
  if (s > headLen) {
    return vec4<f32>(0.0);
  }
  let v = s / headLen;                     // 0 tail → 1 head
  let rear = strike * smoothstep(0.7, 1.0, v);
  let w = width * (0.2 + 0.8 * smoothstep(0.0, 0.3, v)) * (1.0 + 0.45 * exp(-((v - 0.95) / 0.035) * ((v - 0.95) / 0.035)))
        * smoothstep(1.0, 0.985, v);
  let across = (dU - orbit - rear) / max(w, 0.0005);
  let cover = exp(-across * across * 1.4);
  let core = exp(-across * across * 9.0);
  let chev = fract(s * 95.0 + abs(across) * 0.9);
  let scales = smoothstep(0.78, 0.98, chev) * smoothstep(1.2, 0.3, abs(across));
  let eyes = exp(-((v - 0.962) / 0.009) * ((v - 0.962) / 0.009)) * exp(-((abs(across) - 0.42) / 0.16) * ((abs(across) - 0.42) / 0.16));
  return vec4<f32>(cover, core, scales, eyes);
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

  let pAura = u.zoom_params.x;
  let pSerp = u.zoom_params.y;
  let pThr = u.zoom_params.z;
  let pGuard = u.zoom_params.w;

  // ── Source present? (black in Generative input mode). Depth usable? (as in the laser cage) ──
  var srcSum = 0.0;
  var dMin = 1.0;
  var dMax = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
    let dz = textureSampleLevel(readDepthTexture, non_filtering_sampler, o, 0.0).r;
    dMin = min(dMin, dz);
    dMax = max(dMax, dz);
  }
  let hasSource = srcSum > 0.02;
  let useDepth = dMax - dMin > 0.08;
  // sp: screen space, y = 0 at the top, in both modes (the pointer is already in this space)
  let sp = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let thr = mix(0.25, 0.85, pThr);

  // ── Global state ──
  let st0 = loadC(vec2<i32>(0, 0), dimsI);
  let st1 = loadC(vec2<i32>(1, 0), dimsI);
  let isInit = abs(st1.y - HALO_INIT_MARK) > 0.0001;
  let dt = select(clamp(t - st1.x, 0.0, 0.1), 1.0 / 60.0, isInit);

  let bass = plasmaBuffer[0].x;
  let bassAvg = select(st0.z, bass, isInit);
  let avgNew = mix(bassAvg, bass, 1.0 - exp(-dt / 0.5));
  let eAudio = haloEnvFollow(select(st0.w, 0.0, isInit), dt, haloBassOnset(bass, bassAvg, 0.10, 0.30), 1.1);

  // Build → hit → settle inside one 10 s segment.
  let segPhase = segmentPhase(t, SEGMENT_10S, 0.0);
  let HIT_AT = 0.7;
  let build = select(0.0, segmentBuild(segPhase, HIT_AT), segPhase < HIT_AT);
  let segHit = segmentDrop(segPhase, HIT_AT, SEGMENT_10S, 0.05, 3.0);

  // Face guard (default off). Hold the pointer on the face to place it; clicks then stop firing drops.
  let guardOn = smoothstep(0.0, 0.05, pGuard);
  var gc = select(st1.zw, vec2<f32>(0.5, 0.3), isInit);
  let mp = u.zoom_config.yz;
  if (u.zoom_config.w > 0.5 && guardOn > 0.5 && all(mp >= vec2<f32>(0.0)) && all(mp <= vec2<f32>(1.0))) {
    gc = mp;
  }
  let ry = 0.07 + 0.2 * pGuard;
  let fg = faceGuardAmount(sp, FaceGuard(gc, vec2<f32>(0.72 * ry / aspect, ry), 0.5 * ry), guardOn);

  let manual = dropFromClicks(t, 0.04, 3.0) * (1.0 - guardOn);
  let drop = max(max(eAudio, manual), segHit * 0.85);

  // ── The body, and the picture behind it ──
  var base = vec3<f32>(0.0);
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, sp, 0.0).rgb;
  } else {
    base = porch(sp, aspect, t);
  }
  let body = bodyAt(sp, hasSource, useDepth, thr, aspect, t);

  // ── Distance from the body, grown across frames (chamfer relaxation on last frame's field) ──
  // Each frame a pixel takes the nearest of 24 neighbours' distances plus the step to them, so the field
  // follows a moving figure within a few frames and never needs a full distance transform.
  var dist = HALO_FAR;
  var nbrD: array<f32, 24>;
  var nbrR: array<f32, 24>;
  for (var k = 0; k < 8; k++) {
    let a = f32(k) * 0.7853982;
    let dir = vec2<f32>(cos(a), sin(a));
    for (var r = 0; r < 3; r++) {
      let rad = select(select(9.0, 3.0, r == 1), 1.0, r == 0);
      let off = vec2<i32>(round(dir * rad));
      let q = coord + off;
      let stepLen = length(vec2<f32>(off));
      var nd = HALO_FAR;
      if (!isInit && all(q >= vec2<i32>(0)) && all(q < dimsI) && !(q.y == 0 && q.x < 2)) {
        nd = textureLoad(dataTextureC, q, 0).r;
      }
      nbrD[k * 3 + r] = nd;
      nbrR[k * 3 + r] = stepLen;
      dist = min(dist, nd + stepLen);
    }
  }
  if (body > 0.5) {
    dist = 0.0;
  }
  dist = clamp(dist, 0.0, HALO_FAR);
  // Sub-pixel softening right at the outline, from the soft mask.
  let dPix = select(dist, max(dist - 0.5, 0.0), body > 0.02 && body <= 0.5);
  // A smoothed copy for the halo and the serpents: the 3 and 9 px rings, each neighbour held within its
  // step of this pixel (the field is 1-Lipschitz), rounds off the corners a chamfer field has in the
  // hollows between the arms and legs, so the serpents' path flows instead of kinking.
  var dSum = dPix;
  for (var k = 0; k < 8; k++) {
    for (var r = 1; r < 3; r++) {
      let i = k * 3 + r;
      dSum += clamp(nbrD[i], dPix - nbrR[i], dPix + nbrR[i]);
    }
  }
  let dU = dPix / dimsF.y;
  let dS = (dSum / 17.0) / dimsF.y;
  let outside = 1.0 - body;

  // ── Body centre (texel (0,0) measures it; everyone uses last frame's) ──
  var cen = select(st0.xy, vec2<f32>(0.5, 0.55), isInit);
  var cenNew = cen;
  if (coord.x == 0 && coord.y == 0) {
    var sum = 0.0;
    var acc = vec2<f32>(0.0);
    for (var j = 0; j < 12; j++) {
      for (var i = 0; i < 20; i++) {
        let q = vec2<f32>((f32(i) + 0.5) / 20.0, (f32(j) + 0.5) / 12.0);
        let b = bodyAt(q, hasSource, useDepth, thr, aspect, t);
        sum += b;
        acc += b * q;
      }
    }
    // A figure that fills the frame (or none) keeps the centre near the middle.
    let aim = select(vec2<f32>(0.5, 0.55), acc / max(sum, 0.0001), sum > 1.0 && sum < 200.0);
    cenNew = select(mix(cen, aim, 1.0 - exp(-dt / 0.3)), aim, isInit);
  }

  // ── Idea 1: the whole-body aura ──
  let ext = mix(0.04, 0.22, pAura) * (1.0 + 0.3 * build + 0.6 * drop + 0.25 * clamp(avgNew, 0.0, 1.0));
  let flameP = vec2<f32>(sp.x * aspect, sp.y) * 7.0 + vec2<f32>(0.0, t * 0.9);
  let flame = haloFbm(flameP);
  let rise = smoothstep(0.75, 0.0, sp.y - cen.y + 0.2);       // taller tongues above the shoulders
  let auraD = dS / max(ext, 0.001);
  let aura = exp(-auraD * (1.9 - 1.2 * flame * (0.5 + 0.5 * rise))) * outside;
  let warm = vec3<f32>(1.0, 0.7, 0.28);
  let rose = vec3<f32>(0.95, 0.22, 0.55);
  let violet = vec3<f32>(0.32, 0.18, 0.95);
  let cg = clamp(auraD * 0.7, 0.0, 1.0);
  let auraCol = mix(mix(warm, rose, smoothstep(0.0, 0.5, cg)), violet, smoothstep(0.45, 1.0, cg));
  var emis = auraCol * aura * (0.75 + 0.5 * build + 1.2 * drop) * mix(0.4, 1.0, pAura);

  // ── Idea 3: silhouette backlight, a thin continuous rim just outside the outline ──
  let rimW = 2.5 / dimsF.y;
  emis += vec3<f32>(1.0, 0.85, 0.55) * exp(-dU / rimW) * outside * (0.7 + 0.8 * drop);

  // ── Idea 2: two braided serpents coiling around the whole figure on the halo ──
  let v = (sp - cen) * vec2<f32>(aspect, 1.0);
  let phi = atan2(v.y, v.x) / TAU;                           // turns, the seam is hidden by fract()
  let theta = phi * TAU;
  let K = 3.0;                                               // crossings per lap (integer: no seam)
  let orbitBase = ext * 0.55 * (1.0 - 0.3 * build) + 0.012;
  let braid = 0.35 * orbitBase;
  let drift = t * 0.055 + 0.05 * build + 0.08 * drop;        // constant rate plus a bounded push
  let width = mix(0.013, 0.024, clamp(ext / 0.22, 0.0, 1.0)) * (1.0 + 0.3 * drop);
  let strike = 0.06 * drop;
  let wob = sin(K * theta + t * 0.7);
  let sA = serpent(phi, dS, orbitBase + braid * wob, width, 0.42, drift, strike);
  let sB = serpent(phi, dS, orbitBase - braid * wob, width, 0.42, drift + 0.5, strike);
  // Over and under: where the braid crosses, the strand on the outer half of its wave is on top.
  let aTop = wob > 0.0;
  let topS = select(sB, sA, aTop);
  let botS = select(sA, sB, aTop);
  let colA = vec3<f32>(0.1, 1.0, 0.72);
  let colB = vec3<f32>(1.0, 0.2, 0.85);
  let topC = select(colB, colA, aTop);
  let botC = select(colA, colB, aTop);
  let occl = 1.0 - 0.88 * topS.x;
  let gold = vec3<f32>(1.0, 0.85, 0.3);
  var snake = botC * (botS.x * 0.9 + botS.y * 1.4) * (1.0 - 0.6 * botS.z) * occl
            + gold * botS.w * 2.0 * occl;
  snake += topC * (topS.x * 0.9 + topS.y * 1.4) * (1.0 - 0.6 * topS.z) + gold * topS.w * 2.0;
  snake += vec3<f32>(1.0) * max(topS.y, botS.y * occl) * smoothstep(0.6, 1.0, max(drop, build)) * 0.8;
  emis += snake * outside * pSerp * (1.0 + 0.4 * build + 0.6 * drop);

  // ── Idea 5: counter-rotating scale filaments ──
  // Two thin neon threads wrap the halo against the strands' direction. Each swells in and out five times a
  // lap (an integer, so no seam) and is a dashed chain of scale-lights; they weave across the braid and pass
  // under the strand that is on top.
  let filW = 0.0042 * (1.0 + 0.3 * drop);
  var fil = vec3<f32>(0.0);
  for (var k = 0; k < 2; k++) {
    let kf = f32(k);
    let orbitF = orbitBase * (1.0 + 0.45 * sin(5.0 * theta + 2.5 * t + kf * 3.14159265)) + 0.004;
    let fAcross = (dS - orbitF) / filW;
    let fCore = exp(-fAcross * fAcross * 2.0);
    let fDash = smoothstep(0.1, 0.55, 0.5 + 0.5 * sin(36.0 * theta + 3.5 * t + kf * 1.7));
    let fCol = select(vec3<f32>(1.0, 0.88, 0.5), vec3<f32>(0.55, 0.92, 1.0), k == 1);
    fil += fCol * fCore * (0.3 + 0.7 * fDash);
  }
  emis += fil * (1.0 - 0.7 * topS.x) * outside * pSerp * (0.8 + 0.5 * build + 0.7 * drop);

  // ── Idea 6: ionized afterglow wake ──
  // A trail does not vanish when the strand moves on: it recombines over a second or two, white-hot first,
  // then back to the strand's colour. The strand's cover is deposited into A.b (strand A) and A.a (strand B)
  // and read back exactly from C; only where the strand no longer is does it show.
  let isStateTexel = coord.y == 0 && coord.x < 2;
  let wakePrev = select(textureLoad(dataTextureC, coord, 0).ba, vec2<f32>(0.0), isInit || isStateTexel);
  // deposited from the strands' bright cores, so the wake is a thin trail, not a second body
  let wakeDeposit = vec2<f32>(sA.y, sB.y) * outside * clamp(pSerp, 0.0, 1.0);
  let wakeNew = clamp(max(wakeDeposit, wakePrev * exp(-dt / 1.4)), vec2<f32>(0.0), vec2<f32>(1.0));
  let wake = max(wakeNew - wakeDeposit, vec2<f32>(0.0));
  let hotA = mix(colA, vec3<f32>(0.85, 1.0, 0.95), 0.5 * wake.x);
  let hotB = mix(colB, vec3<f32>(1.0, 0.88, 0.98), 0.5 * wake.y);
  emis += (hotA * wake.x + hotB * wake.y) * 1.1 * (1.0 + 0.4 * build + 0.6 * drop);

  // ── Idea 7: strike arc ──
  // A click, or a held pointer while the guard is off (held moves the guard when it is on), sends a serpent
  // from the body centre toward that point: a tapered, slithering body with scale chevrons and a gold fang
  // tip, extending over 0.2 s and relaxing with the click envelope. It starts under the body, so it leaves
  // the outline. Click-driven drops only; audio and segment drops have no aim.
  let held = u.zoom_config.w > 0.5 && guardOn < 0.5;
  let lastHit = dropLastHit();
  let aimUv = select(lastHit.xy, mp, held);
  let strikeAge = select(t - lastHit.z, 1.0, lastHit.z < 0.0);
  let strikeAmt = select(smoothstep(0.03, 0.5, manual), 1.0, held) * step(0.0, aimUv.x);
  let toAim = (aimUv - cen) * vec2<f32>(aspect, 1.0);
  let aimLen = length(toAim);
  var strikeCol = vec3<f32>(0.0);
  if (strikeAmt > 0.002 && aimLen > 0.06) {
    let reachS = smoothstep(0.0, 0.22, strikeAge) * smoothstep(0.0, 0.3, strikeAmt);
    let aimDir = toAim / aimLen;
    let aimPerp = vec2<f32>(-aimDir.y, aimDir.x);
    var bestD = 1000.0;
    var bestS = 0.0;
    var prevP = vec2<f32>(0.0);
    for (var i = 0; i <= 12; i++) {
      let si = f32(i) / 12.0;
      let sr = si * reachS;
      let lat = (0.22 * sin(sr * 3.14159265) + 0.035 * sin(sr * 9.4 - t * 6.0) * sin(sr * 3.14159265)) * aimLen;
      let pt = aimDir * sr * aimLen + aimPerp * lat;
      if (i > 0) {
        let seg = pt - prevP;
        let hh = clamp(dot(v - prevP, seg) / max(dot(seg, seg), 1e-7), 0.0, 1.0);
        let dd = length(v - (prevP + seg * hh));
        let better = dd < bestD;
        bestD = select(bestD, dd, better);
        bestS = select(bestS, (f32(i - 1) + hh) / 12.0, better);
      }
      prevP = pt;
    }
    let wS = mix(0.02, 0.006, bestS) * (1.0 + 0.5 * exp(-((bestS - 0.93) / 0.06) * ((bestS - 0.93) / 0.06)));
    let sAcross = bestD / wS;
    let sCover = exp(-sAcross * sAcross * 1.4);
    let sCore = exp(-sAcross * sAcross * 9.0);
    let sChev = fract(bestS * 26.0 + abs(sAcross) * 0.9);
    let sScales = smoothstep(0.78, 0.98, sChev) * smoothstep(1.2, 0.3, abs(sAcross));
    let tipD = length(v - prevP);
    let fang = exp(-tipD * tipD / 0.00016);
    let sCol = mix(colA, colB, bestS);
    strikeCol = sCol * (sCover * 0.9 + sCore * 1.4) * (1.0 - 0.6 * sScales) + gold * fang * 2.5;
  }
  emis += strikeCol * outside * strikeAmt * min(pSerp, 1.0) * 2.0;

  // ── The drop: a halo shell bursts off the body ──
  let shellR = (1.0 - drop) * 0.4;
  let shellX = (dS - shellR) / (0.012 + 0.03 * (1.0 - drop));
  let shell = exp(-shellX * shellX) * drop * smoothstep(0.02, 0.1, drop);
  emis += vec3<f32>(1.0, 0.9, 0.65) * shell * outside * (0.6 + 0.6 * flame);

  // ── Idea 8: drop corona ──
  // The outermost layer of a halo is a corona, and on an eruption its streamers lengthen. Radial streamers
  // come from noise sampled on the unit circle (cos, sin), so there is no atan2 seam, and they do not depend
  // on the distance, so they stay radial. They shoot out of the halo on the drop; the build only hints.
  let ring2 = vec2<f32>(cos(theta), sin(theta));
  let rayN = haloFbm(ring2 * 3.2 + vec2<f32>(11.0, 3.0 + t * 0.25)) * 0.65 + haloNoise(ring2 * 9.0 + vec2<f32>(t * 0.4, 5.0)) * 0.35;
  let ray = pow(smoothstep(0.36, 0.82, rayN), 1.4);
  let reachC = ext * (0.9 + 1.7 * drop) * (0.5 + 0.9 * ray);
  let coronaK = drop * smoothstep(0.02, 0.12, drop) + 0.12 * build;
  let coronaCol = mix(vec3<f32>(1.0, 0.95, 0.8), rose, smoothstep(0.0, 1.2, dS / max(reachC, 0.001)));
  emis += coronaCol * ray * exp(-dS / max(reachC, 0.001)) * coronaK * outside * 1.1 * mix(0.4, 1.0, pAura);

  emis = clamp(emis * fg, vec3<f32>(0.0), vec3<f32>(6.0));

  // The source picture is never tone-mapped, only what is added to it (faces stay exactly as shot).
  // The porch fallback has an HDR lamp and is tone-mapped whole.
  let lit = aces(base + emis);
  var rgb = lit;
  if (hasSource) {
    rgb = clamp(base + lit - aces(base), vec3<f32>(0.0), vec3<f32>(1.0));
  }
  let glow = clamp(luma(emis), 0.0, 1.0);
  let alpha = clamp(0.85 + 0.15 * glow, 0.0, 1.0);

  let d0 = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  let serpCover = max(sA.x, sB.x) * outside * pSerp;
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(mix(d0, 0.15, clamp(serpCover * 0.6, 0.0, 1.0)), 0.0, 0.0, 0.0));

  // ── State out ──
  var state = vec4<f32>(dist, body, wakeNew.x, wakeNew.y);
  if (coord.x == 0 && coord.y == 0) {
    state = vec4<f32>(cenNew, avgNew, eAudio);
  } else if (coord.x == 1 && coord.y == 0) {
    state = vec4<f32>(t, HALO_INIT_MARK, gc);
  }
  textureStore(dataTextureA, coord, state);
}
