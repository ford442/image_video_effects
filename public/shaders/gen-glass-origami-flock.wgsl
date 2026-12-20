// ═══════════════════════════════════════════════════════════════════
//  Glass Origami Flock
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Ideas: origami cranes in glass (folded body, neck, tail and two-facet wings, each
//         facet a thin film with its own thickness, so the colour shifts as a wing
//         tilts through the beat); a 3D curl-flow flock (the cranes wheel round a
//         drifting centre on a torus, pushed off it by a divergence-free curl field,
//         in perspective so near birds are large and far ones small); chromatic prism
//         glints (split red / green / blue lines along every fold and edge, with a
//         travelling spectral shimmer); wing-wake trails (each crane leaves a faint
//         iridescent wake in A that fades over a second or two); pointer pull and
//         scatter (hover draws the flock toward the pointer, hold or click blows it
//         apart); audio wing-beat (bass shifts the beat to a faster cadence, treble
//         lights the edge shimmer).
//  A packing: per texel rgb = wake light (emissive, pre-ACES, 0..2), a = wake
//             coverage 0..1. Texel (0,0) = (flock centre x, flock centre y, scatter
//             0..1, 1 once set); the centre is in aspect-corrected screen units.
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Flock        number of cranes (10 to 32)
//    p2 Iridescence  how strongly the thin film colours the glass
//    p3 Wake         how long the wing-wake trails linger
//    p4 Attraction   how hard hovering pulls the flock (0 = it wheels freely)
//  Pointer: hover attracts the flock; hold to scatter it; a click scatters it in a burst.
//  Audio: bass moves the wing-beat toward a faster cadence (a blend, never a clock
//  speed), treble lights the spectral edge shimmer, mids lift the film.
//
//  Screen space is `scr` (y = 0 at the top). The generator stage shows storage row
//  0 at the bottom, so scr flips storage y; pointer and click uv are already in scr.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const FLOCK_TAU: f32 = 6.2831853;
const FLOCK_MAX: i32 = 32;
const FLOCK_CAM: f32 = 3.2;
const FLOCK_FOCAL: f32 = 1.5;

fn flockAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn flockLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn flockHash(p: vec2<f32>) -> f32 {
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

fn flockNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = flockHash(i);
  let b = flockHash(i + vec2<f32>(1.0, 0.0));
  let c = flockHash(i + vec2<f32>(0.0, 1.0));
  let d = flockHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn flockFilm(x: f32) -> vec3<f32> {
  // Thin-film interference colours: cyan, violet, gold, rose as thickness grows.
  return 0.5 + 0.5 * cos(FLOCK_TAU * (vec3<f32>(x) + vec3<f32>(0.0, 0.33, 0.67)));
}

// Curl of the potential (sin(1.7y + 0.9z + φ1), sin(1.3z + 0.7x + φ2), sin(1.9x + 0.8y + φ3)):
// divergence-free, so the birds swirl without bunching into sinks.
fn flockCurl(p: vec3<f32>, t: f32) -> vec3<f32> {
  let cx = cos(1.7 * p.y + 0.9 * p.z + t * 0.23);
  let cy = cos(1.3 * p.z + 0.7 * p.x - t * 0.19 + 1.1);
  let cz = cos(1.9 * p.x + 0.8 * p.y + t * 0.17 + 2.3);
  return vec3<f32>(0.8 * cz - 1.3 * cy, 0.9 * cx - 1.9 * cz, 0.7 * cy - 1.7 * cx);
}

// Signed distance to triangle a, b, c (negative inside).
fn flockTri(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, c: vec2<f32>) -> f32 {
  let e0 = b - a;
  let e1 = c - b;
  let e2 = a - c;
  let v0 = p - a;
  let v1 = p - b;
  let v2 = p - c;
  let pq0 = v0 - e0 * clamp(dot(v0, e0) / dot(e0, e0), 0.0, 1.0);
  let pq1 = v1 - e1 * clamp(dot(v1, e1) / dot(e1, e1), 0.0, 1.0);
  let pq2 = v2 - e2 * clamp(dot(v2, e2) / dot(e2, e2), 0.0, 1.0);
  let s = sign(e0.x * e2.y - e0.y * e2.x);
  let d0 = vec2<f32>(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x));
  let d1 = vec2<f32>(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x));
  let d2 = vec2<f32>(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x));
  let d = min(min(d0, d1), d2);
  return -sqrt(d.x) * sign(d.y);
}

