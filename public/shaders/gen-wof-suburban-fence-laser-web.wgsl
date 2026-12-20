// ═══════════════════════════════════════════════════════════════════
//  Suburban Fence Laser Web (Weeks on Fire)
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Ideas: a web of crisscrossing cyan and magenta laser fans from three
//         emitters, one of them a node the pointer steers; phosphor
//         burn-in that builds where the beams cross the fence's Sobel
//         edges and fades through a green afterglow (A → C); a click
//         pulse that strings a cross-web from the click point to every
//         emitter and runs light along all beams; on the drop the slack,
//         wavering web snaps taut and overloads into white flares at
//         every crossing
//  A packing: rgb = phosphor burn energy (raw, linear, pre-ACES, capped
//             at 6), a = 1; texel (0,0) = (node x, node y, pointer steer, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid for the Episode 3 backyard at night, with the fence as the
//  silhouette. Three emitters fire fans of thin lasers through the haze:
//  cyan from the left, magenta from the right, and a node in the middle
//  of the yard that fires both and that the pointer steers. The beams
//  waver a little, like a cheap party laser on a cold night. Where a
//  beam crosses an edge in the footage (the fence pickets, roofline,
//  people) it burns in, and the burn stays and fades slowly through a
//  green phosphor afterglow, so the outline of the yard is gradually
//  drawn in laser light.
//
//  Over each 10 s segment the web snaps taut on the drop at 0.7 (drop
//  envelope from _wof.wgsl): every beam straightens, thickens and goes
//  white-hot, and every crossing overloads into a flare. A click fires a
//  cross-web pulse: new beams string from the click point to every
//  emitter, light runs out along all beams, and the web flares too.
//
//  Sliders:
//    p1 Web         how many beams and how bright
//    p2 Burn        phosphor burn-in and how long it persists
//    p3 Emitter     how fast the fans sweep, and how tightly the node
//                   follows the pointer
//    p4 Face Radius face guard from _wof.wgsl, default 0 = off: inside the
//                   ellipse the output is the source exactly
//  Holding the pointer steers the node; release it and the node drifts
//  back to its own slow figure-eight above the yard.
//
//  With no picture bound (generator stage, storage row 0 shown at the
//  bottom) a stand-in suburb is drawn: night sky, the roofline and
//  chimney of the house behind, a picket fence and a lawn.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const WEB_CYAN = vec3<f32>(0.08, 0.9, 1.0);
const WEB_MAGENTA = vec3<f32>(1.0, 0.1, 0.7);
const WEB_PHOSPHOR = vec3<f32>(0.25, 1.0, 0.45);
const WEB_TAU = 6.2831853;
const WEB_BURN_CAP = 6.0;
const WEB_FAN = 5u;

struct WebHit {
  // Summed beam light (colour), plus sum and sum of squares of the scalar
  // beam intensities, to find crossings.
  col: vec3<f32>,
  sum: f32,
  sum2: f32,
};

fn webLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn webAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn webHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn webNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = webHash(i);
  let b = webHash(i + vec2<f32>(1.0, 0.0));
  let c = webHash(i + vec2<f32>(0.0, 1.0));
  let d = webHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

// Stand-in suburb coverage only (0 sky, 1 solid), for edges and occlusion.
fn webSilhouette(scr: vec2<f32>, aspect: f32, pxH: f32) -> f32 {
  // Roofline of the house behind, with a chimney.
  let x = scr.x;
  let roof = 0.42 - 0.16 * max(0.0, 1.0 - abs(x - 0.62) / 0.34);
  var house = smoothstep(roof - pxH, roof + pxH, scr.y) * step(0.24, x) * step(x, 1.0);
  let chim = step(0.7, x) * step(x, 0.76) * smoothstep(0.24 - pxH, 0.24 + pxH, scr.y);
  house = max(house, chim);
  // Picket fence: points on top, gaps between, two rails.
  let fx = scr.x * aspect / 0.055;
  let slat = abs(fract(fx) - 0.5);
  let topY = 0.55 + 0.03 * (2.0 * slat);
  let picket = smoothstep(topY - pxH, topY + pxH, scr.y) * (1.0 - smoothstep(0.38 - 0.02, 0.38, slat));
  let rail = (smoothstep(0.62 - pxH, 0.62, scr.y) * (1.0 - smoothstep(0.645, 0.645 + pxH, scr.y)))
           + (smoothstep(0.76 - pxH, 0.76, scr.y) * (1.0 - smoothstep(0.785, 0.785 + pxH, scr.y)));
  let fence = clamp(picket + rail, 0.0, 1.0) * (1.0 - smoothstep(0.84, 0.84 + pxH, scr.y));
  let lawn = smoothstep(0.84 - pxH, 0.84 + pxH, scr.y);
  return clamp(max(max(house * 0.6, fence), lawn * 0.8), 0.0, 1.0);
}

