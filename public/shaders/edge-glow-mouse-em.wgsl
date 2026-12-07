// ═══════════════════════════════════════════════════════════════════
//  Edge Glow Mouse EM
//  Category: advanced-hybrid
//  Features: edge-detection, electromagnetic-field, mouse-driven, chromatic, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-11, 2026-11-02, 2026-12-06, 2026-12-07
//  Ideas: Laplacian corona; field-line advection streak; soft inverse-square core (§12.2F); leading-edge glow; iron-filing field lines (LIC, §12.9 H); Gauss-flux edge weighting; equipotential rings; induced edge charge
//  REPAIR: pointer velocity now real (track in A texels, was a racy zeroed extraBuffer); filings fixed to the pixel grid (was re-rolled every frame); continuous field colour (atan2 seam); magnetic term soft-cored and bounded; texel centres
//  A packing: ACES display RGBA; texels (0,0)/(1,0) carry the pointer track [mouse.xy, fract(time), 0.7371] / [smoothed velocity.xy, 0, 0.7371] (C is read as glow history everywhere else)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hueShift(color: vec3<f32>, hue: f32) -> vec3<f32> {
  let k = vec3<f32>(0.57735, 0.57735, 0.57735);
  let cosAngle = cos(hue);
  return color * cosAngle + cross(k, color) * sin(hue) + k * dot(k, color) * (1.0 - cosAngle);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn electricField(pos: vec2<f32>, chargePos: vec2<f32>, charge: f32, core: f32) -> vec2<f32> {
  let r = pos - chargePos;
  let dist = max(length(r), 1e-4);
  // ── Idea 1: soft inverse-square (§12.2F) ──
  // Glow Radius sets the core so the coulomb field stays finite on the cursor.
  return (r / dist) * charge / (dist * dist + core * core);
}

fn magneticField(pos: vec2<f32>, chargePos: vec2<f32>, velocity: vec2<f32>, charge: f32, core: f32) -> f32 {
  let r = pos - chargePos;
  // Repair: the same soft core as the electric field. With a real velocity the bare 1/d^3 reached
  // over a hundred radians of hue next to the cursor.
  let d2 = dot(r, r) + core * core;
  return charge * (velocity.x * r.y - velocity.y * r.x) / (d2 * sqrt(d2));
}

// ── Idea 5: iron-filing field lines (flow-aligned smoothing, §12.9 H) ──
// The field-line speckle is a hash fixed to the pixel grid (repair: HEAD re-rolled it every frame).
// It is averaged (+-6 steps of 1.6 px) along the field line through the pixel. One point charge, so the line is the
// radial ray: a step is a fixed number of pixels along eDirPx, no field evaluation per step.
fn filings(px: vec2<f32>, stepPx: vec2<f32>) -> f32 {
  var acc = hash12(floor(px));
  var wsum = 1.0;
  var pF = px;
  var pB = px;
  for (var i: i32 = 1; i <= 6; i = i + 1) {
    pF = pF + stepPx;
    pB = pB - stepPx;
    let w = 1.0 - f32(i) * 0.12;
    acc = acc + w * (hash12(floor(pF)) + hash12(floor(pB)));
    wsum = wsum + 2.0 * w;
  }
  return acc / wsum;
}

