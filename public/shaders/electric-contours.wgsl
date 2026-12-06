// ═══════════════════════════════════════════════════════════════════
//  Electric Contours — Batch 60 upgrade
//  Category: visual-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba, field-line-tracing,
//            equipotential-surfaces, dielectric-polarization, corona-discharge,
//            click-spark-charges, held-charge, fft-band-arcs, treble-sparkle
//  Complexity: Very High
//  Upgraded: 2026-08-23, 2026-11-02, 2026-12-06
//  Ideas: electrode discs; dielectric polarization; potential-sign tint; primary lines of force
//
//  A packing CHOICE: field diagnostics (not display duplicate).
//    R = potential (scaled), G = field magnitude, B = edge+spark mix,
//    A = dielectric/corona energy. Display writeTexture is ACES-tonemapped;
//    A stores raw diagnostics (never tonemapped). B unused. No extraBuffer writes.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn luminance(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn potentialAt(uv: vec2<f32>, charges: vec4<f32>, mouseCharge: f32, mousePos: vec2<f32>) -> f32 {
  let c1 = uv - vec2<f32>(0.35, 0.5);
  let c2 = uv - vec2<f32>(0.65, 0.5);
  let c3 = uv - mousePos;
  let r1 = length(c1) + 0.001;
  let r2 = length(c2) + 0.001;
  let r3 = length(c3) + 0.001;
  return charges.x / r1 + charges.y / r2 + mouseCharge / r3;
}