fn webBackyard(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.008, 0.01, 0.035), vec3<f32>(0.04, 0.025, 0.06), smoothstep(0.0, 0.6, scr.y));
  let starCell = floor(scr * vec2<f32>(aspect, 1.0) * 180.0);
  let star = fract(sin(dot(starCell, vec2<f32>(12.9898, 78.233))) * 43758.5453);
  col += vec3<f32>(0.6, 0.7, 0.9) * step(0.996, star) * (0.5 + 0.5 * sin(t * 2.0 + star * 90.0)) * (1.0 - smoothstep(0.2, 0.45, scr.y));
  let x = scr.x;
  let roof = 0.42 - 0.16 * max(0.0, 1.0 - abs(x - 0.62) / 0.34);
  let house = smoothstep(roof - pxH, roof + pxH, scr.y) * step(0.24, x);
  let chim = step(0.7, x) * step(x, 0.76) * smoothstep(0.24 - pxH, 0.24 + pxH, scr.y);
  col = mix(col, vec3<f32>(0.018, 0.016, 0.03), max(house, chim));
  // A warm upstairs window.
  let wq = abs(scr - vec2<f32>(0.5, 0.45)) - vec2<f32>(0.03, 0.035);
  col = mix(col, vec3<f32>(0.4, 0.22, 0.07), (1.0 - smoothstep(-pxH, pxH, max(wq.x, wq.y))) * house);
  let s = webSilhouette(scr, aspect, pxH);
  let fenceBand = step(0.5, scr.y) * (1.0 - step(0.84, scr.y));
  col = mix(col, vec3<f32>(0.006, 0.006, 0.01), s * fenceBand);
  let lawnMask = smoothstep(0.84 - pxH, 0.84 + pxH, scr.y);
  let blades = webNoise(vec2<f32>(scr.x * aspect * 150.0, scr.y * 20.0));
  col = mix(col, vec3<f32>(0.012, 0.03, 0.015) * (0.6 + 0.7 * blades), lawnMask);
  return col;
}

fn webSampleLuma(uv: vec2<f32>) -> f32 {
  return webLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
}

// The pointer-free path of the central node: a slow figure-eight.
fn webAutoNode(t: f32, speed: f32) -> vec2<f32> {
  let w = mix(0.12, 0.35, speed);
  return vec2<f32>(0.5 + 0.22 * sin(t * w), 0.3 + 0.08 * sin(t * w * 2.0));
}

// One beam: from o (aspect space) along angle a, with `slack` waver.
// Returns intensity at p and the distance travelled along the beam.
fn webBeam(p: vec2<f32>, o: vec2<f32>, a: f32, width: f32, slack: f32, t: f32, seed: f32) -> vec2<f32> {
  let dir = vec2<f32>(cos(a), sin(a));
  let rel = p - o;
  let along = dot(rel, dir);
  var perp = rel.x * dir.y - rel.y * dir.x;
  // A slack beam wavers along its length; a taut one is straight.
  perp -= slack * 0.012 * sin(along * 11.0 + t * 2.3 + seed * 5.0) * min(along * 3.0, 1.0);
  let core = exp(-perp * perp / (width * width)) + 0.18 * exp(-perp * perp / (width * width * 30.0));
  let v = select(0.0, core * exp(-along * 0.35), along > 0.0);
  return vec2<f32>(v, along);
}

// Burn from last frame; texel (0,0) holds the node, not burn.
fn webBurnAt(c: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.x == 0 && q.y == 0) {
    return vec3<f32>(0.0);
  }
  return min(textureLoad(dataTextureC, q, 0).rgb, vec3<f32>(WEB_BURN_CAP));
}