fn clampPixel(pixel: vec2<i32>, dims: vec2<i32>) -> vec2<i32> {
  return clamp(pixel, vec2<i32>(0), dims - vec2<i32>(1));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

  let pixel = vec2<i32>(gid.xy);
  let dims = vec2<i32>(res);
  let uv = (vec2<f32>(gid.xy) + 0.5) / res;
  let pixelSize = 1.0 / res;
  let time = u.config.x;

  let edgeThreshold = u.zoom_params.x * 0.1 + 0.02;
  let glowRadius = u.zoom_params.y * 0.3 + 0.05;
  let glowIntensity = u.zoom_params.z * 3.0;
  let colorCycle = u.zoom_params.w * 3.14159;
  let chargeStrength = u.zoom_params.x * 2.0;
  let fieldVis = u.zoom_params.y;
  let distortionStrength = u.zoom_params.z * 0.15;

  let mousePos = u.zoom_config.yz;
  let mouseDist = distance(uv, mousePos);

  let c = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let cR = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(pixelSize.x, 0.0), 0.0);
  let cL = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(pixelSize.x, 0.0), 0.0);
  let cU = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, pixelSize.y), 0.0);
  let cD = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(0.0, pixelSize.y), 0.0);
  let colorEdge = length(cR.rgb - cL.rgb) + length(cU.rgb - cD.rgb);

  // Idea 1 — Laplacian corona: second-derivative zero-cross halo around strong edges
  let laplacian = length(cR.rgb + cL.rgb + cU.rgb + cD.rgb - 4.0 * c.rgb);
  let corona = smoothstep(edgeThreshold * 0.5, edgeThreshold * 2.5, laplacian)
    * (1.0 - smoothstep(edgeThreshold * 2.0, edgeThreshold * 5.0, colorEdge));

  // Repair: HEAD kept the previous pointer in extraBuffer[133..134] (thread (0,0) wrote it, every thread read it).
  // The host zeroes that range before each dispatch, so mouseVel was mousePos*60 -- a position, not a motion --
  // on whichever 16x16 tiles ran before the write landed, and 0 elsewhere. The previous pointer now rides texels
  // (0,0)/(1,0) of A (read back as C): [mouse.xy, fract(time), 0.7371] / [smoothed velocity.xy, 0, 0.7371].
  // Same scheme as block-distort-em. Units: uv per second, clamped to 6, dead-banded so a parked pointer is exactly 0.
  let trackA = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let trackB = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let trackOk = abs(trackA.w - 0.7371) < 0.001 && abs(trackB.w - 0.7371) < 0.001;
  let trackDt = fract(time - trackA.z);
  let trackLive = trackOk && trackDt > 0.0005 && trackDt < 0.25;
  let trackMove = mousePos - trackA.xy;
  let instVel = trackMove / max(trackDt, 0.0005) * smoothstep(4.0e-4, 9.0e-4, length(trackMove));
  var sVel = select(vec2<f32>(0.0), mix(trackB.xy, instVel, 0.25), trackLive);
  sVel = sVel * min(1.0, 6.0 / max(length(sVel), 1e-4));
  let mouseVel = sVel * smoothstep(0.02, 0.08, length(sVel));

  let fieldCore = 0.035 + glowRadius * 0.28;
  let eField = electricField(uv, mousePos, chargeStrength, fieldCore);
  let bField = magneticField(uv, mousePos, mouseVel, chargeStrength, fieldCore);
  let fieldMag = length(eField);
  let fieldDir = select(vec2<f32>(0.0), normalize(eField), fieldMag > 0.0001);

  // E direction in pixel axes (the radial ray through this pixel) -- used by the filings and by the flux weight.
  let radPx = (uv - mousePos) * res;
  let radLen = length(radPx);
  let eDirPx = select(vec2<f32>(1.0, 0.0), radPx / max(radLen, 1e-4), radLen > 1e-3);
  // Idea 5 (iron filings): contrast is stretched because an average of 13 hashes is much narrower than one.
  let lic = filings(vec2<f32>(gid.xy) + 0.5, eDirPx * 1.6);
  let streamNoise = 0.5 + (lic - 0.5) * 3.1;
  let streamline = smoothstep(0.4, 0.6, streamNoise) * fieldVis * smoothstep(0.0, 0.5, fieldMag);

  let displacedUV = clamp(uv + fieldDir * distortionStrength * smoothstep(0.0, 2.0, fieldMag), vec2<f32>(0.0), vec2<f32>(1.0));
  let baseColor = textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0).rgb;

  let glowFalloff = 1.0 - smoothstep(0.0, glowRadius, mouseDist);
  let edgeGlowColor = vec3<f32>(
    0.5 + 0.5 * sin(time * 2.0 + colorCycle),
    0.5 + 0.5 * sin(time * 2.0 + 2.09 + colorCycle),
    0.5 + 0.5 * sin(time * 2.0 + 4.18 + colorCycle)
  ) * colorEdge * glowIntensity * glowFalloff;
  let fromCharge = uv - mousePos;
  let fromLen = length(fromCharge);
  let velLen = length(mouseVel);
  let velDir = mouseVel / max(velLen, 1e-4);
  // ── Idea 2: leading-edge glow ──
  // The moving charge piles edge light on the side it is heading into.
  let lead = max(dot(fromCharge / max(fromLen, 1e-4), velDir), 0.0)
    * smoothstep(0.2, 1.4, velLen)
    * smoothstep(0.0, 0.03, fromLen);
  // ── Idea 6: Gauss-flux edge weighting ──
  // Flux through a surface element is E.n: field lines meet a conductor at right angles. The edge normal is the luma
  // gradient of the four taps above; edges that face the charge glow, edges that run along a field line do not.
  // Mean over random edge orientations is 1.05, so the overall level stays close to where it was.
  let gradPx = vec2<f32>(dot(cR.rgb - cL.rgb, vec3<f32>(0.299, 0.587, 0.114)), dot(cU.rgb - cD.rgb, vec3<f32>(0.299, 0.587, 0.114)));
  let gradLen = length(gradPx);
  let flux = select(0.6366, abs(dot(gradPx / max(gradLen, 1e-4), eDirPx)), gradLen > 2.0e-3);
  let fluxW = mix(0.35, 1.45, flux);
  let leadGlow = edgeGlowColor * (1.0 + lead * 0.7) * fluxW;

  // Idea 2 — field-line advection streak: smear edge glow along ∇E from exact C
  let advectOffset = vec2<i32>(round(fieldDir * fieldMag * 3.0 / pixelSize));
  // The two pointer-track texels are not glow: read the texel below them instead.
  let histPx = clampPixel(pixel - advectOffset, dims);
  let histIsTrack = histPx.y == 0 && histPx.x <= 1;
  let prevGlow = textureLoad(dataTextureC, select(histPx, histPx + vec2<i32>(0, 1), histIsTrack), 0);
  let streakGlow = prevGlow.rgb * smoothstep(0.0, 0.8, fieldMag) * colorEdge * 0.35 * fluxW;

  // Repair: bounded (tanh) so a fast flick next to the cursor cannot spin the hue through dozens of turns.
  let hueRot = 3.14159 * tanh(bField * colorCycle * 0.5 / 3.14159);
  var color = hueShift(baseColor, hueRot);
  color = color + leadGlow + streakGlow;
  color = color + vec3<f32>(0.7, 0.85, 1.0) * corona * glowIntensity * 0.4 * fluxW;

  // Repair: HEAD used atan2(..)*0.159 + 0.5, which jumps 0 -> 1 on the ray pointing -x from the cursor (hard cyan | gold seam).
  let fieldColor = mix(vec3<f32>(0.0, 0.6, 1.0), vec3<f32>(1.0, 0.8, 0.0), 0.5 + 0.5 * fieldDir.y);
  var outColor = mix(color, fieldColor, streamline * 0.4);

  let aspect = res.x / res.y;
  let mouseDistAspect = length((uv - mousePos) * vec2<f32>(aspect, 1.0));
  let coreGlow = exp(-mouseDistAspect * mouseDistAspect * 400.0) * chargeStrength;
  outColor = outColor + vec3<f32>(0.6, 0.9, 1.0) * coreGlow * fieldVis;

  // ── Idea: equipotential rings. A point charge's levels are circles.
  // Glow Radius sets the pitch; the field-vis amount draws them.
  let ringPitch = 0.035 + glowRadius * 0.12;
  let ringF = fract(mouseDist / max(ringPitch, 1e-3));
  let ring = (1.0 - smoothstep(0.0, 0.12, abs(ringF - 0.5))) * fieldVis * exp(-mouseDist * 1.6);
  outColor = outColor + vec3<f32>(0.45, 0.75, 1.0) * ring * 0.22;

  // ── Idea: induced edge charge. Edges facing the charge take a warm fringe.
  let induced = smoothstep(0.15, 0.7, flux) * smoothstep(edgeThreshold, edgeThreshold * 4.0, colorEdge) * glowIntensity * 0.12;
  outColor = outColor + vec3<f32>(1.0, 0.72, 0.38) * induced * (1.0 - streamline);

  let alpha = clamp(length(edgeGlowColor) * 0.5 + streamline * 0.3 + corona * 0.25 + prevGlow.a * 0.15, 0.0, 1.0);
  let displayRgb = acesToneMap(outColor);

  textureStore(writeTexture, pixel, vec4<f32>(displayRgb, alpha));
  var aOut = vec4<f32>(displayRgb, alpha);
  if (pixel.y == 0 && pixel.x == 0) { aOut = vec4<f32>(mousePos, fract(time), 0.7371); }
  if (pixel.y == 0 && pixel.x == 1) { aOut = vec4<f32>(sVel, 0.0, 0.7371); }
  textureStore(dataTextureA, pixel, aOut);

  let depth = textureLoad(readDepthTexture, pixel, 0).r;
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
