// ═══════════════════════════════════════════════════════════════════
//  cursor-aura-explosion
//  Category: advanced-hybrid
//  Features: mouse-driven, chromatic-aberration, prism, glow, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: limb dispersion; core spends the photo; secondary bow with Alexander's dark band; sundogs on the ring; (2026-12-07) parhelic circle through the cursor and both sundogs; upper tangent arc on the top of the ring
//  Audio: bass swells the whole halo (every feature sits on the radius), mids answer in the second bow and its dark band, treble glitters the ice features (sundog tails, parhelic circle, tangent arc). All bounded offsets; silence is the picture without them.
//  REPAIR: prism swirl built in aspect-corrected space (was radial instead of tangential off the axes on wide frames); texel-centre uv
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════
//  A glowing cursor aura that acts as a chromatic prism.
//  Inside the aura radius, R/G/B channels separate by pseudo-
//  wavelength. The aura edge glows with spectral colors, and
//  click ripples launch chromatic shockwaves.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Copied verbatim from _std/_std_hash.wgsl (pcg2d, u32ToUnit, hash21): the ice glitter cells.
fn pcg2d(v_in: vec2<u32>) -> vec2<u32> {
  var v = v_in * 1664525u + 1013904223u;
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  return v;
}

fn u32ToUnit(x: u32) -> f32 {
  return f32(x >> 8u) * (1.0 / 16777216.0);
}

fn hash21(p: vec2<f32>) -> f32 {
  return u32ToUnit(pcg2d(bitcast<vec2<u32>>(p)).x);
}