fn webAccum(h: ptr<function, WebHit>, v: f32, col: vec3<f32>) {
  (*h).col += col * v;
  (*h).sum += v;
  (*h).sum2 += v * v;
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
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;

  let webAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let burnAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let emitAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let p = scr * asp;

  // ── Node state (C texel 0,0).
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.5 && st.w < 1.5;
  var steer = select(0.0, clamp(st.z, 0.0, 1.0), inited);
  if (down) {
    steer = min(1.0, steer + 0.1);
  } else {
    steer = steer * 0.98;
  }
  let aim = mix(webAutoNode(t, emitAmt), mouse, steer);
  let prevNode = select(aim, clamp(st.xy, vec2<f32>(0.0), vec2<f32>(1.0)), inited);
  let node = mix(prevNode, aim, mix(0.06, 0.3, emitAmt));

  // ── Source and its edges.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var edge = 0.0;
  var occl = 0.0;
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    let rd = vec2<f32>(textureDimensions(readTexture));
    let o = 1.5 / max(rd, vec2<f32>(1.0));
    let tl = webSampleLuma(suv + vec2<f32>(-o.x, -o.y));
    let tc = webSampleLuma(suv + vec2<f32>(0.0, -o.y));
    let tr = webSampleLuma(suv + vec2<f32>(o.x, -o.y));
    let ml = webSampleLuma(suv + vec2<f32>(-o.x, 0.0));
    let mr = webSampleLuma(suv + vec2<f32>(o.x, 0.0));
    let bl = webSampleLuma(suv + vec2<f32>(-o.x, o.y));
    let bc = webSampleLuma(suv + vec2<f32>(0.0, o.y));
    let br = webSampleLuma(suv + vec2<f32>(o.x, o.y));
    let gx = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl);
    let gy = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr);
    edge = smoothstep(0.08, 0.5, sqrt(gx * gx + gy * gy));
  } else {
    src = vec4<f32>(webBackyard(scr, aspect, t, pxH), 1.0);
    let e = 1.5 * pxH;
    let s0 = webSilhouette(scr, aspect, pxH);
    let sx = webSilhouette(scr + vec2<f32>(e / aspect, 0.0), aspect, pxH) - webSilhouette(scr - vec2<f32>(e / aspect, 0.0), aspect, pxH);
    let sy = webSilhouette(scr + vec2<f32>(0.0, e), aspect, pxH) - webSilhouette(scr - vec2<f32>(0.0, e), aspect, pxH);
    edge = clamp(length(vec2<f32>(sx, sy)) * 1.5, 0.0, 1.0);
    occl = s0;
  }

  // ── Drop envelope: the web snaps taut and overloads.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let drop = clamp(max(segmentDrop(seg, 0.7, SEGMENT_10S, 0.04, 1.8), dropFromClicks(t, 0.02, 0.9)), 0.0, 1.0);
  let slack = (1.0 - drop) * (0.6 + 0.4 * sin(t * 0.7));
  let width = 0.0018 * (1.0 + 1.4 * drop + 0.4 * bass);
  let power = (0.5 + 0.8 * webAmt) * (0.85 + 0.5 * bass) * (1.0 + 1.5 * drop);
  let sweepRate = mix(0.15, 0.7, emitAmt) * (1.0 + 0.5 * mids);

  // ── The web: three fans.
  var hit: WebHit;
  hit.col = vec3<f32>(0.0);
  hit.sum = 0.0;
  hit.sum2 = 0.0;
  let fanN = u32(round(mix(3.0, f32(WEB_FAN), webAmt)));
  let emL = vec2<f32>(0.02, 0.16) * asp;
  let emR = vec2<f32>(0.98, 0.12) * asp;
  let emN = node * asp;
  for (var k = 0u; k < WEB_FAN; k++) {
    if (k >= fanN) {
      break;
    }
    let kf = f32(k) / max(f32(fanN) - 1.0, 1.0) - 0.5;
    let sw = sin(t * sweepRate + f32(k) * 1.3);
    let aL = 0.55 + 0.9 * kf + 0.18 * sw;
    let aR = WEB_TAU * 0.5 - 0.5 - 0.9 * kf - 0.18 * sw;
    let aN = WEB_TAU * 0.25 + 2.4 * kf + 0.25 * sin(t * sweepRate * 0.7 + f32(k));
    let bL = webBeam(p, emL, aL, width, slack, t, f32(k));
    let bR = webBeam(p, emR, aR, width, slack, t, f32(k) + 10.0);
    let bN = webBeam(p, emN, aN, width, slack, t, f32(k) + 20.0);
    webAccum(&hit, bL.x * power, WEB_CYAN);
    webAccum(&hit, bR.x * power, WEB_MAGENTA);
    webAccum(&hit, bN.x * power, select(WEB_CYAN, WEB_MAGENTA, (k & 1u) == 1u));
  }

  // ── Click: a cross-web from the click point to every emitter, with a
  // pulse of light running out from the click along each new strand.
  let n = min(u32(u.config.y), 50u);
  var pulse = 0.0;
  for (var k = 0u; k < 4u; k++) {
    if (k >= n) {
      break;
    }
    let rp = u.ripples[n - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 1.6) {
      continue;
    }
    let fade = exp(-age * 2.2);
    let c = rp.xy * asp;
    let ends = array<vec2<f32>, 3>(emL, emR, emN);
    for (var j = 0; j < 3; j++) {
      let dv = ends[j] - c;
      let len = max(length(dv), 1e-4);
      let a = atan2(dv.y, dv.x);
      let b = webBeam(p, c, a, width * 1.2, 0.0, t, f32(j));
      let inside = select(0.0, 1.0, b.y < len);
      let travel = age * 1.4;
      let pz = exp(-pow((b.y - travel) * 18.0, 2.0)) * inside;
      let v = b.x * inside * fade * 1.6;
      webAccum(&hit, v, select(WEB_MAGENTA, WEB_CYAN, j == 0));
      pulse += b.x * pz * fade * 4.0;
    }
    let ring = length(p - c) - age * 0.5;
    pulse += exp(-ring * ring / 0.00006) * fade;
  }

  // Haze: beams show where there is mist, and not through solid shapes.
  let haze = (0.5 + 0.5 * webNoise(scr * vec2<f32>(7.0, 3.0) + vec2<f32>(t * 0.2, 0.0))) * (1.0 + 0.4 * treble * webNoise(scr * 60.0 + t * 3.0));
  let through = 1.0 - occl * 0.85;
  let beamLight = hit.col * haze * through;

  // Overload flare at the crossings: large where two or more beams meet.
  let crossing = max(hit.sum * hit.sum - hit.sum2, 0.0) * 0.5;
  let flare = vec3<f32>(1.0, 0.95, 1.0) * clamp(crossing, 0.0, 3.0) * (0.25 + 2.5 * drop);

  // ── Phosphor burn-in along the edges the beams cross.
  var prevBurn = vec3<f32>(0.0);
  if (inited) {
    prevBurn = 0.68 * webBurnAt(coord, dimsI)
             + 0.08 * (webBurnAt(coord + vec2<i32>(1, 0), dimsI) + webBurnAt(coord - vec2<i32>(1, 0), dimsI)
                     + webBurnAt(coord + vec2<i32>(0, 1), dimsI) + webBurnAt(coord - vec2<i32>(0, 1), dimsI));
  }
  let decay = mix(0.94, 0.997, burnAmt);
  let deposit = (hit.col * 0.35 + vec3<f32>(pulse) * 0.3) * edge * (0.3 + burnAmt) * (1.0 + drop);
  let burn = min(prevBurn * decay + deposit, vec3<f32>(WEB_BURN_CAP));
  // Fresh burn keeps its laser colour; old burn fades through green.
  let burnL = webLuma(burn);
  let burnShow = mix(WEB_PHOSPHOR * burnL * 1.4, burn, smoothstep(0.05, 0.6, burnL)) * (0.4 + 0.8 * burnAmt);

  // ── Emitter heads glow.
  var heads = 0.0;
  heads += exp(-dot(p - emL, p - emL) / 0.00012);
  heads += exp(-dot(p - emR, p - emR) / 0.00012);
  heads += exp(-dot(p - emN, p - emN) / 0.0002) * (1.0 + steer);
  let headCol = vec3<f32>(0.9, 0.95, 1.0) * heads * 2.5;

  let taut = vec3<f32>(1.0) * webLuma(beamLight) * drop * 0.8;
  var emissive = beamLight * 1.3 + taut + flare + burnShow + headCol + vec3<f32>(0.7, 0.9, 1.0) * pulse * 0.6;
  emissive = clamp(emissive, vec3<f32>(0.0), vec3<f32>(8.0));
  let light = webAces(emissive);
  let base = clamp(src.rgb * (1.0 + 0.4 * drop * edge), vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);

  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let outRgb = mix(src.rgb, lit, guard);
  let alpha = clamp(max(src.a, webLuma(light) * guard), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  let depth = mix(0.3 + 0.3 * webLuma(src.rgb) + 0.2 * occl, 0.85, webLuma(light) * guard);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = vec4<f32>(burn, 1.0);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(node, steer, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
