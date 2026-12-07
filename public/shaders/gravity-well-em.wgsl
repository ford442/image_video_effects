// ═══════════════════════════════════════════════════════════════════
//  Gravity Well EM
//  Category: advanced-hybrid
//  Features: gravitational-lensing, electromagnetic-fields, chromatic, mouse-driven, upgraded-rgba
//  Complexity: Very High
//  Upgraded: 2026-09-11, 2026-11-01, 2026-12-07
//  Ideas: photon ring halo; frame-drag hue shear; lensed counter-image inside the Einstein ring; gravitational redshift toward the well; photon-sphere ring-down; n=2 photon subring
//  A packing: state, read back as C next frame — r held photon-ring intensity, g frame clock (time mod 8 s),
//             b pointer (x on even columns, y on odd; read at texels (0,0)/(1,0)), a band tag -126.5
//             (band (-127,-126]). writeTexture = ACES display RGBA.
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

fn electricField(pos: vec2<f32>, chargePos: vec2<f32>, charge: f32) -> vec2<f32> {
  let r = pos - chargePos;
  let dist = max(length(r), 0.001);
  return charge * normalize(r) / (dist * dist);
}

fn magneticField(pos: vec2<f32>, chargePos: vec2<f32>, velocity: vec2<f32>, charge: f32) -> f32 {
  let r = pos - chargePos;
  let dist = max(length(r), 0.001);
  return charge * (velocity.x * r.y - velocity.y * r.x) / (dist * dist * dist);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw;
  if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

  let pixel = vec2<i32>(gid.xy);
  let uv = vec2<f32>(gid.xy) / res;
  let time = u.config.x;

  let strength = u.zoom_params.x;
  let radius = u.zoom_params.y * 0.4;
  let aberration = u.zoom_params.z * 0.1;
  let density = u.zoom_params.w;
  let chargeStrength = strength * 2.0;
  let colorRotation = aberration * 3.14159;

  let aspect = res.x / res.y;
  let mouse = u.zoom_config.yz;

  let d_vec_raw = uv - mouse;
  let d_vec_aspect = vec2<f32>(d_vec_raw.x * aspect, d_vec_raw.y);
  let dist = length(d_vec_aspect);

  var finalColor = vec3<f32>(0.0);
  var finalAlpha = 1.0;
  var distortionMag = 0.0;
  var ringNow = 0.0;

  // Last frame's state (C = previous A): frame clock, band tag, and the pointer at texels (0,0)/(1,0).
  let c00 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let c10 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let clockNow = time - floor(time / 8.0) * 8.0;
  let dtM = fract((time - c00.g) / 8.0) * 8.0;
  let mouseOk = c00.a <= -126.0 && c00.a > -127.0 && dtM > 0.0 && dtM <= 0.5
    && c00.b >= 0.0 && c10.b >= 0.0 && mouse.x >= 0.0 && mouse.y >= 0.0;
  var mouseVelC = vec2<f32>(0.0);
  if (mouseOk) {
    mouseVelC = (mouse - vec2<f32>(c00.b, c10.b)) / dtM;
    let vLen = length(mouseVelC);
    if (vLen > 8.0) { mouseVelC = mouseVelC * (8.0 / vLen); }
  }

  if (dist > radius) {
    let distSurface = dist - radius;
    let falloff = 1.0 / (pow(distSurface, density) * 10.0 + 1.0);
    let pull = strength * falloff;
    distortionMag = pull;

    var dir = normalize(d_vec_aspect);
    let shift_aspect = dir * pull * 0.1;
    let shift = vec2<f32>(shift_aspect.x / aspect, shift_aspect.y);
    let sample_uv_center = uv - shift;

    // RESCUE (2026-12-07): HEAD kept the previous mouse in extraBuffer[133..134], which the host
    // zeroes every frame while thread (0,0) rewrote it mid-dispatch, so each workgroup saw either 0
    // or the current mouse: the magnetic hue swirl strobed in tiles. The previous mouse now comes
    // from last frame's A (texels (0,0) and (1,0), see the packing) over the real frame gap.
    let mouseVel = mouseVelC;
    let mouseDown = u.zoom_config.w;

    let eField = electricField(uv, mouse, chargeStrength);
    let bField = magneticField(uv, mouse, mouseVel, chargeStrength);

    var totalE = eField;
    var totalB = bField;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
      let ripple = u.ripples[i];
      let elapsed = time - ripple.z;
      if (elapsed > 0.0 && elapsed < 3.0) {
        let orbitAngle = elapsed * 2.0 + f32(i) * 1.256;
        let orbitRadius = 0.05 + 0.1 * smoothstep(0.0, 1.0, elapsed);
        let orbitPos = mouse + vec2<f32>(cos(orbitAngle), sin(orbitAngle)) * orbitRadius;
        let secondaryCharge = -chargeStrength * exp(-elapsed * 0.8);
        let secVel = vec2<f32>(-sin(orbitAngle), cos(orbitAngle)) * 2.0;
        totalE = totalE + electricField(uv, orbitPos, secondaryCharge);
        totalB = totalB + magneticField(uv, orbitPos, secVel, secondaryCharge);
      }
    }

    let fieldMag = length(totalE);
    let fieldDir = select(vec2<f32>(0.0), normalize(totalE), fieldMag > 0.0001);

    let emDisplacement = fieldDir * aberration * smoothstep(0.0, 2.0, fieldMag);
    let uv_r = clamp(sample_uv_center + shift * aberration * 5.0 + emDisplacement, vec2<f32>(0.0), vec2<f32>(1.0));
    let uv_b = clamp(sample_uv_center - shift * aberration * 5.0 + emDisplacement, vec2<f32>(0.0), vec2<f32>(1.0));
    let uv_g = clamp(sample_uv_center + emDisplacement, vec2<f32>(0.0), vec2<f32>(1.0));

    let sampleR = textureSampleLevel(readTexture, u_sampler, uv_r, 0.0);
    let sampleG = textureSampleLevel(readTexture, u_sampler, uv_g, 0.0);
    let sampleB = textureSampleLevel(readTexture, u_sampler, uv_b, 0.0);

    finalColor = vec3<f32>(sampleR.r, sampleG.g, sampleB.b);

    // 2026-11 Idea 1: counter-image. A point lens makes two images of the background: the
    // primary (the shifted sample above) and a dimmer, inverted one at r' = thetaE^2 / r on the
    // far side of the lens. Sample the background there (point-reflected through the well) and
    // blend it in near the core, fading with distance; it is clamped to half strength.
    let thetaE = radius * (1.0 + strength * 0.35);
    let rCounter = thetaE * thetaE / max(dist, 0.0001);
    let counterAspect = -dir * rCounter;
    let counterUV = clamp(mouse + vec2<f32>(counterAspect.x / aspect, counterAspect.y), vec2<f32>(0.0), vec2<f32>(1.0));
    let counterColor = textureSampleLevel(readTexture, u_sampler, counterUV, 0.0).rgb;
    let counterWeight = min(0.55 * exp(-distSurface / max(0.5 * thetaE, 0.01)), 0.5) * clamp(strength * 1.5, 0.0, 1.0);
    finalColor = mix(finalColor, counterColor, counterWeight);

    // 2026-11 Idea 2: gravitational redshift. Light climbing out of the well loses energy:
    // 1 + z = 1 / sqrt(1 - rs / r), with rs scaled from the existing radius and strength. The
    // brightness falls and the blue falls fastest, 1/(1+z)^(0.5, 1.0, 1.8) per channel.
    let rsRedshift = radius * 0.8 * strength;
    let redshiftZ = 1.0 / sqrt(max(1.0 - rsRedshift / max(dist, 0.0001), 0.05)) - 1.0;
    finalColor = finalColor * pow(vec3<f32>(1.0 / (1.0 + redshiftZ)), vec3<f32>(0.5, 1.0, 1.8));

    // Idea 2 — frame-drag hue shear: azimuthal hue rotation outside the well
    let azimuth = atan2(d_vec_aspect.y, d_vec_aspect.x);
    let frameDrag = azimuth * strength * smoothstep(radius * 1.05, radius * 2.5, dist);
    let hueRot = totalB * colorRotation * 0.5 + frameDrag;
    finalColor = hueShift(finalColor, hueRot);

    let glow = exp(-distSurface * 20.0) * strength;
    let glowColor = vec3<f32>(0.5, 0.2, 0.8) * glow;
    let coreGlow = exp(-dist * dist * 400.0) * chargeStrength;
    let emGlowColor = vec3<f32>(0.6, 0.9, 1.0);
    finalColor = finalColor + glowColor + emGlowColor * coreGlow * 0.3;

    // Idea 1 — photon ring halo at Einstein-radius critical curve
    let einsteinR = radius * (1.0 + strength * 0.35);
    let ringDist = abs(dist - einsteinR);
    let photonRing = exp(-ringDist * ringDist * 800.0) * strength * (0.6 + mouseDown * 0.4);
    finalColor = finalColor + vec3<f32>(1.0, 0.92, 0.75) * photonRing;
    // ── Idea 6: n=2 photon subring. Light that loops the photon sphere once more before escaping
    // forms a second, exponentially thinner and dimmer ring just inside the first (the photon-ring
    // substructure); a thin, faint copy hugging the inner side of the critical curve.
    let subDist = dist - einsteinR * 0.955;
    let subRing = exp(-subDist * subDist * 6000.0) * strength * 0.35 * (0.6 + mouseDown * 0.4);
    finalColor = finalColor + vec3<f32>(1.0, 0.86, 0.62) * subRing;
    ringNow = photonRing + subRing;

    let streamUV = uv + fieldDir * hash12(uv * 100.0 + time * 0.5) * 0.02;
    let streamNoise = hash12(streamUV * 200.0 + fieldMag * 10.0);
    let streamline = smoothstep(0.4, 0.6, streamNoise) * smoothstep(0.0, 0.5, fieldMag);
    let fieldColor = mix(vec3<f32>(0.0, 0.6, 1.0), vec3<f32>(1.0, 0.8, 0.0), atan2(fieldDir.y, fieldDir.x) * 0.159 + 0.5);
    finalColor = mix(finalColor, fieldColor, streamline * 0.3);

    let compressionFactor = 1.0 + distortionMag * 0.2;
    let scatteringLoss = distortionMag * 0.4;
    let chromaticScatter = aberration * distortionMag * 0.5;
    finalAlpha = clamp((sampleR.a + sampleG.a + sampleB.a) / 3.0 * compressionFactor - scatteringLoss - chromaticScatter, 0.4, 1.0);
    finalAlpha = min(finalAlpha + glow * 0.5 + photonRing * 0.35, 1.0);
  } else {
    let edge = smoothstep(radius, radius * 0.95, dist);
    finalColor = vec3<f32>(0.02, 0.0, 0.05) * (1.0 - edge);
    finalAlpha = 1.0 - edge * 0.3;
  }

  // ── Idea 5: photon-sphere ring-down. Photons orbiting at the photon sphere leak out over a few
  // orbits, so when the well moves (or the button is released) the old photon ring does not vanish:
  // it rings down. The ring intensity is held per texel in A and decays in real time (tau 0.2 s,
  // from the frame clock in A.g); only the held-minus-now deficit is drawn, after ACES, and never
  // inside the shadow. History counts only with our band tag and a gap of at most 0.5 s.
  let prevC = textureLoad(dataTextureC, pixel, 0);
  let dtC = fract((time - prevC.g) / 8.0) * 8.0;
  let validC = prevC.a <= -126.0 && prevC.a > -127.0 && dtC <= 0.5;
  let heldPrev = select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtC / 0.2), validC);
  let ringHeld = clamp(max(ringNow, heldPrev), 0.0, 1.0);
  let ringDown = clamp(ringHeld - ringNow, 0.0, 1.0) * smoothstep(radius, radius * 1.12, dist);

  let displayRgb = acesToneMap(finalColor);
  let shownRgb = clamp(displayRgb + vec3<f32>(1.0, 0.9, 0.7) * ringDown * 0.75, vec3<f32>(0.0), vec3<f32>(1.0));
  textureStore(writeTexture, pixel, vec4<f32>(shownRgb, finalAlpha));
  let mouseCh = select(mouse.y, mouse.x, (pixel.x & 1) == 0);
  textureStore(dataTextureA, pixel, vec4<f32>(ringHeld, clockNow, mouseCh, -126.5));

  let depth = textureLoad(readDepthTexture, pixel, 0).r;
  let depthMod = 1.0 - distortionMag * 0.1;
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth * depthMod, 0.0, 0.0, 0.0));
}