// REPAIR: the swirl is built in aspect-corrected space and mapped back to uv. HEAD took the
// perpendicular in uv, so on a wide frame it was radial off the axes. The deflection carries
// `aspect` so the pixel displacement at the four axis points equals the old one; a square frame
// is unchanged.
fn prismDisplace(uv: vec2<f32>, mousePos: vec2<f32>, wavelengthOffset: f32, strength: f32, aspect: f32) -> vec2<f32> {
  let toMouse = (uv - mousePos) * vec2<f32>(aspect, 1.0);
  let dist = length(toMouse);
  let deflection = wavelengthOffset * strength * aspect / max(dist, 0.02);
  let perpendicular = vec2<f32>(-toMouse.y, toMouse.x) / max(dist, 0.0001);
  return uv + perpendicular * deflection / vec2<f32>(aspect, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;  // REPAIR: texel centre
  let aspect = resolution.x / resolution.y;
  let time = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  let radius = u.zoom_params.x * 0.5;
  let intensity = u.zoom_params.y;
  let prismStrength = mix(0.02, 0.12, u.zoom_params.z);
  let dispersion = mix(0.5, 3.0, u.zoom_params.w);

  var mousePos = u.zoom_config.yz;
  let mouseDown = u.zoom_config.w;

  let uvCorrected = vec2<f32>(uv.x * aspect, uv.y);
  let mouseCorrected = vec2<f32>(mousePos.x * aspect, mousePos.y);
  let dist = distance(uvCorrected, mouseCorrected);

  // Audio (bass): the halo swells on the kick. A bounded offset on the breathing radius, gated so a
  // Radius of 0 stays an empty aura. The disc, the ring, both bows, the sundogs and the tangent arc
  // all sit on currentRadius, so the whole halo moves together. The ring hues below subtract `swell`
  // again, so a kick moves the rings without recolouring them (bass is a position offset only).
  let swell = 0.04 * bass * smoothstep(0.02, 0.08, radius);
  let currentRadius = radius + sin(time * 3.0) * 0.02 + swell;
  let mask = 1.0 - smoothstep(currentRadius, currentRadius + 0.05, dist);

  // ── Idea 1: limb dispersion. The rim throws colour; the core keeps a smaller split.
  let limb = smoothstep(currentRadius * 0.42, max(currentRadius, 0.001), dist);
  let dispAmt = prismStrength * mix(0.22, 1.0, limb);
  let rUV = prismDisplace(uv, mousePos, -1.0 * dispersion, dispAmt, aspect);
  let gUV = prismDisplace(uv, mousePos, 0.0, dispAmt, aspect);
  let bUV = prismDisplace(uv, mousePos, 1.0 * dispersion, dispAmt, aspect);

  // Ripple chromatic shockwaves
  let rippleCount = min(u32(u.config.y), 50u);
  var rOffset = vec2<f32>(0.0);
  var gOffset = vec2<f32>(0.0);
  var bOffset = vec2<f32>(0.0);

  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let elapsed = time - ripple.z;
    if (elapsed > 0.0 && elapsed < 2.5) {
      let rPos = ripple.xy;
      let rDist = length((uv - rPos) * vec2<f32>(aspect, 1.0));
      let wave = sin(rDist * 30.0 - elapsed * 10.0) * exp(-elapsed * 1.5) * smoothstep(0.5, 0.0, rDist);
      let rWave = sin(rDist * 30.0 - elapsed * 10.0 - 0.5) * exp(-elapsed * 1.5) * smoothstep(0.5, 0.0, rDist);
      let bWave = sin(rDist * 30.0 - elapsed * 10.0 + 0.5) * exp(-elapsed * 1.5) * smoothstep(0.5, 0.0, rDist);
      let dir = select(vec2<f32>(0.0), normalize((uv - rPos) * vec2<f32>(aspect, 1.0)), rDist > 0.001);
      rOffset = rOffset + dir * rWave * 0.03;
      gOffset = gOffset + dir * wave * 0.03;
      bOffset = bOffset + dir * bWave * 0.03;
    }
  }

  let effectIntensity = 1.0 + mouseDown * 1.5;

  // Base edge detection / high pass
  let offset = 1.0 / resolution.x;
  let left = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(-offset, 0.0), 0.0);
  let right = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(offset, 0.0), 0.0);
  let top = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, -offset), 0.0);
  let bottom = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, offset), 0.0);
  let edges = abs(left - right) + abs(top - bottom);

  let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  let r = textureSampleLevel(readTexture, u_sampler, clamp(rUV + rOffset * effectIntensity, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let g = textureSampleLevel(readTexture, u_sampler, clamp(gUV + gOffset * effectIntensity, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g;
  let b = textureSampleLevel(readTexture, u_sampler, clamp(bUV + bOffset * effectIntensity, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  let chroma = vec3<f32>(r, g, b);
  let lum = dot(chroma, vec3<f32>(0.299, 0.587, 0.114));
  let saturated = mix(vec3<f32>(lum), chroma, 1.5);
  let effectColor = edges.rgb * 2.0 + vec3<f32>(0.0, 0.5, 1.0) * intensity;
  let insideRgb = mix(effectColor, saturated, 0.6);
  var rgb = mix(baseColor.rgb, insideRgb, mask);

  let ring = smoothstep(currentRadius - 0.01, currentRadius, dist) * smoothstep(currentRadius + 0.01, currentRadius, dist);
  let ringHue = fract((dist - swell) * 5.0 + time * 0.5);
  let ringColor = vec3<f32>(
    0.5 + 0.5 * cos(6.28318 * (ringHue + 0.0)),
    0.5 + 0.5 * cos(6.28318 * (ringHue + 0.33)),
    0.5 + 0.5 * cos(6.28318 * (ringHue + 0.67))
  );
  rgb = rgb + ringColor * ring * intensity * 2.0;

  // ── Idea 3: secondary bow with Alexander's dark band. A prism ring is a rainbow, and a rainbow
  // comes in two: a fainter second ring at 1.24 R with the colour order reversed, and the sky
  // between the bows is darker than the sky outside them, so the aura takes light from the photo
  // instead of only adding it. Gated off as the Radius slider reaches 0.
  let bowR = max(currentRadius, 0.0);
  let bowGate = smoothstep(0.02, 0.06, bowR);
  let bow2R = bowR * 1.24;
  let alexander = smoothstep(bowR + 0.012, bowR + 0.03, dist) * (1.0 - smoothstep(bow2R - 0.03, bow2R - 0.006, dist));
  // Audio (mids): the second bow answers the body of the sound: it brightens and its dark band deepens.
  rgb = rgb * (1.0 - 0.30 * (1.0 + 0.8 * mids) * mix(0.4, 1.0, intensity) * alexander * bowGate);
  let ring2 = smoothstep(bow2R - 0.008, bow2R, dist) * smoothstep(bow2R + 0.008, bow2R, dist);
  let ringHue2 = fract(time * 0.5 + (bowR - swell) * 5.0 + 0.5 - (dist - bow2R) * 5.0);
  let ringColor2 = vec3<f32>(
    0.5 + 0.5 * cos(6.28318 * (ringHue2 + 0.0)),
    0.5 + 0.5 * cos(6.28318 * (ringHue2 + 0.33)),
    0.5 + 0.5 * cos(6.28318 * (ringHue2 + 0.67))
  );
  rgb = rgb + ringColor2 * ring2 * intensity * 0.7 * (1.0 + 1.0 * mids) * bowGate;

  // ── Idea 4: sundogs. At the two horizontal points of the ring sit the bright parhelia of an
  // ice halo: a white core on the ring and a tail running outward along the horizon that goes
  // red (the edge toward the source) to blue-white. They sit on the ring, so Radius moves them.
  let sdOut = abs(uvCorrected.x - mouseCorrected.x) - bowR;
  let sdAcross = uvCorrected.y - mouseCorrected.y;
  let sdSigma = 0.014 + 0.18 * max(sdOut, 0.0);
  let sdTail = smoothstep(-0.02, 0.0, sdOut) * exp(-max(sdOut, 0.0) / 0.11)
    * exp(-0.5 * sdAcross * sdAcross / (sdSigma * sdSigma));
  let sdColor = mix(vec3<f32>(1.0, 0.28, 0.14), vec3<f32>(0.55, 0.78, 1.0), smoothstep(0.0, 0.12, sdOut));
  let sdCore = exp(-(sdOut * sdOut + sdAcross * sdAcross) / (0.014 * 0.014));
  // Audio (treble): ice-crystal glitter. Fine hash cells (about 2 px at 384) twinkle on a slow
  // per-cell phase (0.4 Hz each, no per-frame re-roll) and multiply the three ice features below
  // (sundog tails, parhelic circle, tangent arc). At treble 0 the multiplier is exactly 1.
  let twinkle = pow(0.5 + 0.5 * sin(time * 2.4 + 6.28318 * hash21(floor(uvCorrected * 170.0))), 10.0);
  let glitter = 1.0 + 2.5 * treble * twinkle;
  let sundog = (sdColor * sdTail * 1.7 * glitter + vec3<f32>(1.0, 0.95, 0.88) * sdCore * 1.3) * intensity * bowGate;
  rgb = rgb + sundog;

  // ── Idea 5: parhelic circle. The faint white horizontal band a real sundog display draws through
  // the sun and both sundogs and on across the sky: the line the Idea 4 tails are strung on. Weaker
  // inside the ring, fading with distance from the cursor. Sits at the cursor's height, so the
  // pointer moves it.
  let parDx = abs(uvCorrected.x - mouseCorrected.x);
  let parInside = mix(0.35, 1.0, smoothstep(bowR * 0.9, bowR * 1.1, parDx));
  let parhelic = exp(-0.5 * sdAcross * sdAcross / (0.006 * 0.006)) * exp(-parDx / 0.55) * parInside * bowGate;
  rgb = rgb + vec3<f32>(1.0, 0.97, 0.92) * parhelic * 0.40 * intensity * glitter;

  // ── Idea 6: upper tangent arc. The bright wings that sit on top of a 22 degree halo: a parabola
  // y = R + 1.2 x^2 / R tangent to the ring at its top point (image rows grow downward, so "up" is
  // the smaller uv.y), sharp on its inner (red) edge, tailing outward to blue-white, wings gone by
  // |x| = R. It sits on currentRadius, so Radius and the bass swell move it.
  let arcX = uvCorrected.x - mouseCorrected.x;
  let arcUp = mouseCorrected.y - uvCorrected.y;
  let arcR = max(bowR, 0.05);
  let arcD = arcUp - (arcR + 1.2 * arcX * arcX / arcR);
  let arcWing = 1.0 - smoothstep(0.35 * arcR, arcR, abs(arcX));
  let arcProfile = smoothstep(-0.007, 0.002, arcD) * exp(-max(arcD, 0.0) / 0.020) * arcWing;
  let arcColor = mix(vec3<f32>(1.0, 0.30, 0.16), vec3<f32>(0.55, 0.78, 1.0), smoothstep(0.0, 0.06, arcD));
  rgb = rgb + arcColor * arcProfile * 0.9 * intensity * bowGate * glitter;

  // ── Idea 2: the core spends the photo, then the existing glow is added.
  let mouseDist = length((uv - mousePos) * vec2<f32>(aspect, 1.0));
  let core = exp(-mouseDist * mouseDist * 100.0);
  let photoLuma = dot(rgb, vec3<f32>(0.299, 0.587, 0.114));
  rgb = mix(rgb, vec3<f32>(photoLuma) * 0.42, clamp(core * 0.9, 0.0, 0.72));
  rgb = rgb + vec3<f32>(0.5, 0.3, 0.8) * core * prismStrength * 8.0;

  let totalDisp = length(rUV - gUV) + length(gUV - bUV);
  let alpha = clamp(baseColor.a * (1.0 - mask) + mask * (0.25 + totalDisp * 4.0) + ring * intensity
    + (ring2 * 0.5 + max(sundog.r, max(sundog.g, sundog.b)) * 0.4 + arcProfile * 0.3) * bowGate + parhelic * 0.25, 0.0, 1.0);
  let display = acesToneMap(max(rgb, vec3<f32>(0.0)));
  let coord = vec2<i32>(global_id.xy);
  let outColor = vec4<f32>(display, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(dataTextureA, coord, outColor);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
