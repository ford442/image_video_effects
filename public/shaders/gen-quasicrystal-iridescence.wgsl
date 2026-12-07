// ═══════════════════════════════════════════════════════════════════
//  Quasicrystal Iridescence
//  Category: advanced-hybrid
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Very High
//  Created: 2026-04-18
//  Upgraded: 2026-09-15, 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: phason strain along k-perp; Ammann lattice lines from the n-fold sum; gravity drainage of the film (thin top, thick bottom); black-film fade below ~140 nm. REPAIR: the thin-film mix weight was <= 0.0017 at HEAD (film invisible); now a 25 % base layer rising to 85 % at the edge; STM-style relief (the analytic gradient of the density sum lights the metal, specular beads on the n-fold sites, the lamp follows the held pointer); Penrose inflation (supertile edges at 1/phi scale, engraved dark-bronze seams with a bright shoulder). REPAIR: the film mean was orange-yellow (a flat spectrum mapped to (0.51, 0.38, 0.24) and the film could not reach blue), now hue-balanced at the same brightness; the held-pointer film bump is round (aspect corrected); viscous film healing (C read: the pressed film dimple is held per texel and heals in real time, ~0.45 s, so a drag leaves a thinned trough that heals from black film back through the interference colours, and a release fades instead of snapping); Fibonacci terrace steps (STM step edges at two iso-levels of the density sum in golden-ratio spacing, lit toward the lamp)
//  A packing: A = state, not colour: (film dimple depth D 0..1, frame clock = time mod 8 s, 0, tag -74.5 in (-75,-74]); C reads it back.
//             writeTexture = ACES display RGBA (alpha = coverage mix), unchanged; depth unchanged
// ═══════════════════════════════════════════════════════════════════
//  Penrose tiling-inspired patterns with 5-fold symmetry enhanced by
//  thin-film iridescence. Quasicrystal depth drives film thickness,
//  producing soap-bubble spectral colors across the aperiodic tiling.

#include "_prelude.wgsl"
// zoom_params: x=Symmetry, y=Pattern Density, z=Color Cycle, w=Projection Angle

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 1 — phason: offset each wavevector along its perpendicular.
fn quasicrystal(uv: vec2<f32>, n: i32, t: f32, angle: f32, phason: f32) -> f32 {
  var value = 0.0;
  let pi = 3.14159265359;
  for (var i: i32 = 0; i < n; i++) {
    let theta = angle + pi * 2.0 * f32(i) / f32(n);
    let k = vec2<f32>(cos(theta), sin(theta));
    let kPerp = vec2<f32>(-k.y, k.x);
    let q = uv + kPerp * phason * (f32(i) - f32(n) * 0.5);
    value += cos(dot(q, k) * 10.0 + t);
  }
  return value / f32(n);
}

// Idea 3 helper: the same wave sum with its analytic gradient d/d(uv) = -10 * sum(sin * k) / n (xyz = value, d/dx, d/dy).
fn quasicrystalG(uv: vec2<f32>, n: i32, t: f32, angle: f32, phason: f32) -> vec3<f32> {
  var value = 0.0;
  var grad = vec2<f32>(0.0);
  let pi = 3.14159265359;
  for (var i: i32 = 0; i < n; i++) {
    let theta = angle + pi * 2.0 * f32(i) / f32(n);
    let k = vec2<f32>(cos(theta), sin(theta));
    let kPerp = vec2<f32>(-k.y, k.x);
    let q = uv + kPerp * phason * (f32(i) - f32(n) * 0.5);
    let ph = dot(q, k) * 10.0 + t;
    value += cos(ph);
    grad -= k * sin(ph);
  }
  return vec3<f32>(value / f32(n), grad * (10.0 / f32(n)));
}

fn rot2(a: f32) -> mat2x2<f32> {
  let s = sin(a);
  let c = cos(a);
  return mat2x2<f32>(c, -s, s, c);
}

fn wavelengthToRGB(lambda: f32) -> vec3<f32> {
  let t = clamp((lambda - 380.0) / (700.0 - 380.0), 0.0, 1.0);
  let r = smoothstep(0.5, 0.85, t) + smoothstep(0.0, 0.2, t) * 0.2;
  let g = 1.0 - abs(t - 0.45) * 2.5;
  let b = 1.0 - smoothstep(0.0, 0.45, t);
  return max(vec3<f32>(r, g, b), vec3<f32>(0.0));
}

