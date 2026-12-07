// ═══════════════════════════════════════════════════════════════════
//  Virtual Lens
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-04, 2026-11-20, 2026-12-07
//  Ideas: focal plane at the cursor depth with disc defocus; Fresnel glass reflection of the surroundings; spherical aberration on that disc; cos^4 vignetting (§12.2A); hand-held loupe drag; focus hunting
//  A packing: uniform lens state in every texel (held centre xy, held focus depth, tag/clock −174 − 0.99·fract(t/8)); C read at (0,0). writeTexture keeps ACES display RGBA (single magnification UV, no per-channel split)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Magnification, y=Radius, z=Aberration, w=Softness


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

fn schlickFresnel(cosTheta: f32, F0: f32) -> f32 {
  return F0 + (1.0 - F0) * pow(1.0 - cosTheta, 5.0);
}

fn gaussianMask(dist: f32, sigma: f32) -> f32 {
  return exp(-dist * dist / (2.0 * sigma * sigma));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn sampleSafe(uv: vec2<f32>) -> vec3<f32> {
  return textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let coords = vec2<i32>(global_id.xy);
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / resolution.y;
    var mouse = u.zoom_config.yz;

    // ── Idea 5: hand-held loupe drag
    // A hand lens has mass: the glass trails the cursor (τ 0.1 s, real time) instead of teleporting.
    // Uniform state sits in every texel of A and is read once from C at (0,0); invalid or stale state
    // (another effect in C, a pause > 0.5 s) snaps to the cursor, so there is no fade-in.
    let lensPrev = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let tNow8 = fract(u.config.x / 8.0) * 8.0;
    let tagPos = -174.0 - lensPrev.a;
    var lensValid = false;
    var dtLens = 0.0;
    if (tagPos >= 0.0 && tagPos < 0.995) {
        dtLens = fract((tNow8 - (tagPos / 0.99) * 8.0) / 8.0) * 8.0;
        lensValid = dtLens <= 0.5;
    }
    if (lensValid) {
        mouse = mix(mouse, clamp(lensPrev.xy, vec2<f32>(-0.5), vec2<f32>(1.5)), exp(-dtLens / 0.1));
    }

    let bass = plasmaBuffer[0].x;
    let magnification = u.zoom_params.x * 0.8 * (1.0 + bass * 0.2);
    let radius = u.zoom_params.y;
    let aberration = u.zoom_params.z * 0.05 * (1.0 + bass * 0.3);
    let softness = u.zoom_params.w * 0.2;

    var uv_corrected = uv;
    uv_corrected.x *= aspect;
    var mouse_corrected = mouse;
    mouse_corrected.x *= aspect;

    let dist = distance(uv_corrected, mouse_corrected);
    let mask = smoothstep(radius + softness, radius, dist);

    var dir = uv - mouse;
    let distortion = sin(mask * 1.57079) * magnification;

    // Single magnification displacement — no per-channel UVs
    let displacedUV = uv - dir * distortion;
    // Idea 1: focal plane. A hand lens is focused on whatever sits under the
    // cursor; magnified content at other depths falls out of focus. Six taps on
    // a disc whose radius grows with |depth - focus depth|, only inside the glass.
    let focusTarget = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(mouse, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    // ── Idea 6: focus hunting
    // Once the glass arrives, the focal plane eases to the depth now under its centre (τ 0.3 s)
    // instead of snapping: the focus pull of a hand-held magnifier. Same uniform state (A.z).
    var focusDepth = focusTarget;
    if (lensValid) {
        focusDepth = mix(focusTarget, clamp(lensPrev.z, 0.0, 1.0), exp(-dtLens / 0.3));
    }
    let sceneDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(displacedUV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    // ── Idea 3: spherical aberration
    // Aberration still tints. The outer zone of the singlet also misses the
    // focal plane, so the existing disc grows with (dist/radius)².
    let zone = clamp(dist / max(radius, 0.001), 0.0, 1.0);
    let coc = abs(sceneDepth - focusDepth) * 0.014 * mask * (0.5 + magnification)
            + aberration * zone * zone * 0.4 * mask;
    var defocus = sampleSafe(displacedUV) * 2.0;
    for (var k = 0; k < 6; k = k + 1) {
        let a = f32(k) * 1.0472;
        defocus = defocus + sampleSafe(displacedUV + vec2<f32>(cos(a) / aspect, sin(a)) * coc);
    }
    let baseColor = defocus / 8.0;

    // Spectral tint via mix based on aberration strength
    let wavelength = mix(420.0, 700.0, aberration * 10.0 + distortion * 2.0);
    let spectralTint = wavelengthToRGB(wavelength);
    let tintStrength = clamp(aberration * 4.0, 0.0, 1.0);
    var tintedColor = mix(baseColor, baseColor * spectralTint, tintStrength);
    // Idea 2: the glass also reflects the room. A mirrored, minified and
    // softened view of the surroundings rides on the surface, weighted by a
    // Fresnel term that rises toward the rim.
    let rimT = clamp(dist / max(radius, 0.001), 0.0, 1.0);
    let reflFresnel = schlickFresnel(sqrt(max(1.0 - rimT * rimT, 0.0)), 0.04);
    let reflUV = mouse - dir * 1.6;
    let reflOff = vec2<f32>(0.006 / aspect, 0.006);
    let reflection = (sampleSafe(reflUV + reflOff) + sampleSafe(reflUV - reflOff)
        + sampleSafe(reflUV + vec2<f32>(reflOff.x, -reflOff.y)) + sampleSafe(reflUV - vec2<f32>(reflOff.x, -reflOff.y))) * 0.25;
    tintedColor = mix(tintedColor, reflection * 0.85 + vec3<f32>(0.04), clamp(reflFresnel * 0.6, 0.0, 0.45) * mask);

    // Lens rim glow for glass edge highlight
    let rim = smoothstep(radius * 0.9, radius, dist) * mask * 0.2;
    var color = tintedColor + vec3<f32>(rim);

    // Central hotspot for bright specular core
    let core = gaussianMask(dist, radius * 0.25) * mask * 0.08;
    color = color + vec3<f32>(core);

    // Alpha: lens edge falloff * Fresnel reflectance
    let viewDir = normalize(uv - vec2<f32>(0.5));
    let lensNormal = normalize(uv - mouse);
    let cosTheta = abs(dot(viewDir, lensNormal));
    let fresnel = schlickFresnel(cosTheta, 0.04);
    let edgeFalloff = gaussianMask(dist, radius * 0.5) * mask;
    let alpha = mix(0.3, clamp(edgeFalloff * 0.8 + fresnel * 0.4 + rim * 0.6, 0.0, 1.0), mask);

    // Depth-aware attenuation: lens is more transparent on distant pixels
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let depthAlpha = alpha * mix(0.6, 1.0, 1.0 - depth * 0.5);
    let depthBlend = mix(0.3, 1.0, 1.0 - depth * 0.4);
    let finalColor = mix(baseColor, color, depthBlend * mask);

    // Time-based caustic micro-shimmer on the lens surface
    let time = u.config.x;
    let shimmer = sin(dist * 50.0 - time * 3.0) * 0.02 * mask;
    let shimmerColor = finalColor + vec3<f32>(shimmer);

    // Secondary inner ring for double-glass optic feel
    let innerRadius = radius * 0.55;
    let innerMask = smoothstep(innerRadius + softness * 0.5, innerRadius, dist);
    let innerRim = smoothstep(innerRadius * 0.85, innerRadius, dist) * innerMask * 0.12;
    let opticColor = shimmerColor + vec3<f32>(innerRim);

    // Chromatic darkening at lens perimeter for physical realism
    // ── Idea 4: cos^4 vignetting (§12.2A)
    // Illumination through the glass falls as the fourth power of the cosine
    // of the field angle. Lens Radius is that field. It multiplies the existing darkening.
    let cosField = sqrt(max(1.0 - zone * zone, 0.0));
    let cos4 = cosField * cosField * cosField * cosField;
    let edgeDarken = (1.0 - smoothstep(radius * 0.7, radius, dist) * 0.15) * mix(1.0, cos4, 0.35 * mask);
    let darkenedColor = opticColor * edgeDarken;

    // Additional bass-reactive pulse warps the lens edge slightly
    let bassPulse = sin(time * 6.0) * bass * 0.02 * mask;
    let pulsedColor = aces(max(darkenedColor + vec3<f32>(bassPulse), vec3<f32>(0.0)) * 0.8);

    // Final composite with all translucency layers
    textureStore(writeTexture, coords, vec4<f32>(pulsedColor, depthAlpha));

    // Preserve depth buffer for downstream effects
    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coords, vec4<f32>(d, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, vec4<f32>(mouse, focusDepth, -174.0 - 0.99 * fract(u.config.x / 8.0)));
}
