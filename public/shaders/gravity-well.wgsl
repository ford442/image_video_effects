// ═══════════════════════════════════════════════════════════════════
//  Gravity Well
//  Category: distortion
//  Features: upgraded-rgba, depth-aware, audio-reactive, mouse-driven, photon-sphere, relativistic-doppler
//  Complexity: Very High
//  Scientific: Schwarzschild-like radial lensing with photon-sphere rings, gravitational redshift, and Doppler-bright accretion flow.
//  Upgraded: 2026-10-26 (prev 2026-09-21), 2026-12-07
//  Ideas: lensed far-side disk halo over the shadow; Keplerian shear streaks (Ω ∝ r^-1.5); ISCO lip; chromatic deflection; orbital hot-spot afterglow; photon-ring ring-down
//  A packing: state (held disk heat in display units, clock = time mod 8 s, held bass, tag -138.5); C read; ACES on display only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / max(x * (2.43 * x + 0.59) + 0.14, vec3<f32>(1e-4)), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn sampleColor(uv: vec2<f32>) -> vec4<f32> {
  return textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
}

fn sampleDepth(uv: vec2<f32>) -> f32 {
  return textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
}

fn blackbodyRGB(T: f32) -> vec3<f32> {
  let t = clamp(T, 1000.0, 15000.0);
  let tt = t / 100.0;
  var r = 1.0;
  var g = 1.0;
  var b = 1.0;

  if (t <= 6600.0) {
    r = 1.0;
    g = 0.39008157 * log(tt) - 0.63184144;
    if (t < 2000.0) {
      b = 0.0;
    } else {
      b = 0.54320679 * log(max(tt - 10.0, 0.01)) - 1.19625408;
    }
  } else {
    r = 1.29293618 * pow(tt - 60.0, -0.1332047592);
    g = 1.12989086 * pow(tt - 60.0, -0.0755148492);
    b = 1.0;
  }

  return clamp(vec3<f32>(r, g, b), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 2 — Keplerian shear. Streaks orbit at Ω ∝ r^-1.5, so the inner disk laps the
// outer and the pattern winds into spirals. Two phases cross-faded over a 6 s cycle keep
// the winding bounded (otherwise it would alias into noise after a minute).
fn keplerStreaks(angle: f32, radiusNorm: f32, omega: f32, t: f32) -> f32 {
  let period = 6.0;
  var acc = 0.0;
  for (var k = 0; k < 2; k = k + 1) {
    let cyc = fract(t / period + f32(k) * 0.5);
    let w = 1.0 - abs(2.0 * cyc - 1.0);
    let phase = angle - cyc * period * omega + f32(k) * 1.7;
    acc += w * (0.5 + 0.5 * sin(phase * 7.0 + radiusNorm * 23.0 + sin(phase * 3.0 - radiusNorm * 11.0) * 1.4));
  }
  return acc;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }

  let coord = vec2<i32>(i32(global_id.x), i32(global_id.y));
  let uv = vec2<f32>(global_id.xy) / resolution;
  let center = u.zoom_config.yz;
  let bass = plasmaBuffer[0].x;

  let rs = max(0.008, mix(0.015, 0.10, u.zoom_params.x));
  let diskOuter = rs * mix(3.5, 8.5, u.zoom_params.y);
  let flareGain = mix(0.5, 2.5, u.zoom_params.z);
  let higherOrder = mix(0.2, 1.2, u.zoom_params.w);

  let aspect = resolution.x / max(resolution.y, 1.0);
  let pos = vec2<f32>((uv.x - center.x) * aspect, uv.y - center.y);
  let r = length(pos);
  let radialDir = pos / max(r, 1e-4);
  let impact = max(r, rs * 1.02);
  let deflection = clamp(4.0 * rs / impact + higherOrder * 6.0 * rs * rs / (impact * impact), 0.0, 3.0);
  let sourceRadius = r + deflection * rs * 0.55;
  let sampleUV = center + vec2<f32>(radialDir.x * sourceRadius / aspect, radialDir.y * sourceRadius);
  // ── Idea 2: chromatic deflection — lensing order splits red and blue off the green ray
  let split = 0.05 * higherOrder;
  let radiusR = r + deflection * (1.0 + split) * rs * 0.55;
  let radiusB = r + deflection * (1.0 - split) * rs * 0.55;
  let sampleUVR = center + vec2<f32>(radialDir.x * radiusR / aspect, radialDir.y * radiusR);
  let sampleUVB = center + vec2<f32>(radialDir.x * radiusB / aspect, radialDir.y * radiusB);

  let background = sampleColor(sampleUV);
  let backgroundRGB = vec3<f32>(sampleColor(sampleUVR).r, background.g, sampleColor(sampleUVB).b);
  let backgroundDepth = sampleDepth(sampleUV);

  let gravRedshift = 1.0 / sqrt(max(1.0 - rs / max(r, rs * 1.02), 0.05)) - 1.0;
  let redTint = clamp(vec3<f32>(1.0 + gravRedshift * 0.35, 0.95, 1.0 - gravRedshift * 0.45), vec3<f32>(0.0), vec3<f32>(2.0));

  let photonSphere = 1.5 * rs;
  let bCrit = rs * 2.59807621135;
  let photonRing = exp(-pow((r - photonSphere) / max(rs * 0.12, 0.001), 2.0));
  let einsteinRing = exp(-pow((r - bCrit) / max(rs * 0.18, 0.001), 2.0));
  let secondaryImage = exp(-pow((r - bCrit * 1.35) / max(rs * 0.24, 0.001), 2.0)) * smoothstep(0.8, 2.5, deflection);

  let shadow = 1.0 - smoothstep(rs * 0.95, rs * 1.10, r);

  let tiltAngle = 0.55;
  let ct = cos(tiltAngle);
  let st = sin(tiltAngle);
  let diskX = ct * pos.x - st * pos.y;
  let diskY = st * pos.x + ct * pos.y;
  let diskPlane = vec2<f32>(diskX, diskY * 0.25);
  let diskRadius = length(diskPlane);
  let diskMask = smoothstep(rs * 1.45, rs * 1.85, diskRadius) * (1.0 - smoothstep(diskOuter * 0.75, diskOuter, diskRadius)) * exp(-abs(diskY) / max(rs * 0.18, 0.001));

  let beta = sqrt(clamp(0.5 * rs / max(diskRadius, rs * 1.5), 0.0, 0.92));
  let gamma = 1.0 / sqrt(max(1.0 - beta * beta, 0.05));
  var tangent = vec2<f32>(1.0, 0.0);
  if (diskRadius > 1e-4) {
    tangent = vec2<f32>(-diskPlane.y, diskPlane.x) / diskRadius;
  }
  let approachingDir = normalize(vec2<f32>(-0.9, -0.35));
  let cosPhi = dot(tangent, approachingDir);
  let doppler = clamp(1.0 / (gamma * max(1.0 - beta * cosPhi, 0.1)), 0.4, 2.8);
  let gravFactor = sqrt(max(1.0 - rs / max(diskRadius, rs * 1.05), 0.03));
  let radialNorm = clamp((diskRadius - rs * 1.6) / max(diskOuter - rs * 1.6, 0.001), 0.0, 1.0);
  let localTemp = mix(11000.0, 1800.0, radialNorm);
  let observedTemp = localTemp * doppler * gravFactor;
  let flare = 1.0 + flareGain * bass * smoothstep(0.0, 1.0, max(cosPhi, 0.0));
  let diskAngle = atan2(diskPlane.y, diskPlane.x);
  let omega = 2.2 * pow(rs * 1.6 / max(diskRadius, rs * 1.6), 1.5);
  let streaks = keplerStreaks(diskAngle, radialNorm, omega, u.config.x);
  let diskBody = blackbodyRGB(observedTemp) * diskMask * pow(doppler, 3.0) * gravFactor * flare * 1.4
    * mix(1.0, 0.35 + streaks * 1.1, 0.5);
  // ── Idea 1: ISCO lip — the plunge inside 3 rs dims; a bright ring sits on the orbit
  let isco = rs * 3.0;
  let plunge = 1.0 - smoothstep(isco - rs * 0.35, isco, diskRadius);
  let iscoD = (diskRadius - isco) / max(rs * 0.16, 0.001);
  let iscoLip = exp(-iscoD * iscoD);
  let diskEmission = diskBody * mix(1.0, 0.42, plunge)
    + blackbodyRGB(mix(observedTemp, 9000.0, 0.5)) * iscoLip * flare * (0.55 + bass * 0.25) * (1.0 - shadow);

  // Idea 1 — lensed far side. Light from the disk behind the hole is bent up and over
  // (and under) the shadow, so the back of the disk shows as a thin arc hugging the
  // critical impact parameter, strongest perpendicular to the disk plane. It sits behind
  // the near disk and never inside the shadow.
  let haloWidth = max(rs * mix(0.25, 0.7, u.zoom_params.y), 0.001);
  let haloDist = r - bCrit * 0.98;
  let haloBand = smoothstep(-rs * 0.06, 0.0, haloDist) * exp(-max(haloDist, 0.0) / haloWidth);
  let perpToDisk = abs(diskY) / max(r, 1e-4);
  let haloArc = smoothstep(0.2, 0.8, perpToDisk);
  let circTangent = vec2<f32>(-pos.y, pos.x) / max(r, 1e-4);
  let haloBeta = sqrt(clamp(0.5 * rs / max(bCrit, rs * 1.5), 0.0, 0.92));
  let haloGamma = 1.0 / sqrt(max(1.0 - haloBeta * haloBeta, 0.05));
  let haloDoppler = clamp(1.0 / (haloGamma * max(1.0 - haloBeta * dot(circTangent, approachingDir), 0.1)), 0.4, 2.8);
  let haloTemp = mix(11000.0, 1800.0, clamp(max(haloDist, 0.0) / (haloWidth * 3.0), 0.0, 1.0)) * haloDoppler * 0.8;
  let haloEmission = blackbodyRGB(haloTemp) * haloBand * haloArc * pow(haloDoppler, 3.0) * 0.9
    * (1.0 - diskMask) * (1.0 - shadow) * mix(1.0, 0.35 + keplerStreaks(atan2(pos.y, pos.x), 0.5, 1.4, u.config.x) * 1.1, 0.4);

  let ringColor = blackbodyRGB(10500.0) * (einsteinRing * 1.8 + photonRing * 1.2 * (1.0 + bass * 0.4));
  let secondaryColor = blackbodyRGB(6500.0) * secondaryImage * 0.45;

  let finalColor = backgroundRGB * redTint * (1.0 - shadow) + ringColor + secondaryColor + diskEmission + haloEmission;
  let finalAlpha = clamp(max(background.a, diskMask * 0.55 + einsteinRing * 0.35 + haloBand * haloArc * 0.3 + shadow), 0.0, 1.0);
  let outDepth = clamp(backgroundDepth * (1.0 - shadow) + shadow, 0.0, 1.0);

  var display = acesFilm(max(finalColor, vec3<f32>(0.0)));

  // ── Idea 5: orbital hot-spot afterglow — the Keplerian streaks are hot spots; the gas they
  // leave behind cools instead of vanishing. A holds the disk heat (display units) and a frame
  // clock; history counts only with our tag and a real-time gap ≤ 0.5 s, so a foreign or stale
  // C reads as zero. Only the deficit (held − now) is drawn, after ACES, as cooler 2600 K glow.
  let prev = textureLoad(dataTextureC, coord, 0);
  let clock = u.config.x - floor(u.config.x / 8.0) * 8.0;
  let dt = fract((clock - prev.g) / 8.0) * 8.0;
  let valid = prev.a > -139.0 && prev.a <= -138.0 && dt <= 0.5;
  // Only the hot part of the emission (L above 0.35) is held, so faint outer disk light leaves no haze.
  let heatNow = 1.0 - exp(-max(dot(diskEmission + haloEmission, vec3<f32>(0.2126, 0.7152, 0.0722)) - 0.35, 0.0));
  let heatPrev = select(0.0, clamp(prev.r, 0.0, 1.0), valid);
  let heatHeld = max(heatNow, heatPrev * exp(-dt / 0.3));
  let cooling = (heatHeld - heatNow) * (1.0 - shadow);
  display += vec3<f32>(1.0000, 0.6391, 0.3098) * cooling * 0.5; // blackbodyRGB(2600 K)

  // ── Idea 6: photon-ring ring-down — light trapped near the photon sphere leaks out late, so
  // after a bass flare the ring stays lit and decays (held bass, τ 0.5 s; every texel computes
  // the same value). Beat-driven: steady bass gives no ring-down.
  let bassPrev = select(0.0, clamp(prev.b, 0.0, 1.0), valid);
  let bassHeld = max(bass, bassPrev * exp(-dt / 0.5));
  display += vec3<f32>(0.7787, 0.8476, 1.0000) * photonRing * (bassHeld - bass) * 0.6 * (1.0 - shadow); // blackbodyRGB(10500 K)

  textureStore(writeTexture, coord, vec4<f32>(clamp(display, vec3<f32>(0.0), vec3<f32>(1.0)), finalAlpha));
  textureStore(dataTextureA, coord, vec4<f32>(heatHeld, clock, bassHeld, -138.5));
  textureStore(writeDepthTexture, coord, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