fn flockBackground(sp: vec2<f32>, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.005, 0.006, 0.02), vec3<f32>(0.0008, 0.001, 0.005), clamp(length(sp) * 0.9, 0.0, 1.0));
  let neb = flockNoise(sp * 2.2 + vec2<f32>(t * 0.01, 0.0)) * 0.6 + flockNoise(sp * 5.1 - vec2<f32>(0.0, t * 0.012)) * 0.4;
  col += vec3<f32>(0.012, 0.006, 0.026) * smoothstep(0.5, 0.95, neb);
  let sc = floor(sp * 160.0);
  let sh = flockHash(sc);
  col += vec3<f32>(0.6, 0.7, 1.0) * step(0.9965, sh) * (0.35 + 0.25 * sin(t * 0.9 + sh * 60.0));
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let scr = vec2<f32>(suv.x, 1.0 - suv.y);
  // Aspect-corrected screen point, y up.
  let sp = (scr - vec2<f32>(0.5)) * vec2<f32>(aspect, -1.0);
  let t = u.config.x;

  let flockAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let iridAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let wakeAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let attractAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;
  let mouseSp = (mouse - vec2<f32>(0.5)) * vec2<f32>(aspect, -1.0);

  // ── Flock centre and scatter, kept in A texel (0,0).
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var centre = vec2<f32>(0.0);
  var scatter = 0.0;
  if (st.w > 0.5) {
    centre = st.xy;
    scatter = st.z;
  }
  let wander = vec2<f32>(0.35 * sin(t * 0.13) + 0.15 * sin(t * 0.31 + 1.0), 0.18 * sin(t * 0.17 + 2.0));
  let goal = mix(wander, mouseSp, attractAmt * 0.85);
  centre = centre + (goal - centre) * 0.03;
  // Scatter: held, or the newest click as a fast burst that settles.
  var clickHit = 0.0;
  let n = min(u32(u.config.y), 50u);
  if (n > 0u) {
    let rip = u.ripples[n - 1u];
    let age = t - rip.z;
    if (rip.z > 0.0 && age >= 0.0) {
      clickHit = exp(-age * 1.6);
    }
  }
  scatter = clamp(max(max(scatter * 0.965, select(0.0, 1.0, down)), clickHit), 0.0, 1.0);
  let scatterAt = vec3<f32>(select(centre, mouseSp, down || clickHit > 0.05) * FLOCK_CAM / FLOCK_FOCAL, 0.0);

  // ── The cranes.
  let count = i32(round(mix(10.0, f32(FLOCK_MAX), flockAmt)));
  let bassMix = clamp(bass * 0.7, 0.0, 1.0);
  let centre3 = vec3<f32>(centre * FLOCK_CAM / FLOCK_FOCAL, 0.0);
  var col = flockBackground(sp, t);
  var glow = vec3<f32>(0.0);
  var cover = 0.0;
  var nearestZ = 1e3;
  var wakeEmit = vec3<f32>(0.0);
  for (var i = 0; i < FLOCK_MAX; i++) {
    if (i >= count) {
      break;
    }
    let fi = f32(i);
    let h1 = flockHash(vec2<f32>(fi, 0.37));
    let h2 = flockHash(vec2<f32>(fi, 1.91));
    let h3 = flockHash(vec2<f32>(fi, 4.13));
    // Wheeling torus round the centre, then the curl flow pushes each bird off it.
    let omega = 0.32 + 0.12 * h2;
    let theta = h1 * FLOCK_TAU + t * omega;
    let ringR = 0.75 + 0.45 * h2;
    let base = vec3<f32>(ringR * cos(theta), 0.45 * (h3 - 0.5) + 0.12 * sin(t * 0.5 + fi), ringR * 0.65 * sin(theta));
    let curl = flockCurl(base * 0.9 + vec3<f32>(fi * 0.13), t);
    var pos = centre3 + base + curl * 0.16;
    // Scatter: blown outward from the pointer.
    let away = pos - scatterAt;
    pos += normalize(away + vec3<f32>(1e-3, 0.0, 0.0)) * scatter * (0.9 + 0.6 * h1) / (0.6 + length(away));
    let zc = pos.z + FLOCK_CAM;
    if (zc < 0.4) {
      continue;
    }
    let proj = pos.xy * FLOCK_FOCAL / zc;
    let size = 0.2 * FLOCK_FOCAL / zc;
    let d = sp - proj;
    if (dot(d, d) > size * size * 1.3) {
      continue;
    }
    // Heading: the orbit tangent plus the curl, projected to the screen.
    let tangent = vec3<f32>(-sin(theta), 0.0, 0.65 * cos(theta)) * ringR * omega + curl * 0.1;
    let ahead = (pos.xy + tangent.xy * 0.3) * FLOCK_FOCAL / max(pos.z + tangent.z * 0.3 + FLOCK_CAM, 0.4);
    var hd = ahead - proj;
    hd = select(vec2<f32>(1.0, 0.0), normalize(hd), dot(hd, hd) > 1e-8);
    let side = vec2<f32>(-hd.y, hd.x);
    let q = vec2<f32>(dot(d, hd), dot(d, side)) / size;

    // Wing-beat: two cadences, bass blends toward the faster one.
    let ph = h3 * FLOCK_TAU;
    let flap = mix(sin(t * FLOCK_TAU * 1.1 + ph), sin(t * FLOCK_TAU * 2.2 + ph), bassMix);
    let span = 0.25 + 0.65 * abs(flap);
    let lift = 0.12 * flap;

    // Origami crane: diamond body, neck and tail spikes, two folded wings.
    let body = flockTri(q, vec2<f32>(0.32, 0.0), vec2<f32>(-0.2, 0.11), vec2<f32>(-0.2, -0.11));
    let neck = flockTri(q, vec2<f32>(0.15, 0.03), vec2<f32>(0.78, 0.07), vec2<f32>(0.15, -0.04));
    let headTip = flockTri(q, vec2<f32>(0.7, 0.04), vec2<f32>(0.86, -0.05), vec2<f32>(0.76, 0.08));
    let tail = flockTri(q, vec2<f32>(-0.1, 0.03), vec2<f32>(-0.74, 0.02), vec2<f32>(-0.1, -0.04));
    // Each wing in two facets split along its fold line.
    let tipL = vec2<f32>(-0.12 + lift, span);
    let tipR = vec2<f32>(-0.12 + lift, -span);
    let wL1 = flockTri(q, vec2<f32>(0.14, 0.02), tipL, vec2<f32>(-0.02, 0.02));
    let wL2 = flockTri(q, vec2<f32>(-0.02, 0.02), tipL, vec2<f32>(-0.2, 0.02));
    let wR1 = flockTri(q, vec2<f32>(0.14, -0.02), vec2<f32>(-0.02, -0.02), tipR);
    let wR2 = flockTri(q, vec2<f32>(-0.02, -0.02), vec2<f32>(-0.2, -0.02), tipR);
    let shape = min(min(min(body, neck), min(headTip, tail)), min(min(wL1, wL2), min(wR1, wR2)));
    let px = 1.5 / (dimsF.y * size);
    let inside = 1.0 - smoothstep(-px, px, shape);
    let edgeD = abs(shape);
    if (inside <= 0.0 && edgeD > 0.08) {
      continue;
    }
    // Facet id picks its film thickness and its tilt through the beat.
    var facet = 0.0;
    if (wL1 < 0.0 || wR1 < 0.0) {
      facet = 1.0;
    } else if (wL2 < 0.0 || wR2 < 0.0) {
      facet = 2.0;
    } else if (neck < 0.0 || tail < 0.0 || headTip < 0.0) {
      facet = 3.0;
    }
    let tilt = select(0.0, flap * (1.0 - 0.5 * (facet - 1.0)), facet == 1.0 || facet == 2.0);
    let thickness = 0.3 + 0.17 * facet + 0.25 * tilt + 0.15 * h2 + 0.06 * min(mids, 1.5);
    let film = flockFilm(thickness * 1.6 + q.x * 0.3);
    let fresnel = 0.25 + 0.75 * pow(1.0 - abs(0.55 + 0.4 * tilt), 2.0);
    // Glass: the void seen through it, tinted by the film, plus reflected film light.
    let refr = flockBackground(sp + vec2<f32>(0.02 * tilt, 0.012 * facet) * size, t);
    let glass = refr * mix(vec3<f32>(1.0), film, 0.5 * iridAmt) * 0.8
              + film * mix(0.05, 0.32, iridAmt) * fresnel;
    // Depth fade: far birds sink into the dark.
    let near = clamp(1.6 - zc * 0.35, 0.25, 1.0);
    col = mix(col, glass * near + vec3<f32>(0.05, 0.06, 0.1) * near, inside * 0.82);
    // Prism glints: split channels along every edge and fold, with a moving spectrum.
    let w = 0.012 + 0.01 * min(treble, 1.5);
    let shift = 0.006;
    let gR = exp(-abs(shape - shift) / w);
    let gG = exp(-abs(shape) / w);
    let gB = exp(-abs(shape + shift) / w);
    let foldLine = exp(-abs(q.y) / 0.02) * step(-0.2, q.x) * step(q.x, 0.14) * inside;
    let spectrum = flockFilm(q.x * 0.8 + q.y * 0.5 + t * 0.12 + 0.25 * min(treble, 1.5) + h1);
    let glintAmt = (0.25 + 0.55 * fresnel) * (0.6 + 0.7 * min(treble, 1.5)) * near;
    glow += (vec3<f32>(gR, gG, gB) * spectrum * 1.4 + spectrum * foldLine * 0.6) * glintAmt;
    cover = max(cover, inside * 0.82);
    if (inside > 0.5 && zc < nearestZ) {
      nearestZ = zc;
    }
    // Wake: wing tips and body feed the trail.
    wakeEmit += film * inside * (0.08 + 0.12 * abs(flap)) * near;
  }

  // ── Wing-wake trails, persistent in A (exact load).
  let prev = textureLoad(dataTextureC, coord, 0);
  var wake = prev.rgb;
  var wakeA = prev.a;
  if (coord.x == 0 && coord.y == 0) {
    wake = vec3<f32>(0.0);
    wakeA = 0.0;
  }
  let decay = mix(0.86, 0.975, wakeAmt);
  wake = min(wake * decay + wakeEmit, vec3<f32>(2.0));
  wakeA = clamp(max(wakeA * decay, cover * 0.6), 0.0, 1.0);

  // ── Compose: base glass scene, then glints and wake light through ACES.
  var emissive = glow + wake * mix(0.15, 0.6, wakeAmt) * (1.0 - cover * 0.7);
  emissive = min(emissive, vec3<f32>(8.0));
  let light = flockAces(emissive);
  let base = clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
  let outRgb = base + light * (vec3<f32>(1.0) - base);

  let alpha = clamp(max(cover, max(flockLuma(light) * 1.5, wakeA * 0.5)), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  let depth = select(0.05, clamp(1.0 - (nearestZ - 2.0) / 3.0, 0.1, 1.0), nearestZ < 100.0);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  var stored = vec4<f32>(wake, wakeA);
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(centre, scatter, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
