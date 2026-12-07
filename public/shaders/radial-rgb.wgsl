// ═══════════════════════════════════════════════════════════════════
//  Radial RGB
//  Category: distortion
//  Features: mouse-driven, chromatic-aberration, upgraded-rgba, audio-reactive
//  Complexity: Medium
//  Upgraded: 2026-09-08, 2026-11-09, 2026-11-22, 2026-11-29, 2026-12-07
//  Ideas: radial chromatic (R/B at different k1); mustache k3 r^6 Brown term; held-pointer decentred optical axis; tangential astigmatism smear; cat's-eye mechanical vignette; Cauchy lateral colour (§12.2F); radial coma tails; longitudinal (axial) colour fringing; back-element ghost (§12.2F lens-flare ghosts); shift-element glide (C read: the decentred axis eases to the pointer and home again in real time, 0.12 s); Petzval field curvature (corners defocus with field radius^2)
//  Rescue (2026-11-29): sample at pixel centres (gid/res softened the frame even at lens identity)
//  A packing: A = (lens axis xy, frame clock = time mod 64, tag -42.5) = shift-element glide state (Idea 5); C reads it back.
//             writeTexture = ACES display RGBA (alpha = lens transmission), unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ Math Snippets ═══
fn tentAlpha(x: f32) -> f32 {
  return smoothstep(0.0, 0.4, x) * (1.0 - smoothstep(0.4, 1.0, x));
}

fn gaussianMask(dist: f32, sigma: f32) -> f32 {
  return exp(-dist * dist / (2.0 * sigma * sigma));
}

fn schlickFresnel(cosTheta: f32, F0: f32) -> f32 {
  return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
}

fn wavelengthToRGB(lambda: f32) -> vec3<f32> {
  var r = 0.0; var g = 0.0; var b = 0.0;
  if (lambda < 440.0) { r = (440.0 - lambda) / 60.0; b = 1.0; }
  else if (lambda < 490.0) { g = (lambda - 440.0) / 50.0; b = 1.0; }
  else if (lambda < 510.0) { g = 1.0; b = (510.0 - lambda) / 20.0; }
  else if (lambda < 580.0) { r = (lambda - 510.0) / 70.0; g = 1.0; }
  else if (lambda < 645.0) { r = 1.0; g = (645.0 - lambda) / 65.0; }
  else { r = 1.0; }
  var intensity = 1.0;
  if (lambda < 420.0) { intensity = 0.3 + 0.7 * (lambda - 380.0) / 40.0; }
  else if (lambda > 700.0) { intensity = 0.3 + 0.7 * (780.0 - lambda) / 80.0; }
  return clamp(vec3(r, g, b) * intensity, vec3(0.0), vec3(1.0));
}

fn lensDistort(uv: vec2<f32>, center: vec2<f32>, k1: f32, k2: f32, k3: f32) -> vec2<f32> {
  let d = uv - center;
  let r2 = dot(d, d);
  let r4 = r2 * r2;
  let r6 = r4 * r2;
  let dist = 1.0 + k1 * r2 + k2 * r4 + k3 * r6;
  return center + d * dist;
}

// Cauchy n(lambda) = A + B / lambda^2 (lambda in um) evaluated at 650 / 550 / 450 nm and
// normalised to green: per-channel image magnification of an uncorrected glass element.
fn cauchyScale(B: f32) -> vec3<f32> {
  let lam = vec3<f32>(0.650, 0.550, 0.450);
  let n = vec3<f32>(1.0) + vec3<f32>(B) / (lam * lam);
  return n / n.y;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var v = 0.0;
  var a = 0.5;
  var f = 1.0;
  for (var i = 0; i < octaves; i = i + 1) {
    let n = sin(p * f * 3.14159) * cos(p.yx * f * 2.71828);
    v = v + a * (n.x * n.y * 0.5 + 0.5);
    a = a * 0.5;
    f = f * 2.0;
  }
  return v;
}

