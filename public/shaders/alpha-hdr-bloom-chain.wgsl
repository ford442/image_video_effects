// ═══════════════════════════════════════════════════════════════════
//  Alpha HDR Bloom Chain
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-15, 2027-01-01
//  Ideas: Cauchy ratio on spectral taps (§12.2F); energy-conserving bloom (§12.2F)
//  Ideas (2027-01-01): the chain carries glow outward frame by frame; ciliary needles; dust on the glass
//  A packing: raw HDR RGB + overexposure in A (ACES on writeTexture only); texel (0,0) = ownership mark
// ═══════════════════════════════════════════════════════════════════
// Floor landed 2026-08-27. A/C packing remains [raw HDR rgb, overexposure]. B and extraBuffer are unused.

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;
const LINK: f32 = 0.6;    // share of a highlight's spread that the first link draws itself
const CARRY: f32 = 0.78;   // share of the glow each link passes on; below 1, or it would never fade

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
               (x * (2.43 * x + 0.59) + 0.14),
               vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn safeCoord(uv: vec2<f32>, resolution: vec2<f32>) -> vec2<i32> {
  let hi = vec2<i32>(resolution) - vec2<i32>(1);
  return clamp(vec2<i32>(clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * resolution), vec2<i32>(0), hi);
}

fn historyAt(uv: vec2<f32>, resolution: vec2<f32>) -> vec4<f32> {
  return textureLoad(dataTextureC, max(safeCoord(uv, resolution), vec2<i32>(0, 1)), 0);
}

// Texel (0,0) holds this mark instead of light. Light and overexposure are never negative, so a C
// that another effect wrote is never taken for this file's history.
const BLOOM_MARK = vec4<f32>(-1.5, 6.25, -3.75, -9.5);