fn thinFilmColor(thicknessNm: f32, cosTheta: f32, filmIOR: f32) -> vec3<f32> {
  let sinTheta_t = sqrt(max(1.0 - cosTheta * cosTheta, 0.0)) / filmIOR;
  let cosTheta_t = sqrt(max(1.0 - sinTheta_t * sinTheta_t, 0.0));
  let opd = 2.0 * filmIOR * thicknessNm * cosTheta_t;
  var color = vec3<f32>(0.0);
  var sampleCount = 0.0;
  for (var lambda = 380.0; lambda <= 700.0; lambda = lambda + 20.0) {
    let phase = opd / lambda;
    // 2026-11 Idea 2: black film. Below ~lambda/4 the two reflections cancel, so a film thinner than ~140 nm
    // goes dark (smoothstep 40 -> 140 nm) instead of staying bright as HEAD's cos^2 does at zero thickness.
    let interference = (cos(phase * 6.28318530718) * 0.5 + 0.5) * smoothstep(40.0, 140.0, thicknessNm);
    color += wavelengthToRGB(lambda) * interference;
    sampleCount = sampleCount + 1.0;
  }
  // REPAIR: hue balance. The 17 samples of a FLAT spectrum sum to (0.511, 0.377, 0.241) through wavelengthToRGB, so the film
  // was tinted orange-yellow and could not reach blue (0 % blue-dominant pixels at the defaults). This scales each channel by
  // mean / flat-spectrum response, so equal interference is neutral grey and the hue comes from the interference alone. The
  // film's average brightness is unchanged on purpose. (A full energy normalisation, x(1.96, 2.65, 4.15), would also lift
  // the film's ~0.4 ceiling to white, but at the 0.35-0.9 um thicknesses used here it washes the frame silver: left as an
  // open call, see NOTES.) vec3(1.0) restores HEAD.
  return color / max(sampleCount, 1.0) * vec3<f32>(0.737, 0.998, 1.560);
}

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) { return; }
  let uv = vec2<f32>(global_id.xy) / resolution;
  let t = u.config.x;
  let coord = vec2<i32>(global_id.xy);

  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  let symmetry = i32(mix(5.0, 13.0, u.zoom_params.x));
  let patternDensity = mix(3.0, 15.0, u.zoom_params.y);
  let colorCycle = u.zoom_params.z;
  let projAngle = mix(0.0, 6.28318, u.zoom_params.w);

  let aspect = resolution.x / max(resolution.y, 1.0);
  var p = (uv - 0.5) * vec2<f32>(aspect, 1.0) * patternDensity;
  p = rot2(t * 0.05 + projAngle) * p;

  let phason = 0.08 * sin(t * 0.17 + mids * 1.4);
  let qcG = quasicrystalG(p, symmetry, t * 0.2, projAngle, phason);
  let qc = qcG.x;
  let threshold = 0.2;
  let pattern = smoothstep(-threshold, threshold, qc);

  let qc2 = quasicrystal(p * 1.5 + 0.5, symmetry, t * 0.15, projAngle + 0.1, phason * 0.7);
  let pattern2 = smoothstep(-threshold * 0.5, threshold * 0.5, qc2);

  // HEAD dual-maps the same sliders onto film (keep verbatim).
  let filmThicknessBase = mix(200.0, 800.0, u.zoom_params.x) * (1.0 + bass * 0.25);
  let filmIOR = mix(1.2, 2.4, u.zoom_params.y);
  let intensity = mix(0.3, 1.5, u.zoom_params.z);
  let turbulence = mix(0.0, 1.0, u.zoom_params.w);

  let toCenter = uv - vec2<f32>(0.5);
  let dist = length(toCenter);
  let cosTheta = sqrt(max(1.0 - dist * dist * 0.5, 0.01));

  let noiseVal = hash12(uv * 12.0 + t * 0.1) * 0.5 + hash12(uv * 25.0 - t * 0.15) * 0.25;

  let depth = pattern * 0.5 + pattern2 * 0.3;
  // 2026-11 Idea 1: gravity drainage. A soap film drains, so it is thin at the top and thick at the bottom
  // (uv.y = 0 is the top of the frame): thickness x mix(0.72, 1.28, uv.y).
  var thickness = filmThicknessBase * (0.7 + depth * 0.6 + noiseVal * turbulence) * mix(0.72, 1.28, uv.y);

  let mousePos = u.zoom_config.yz;
  let isMouseDown = u.zoom_config.w > 0.5;
  let mouseDist = length((uv - mousePos) * vec2<f32>(aspect, 1.0));  // REPAIR: round, not 1.78x wider than tall
  let mouseInfluence = exp(-mouseDist * mouseDist * 800.0) * select(0.0, 1.0, isMouseDown);
  // ── Idea 5: viscous film healing (THE READ) ───────────────────────
  // A pressed soap film does not spring flat when the press lifts: the viscous film heals over ~0.45 s, and its
  // interference rings keep ringing while they flatten. The dimple depth D is held per texel in A (state, not
  // colour): D = max(press now, D_prev * exp(-dt / 0.45 s)), dt from the frame clock in A.y, so it heals in real
  // time at any frame rate. A drag leaves a healing trough along its path. Zero C, another effect's C (tag outside
  // (-75,-74]) or a stale clock start at the press now: frame 1 is HEAD. No colour is reused: nothing can smear.
  let prevFilm = textureLoad(dataTextureC, coord, 0);
  let clockNow = t - 8.0 * floor(t / 8.0);
  let dtFilm = fract((t - prevFilm.y) / 8.0) * 8.0;
  let filmOk = prevFilm.w <= -74.0 && prevFilm.w > -75.0 && dtFilm <= 0.5;
  let dimple = max(mouseInfluence, select(0.0, clamp(prevFilm.x, 0.0, 1.0), filmOk) * exp(-dtFilm / 0.45));
  thickness += dimple * 300.0 * sin(t * 3.0 + mouseDist * 30.0);
  // The healing part (held minus pressed now) is film that was stretched thin: it reads as black film and climbs
  // back through the interference orders as it thickens again.
  let filmHeal = max(dimple - mouseInfluence, 0.0);
  thickness *= 1.0 - 0.85 * filmHeal;

  let iridescent = thinFilmColor(thickness, cosTheta, filmIOR) * intensity;

  // Repair (floor): HEAD mixed the film in with weight fresnel * 0.7 where fresnel = (1 - cosTheta)^3 and cosTheta =
  // sqrt(1 - dist^2 / 2) never drops below 0.87, so the weight was at most 0.0017 across the frame: the thin-film
  // colour this shader is named for was invisible (and so would be the two ideas below). The viewing angle now
  // reaches grazing at the frame edge (cos = sqrt(1 - 2 dist^2)), and the film is a 25 % base layer rising toward
  // the edge (max 0.85). cosTheta for the film's optical path difference is unchanged.
  let cosThetaWide = sqrt(max(1.0 - dist * dist * 2.0, 0.02));
  let fresnel = pow(1.0 - cosThetaWide, 3.0);
  // Idea 5: the stretched, healing film stands proud of the metal, so it dominates where it is healing.
  let filmWeight = clamp(0.25 + 0.55 * fresnel + 0.6 * filmHeal, 0.0, 0.85);

  let m = fract(qc + qc2 + t * colorCycle * 0.05);
  let gold = vec3<f32>(1.0, 0.84, 0.0);
  let silver = vec3<f32>(0.75, 0.75, 0.75);
  let bronze = vec3<f32>(0.8, 0.5, 0.2);
  var baseCol = mix(gold, silver, clamp(m * 3.0, 0.0, 1.0));
  baseCol = mix(baseCol, mix(silver, bronze, clamp((m - 0.33) * 3.0, 0.0, 1.0)), step(0.33, m));
  baseCol = mix(baseCol, mix(bronze, gold, clamp((m - 0.66) * 3.0, 0.0, 1.0)), step(0.66, m));

  let edge = abs(qc);
  let edgeMask = smoothstep(0.05, 0.0, edge);
  baseCol = baseCol + vec3<f32>(1.0, 0.95, 0.8) * edgeMask * 0.4;

  var outColor = mix(baseCol, iridescent, filmWeight);

  // ── Idea 3: STM-style relief ──────────────────────────────────────
  // A quasicrystal surface is read as a topograph (STM images are shaded as height maps). The sum's own slope is the
  // surface normal: d(qc)/dp from quasicrystalG, no extra taps. One lamp sits upper left; the held pointer drags it.
  let lamp = select(vec2<f32>(0.28, 0.22), mousePos, isMouseDown);
  let Lv = normalize(vec3<f32>((lamp - uv) * vec2<f32>(aspect, 1.0), 0.55));
  let N = normalize(vec3<f32>(-qcG.yz * 0.12, 1.0));
  let Hv = normalize(Lv + vec3<f32>(0.0, 0.0, 1.0));
  let reliefShade = clamp(1.0 + 1.1 * (dot(N, Lv) - Lv.z), 0.55, 1.45);
  // sites where (almost) all n phases align are the n-fold centres of the tiling: they get a bead of light
  let site = smoothstep(0.55, 0.9, qc);
  let reliefSpec = pow(max(dot(N, Hv), 0.0), 60.0) * 0.5 + site * site * 0.35;
  outColor = outColor * reliefShade + vec3<f32>(1.0, 0.93, 0.74) * reliefSpec;

  // ── Idea 4: Penrose inflation ─────────────────────────────────────
  // Penrose tilings are defined by inflation: the same tiling reappears at the golden-ratio scale (supertiles). HEAD has
  // the fine level and a 1.5x level; this adds the 1/phi level and draws its zero set as an engraved dark-bronze seam with
  // a bright shoulder. |qcS| / |grad qcS| is the distance to the contour in p units, so the seam has constant width.
  let qcS = quasicrystalG(p * 0.618034 + vec2<f32>(0.37, -0.21), symmetry, t * 0.12, projAngle + 0.05, phason * 0.6);
  let seamDist = abs(qcS.x) / max(length(qcS.yz) * 0.618034, 0.05);
  let seamW = max(0.042, 1.3 * patternDensity / resolution.y);   // at least ~1.3 px wide at any size (p units per pixel = density / height)
  let seam = smoothstep(seamW, seamW * 0.29, seamDist);
  let shoulder = smoothstep(seamW * 4.3, seamW * 1.2, seamDist) - seam;
  outColor = mix(outColor, vec3<f32>(0.16, 0.09, 0.04), seam * 0.65) + vec3<f32>(1.0, 0.93, 0.72) * shoulder * 0.14;

  // ── Idea 6: Fibonacci terrace steps (STM) ─────────────────────────
  // STM images of five-fold quasicrystal surfaces show flat terraces separated by step edges whose heights come in
  // the golden ratio (S and L = phi * S). Two iso-levels of the density sum, qc = 0.30 and 0.30 * phi, are drawn as
  // constant-width step edges (|qc - L| / |grad qc| = distance in p units): lit on the side that faces the lamp,
  // shadowed on the far side. Reuses Idea 3's analytic gradient and lamp: no new taps.
  let gradLen = max(length(qcG.yz), 0.05);
  let lampSide = dot(normalize(qcG.yz + vec2<f32>(1e-5)), normalize((lamp - uv) * vec2<f32>(aspect, 1.0) + vec2<f32>(1e-5)));
  var terrace = 0.0;
  for (var s: i32 = 0; s < 2; s = s + 1) {
    let level = 0.30 * select(1.0, 1.618034, s == 1);
    terrace = terrace + smoothstep(seamW * 0.9, seamW * 0.2, abs(qc - level) / gradLen);
  }
  outColor = outColor * (1.0 - 0.45 * terrace * max(-lampSide, 0.0)) + vec3<f32>(1.0, 0.95, 0.8) * terrace * max(lampSide, 0.0) * 0.3;

  // Idea 2 — Ammann lattice lines perpendicular to each k.
  var ammann = 0.0;
  let pi = 3.14159265359;
  for (var i: i32 = 0; i < symmetry; i++) {
    let theta = projAngle + pi * 2.0 * f32(i) / f32(symmetry);
    let k = vec2<f32>(cos(theta), sin(theta));
    let stripes = abs(fract(dot(p, k) * 2.4 + phason * 0.5) - 0.5);
    ammann += smoothstep(0.07, 0.0, stripes);
  }
  ammann = ammann / max(f32(symmetry), 1.0);
  outColor = outColor + vec3<f32>(1.0, 0.96, 0.82) * ammann * (0.12 + treble * 0.18);

  let shimmer = sin(p.x * 20.0 + t) * sin(p.y * 20.0 + t * 1.3);
  outColor = outColor + vec3<f32>(0.1) * shimmer * 0.05;

  let mapped = acesToneMap(outColor * (1.05 + bass * 0.08));
  let vignette = 1.0 - length(uv - 0.5) * 0.5;
  let finalRGB = mapped * vignette;
  let alpha = clamp(edgeMask * 0.45 + fresnel * 0.35 + ammann * 0.2 + depth * 0.15 + seam * 0.2, 0.05, 1.0);
  let outCol = vec4<f32>(finalRGB, alpha);

  textureStore(writeTexture, coord, outCol);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(dimple, clockNow, 0.0, -74.5));
}