fn smoothVignette(uv: vec2<f32>, intensity: f32, roundness: f32) -> f32 {
  let dist = length(uv - 0.5);
  let inner = 0.3 * roundness;
  let outer = 0.85;
  // FIX 2026-11-09: a softEdge = smoothstep(0, inner, dist) factor here blacked out the
  // frame centre (dist 0 -> 0). A vignette darkens the rim only.
  return 1.0 - smoothstep(inner, outer, dist * intensity);
}

fn smoothFalloff(x: f32, edge0: f32, edge1: f32) -> f32 {
  let t = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
  return t * t * (3.0 - 2.0 * t);
}

fn audioPulse(audio: vec4<f32>, uv: vec2<f32>, intensity: f32) -> f32 {
  let bass = audio.x;
  let mids = audio.y;
  let treble = audio.z;
  let dist = length(uv - 0.5);
  let bassPulse = bass * gaussianMask(dist, 0.25);
  let trebleSparkle = treble * gaussianMask(dist, 0.08);
  return 1.0 + (bassPulse + trebleSparkle) * intensity;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  // Rescue: sample at pixel centres. HEAD's gid/res landed on texel corners, so the linear
  // sampler averaged 2x2 texels even with the lens at identity.
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;

  let audio0 = plasmaBuffer[0];
  // Idea: held-pointer decentred optical axis — dragging slides the lens centre (a shifted /
  // decentred element), so the barrel, fringes and vignette all re-centre on the pointer.
  // Gated on mouse down: the idle pointer parks at the frame centre anyway.
  let held = u.zoom_config.w > 0.5;
  let axisTarget = select(vec2<f32>(0.5), clamp(u.zoom_config.yz, vec2<f32>(0.1), vec2<f32>(0.9)), held);
  // ── Idea 5: shift-element glide (THE READ) ──────────────────────────
  // The decentring element is real glass sliding in its mount: it has mass. Instead of
  // teleporting to the pointer on press (and snapping home on release) the axis eases toward
  // its target with a 0.12 s time constant. C holds the axis this lens used last frame
  // (A = axis.xy, frame clock = time mod 64, tag -42.5; every texel holds the same state), so
  // the glide runs in real time (dt from the clock) whatever the frame rate. A zero C, a
  // foreign picture (tag outside (-43,-42]), a stale clock or an axis outside the shift range
  // starts the lens at its target: no glide, no fade-in. No colour is ever reused: nothing
  // smears, and the approach (gain < 1 toward a clamped target) cannot run away.
  let prevAxis = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
  let clockNow = u.config.x - 64.0 * floor(u.config.x / 64.0);
  var axisDt = clockNow - prevAxis.z;
  if (axisDt < 0.0) { axisDt = axisDt + 64.0; }
  let axisValid = prevAxis.w > -43.0 && prevAxis.w <= -42.0 && axisDt <= 1.0
                && all(prevAxis.xy >= vec2<f32>(0.1)) && all(prevAxis.xy <= vec2<f32>(0.9));
  let center = select(axisTarget, mix(prevAxis.xy, axisTarget, 1.0 - exp(-axisDt / 0.12)), axisValid);
  let k1 = (u.zoom_params.x - 0.5) * 2.0;
  let k2 = (u.zoom_params.y - 0.5) * 2.0;
  let anamorphic = 1.0 + u.zoom_params.z * 2.0;
  let dispersion = u.zoom_params.w * 0.05;

  let k3 = k1 * k2 * 0.35;
  // Radial chromatic: R/B at slightly different barrel coefficients.
  let k1R = k1 * (1.0 + dispersion * 10.0);
  let k1B = k1 * (1.0 - dispersion * 10.0);
  var uvG = lensDistort(uv, center, k1, k2, k3);
  var uvR = lensDistort(uv, center, k1R, k2, k3);
  var uvB = lensDistort(uv, center, k1B, k2, k3);
  // ── Idea 1: Cauchy lateral colour (§12.2F) ───────────────────────
  // The k1-per-channel term above vanishes at k1 = 0 (the saved default: no RGB split at all).
  // A real glass element also magnifies each wavelength differently with NO distortion: R, B
  // scale about the optical axis by the Cauchy index ratio, G stays the reference. Strength
  // rides the existing Dispersion slider; the same dispersion gate below fades it in.
  let lat = cauchyScale(u.zoom_params.w * 0.06);
  uvR = center + (uvR - center) * lat.x;
  uvB = center + (uvB - center) * lat.z;
  uvG.y = (uvG.y - 0.5) / anamorphic + 0.5;
  uvR.y = (uvR.y - 0.5) / anamorphic + 0.5;
  uvB.y = (uvB.y - 0.5) / anamorphic + 0.5;
  uvG = clamp(uvG, vec2<f32>(0.0), vec2<f32>(1.0));
  uvR = clamp(uvR, vec2<f32>(0.0), vec2<f32>(1.0));
  uvB = clamp(uvB, vec2<f32>(0.0), vec2<f32>(1.0));

  let distortedUV = uvG;
  let displacementMag = length(distortedUV - uv);
  // Idea: tangential astigmatism smear — off-axis points spread along the tangential
  // (circumferential) direction, growing with field radius^2 and dispersion; bass widens it.
  let fieldVec = uv - center;
  let fieldR2 = dot(fieldVec, fieldVec);
  let tangentDir = vec2<f32>(-fieldVec.y, fieldVec.x) / max(sqrt(fieldR2), 1e-4);
  let astig = tangentDir * fieldR2 * dispersion * 0.6 * (1.0 + audio0.x * 0.5);
  let centreG = textureSampleLevel(readTexture, u_sampler, uvG, 0.0).rgb;
  var splitColor = vec3<f32>(
    textureSampleLevel(readTexture, u_sampler, uvR, 0.0).r,
    centreG.g,
    textureSampleLevel(readTexture, u_sampler, uvB, 0.0).b
  ) * 0.5;
  for (var k = -1; k <= 1; k = k + 2) {
    let o = astig * f32(k);
    splitColor += vec3<f32>(
      textureSampleLevel(readTexture, u_sampler, clamp(uvR + o, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r,
      textureSampleLevel(readTexture, u_sampler, clamp(uvG + o, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g,
      textureSampleLevel(readTexture, u_sampler, clamp(uvB + o, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b
    ) * 0.25;
  }
  let baseColor = centreG;
  let lensImage = mix(baseColor, splitColor, clamp(dispersion * 14.0, 0.0, 1.0));

  // ── Idea 3: longitudinal (axial) colour fringing ────────────────────
  // The same glass that magnifies each wavelength differently (Idea 1) also FOCUSES them on
  // different planes: with G sharp on the sensor, R and B land as small discs. Unlike lateral
  // colour this does not depend on field position — it fringes bright edges at the dead centre
  // too: magenta spills outside a highlight, green is left just inside. Only R and B receive the
  // (disc mean - sharp) difference; radius and amount ride Dispersion, the radius capped so
  // four taps never separate into copies.
  let aspectInv = resolution.y / resolution.x;
  let axialR = min(dispersion * 0.3, 0.006);
  let axialStep = vec2<f32>(aspectInv, 1.0) * axialR;
  var disc = vec2<f32>(0.0);
  for (var k = 0; k < 4; k = k + 1) {
    let corner = vec2<f32>(f32(k & 1), f32(k >> 1)) * 2.0 - 1.0;
    disc += textureSampleLevel(readTexture, u_sampler, clamp(uvG + corner * axialStep, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rb;
  }
  let axial = (disc * 0.25 - baseColor.rb) * clamp(dispersion * 40.0, 0.0, 1.0);
  var sampled = max(lensImage + vec3<f32>(axial.x, 0.0, axial.y), vec3<f32>(0.0));

  // ── Idea 6: Petzval field curvature ─────────────────────────────────
  // An uncorrected lens focuses onto a curved (Petzval) surface, so a flat sensor sees the
  // field defocus with radius^2: the centre stays sharp, the corners go soft. Radial-symmetric
  // disc blur (unlike the tangential astigmatism and the radial coma above), measured from the
  // optical axis (so it follows the decentred lens), deeper with Lens Curvature. A 3-tap
  // triangle plus the centre, only in the outer field (r^2 > 0.16) where it reads, feathered in; skipped
  // where the blur would be under half a texel.
  let petzR = 0.016 * fieldR2 * 2.0 * (0.5 + u.zoom_params.y);
  if (fieldR2 > 0.16 && petzR * resolution.y > 0.5) {
    var petz = vec3<f32>(0.0);
    var pDir = vec2<f32>(0.0, 1.0);
    for (var k = 0; k < 3; k = k + 1) {
      petz += textureSampleLevel(readTexture, u_sampler, clamp(uvG + pDir * vec2<f32>(aspectInv, 1.0) * petzR, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
      pDir = vec2<f32>(-0.5 * pDir.x - 0.8660254 * pDir.y, 0.8660254 * pDir.x - 0.5 * pDir.y);
    }
    sampled = mix(sampled, (petz + baseColor) * 0.25 + (sampled - baseColor) * 0.5, clamp((fieldR2 - 0.16) * 4.0, 0.0, 1.0) * 0.8);
  }

  // Spectral tint derived from displacement magnitude via wavelength mapping
  let wavelength = mix(520.0, 680.0, clamp(displacementMag * 20.0, 0.0, 1.0));
  let spectralTint = wavelengthToRGB(wavelength);
  let tintStrength = tentAlpha(displacementMag * 8.0) * dispersion * 10.0;
  var color = mix(sampled, sampled * spectralTint, tintStrength);

  // ── Idea 2: radial coma tails ───────────────────────────────────
  // Off-axis point highlights are drawn by a real lens as comets, tail along the RADIAL
  // direction (astigmatism above is the tangential partner). Two taps toward the axis,
  // soft-knee on tap luma so only highlights trail, decaying weights, length and amount grow
  // with field radius x Dispersion; bass lengthens it like it widens the astigmatism. The
  // trail is taken from highlights only and not stacked on a pixel that is itself one.
  let lumW = vec3<f32>(0.2126, 0.7152, 0.0722);
  let fieldR = sqrt(fieldR2);
  let radialDir = fieldVec / max(fieldR, 1e-4);
  let comaLen = fieldR * dispersion * 0.4 * (1.0 + audio0.x * 0.5);
  var coma = vec3<f32>(0.0);
  for (var k = 1; k <= 2; k = k + 1) {
    let kf = f32(k);
    let tap = textureSampleLevel(readTexture, u_sampler, clamp(uvG - radialDir * comaLen * 1.5 * kf, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    coma += tap * smoothstep(0.62, 1.0, dot(tap, lumW)) / (1.0 + 0.8 * kf * kf);
  }
  let comaAmt = clamp(dispersion * 28.0, 0.0, 1.0) * clamp(fieldR * 2.0, 0.0, 1.0)
              * (1.0 - smoothstep(0.62, 1.0, dot(sampled, lumW)));
  color = color + coma * comaAmt * 1.1;

  // Audio-reactive pulse from plasmaBuffer: bass drives brightness, treble adds sparkle
  let audio = plasmaBuffer[0];
  let bass = audio.x;
  let mids = audio.y;
  let treble = audio.z;
  let pulse = 1.0 + bass * 0.3 * gaussianMask(displacementMag, 0.15);
  let sparkle = treble * 0.2 * gaussianMask(displacementMag, 0.08);
  color = color * pulse + vec3<f32>(sparkle);
  color = color * (1.0 + mids * 0.1 * smoothFalloff(displacementMag, 0.0, 0.05));

  // Depth-aware compositing: pull background through in deep regions
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depthFade = smoothstep(0.0, 0.5, depth);
  let depthMid = smoothstep(0.2, 0.6, depth);
  color = mix(color, sampled, depthFade * 0.35);
  color = mix(color, color * 1.15, depthMid * mids * 0.5);

  // Multi-zone vignette falloff with smooth inner/outer curves
  let vignetteIntensity = 1.0 + abs(k1) * 0.5;
  let vignette = smoothVignette(uv - (center - 0.5) * 0.5, vignetteIntensity, 1.0);
  // Idea: cat's-eye mechanical vignette — off-axis the entrance pupil is clipped by the rear
  // barrel, a second disc displaced along the field direction; the lens-shaped intersection
  // darkens the outer field with an almond-shaped falloff (stronger with |k1|).
  let catShift = fieldVec * (1.2 + abs(k1) * 0.8);
  let catEye = 1.0 - smoothstep(0.55, 0.85, length(fieldVec + catShift * 0.5) * 1.1);
  color = color * vignette * mix(1.0, catEye, 0.3);

  // Additional smoothstep falloff for edge darkening near frame boundaries
  let edgeX = smoothstep(0.0, 0.08, uv.x) * (1.0 - smoothstep(0.92, 1.0, uv.x));
  let edgeY = smoothstep(0.0, 0.08, uv.y) * (1.0 - smoothstep(0.92, 1.0, uv.y));
  let edgeMask = edgeX * edgeY;
  color = mix(color * 0.85, color, edgeMask);

  // ── Idea 4: back-element ghost (§12.2F lens-flare ghosts) ───────────
  // A reflection between rear surfaces throws a second, inverted, out-of-focus image of the
  // bright parts of the frame, point-mirrored through the SAME optical axis (so holding the
  // pointer to decentre the lens swings the ghost the opposite way). uv_g = c + (c - uv)*s;
  // only highlights are bright enough to survive two coated reflections. Added after the
  // vignettes: it is stray light, not part of the image circle. Strength rides Dispersion.
  let ghostUV = center + (center - uv) * 1.35;
  let ghostIn = smoothstep(vec2<f32>(0.0), vec2<f32>(0.06), ghostUV) * (vec2<f32>(1.0) - smoothstep(vec2<f32>(0.94), vec2<f32>(1.0), ghostUV));
  // Only sources near the axis reflect cleanly; steep off-axis paths are cut by the barrel.
  let ghostGate = ghostIn.x * ghostIn.y * (1.0 - smoothstep(0.2, 0.42, length(ghostUV - center)))
                * clamp(dispersion * 40.0, 0.0, 1.0);
  var ghostGlow = vec3<f32>(0.0);
  if (ghostGate > 0.0) { // outside the reflection cone there is nothing to fetch
    let ghostPx = vec2<f32>(aspectInv, 1.0) * 0.012;
    var tapDir = vec2<f32>(1.0, 0.4);
    var ghost = vec3<f32>(0.0);
    for (var k = 0; k < 4; k = k + 1) {
      let tap = textureSampleLevel(readTexture, u_sampler, clamp(ghostUV + tapDir * ghostPx, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
      ghost += tap * smoothstep(0.78, 1.0, dot(tap, lumW));
      tapDir = vec2<f32>(-tapDir.y, tapDir.x); // quarter turn: a rotated 4-tap disc
    }
    ghostGlow = ghost * 0.25 * ghostGate * vec3<f32>(0.2, 0.38, 0.3);
  }
  color = color + ghostGlow;

  // Fresnel-style transmission for glass translucency
  let viewDot = max(1.0 - length(uv - 0.5) * 2.0, 0.0);
  let fresnel = schlickFresnel(viewDot, 0.04);
  let edgeDist = length(uv - 0.5);
  let transmission = 1.0 - smoothstep(0.4, 0.9, edgeDist * (1.0 + abs(k1) * 0.3));
  let lensAlpha = smoothFalloff(displacementMag, 0.0, 0.08) * 0.6;
  let alpha = clamp((transmission + lensAlpha) * (1.0 + displacementMag * 4.0) * (1.0 - fresnel * 0.25), 0.25, 0.95);

  let outColor = vec4<f32>(acesToneMap(color), alpha);
  textureStore(writeTexture, global_id.xy, outColor);
  textureStore(writeDepthTexture, global_id.xy, vec4(depth, 0.0, 0.0, 0.0));
  // A carries the glide state (Idea 5), not colour: nothing but this shader reads it.
  textureStore(dataTextureA, global_id.xy, vec4<f32>(center, clockNow, -42.5));
}
