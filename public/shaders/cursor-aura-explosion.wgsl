// ═══════════════════════════════════════════════════════════════════
//  cursor-aura-explosion
//  Category: advanced-hybrid
//  Features: mouse-driven, chromatic-aberration, prism, glow, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: limb dispersion; core spends the photo; secondary bow with Alexander's dark band; sundogs on the ring; retinal afterimage of the bow; droplet corona around the core
//  REPAIR: prism swirl built in aspect-corrected space (was radial instead of tangential off the axes on wide frames); texel-centre uv
//  A packing: STATE (r = held bow strength, g = held bow hue, b = clock = time mod 8 s, a = tag -158.5, band (-159,-158]);
//             writeTexture = ACES display RGBA with HEAD's coverage alpha. C (previous A) is read for the afterimage.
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

fn spectral(h: f32) -> vec3<f32> {
  return vec3<f32>(
    0.5 + 0.5 * cos(6.28318 * (h + 0.0)),
    0.5 + 0.5 * cos(6.28318 * (h + 0.33)),
    0.5 + 0.5 * cos(6.28318 * (h + 0.67))
  );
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

  let radius = u.zoom_params.x * 0.5;
  let intensity = u.zoom_params.y;
  let prismStrength = mix(0.02, 0.12, u.zoom_params.z);
  let dispersion = mix(0.5, 3.0, u.zoom_params.w);

  var mousePos = u.zoom_config.yz;
  let mouseDown = u.zoom_config.w;

  let uvCorrected = vec2<f32>(uv.x * aspect, uv.y);
  let mouseCorrected = vec2<f32>(mousePos.x * aspect, mousePos.y);
  let dist = distance(uvCorrected, mouseCorrected);

  let currentRadius = radius + sin(time * 3.0) * 0.02;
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
  let ringHue = fract(dist * 5.0 + time * 0.5);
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
  rgb = rgb * (1.0 - 0.30 * mix(0.4, 1.0, intensity) * alexander * bowGate);
  let ring2 = smoothstep(bow2R - 0.008, bow2R, dist) * smoothstep(bow2R + 0.008, bow2R, dist);
  let ringHue2 = fract(time * 0.5 + bowR * 5.0 + 0.5 - (dist - bow2R) * 5.0);
  let ringColor2 = vec3<f32>(
    0.5 + 0.5 * cos(6.28318 * (ringHue2 + 0.0)),
    0.5 + 0.5 * cos(6.28318 * (ringHue2 + 0.33)),
    0.5 + 0.5 * cos(6.28318 * (ringHue2 + 0.67))
  );
  rgb = rgb + ringColor2 * ring2 * intensity * 0.7 * bowGate;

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
  let sundog = (sdColor * sdTail * 1.7 + vec3<f32>(1.0, 0.95, 0.88) * sdCore * 1.3) * intensity * bowGate;
  rgb = rgb + sundog;

  // ── Idea 2: the core spends the photo, then the existing glow is added.
  let mouseDist = length((uv - mousePos) * vec2<f32>(aspect, 1.0));
  let core = exp(-mouseDist * mouseDist * 100.0);
  let photoLuma = dot(rgb, vec3<f32>(0.299, 0.587, 0.114));
  rgb = mix(rgb, vec3<f32>(photoLuma) * 0.42, clamp(core * 0.9, 0.0, 0.72));
  rgb = rgb + vec3<f32>(0.5, 0.3, 0.8) * core * prismStrength * 8.0;

  // ── Idea 6: droplet corona around the core. Cloud droplets diffract the bright core into tight
  // coloured rings (a Fraunhofer corona): ring radius scales with wavelength, so red sits outermost
  // and blue innermost, and the second order is wider and fainter.
  if (mouseDist < 0.17) {
    let coronaR = vec3<f32>(0.066, 0.056, 0.046);
    let cd1 = (vec3<f32>(mouseDist) - coronaR) / 0.011;
    let cd2 = (vec3<f32>(mouseDist) - coronaR * 1.85) / 0.016;
    let corona = exp(-cd1 * cd1) + 0.4 * exp(-cd2 * cd2);
    rgb = rgb + corona * 0.32 * mix(0.4, 1.0, intensity) * bowGate;
  }

  let totalDisp = length(rUV - gUV) + length(gUV - bUV);
  let alpha = clamp(baseColor.a * (1.0 - mask) + mask * (0.25 + totalDisp * 4.0) + ring * intensity
    + (ring2 * 0.5 + max(sundog.r, max(sundog.g, sundog.b)) * 0.4) * bowGate, 0.0, 1.0);
  var display = acesToneMap(max(rgb, vec3<f32>(0.0)));
  let coord = vec2<i32>(global_id.xy);

  // ── Idea 5: retinal afterimage of the bow. The ring is a bright, saturated spectral band, and
  // where it has just been (the breathing radius moves it every frame, a moving cursor more) the
  // eye keeps a dim ghost in the COMPLEMENTARY hue. A holds the raw ring strength and its hue as
  // state; it fades in real time (tau 0.22 s) and only the part that has left (held - now) is drawn,
  // after ACES, so a still frame and an empty C add nothing.
  let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1)), 0);
  let clock = fract(time / 8.0) * 8.0;
  let dtA = fract((clock - prevC.b) / 8.0) * 8.0;
  let validC = prevC.a <= -158.0 && prevC.a > -159.0 && dtA > 0.0 && dtA <= 0.5;
  let heldRing = select(0.0, prevC.r * exp(-dtA / 0.22), validC);
  let ghost = max(heldRing - ring, 0.0);
  let heldHue = select(ringHue, prevC.g, heldRing > ring);
  display = clamp(display + (vec3<f32>(1.0) - spectral(heldHue)) * ghost * 0.45 * mix(0.4, 1.0, intensity), vec3<f32>(0.0), vec3<f32>(1.0));

  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  textureStore(dataTextureA, coord, vec4<f32>(max(ring, heldRing), heldHue, clock, -158.5));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
