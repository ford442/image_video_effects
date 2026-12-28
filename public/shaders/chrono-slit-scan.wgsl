// ═══════════════════════════════════════════════════════════════════
//  Chrono Slit Scan
//  Category: image
//  Features: temporal-persistence, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-01, 2026-12-28
//  Ideas: jaw lip; transport weave
//  Ideas (2026-12-28): artwork drift behind the slit; trichrome slit; photo-finish clock on the film edge
//  A packing: linear history RGBA (ACES on writeTexture only)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const PHI: f32 = 1.61803398875;

// ── Canonical hash & fBM ──────────────────────────────────────────
fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
    u.y
  );
}

fn fbm(p: vec2<f32>, oct: i32) -> f32 {
  var s = 0.0;
  var a = 0.5;
  var f = 1.0;
  for (var i = 0; i < oct; i++) {
    s += a * valueNoise(p * f);
    f *= 2.0;
    a *= 0.5;
  }
  return s;
}

// ── Color / SDF helpers ───────────────────────────────────────────
fn luma(rgb: vec3<f32>) -> f32 {
  return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

// ── Slit field helpers ────────────────────────────────────────────
fn slitRate(i: i32, s: f32) -> f32 {
  return s * (1.0 + f32(i) * 0.3);          // screen widths per second
}

// Rescue: mids used to multiply absolute time through s, so the slits jumped with the music.
// The rate is constant and `push` is a bounded audio offset.
fn slitPosition(i: i32, t: f32, s: f32, push: f32) -> f32 {
  let offset = fract(f32(i + 1) * PHI);
  return fract(t * slitRate(i, s) + offset + push);
}

// Idea 3: sideways position of the backing art at time t, in uv. Two slow moves of the art table;
// the uv.y terms tilt it, so uprights lean and bow as well as stretch.
fn artworkDrift(t: f32, y: f32) -> f32 {
  return 0.034 * sin(t * 0.83 + y * 2.2) + 0.018 * sin(t * 1.9 - y * 4.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv = vec2<f32>(pixel) / res;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let held = f32(u.zoom_config.w > 0.5);

  // Audio features
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Tunable parameters mapped to zoom_params
  //   p1 = slitCount (2–3 slits), p2 = slitWidth
  //   p3 = slitSpeed, p4 = feather
  let slitCount = mix(2.0, 3.0, u.zoom_params.x);
  let baseWidth = (u.zoom_params.y * 0.08 + 0.002) * (1.0 + bass * 0.5);
  let slitSpeed = u.zoom_params.z * 0.6 + 0.05;
  let feather = (u.zoom_params.w * 0.5 + 0.01) * (1.0 + treble * 0.6);

  // Audio pushes the slits forward by a bounded amount
  let audioPush = min(mids, 1.5) * 0.06;

  // Depth-aware scale (depth is canvas-sized and unfilterable: sample it at uv)
  let sampleUV = (vec2<f32>(pixel) + 0.5) / res;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, sampleUV, 0.0).r;
  let depthBoost = 1.0 + depth * 0.5;

  // ── Coarse multi-slit field ──────────────────────────────────────
  // Build the base distance field without fbm warp. Track the nearest
  // active slit index so the expensive warp can be applied to one slit
  // only and with reduced octaves when far away.
  var dist = 1.0;
  var nearestIdx: i32 = 0;
  for (var i: i32 = 0; i < 3; i = i + 1) {
    let isActive = step(f32(i) + 0.5, slitCount);
    let pos = slitPosition(i, time, slitSpeed, audioPush);
    let d = abs(uv.x - pos);
    let blended = smin(dist, d, 0.15);
    let closer = step(d, dist);
    nearestIdx = select(nearestIdx, i, (closer * isActive) > 0.5);
    dist = mix(dist, blended, isActive);
  }

  // Fractal width modulation
  let widthMod = 1.0 + fbm(vec2<f32>(time, uv.y * 2.0), 3) * 0.5;
  let slitW = baseWidth * widthMod * depthBoost;

  // ── LOD warp refinement ──────────────────────────────────────────
  // Full 3-octave warp is only needed inside the influence radius of a
  // slit. Outside that, a single-octave sample (multiplied by zero)
  // keeps the branchless path cheap.
  let refineRange = slitW * 2.5 + 0.04;
  // Rescue: this was a hard 0/1 switch, and the jump in distance cut vertical edges into the
  // picture. It fades out over the outer half of the range, still beyond the slit itself.
  let needsRefine = 1.0 - smoothstep(refineRange * 0.5, refineRange, dist);
  let warpOctaves = select(1, 3, needsRefine > 0.0);
  let warp = fbm(vec2<f32>(uv.y * 3.0 + f32(nearestIdx), time * 0.5), warpOctaves) * 0.05 * needsRefine;

  let nearPos = slitPosition(nearestIdx, time, slitSpeed, audioPush);
  let dragBand = exp(-abs(uv.y - mouse.y) * 24.0) * held;
  let warpedPos = fract(nearPos + warp + (mouse.x - nearPos) * dragBand * 0.35);
  let dWarp = abs(uv.x - warpedPos);
  // Rescue: the smooth union goes below zero, which drove the exponentials below past 1 and the
  // blend into extrapolation (alpha reached +/-35,000 through C). Inside the slit, distance is 0.
  dist = max(mix(dist, smin(dist, dWarp, 0.15), needsRefine), 0.0);

  // Fast moving slit heads and click-launched temporal scan fronts.
  let headY = 0.5 + 0.48 * sin(time * (2.8 + u.zoom_params.z * 4.0) + f32(nearestIdx) * 2.1);
  let slitHead = exp(-abs(uv.y - headY) * 70.0) * exp(-dist * 90.0);
  let crossRunner = exp(-abs(fract(uv.y * 3.0 - time * 0.65) - 0.5) * 35.0) * exp(-dist * 45.0);

  var clickWave = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 1.4) {
      clickWave = max(clickWave,
        exp(-abs(distance(uv, rp.xy) - age * 0.48) * 78.0) * (1.0 - age / 1.4));
    }
  }

  // Feathered slit mask enriched by the moving heads and bounded click fronts.
  // ── Idea 1: jaw lip ──────────────────────────────────────────────
  // The metal jaws sit where the distance field meets the slit width.
  // That edge exposes a thin line the smoothstep used to fade to zero.
  let jaw = exp(-abs(dist - slitW) / max(slitW * 0.35, 0.0015));
  let mask = max(max(1.0 - smoothstep(slitW * feather, slitW, dist), jaw * 0.85),
                 max(slitHead * 0.85, max(crossRunner * 0.5, clickWave * 0.75)));

  // Spatially-varying temporal decay
  let decayNoise = fbm(uv * 4.0 + time * 0.1, 3);
  let decay = mix(1.0, 0.92 + decayNoise * 0.04, 0.5);

  // Sample temporal history once (pixel-aligned load)
  let history = textureLoad(dataTextureC, pixel, 0);

  // ── Early exit for sparse slit coverage ──────────────────────────
  // When the slit mask is negligible this pixel only needs decayed
  // history, avoiding the current-frame texture sample entirely.
  if (mask < 0.005) {
    let faded = history.rgb * decay;
    let alpha = history.a * decay;
    textureStore(writeTexture, pixel, vec4<f32>(aces(max(faded, vec3<f32>(0.0))), alpha));
    textureStore(dataTextureA, pixel, vec4<f32>(faded, alpha));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
    return;
  }

  // ── Idea 2: transport weave ──────────────────────────────────────
  // The gate creeps vertically while the slit is open. Slit Speed sets
  // how far that creep goes; outside the mask this sample is never taken.
  let weave = sin(time * 1.7 + uv.x * 12.0) * slitSpeed * 0.008;

  // ── Idea 3: artwork drift ────────────────────────────────────────
  // In a slit-scan rig the artwork moves while the slit crosses it, so where the art runs with the
  // slit the print is stretched and where it runs against it the print is squeezed. Near things
  // travel further than far ones. The move is let out near the frame edge, so no pass runs off the art.
  let edgeHold = min(1.0, sampleUV.x * 8.0) * min(1.0, (1.0 - sampleUV.x) * 8.0);
  let drift = artworkDrift(time, uv.y) * (0.75 + 0.5 * depth) * edgeHold;

  // ── Idea 4: trichrome slit ───────────────────────────────────────
  // Red, green and blue filters sit side by side across the slit, so each colour is exposed a moment
  // apart. The gate creeps in between (same creep as the weave), which leaves red and blue fringes
  // on horizontal edges, swapping sides as the creep reverses.
  let creep = cos(time * 1.7 + uv.x * 12.0) * (0.0012 + slitSpeed * 0.012);
  let artUV = sampleUV + vec2<f32>(drift, weave);
  let green = textureSampleLevel(readTexture, u_sampler, clamp(artUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
  let red = textureSampleLevel(readTexture, u_sampler, clamp(artUV + vec2<f32>(0.0, creep), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let blue = textureSampleLevel(readTexture, u_sampler, clamp(artUV - vec2<f32>(0.0, creep), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  var current = vec4<f32>(red, green.g, blue, green.a);

  // ── Idea 5: photo-finish clock ───────────────────────────────────
  // The slit burns a time scale into the bottom edge of the film: a tick every tenth of a second, a
  // long one every second. tickTime is when this slit's centre crossed this column, so ticks are
  // laid crisp and stay put for the whole pass, and a faster slit spaces them wider.
  let slitVelocity = slitRate(nearestIdx, slitSpeed);
  let tickTime = (time + (sampleUV.x - nearPos) / slitVelocity) * 10.0;
  let tickIndex = round(tickTime);
  let tickDist = abs(tickTime - tickIndex) * slitVelocity * 0.1;
  let longTick = abs(tickIndex - 10.0 * round(tickIndex * 0.1)) < 0.5;
  let tickHeight = select(0.016, 0.034, longTick);
  let tickWidth = max(0.0011, 0.6 / res.x);
  let tick = (1.0 - smoothstep(tickWidth, tickWidth * 2.0, tickDist))
           * smoothstep(tickHeight + 0.002, tickHeight, 1.0 - sampleUV.y);
  current = vec4<f32>(mix(current.rgb, vec3<f32>(1.0, 0.74, 0.34), tick * 0.9), current.a);

  // Compose: freshly scanned regions pick up current color and intensity
  let alpha = mix(history.a * decay, saturate(luma(current.rgb) + 0.2), mask);
  var color = mix(history.rgb * decay, current.rgb, mask);
  let spectralHead = 0.5 + 0.5 * cos(TAU * (vec3<f32>(uv.y + time * 0.1)
                                         + vec3<f32>(0.0, 0.33, 0.67)));
  color += spectralHead * (slitHead * 0.22 + clickWave * 0.18) * (0.5 + treble);

  textureStore(writeTexture, pixel, vec4<f32>(aces(max(color, vec3<f32>(0.0))), alpha));
  textureStore(dataTextureA, pixel, vec4<f32>(color, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
