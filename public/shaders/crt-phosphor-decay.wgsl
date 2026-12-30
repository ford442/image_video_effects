// ═══════════════════════════════════════════════════════════════════
//  CRT Phosphor Decay
//  Category: retro-glitch
//  Features: audio-reactive, mouse-driven, depth-aware, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-21, 2026-11-19, 2026-12-28
//  Ideas: two-rate phosphor knee; triad-aligned grain bleed; interlaced field parity; beam-current scanline bloom (§12.2B); dynamic convergence error (§12.2B)
//  Ideas (2026-12-28): aperture-grille damper wires; video-amplifier streaking to the right of bright objects; high-voltage
//    sag that widens bright lines. All three scale with Scanline Intensity, so 0 is still a clean picture
//  Rescued (2026-12-28): only the live beam is tone-mapped, so trails end (stored display colour used to be tone-mapped again
//    every frame and froze as a ghost); raw pointer instead of an inert spring; row voice reads real FFT bins; static has a
//    fixed grain size; depth is sampled at uv
//  A packing: ACES display RGBA (C is read as colour history)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  let p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  let p3d = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3d.x + p3d.y) * p3d.z);
}

fn halation(uv: vec2<f32>, spread: f32, centre: vec3<f32>) -> vec3<f32> {
  let e = vec2<f32>(spread / u.config.z, 0.0);
  var c = textureSampleLevel(readTexture, u_sampler, clamp(uv - e * 2.0, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb * 0.08;
  c += textureSampleLevel(readTexture, u_sampler, clamp(uv - e, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb * 0.17;
  c += centre * 0.50;
  c += textureSampleLevel(readTexture, u_sampler, clamp(uv + e, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb * 0.17;
  c += textureSampleLevel(readTexture, u_sampler, clamp(uv + e * 2.0, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb * 0.08;
  return c;
}

// Aperture-grille triad weights for a pixel column. HEAD sampled this with
// fract(uv.x * resX), which is identically 0.5 for every texel and collapsed
// the mask to a flat tint; a triad is three pixels wide, so phase off coord.x.
fn triadMask(px: f32) -> vec3<f32> {
  let phase = fract(px / 3.0);
  return vec3<f32>(
    smoothstep(0.0, 0.33, phase) * (1.0 - smoothstep(0.33, 0.66, phase)),
    smoothstep(0.33, 0.66, phase) * (1.0 - smoothstep(0.66, 1.0, phase)),
    smoothstep(0.66, 1.0, phase)
  ) * 0.4 + 0.6;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let time = u.config.x;
  let aspect = resolution.x / max(resolution.y, 1.0);
  let held = u.zoom_config.w > 0.5;
  let mouse = u.zoom_config.yz;

  let audioSens = u.zoom_params.w;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0) * audioSens;
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0) * audioSens;
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0) * audioSens;
  let rowVoice = clamp(extraBuffer[5u + (gid.y % 8u) * 8u], 0.0, 1.0) * audioSens;

  let decayBase = 0.82 + u.zoom_params.x * 0.17;
  let scanlineStr = u.zoom_params.y * (1.0 + mids * 0.5);
  let haloSpread = u.zoom_params.z * 4.0 + 0.5;

  let crt = clamp(u.zoom_params.y, 0.0, 1.0);

  // ── Idea (2026-12-28): high-voltage sag ─────────────────────────
  // The light drawn over the last few lines loads the supply. As the voltage drops the beam gets easier to deflect, so the
  // line swings wider and straight edges bow outward level with bright areas. Zero at the screen centre.
  var load = 0.0;
  for (var i = 0; i < 8; i = i + 1) {
    let at = vec2<f32>((f32(i) + 0.5) / 8.0, max(uv.y - f32((i * 5) % 8) * 0.006, 0.0));
    load += dot(textureSampleLevel(readTexture, u_sampler, at, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
  }
  let swing = 1.0 + (load * 0.125 - 0.35) * 0.05 * crt;
  let beamUV = vec2<f32>(0.5 + (uv.x - 0.5) / swing, uv.y);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  // ── Idea 5: dynamic convergence error ───────────────────────────
  // The three guns are never perfectly converged and the misregistration
  // grows toward the corners: red lands a little outward, blue a little
  // inward. Radial, linear in r² (0 at centre, ~2 px at a corner); gated
  // by the raw scanline slider (CRT-ness), so 0 = a converged picture.
  let cNorm = (uv - 0.5) * vec2<f32>(aspect, 1.0);
  let r2n = dot(cNorm, cNorm) / (0.25 * (aspect * aspect + 1.0));
  let convShift = (uv - 0.5) * (0.004 * r2n * clamp(u.zoom_params.y, 0.0, 1.0));
  let fresh0 = textureSampleLevel(readTexture, u_sampler, clamp(beamUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
  let convR = textureSampleLevel(readTexture, u_sampler, clamp(beamUV - convShift, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let convB = textureSampleLevel(readTexture, u_sampler, clamp(beamUV + convShift, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  let fresh = vec4<f32>(convR, fresh0.g, convB, fresh0.a);
  let halo = halation(beamUV, haloSpread, fresh0.rgb);
  let luma = dot(fresh.rgb, vec3<f32>(0.299, 0.587, 0.114));

  // ── Idea (2026-12-28): video-amplifier streaking ────────────────
  // After a steep fall from bright to dark the amplifier dips below the new level, then drifts back from above. The beam
  // runs left to right, so both land on the right of the bright object. Taps look back along the line; the offset inside
  // each step is a fixed per-pixel dither, which hides the steps.
  let dither = fract(52.9829189 * fract(dot(vec2<f32>(gid.xy), vec2<f32>(0.06711056, 0.00583715))));
  var streak = vec3<f32>(0.0);
  for (var i = 0; i < 7; i = i + 1) {
    let back = (f32(i) + dither) * 0.017;
    let was = textureSampleLevel(readTexture, u_sampler, vec2<f32>(max(beamUV.x - back, 0.0), uv.y), 0.0).rgb;
    streak += max(was - fresh0.rgb - vec3<f32>(0.22), vec3<f32>(0.0)) * exp(-f32(i) * 0.33);
  }
  let justWas = textureSampleLevel(readTexture, u_sampler, vec2<f32>(max(beamUV.x - 0.005, 0.0), uv.y), 0.0).rgb;
  let dip = max(justWas - fresh0.rgb - vec3<f32>(0.22), vec3<f32>(0.0));
  let video = max(fresh.rgb + (streak * 0.17 - dip * 0.55) * crt, vec3<f32>(0.0));

  let boosted = mix(video, halo, smoothstep(0.3, 0.9, luma) * 0.35 * (0.5 + depth * 0.5)) * (1.0 + bass * 0.3);

  // ── Idea 3: interlaced field parity ─────────────────────────────
  // Odd and even lines refresh on alternate fields, so at any instant half
  // the raster is one field stale and is carried purely by the phosphor
  // tail. Gated by the scanline slider, so a user at 0 sees a progressive
  // frame exactly as before.
  let fieldParity = f32(u32(floor(time * 50.0)) & 1u);
  let rowParity = f32(u32(coord.y) & 1u);
  let onField = 1.0 - abs(rowParity - fieldParity);
  let refresh = 1.0 - (1.0 - onField) * 0.65 * clamp(scanlineStr, 0.0, 1.0);

  // ── Idea 1: two-rate phosphor knee ──────────────────────────────
  // P22 is not a single exponential. A hot grain sheds fast, then crosses a
  // knee into a long low-level afterglow. Excitation is read from the
  // history's own luma, so no new channel is claimed in A.
  let prev = textureLoad(dataTextureC, coord, 0).rgb;
  let excite = dot(prev, vec3<f32>(0.299, 0.587, 0.114));
  let hot = smoothstep(0.22, 0.52, excite);
  let fastRate = decayBase * 0.70;
  let tailRate = min(decayBase * 1.07, 0.994);
  let rate = mix(tailRate, fastRate, hot);
  let decayed = vec3<f32>(prev.r * rate, prev.g * rate * 0.97, prev.b * rate * 0.94);

  // ── Idea 2: triad-aligned grain bleed ───────────────────────────
  // Grains bleed sideways into the neighbouring stripe of the mask rather
  // than into the pixel grid, so each neighbour is weighted by its own
  // triad phase. Only the decayed history bleeds — never the live source —
  // and max() keeps it a one-way spill from bright grains into dark ones.
  let maxX = i32(resolution.x) - 1;
  let prevL = textureLoad(dataTextureC, vec2<i32>(clamp(coord.x - 1, 0, maxX), coord.y), 0).rgb;
  let prevR = textureLoad(dataTextureC, vec2<i32>(clamp(coord.x + 1, 0, maxX), coord.y), 0).rgb;
  let bled = (prevL * triadMask(f32(coord.x - 1)) + prevR * triadMask(f32(coord.x + 1))) * rate * 0.5;
  let persist = max(decayed, bled * (0.35 + 0.45 * clamp(scanlineStr, 0.0, 1.0)));

  // (2026-12-28) `outCol` is the live beam only. It meets the phosphor tail after the tone map, below.
  var outCol = boosted * refresh;

  let scanFreq = resolution.y * 0.5 * (1.0 + treble * 0.08 + rowVoice * 0.025);
  // ── Idea 4: beam-current scanline bloom ─────────────────────────
  // The beam spot grows with beam current, so a bright line swells into the
  // gap between lines and defocuses the triad: the raster is most visible on
  // dark/mid content and nearly gone in the whites. `beam` is the luma of the
  // line being drawn (source + halation, already computed above); the sine
  // profile slides toward its square root (a flatter-topped, wider line) and
  // the mask depth is eased.
  let beam = smoothstep(0.35, 0.95, dot(boosted, vec3<f32>(0.299, 0.587, 0.114)));
  let scanline = sin(uv.y * scanFreq) * 0.5 + 0.5;
  let scanProfile = mix(scanline, sqrt(max(scanline, 0.0)), beam);
  outCol *= mix(1.0, scanProfile, scanlineStr * 0.7);

  outCol *= mix(vec3<f32>(1.0), triadMask(f32(coord.x)), scanlineStr * 0.5 * (1.0 - 0.4 * beam));

  // ── Idea (2026-12-28): damper wires ─────────────────────────────
  // Two thin wires hold the grille's strips still, a third in from the top and from the bottom. They shade the phosphor.
  let wireHalf = max(0.0009, 0.5 / resolution.y);
  let wireDist = min(abs(uv.y - 0.3333), abs(uv.y - 0.6667));
  let wire = 1.0 - smoothstep(wireHalf, wireHalf + 1.0 / resolution.y, wireDist);
  let wireShade = 1.0 - wire * 0.55 * smoothstep(0.0, 0.4, crt);
  outCol *= wireShade;

  let mDist = length((uv - mouse) * vec2<f32>(aspect, 1.0));
  let mouseFalloff = 1.0 - smoothstep(0.0, 0.12, mDist);
  outCol += hash12(vec2<f32>(gid.xy) + (floor(time * 60.0) % 512.0) * vec2<f32>(5.37, 3.11)) * mouseFalloff * (0.25 + treble * 0.25) * select(0.5, 1.0, held);

  var clickBloom = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 2.2) {
      let radius = length((uv - ripple.xy) * vec2<f32>(aspect, 1.0));
      clickBloom = max(clickBloom, (1.0 - smoothstep(0.0, 0.10, radius)) * exp(-age * 2.8) + exp(-abs(radius - age * 0.12) * 65.0) * exp(-age * 1.2) * 0.7);
    }
  }
  outCol += vec3<f32>(1.0, 0.55 + rowVoice * 0.25, 0.3 + treble * 0.3) * clickBloom * 0.65;

  // `persist` is already display colour (C is last frame's output), so it joins here and is never tone-mapped twice.
  outCol = max(acesToneMap(outCol * (0.95 + bass * 0.05)), persist);

  let alpha = clamp(fresh.a * 0.85 + clickBloom * 0.25 + mouseFalloff * 0.1 + bass * 0.05, 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(outCol, alpha));
  textureStore(dataTextureA, coord, vec4<f32>(outCol, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