fn fieldAt(uv: vec2<f32>, charges: vec4<f32>, mouseCharge: f32, mousePos: vec2<f32>) -> vec2<f32> {
  let eps = 0.005;
  let p0 = potentialAt(uv, charges, mouseCharge, mousePos);
  let px = potentialAt(uv + vec2<f32>(eps, 0.0), charges, mouseCharge, mousePos);
  let py = potentialAt(uv + vec2<f32>(0.0, eps), charges, mouseCharge, mousePos);
  return -vec2<f32>(px - p0, py - p0) / eps;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / max(resolution.y, 1.0);
  let mouse_uv = u.zoom_config.yz;
  let time = u.config.x;
  let held = f32(u.zoom_config.w > 0.5);

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  // Rescue: plasmaBuffer[2..] does not exist. The arcs were reading zero.
  let band1 = mids;
  let band4 = treble;
  let band6 = clamp(mids * 0.5 + treble, 0.0, 1.0);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let edge_threshold_base = u.zoom_params.x * 0.5;
  let glow_multiplier = mix(0.0, 2.0, u.zoom_params.y) * (1.0 + bass * 0.35);
  let field_density = u.zoom_params.z * (1.0 + (1.0 - depth) * 0.5);
  let audio_spark = u.zoom_params.w * (1.0 + mids * 0.5 + treble * 0.35);

  let texel = 1.0 / resolution;
  let c00 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(-1.0, -1.0), 0.0).rgb);
  let c10 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(0.0, -1.0), 0.0).rgb);
  let c20 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(1.0, -1.0), 0.0).rgb);
  let c01 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(-1.0, 0.0), 0.0).rgb);
  let c21 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(1.0, 0.0), 0.0).rgb);
  let c02 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(-1.0, 1.0), 0.0).rgb);
  let c12 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(0.0, 1.0), 0.0).rgb);
  let c22 = luminance(textureSampleLevel(readTexture, u_sampler, uv + texel * vec2<f32>(1.0, 1.0), 0.0).rgb);

  let sx = -1.0 * c00 - 2.0 * c10 - 1.0 * c20 + 1.0 * c02 + 2.0 * c12 + 1.0 * c22;
  let sy = -1.0 * c00 - 2.0 * c01 - 1.0 * c02 + 1.0 * c20 + 2.0 * c21 + 1.0 * c22;
  let edge = sqrt(sx * sx + sy * sy);

  let q1 = 0.5 + bass * 0.3 + band1 * 0.15;
  let q2 = -0.5 - bass * 0.2 - band6 * 0.12;
  // Held boosts live mouse charge; hover keeps a weak probe charge.
  var mouseCharge = select(0.25 + treble * 0.15, 1.15 + bass * 0.55, held > 0.5);

  // Cap click sparks as temporary charges from ripple history.
  var sparkCharge = 0.0;
  var sparkField = vec2<f32>(0.0);
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri++) {
    let r = u.ripples[ri];
    let elapsed = time - r.z;
    if (elapsed > 0.0 && elapsed < 2.2) {
      let age = elapsed / 2.2;
      let q = (0.85 + mids * 0.4) * exp(-elapsed * 1.6) * (1.0 - age);
      let delta = uv - r.xy;
      let rr = length(delta * vec2<f32>(aspect, 1.0)) + 0.001;
      sparkCharge += q / rr;
      sparkField += -delta * (q / (rr * rr));
    }
  }

  let charges = vec4<f32>(q1, q2, 0.0, 0.0);
  let pot = potentialAt(uv, charges, mouseCharge, mouse_uv) + sparkCharge;
  let eField = fieldAt(uv, charges, mouseCharge, mouse_uv) + sparkField;
  let fieldMag = length(eField);

  let equipotential = abs(sin(pot * field_density * 8.0));
  let fieldLine = abs(sin(atan2(eField.y, eField.x) * field_density * 5.0 + time * 2.0));

  // FFT band arcs — angular spokes modulated by mid/high bins.
  let angle = atan2(eField.y, eField.x);
  // Rescue: audio adds phase. It does not scale absolute time.
  let arcA = abs(sin(angle * (6.0 + band4 * 4.0) + time * 3.0 + mids * 1.5));
  let arcB = abs(sin(angle * (11.0 + band1 * 5.0) - time * 2.2 - treble * 1.2));
  let bandArcs = pow(arcA * arcB, 2.0) * fieldMag * (0.08 + band4 * 0.12);

  let dist = distance(uv * vec2<f32>(aspect, 1.0), mouse_uv * vec2<f32>(aspect, 1.0));
  let mouse_influence = smoothstep(0.5, 0.0, dist);

  let noise = hash12(uv * 50.0 + vec2<f32>(time * 2.0));
  let spark = smoothstep(0.9, 1.0, noise * mouse_influence * mix(0.0, 10.0, audio_spark));
  // Treble sparkle — high-frequency grain along strong field / edges.
  let sparkle = smoothstep(0.82, 1.0, hash12(uv * 120.0 + vec2<f32>(time * 9.0, treble)))
              * treble * (0.35 + fieldMag * 0.08 + edge * 0.4);

  let base_color = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  let color_a = vec3<f32>(0.1, 0.85, 1.0);
  let color_b = vec3<f32>(1.0, 0.15, 0.85);
  let dielectric = mix(vec3<f32>(0.8, 1.0, 0.6), vec3<f32>(1.0, 0.6, 0.4), mids);
  let mix_factor = 0.5 + 0.5 * sin(time * 3.0 + dist * 10.0 + bass * 2.0);
  // ── Idea: potential-sign tint ──
  // The dipole is already in `pot`. Positive half goes blue, negative half warm.
  // The old cyan/magenta mix stays in the other 38%.
  let pol = clamp(pot * 1.4, -1.0, 1.0);
  let polColor = mix(vec3<f32>(1.0, 0.42, 0.18), vec3<f32>(0.28, 0.62, 1.0), pol * 0.5 + 0.5);
  let edge_color = mix(mix(color_a, color_b, mix_factor), polColor, 0.62);

  let final_edge = smoothstep(edge_threshold_base, edge_threshold_base + 0.3, edge);
  let field_contrib_raw = (equipotential * 0.4 + fieldLine * 0.6) * fieldMag * 0.1 + bandArcs;
  // ── Idea 1: electrode discs ──
  // The 1/r wells are point charges. A metal cap stops the zebra at the electrode.
  let disc1 = smoothstep(0.018, 0.0, length(uv - vec2<f32>(0.35, 0.5)));
  let disc2 = smoothstep(0.018, 0.0, length(uv - vec2<f32>(0.65, 0.5)));
  let disc3 = smoothstep(0.016, 0.0, dist) * (0.4 + held * 0.6);
  let electrode = max(disc1, max(disc2, disc3));
  let field_contrib = field_contrib_raw * (1.0 - electrode);
  // ── Idea: primary lines of force ──
  // Integer angular count so sin(nθ) is continuous across the atan2 cut.
  // Thinner and brighter than the dense fieldLine fill.
  let nPrim = 4.0 + floor(field_density * 6.0);
  let primary = pow(abs(sin(angle * nPrim)), 12.0) * (1.0 - electrode);

  let plasma_glow = edge_color * glow_multiplier * (final_edge + field_contrib);
  // Corona bloom packets — soft anisotropic flares on high |E|.
  let coronaCore = smoothstep(2.0, 6.0, fieldMag);
  let packet = smoothstep(0.12, 0.0, abs(fract(dot(uv, normalize(eField + vec2<f32>(0.001))) * 14.0 - time * 2.4 - bass * 1.6) - 0.5));
  let corona = vec3<f32>(1.0, 0.9, 0.7) * coronaCore * (spark * 2.0 + packet * 1.4 + sparkCharge * 0.35);
  let coronaBloom = corona * (0.55 + held * 0.25) + vec3<f32>(0.7, 0.85, 1.0) * sparkle;

  let result = mix(base_color.rgb * 0.2, plasma_glow + corona, clamp(final_edge + field_contrib * 0.5, 0.0, 1.0));
  let dielectric_shift = dielectric * field_contrib * 0.3 * depth;
  let glow = mouse_influence * 0.3 * edge_color * glow_multiplier * select(1.0, 1.45, held > 0.5);
  // ── Idea 2: dielectric polarization ──
  // The photo edge lights where its normal lines up with E. Same dielectric tint as the field.
  let gradLen = max(length(vec2<f32>(sx, sy)), 1e-4);
  let align = abs(dot(vec2<f32>(sx, sy), eField)) / max(gradLen * max(fieldMag, 1e-4), 1e-4);
  let polar = align * final_edge * clamp(fieldMag * 0.12, 0.0, 1.0);
  let final_rgb = result + glow + dielectric_shift + coronaBloom * 0.65 + bandArcs * edge_color * (1.0 - electrode)
    + dielectric * polar * 0.55
    + vec3<f32>(0.82, 0.9, 1.0) * electrode * (0.35 + glow_multiplier * 0.2)
    + polColor * primary * (0.5 + glow_multiplier * 0.28);

  let bloom = corona * 0.5 + vec3<f32>(spark) * edge_color + sparkle * vec3<f32>(1.0, 0.95, 0.8);
  let tonemapped = acesToneMap(final_rgb + bloom);

  let fieldLineDensity = clamp(fieldMag * 0.15 + final_edge * 0.5, 0.0, 1.0);
  let dielectricDisplacement = clamp(field_contrib * 2.0, 0.0, 1.0);
  let alpha = clamp(fieldLineDensity * dielectricDisplacement * depth + spark + sparkle * 0.5 + mouse_influence * 0.15 + base_color.a * 0.2, 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(tonemapped, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));

  // Raw field diagnostics into A (un-tonemapped).
  let diagR = clamp(pot * 0.15 + 0.5, 0.0, 1.0);
  let diagG = clamp(fieldMag * 0.12, 0.0, 1.0);
  let diagB = clamp(final_edge + spark * 0.5 + sparkle, 0.0, 1.0);
  let diagA = clamp(dielectricDisplacement + coronaCore * 0.4 + sparkCharge * 0.2, 0.0, 1.0);
  textureStore(dataTextureA, coord, vec4<f32>(diagR, diagG, diagB, diagA));
}