// Saturation round the luma. Above 1 it stops where a channel would pass zero: clipping there
// adds light, and light added inside a feedback loop comes back every frame.
fn saturate3(c: vec3<f32>, amount: f32) -> vec3<f32> {
  let l = luma(c);
  let lowest = min(c.r, min(c.g, c.b));
  let limit = l / max(l - lowest, 1e-5);
  return max(mix(vec3<f32>(l), c, min(amount, max(limit, 1.0))), vec3<f32>(0.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  var q = fract(vec3<f32>(p.xyx) * 0.1031);
  q = q + dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

// Brightness of the needles round a light, by the angle they are seen at. Periodic, mean 1.
fn needles(angle: f32, time: f32) -> f32 {
  var v = 0.0;
  for (var k = 0; k < 2; k = k + 1) {
    let count = select(57.0, 151.0, k == 1);
    let x = (angle / TAU + 0.5) * count;
    let i = floor(x);
    let f = x - i;
    let a = hash21(vec2<f32>(i, f32(k) * 17.0 + 3.0));
    let b = hash21(vec2<f32>((i + 1.0) - count * floor((i + 1.0) / count), f32(k) * 17.0 + 3.0));
    let breathe = 0.5 + 0.5 * sin(time * 0.6 + TAU * mix(a, b, f));
    v += mix(a, b, f * f * (3.0 - 2.0 * f)) * (0.6 + 0.8 * breathe);
  }
  return v;
}

// What sits on the front element: soft motes of a few sizes and one wiped smear. 0 = clean glass.
fn lensDust(p: vec2<f32>) -> f32 {
  var d = 0.0;
  for (var k = 0; k < 2; k = k + 1) {
    let cells = select(5.0, 13.0, k == 1);
    let q = p * cells + f32(k) * 7.3;
    let id = floor(q);
    let rnd = vec3<f32>(hash21(id + 1.7), hash21(id + 9.1), hash21(id + 23.9));
    let size = mix(0.05, 0.2, rnd.z * rnd.z);
    let away = length(fract(q) - mix(vec2<f32>(0.22), vec2<f32>(0.78), rnd.xy));
    let mote = smoothstep(size, size * 0.72, away) * (0.55 + 0.45 * smoothstep(size * 0.3, size * 0.9, away));
    d += mote * step(0.45, hash21(id + 41.3)) * (0.35 + 0.65 * rnd.x);
  }
  let along = dot(p, vec2<f32>(0.34, 0.94));
  let across = dot(p, vec2<f32>(0.94, -0.34));
  let streak = hash21(vec2<f32>(floor(along * 95.0), 5.0)) * (0.5 + 0.5 * sin(along * 300.0));
  d += 0.3 * streak * smoothstep(0.34, 0.0, abs(along - 0.78)) * smoothstep(0.55, 0.1, abs(across - 0.9));
  return clamp(d, 0.0, 1.0);
}

// Colour of the pointer's halo at a distance from it.
fn haloTint(dist: f32, time: f32) -> vec3<f32> {
  return 0.55 + 0.45 * cos(TAU * (vec3<f32>(0.02, 0.36, 0.70) + time * 0.035 + dist * 0.28));
}

fn spectralSample(uv: vec2<f32>, direction: vec2<f32>, shift: f32) -> vec3<f32> {
  // ── Idea 1: Cauchy ratio (§12.2F) ──────────────────────────────
  // n(λ) = 1 + B/λ². Green keeps the small offset. Blue outruns red; directions stay opposite.
  let lam = vec3<f32>(0.650, 0.550, 0.450);
  let nRel = (1.0 + 0.0045 / (lam * lam));
  let nN = nRel / nRel.y;
  let span = max(nN.z - nN.x, 1e-4);
  let devR = (nN.y - nN.x) / span;
  let devB = (nN.z - nN.y) / span;
  let r = textureSampleLevel(readTexture, u_sampler, clamp(uv + direction * shift * (0.7 + devR), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let g = textureSampleLevel(readTexture, u_sampler, clamp(uv + direction * shift * 0.19, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g;
  let b = textureSampleLevel(readTexture, u_sampler, clamp(uv - direction * shift * (0.7 + devB), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  return vec3<f32>(r, g, b);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let aspectVec = vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
  let time = u.config.x;
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let held = u.zoom_config.w > 0.5;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);

  let radius = mix(0.006, 0.085, u.zoom_params.x) * (1.0 + bass * 0.24);
  let intensity = mix(0.15, 2.8, u.zoom_params.y) * (1.0 + mids * 0.55);
  let exposureScale = mix(0.45, 2.4, u.zoom_params.z);
  let saturation = mix(0.15, 1.9, u.zoom_params.w) * (1.0 + treble * 0.12);

  let source = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let mouseDelta = (uv - mouse) * aspectVec;
  let mouseDist = length(mouseDelta);
  let mouseDir = mouseDelta / max(mouseDist, 0.0001);
  let hoverHalo = exp(-mouseDist * (9.0 + u.zoom_params.x * 15.0));
  let heldGain = select(0.18, 1.0, held);

  var clickFront = 0.0;
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 2.2) {
      let rd = length((uv - ripple.xy) * aspectVec);
      let front = age * (0.28 + bass * 0.08);
      clickFront += exp(-abs(rd - front) * 42.0) * exp(-age * 1.4);
    }
  }

  let own = all(textureLoad(dataTextureC, vec2<i32>(0), 0) == BLOOM_MARK);

  var bloom = vec3<f32>(0.0);
  var weightSum = 0.0;
  for (var i = 0; i < 16; i = i + 1) {
    let fi = f32(i);
    let ring = 0.45 + 0.55 * f32(i % 4) / 3.0;
    let angle = TAU * fi / 16.0 + time * 0.025 + treble * 0.3;
    let direction = vec2<f32>(cos(angle), sin(angle)) / aspectVec;
    let shift = radius * ring * (1.0 + clickFront * 0.35);
    let sampleColor = spectralSample(uv, direction, shift);
    // Three taps in three places: each channel passes the threshold for itself, and the
    // sum is divided by the whole ring, so a pixel glows by how much light is near it.
    let bright = max(sampleColor * exposureScale - (0.62 - bass * 0.06), vec3<f32>(0.0));
    let weight = exp(-ring * ring * 1.35);
    bloom += sampleColor * min(bright, vec3<f32>(1.0)) * weight;
    weightSum += weight;
  }
  bloom /= max(weightSum, 0.001);

  // ── Idea 1 (2027-01-01): the chain ──
  // Each link of a bloom chain hands its blur to a wider one. Here each frame is a link: eight
  // taps pick up last frame's glow one ring further in, and pass it on a little weaker. Glow is
  // the light in C beyond the exposed source, so the long tail needs no state of its own.
  let spectralTint = haloTint(mouseDist, time);
  let hoverLight = heldGain * intensity * (0.18 + treble * 0.22);
  var carried = vec3<f32>(0.0);
  var toward = vec2<f32>(0.0);
  var lightNear = luma(bloom);
  if (own) {
    for (var i = 0; i < 8; i = i + 1) {
      let angle = TAU * (f32(i) + 0.5) / 8.0;
      let reach = radius * select(0.55, 1.15, (i & 1) == 1);
      let dir = vec2<f32>(cos(angle), sin(angle));
      let tapUV = uv + dir / aspectVec * reach;
      let inside = step(0.0, min(min(tapUV.x, tapUV.y), min(1.0 - tapUV.x, 1.0 - tapUV.y)));
      let at = safeCoord(tapUV, resolution);
      let was = textureLoad(dataTextureC, max(at, vec2<i32>(0, 1)), 0).rgb;
      let lit = textureLoad(readTexture, max(at, vec2<i32>(0, 1)), 0).rgb * exposureScale;
      lightNear = max(lightNear, luma(max(lit, vec3<f32>(0.0))) - 0.62);
      // The pointer's halo is a lamp held to the lens, not a highlight, so it stays out of the chain
      let lampDist = length(((vec2<f32>(at) + 0.5) / resolution - mouse) * aspectVec);
      let lamp = haloTint(lampDist, time) * hoverLight * exp(-lampDist * (9.0 + u.zoom_params.x * 15.0));
      let base = saturate3(max(lit, vec3<f32>(0.0)) + lamp, saturation);
      var glow = clamp(was - base, vec3<f32>(0.0), vec3<f32>(6.0)) * inside;
      // Only as much as the texel is really brighter: a shift of hue alone is not light
      glow *= min(1.0, max(luma(was) - luma(base), 0.0) / max(luma(glow), 1e-5));
      // Saturation is applied again below; take it out here or the tail would turn neon
      let even = luma(glow);
      let plain = vec3<f32>(even) + (glow - vec3<f32>(even)) / max(saturation, 1.0);
      carried += plain;
      toward += dir * luma(plain);
    }
    carried *= CARRY / 8.0;
    // When the picture gets darker, last frame's picture looks like glow to the line above. Real
    // glow this strong has its light within reach of the taps; without one only a faint tail passes.
    let most = intensity * 0.07 + (max(lightNear, 0.0) + clickFront) * intensity * 2.0;
    carried *= min(1.0, most / max(luma(carried), 1e-5));
  }

  // ── Idea 2 (2027-01-01): ciliary needles ──
  // The fibres of the eye's lens comb a glare into fine needles that point at the light. The
  // taps above know where that is. In an even glow they pull every way at once: no needles.
  let pull = length(toward);
  // It goes on the picture and is never stored: the eye and the glass come after the light.
  let comb = clamp(pull / max(luma(carried) * 8.0 / CARRY, 1e-4) * 2.2, 0.0, 1.0) *
             smoothstep(0.0, 0.002, pull) * (1.0 - 0.85 * smoothstep(0.06, 0.32, luma(carried)));
  let ray = atan2(toward.y, toward.x + 1e-6);
  let combed = mix(1.0, needles(ray, time), comb * 0.6);

  // ── Idea 3 (2027-01-01): dust on the glass ──
  // Dust on the front element scatters glare and nothing else, so it only shows inside the glow.
  let dust = lensDust(uv * aspectVec);

  let swirl = vec2<f32>(-mouseDir.y, mouseDir.x) / aspectVec;
  let historyUV = uv - swirl * hoverHalo * heldGain * (0.002 + mids * 0.003) - mouseDir / aspectVec * clickFront * 0.003;
  let history = historyAt(historyUV, resolution);
  let trust = select(0.0, 1.0, own);
  // ── Idea 2: energy-conserving bloom (§12.2F) ───────────────────
  // Part of the spread is taken from the exposed source, then the spread is added back.
  let sourceHdr = max(source.rgb * exposureScale, vec3<f32>(0.0));
  let spread = bloom * intensity * LINK * (0.65 + hoverHalo * heldGain * 0.85);
  let taken = min(max(spread, vec3<f32>(0.0)) * 0.35, sourceHdr);
  var hdr = sourceHdr - taken + spread + carried;
  hdr += spectralTint * (hoverHalo * heldGain + clickFront) * intensity * (0.18 + treble * 0.22);
  hdr = mix(hdr, history.rgb, clamp(0.035 + mids * 0.025 + clickFront * 0.035, 0.0, 0.14) * trust);

  hdr = saturate3(max(hdr, vec3<f32>(0.0)), saturation);
  let overexposure = max(max(hdr.r, max(hdr.g, hdr.b)) - 1.0, 0.0);
  let onGlass = dust * 1.5 * (1.0 - smoothstep(0.6, 2.0, luma(sourceHdr)));
  let display = aces(max(hdr + carried * (combed - 1.0 + onGlass), vec3<f32>(0.0)));
  let bloomCoverage = clamp(max(overexposure * 0.22, max(hoverHalo * heldGain, clickFront) * 0.42), 0.0, 1.0);
  let alpha = clamp(source.a + (1.0 - source.a) * bloomCoverage, 0.0, 1.0);

  textureStore(dataTextureA, coord, select(vec4<f32>(hdr, overexposure), BLOOM_MARK, all(gid.xy == vec2<u32>(0u))));
  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
