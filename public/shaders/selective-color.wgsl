// ═══════════════════════════════════════════════════════════════════
//  Voronoi Multi-Focal Selective
//  Category: image
//  Features: mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-16, 2026-11-09, 2026-12-06, 2026-12-07
//  Ideas: hue window around the pointer sample; mask contour on the island edge;
//         chroma-plane hue + saturation window with a 5-tap key (luminance independent);
//         mono-stock density-weighted grain (§12.2A) only in the removed-colour field;
//         hand-tint wash (soft misregistered chroma brush over the sharp mono luma, bass widens it);
//         split-toned mono stock (cool shadows / warm highlights, treble lifts the grain hiss);
//         hand-tint wash lingers (C read: island coverage and hue-window tint held in real time; the wash lifts off over ~0.35 s);
//         watercolour tide line (a pigment rim where the lifting wash dries)
//  A packing: A = state, not colour: (held island coverage H, frame clock = time mod 8 s, held hue-window tint K, tag -72.5);
//             C reads it back.
//             writeTexture = ACES display RGBA (unchanged packing); depth unchanged
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn hash22(p: vec2<f32>) -> vec2<f32> {
  return fract(sin(vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)))) * 43758.5453);
}
fn valueNoise2D(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i + vec2<f32>(0.0, 0.0)), hash12(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var v = 0.0; var a = 0.5;
  var rot = mat2x2<f32>(cos(0.5), sin(0.5), -sin(0.5), cos(0.5));
  var pos = p;
  for(var i: i32 = 0; i < octaves; i = i + 1) {
    v = v + a * valueNoise2D(pos);
    pos = rot * pos * 2.0 + 100.0;
    a = a * 0.5;
  }
  return v;
}
fn voronoi(uv: vec2<f32>, time: f32) -> vec2<f32> {
  let i = floor(uv);
  let f = fract(uv);
  var minDist = 1.0;
  var cellId = vec2<f32>(0.0);
  for(var y: i32 = -1; y <= 1; y = y + 1) {
    for(var x: i32 = -1; x <= 1; x = x + 1) {
      let neighbor = vec2<f32>(f32(x), f32(y));
      let point = neighbor + hash22(i + neighbor);
      let diff = point - f;
      let dist = length(diff);
      let closer = f32(dist < minDist);
      minDist = mix(minDist, dist, closer);
      cellId = mix(cellId, i + neighbor, closer);
    }
  }
  return vec2<f32>(minDist, hash12(cellId));
}
fn sdStar(p: vec2<f32>, points: f32, inner_r: f32, outer_r: f32) -> f32 {
  let angle = atan2(p.y, p.x);
  let sector = 3.14159265 / points;
  let a = fract(angle / (2.0 * sector)) * 2.0 * sector - sector;
  let r = mix(inner_r, outer_r, smoothstep(-0.1, 0.1, a));
  return length(p) - r;
}
fn sdHexagon(p: vec2<f32>, r: f32) -> f32 {
  let k = vec3<f32>(-0.8660254, 0.5, 0.57735027);
  let q = abs(p);
  let d = dot(k.xy, q);
  return max(d, q.y) - r * k.z;
}
fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn chromaticSplit(uv: vec2<f32>, offset: vec2<f32>) -> vec3<f32> {
  let r = textureSampleLevel(readTexture, u_sampler, uv + offset, 0.0).r;
  let g = textureSampleLevel(readTexture, u_sampler, uv, 0.0).g;
  let b = textureSampleLevel(readTexture, u_sampler, uv - offset, 0.0).b;
  return vec3<f32>(r, g, b);
}
fn depthSobel(uv: vec2<f32>, texel: vec2<f32>) -> f32 {
  let d00 = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(-texel.x, -texel.y), 0.0).r;
  let d10 = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>( texel.x, -texel.y), 0.0).r;
  let d01 = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>(-texel.x,  texel.y), 0.0).r;
  let d11 = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv + vec2<f32>( texel.x,  texel.y), 0.0).r;
  let dx = (d11 + d10) - (d01 + d00);
  let dy = (d11 + d01) - (d10 + d00);
  return clamp(length(vec2<f32>(dx, dy)) * 3.0, 0.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / resolution.y;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;

  let radius = u.zoom_params.x;
  let softness = max(u.zoom_params.y * 0.25, 0.001);
  let desatStrength = u.zoom_params.z;
  let feather = u.zoom_params.w;

  let color = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let gray = dot(color.rgb, vec3<f32>(0.299, 0.587, 0.114));
  let grayVec = vec3<f32>(gray);

  // 1. Voronoi-based multi-focal organic desaturation regions
  let vScale = mix(4.0, 14.0, radius);
  let vUV = uv * vScale + mouse * 3.0 + sin(time * 0.2) * 0.5;
  let voro = voronoi(vUV, time);
  let voroMask = smoothstep(0.45, 0.45 - softness, voro.x);

  // 2. Fractal noise masking for irregular organic shapes
  let fbmVal = fbm(uv * 5.0 + time * 0.15, 5);
  let fbmMask = smoothstep(0.35, 0.35 + softness, fbmVal);

  // 3. Polar coordinate angular sector reveals
  let centered = uv - mouse;
  let polarAngle = atan2(centered.y, centered.x);
  let sectorCount = mix(2.0, 10.0, feather);
  let sectorAngle = 6.2831853 / sectorCount;
  let sectorFrac = fract(polarAngle / sectorAngle);
  let polarMask = 1.0 - smoothstep(0.5 - softness * 0.5, 0.5 + softness * 0.5, abs(sectorFrac - 0.5));

  // 4. SDF shape library: hexagon ↔ star morph
  let sdfUV = centered * vec2<f32>(aspect, 1.0);
  let shapeSize = mix(0.12, 0.45, radius);
  let hexD = sdHexagon(sdfUV, shapeSize);
  let starD = sdStar(sdfUV, 5.0, shapeSize * 0.35, shapeSize);
  let shapeMorph = smoothstep(0.3, 0.7, feather * 2.0);
  let shapeD = mix(hexD, starD, shapeMorph);
  let shapeMask = 1.0 - smoothstep(0.0, softness * 2.0, shapeD);

  // 5. Wave propagation reveal from mouse click ripples
  var rippleMask = 0.0;
  let rippleCount = u32(u.config.y);
  let rpAspect = vec2<f32>(aspect, 1.0);
  for(var i: u32 = 0u; i < rippleCount && i < 50u; i = i + 1u) {
    let r = u.ripples[i];
    let rp = (r.xy - uv) * rpAspect;
    let dist = length(rp);
    let age = time - r.z;
    let wave = sin(dist * 35.0 - age * 6.0) * 0.5 + 0.5;
    let decay = exp(-age * 1.8);
    let localMask = wave * decay * smoothstep(0.6, 0.0, dist);
    rippleMask = max(rippleMask, localMask);
  }

  // Aggregate masks with organic blending
  let baseMask = max(max(voroMask, fbmMask * 0.6), max(polarMask, shapeMask));
  let combinedMask = clamp(baseMask + rippleMask, 0.0, 1.0);
  let edgeDist = abs(combinedMask - 0.5) * 2.0;
  let boundary = 1.0 - smoothstep(0.0, 0.25, edgeDist);

  // 6. Chromatic aberration reveal at desaturation boundaries
  let caOffset = boundary * softness * 0.025;
  let caColor = chromaticSplit(uv, vec2<f32>(caOffset, 0.0));

  // 7. Depth-aware edge detection via Sobel operator
  let texel = 1.0 / resolution;
  let edgeMag = depthSobel(uv, texel);

  // Idea 1 — hue window: islands keep the color under the pointer.
  // Idea 3 — the window is now measured in the chroma plane (hue angle + saturation), so a
  // shadow and a highlight of the same hue both pass, and the key is a 5-tap cross average
  // instead of one noisy texel. A neutral key falls back to HEAD's RGB distance.
  let m0 = clamp(mouse, vec2<f32>(0.0), vec2<f32>(1.0));
  let kp = 0.006;
  let key = (textureSampleLevel(readTexture, u_sampler, m0, 0.0).rgb
           + textureSampleLevel(readTexture, u_sampler, clamp(m0 + vec2<f32>(kp, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
           + textureSampleLevel(readTexture, u_sampler, clamp(m0 - vec2<f32>(kp, 0.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
           + textureSampleLevel(readTexture, u_sampler, clamp(m0 + vec2<f32>(0.0, kp), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb
           + textureSampleLevel(readTexture, u_sampler, clamp(m0 - vec2<f32>(0.0, kp), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb) * 0.2;
  let rgbGate = 1.0 - smoothstep(0.08, 0.38, length(color.rgb - key));
  let keyChroma = key - vec3<f32>(dot(key, vec3<f32>(0.299, 0.587, 0.114)));
  let pixChroma = color.rgb - grayVec;
  let lenK = length(keyChroma);
  let lenC = length(pixChroma);
  let cosSim = dot(pixChroma, keyChroma) / max(lenC * lenK, 1e-4);
  let satWindow = mix(0.6, 1.0, smoothstep(0.15, 0.5, lenC / max(lenK, 1e-3)));
  let chromaGate = smoothstep(0.74, 0.97, cosSim) * smoothstep(0.015, 0.07, lenC) * satWindow;
  let hueGate = mix(rgbGate, chromaGate, smoothstep(0.03, 0.10, lenK));
  // Audio (plasmaBuffer[0] only): bass widens the colourist's brush, treble lifts the grain. Bounded.
  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
  // ── Idea 6: split-toned mono stock ──
  // Everything that loses colour lands on a toned silver print, not neutral gray: shadows
  // lean to a cool selenium blue-black, highlights to a warm paper sepia. Luma preserved.
  let toneT = clamp(gray, 0.0, 1.0);
  let toneTint = mix(vec3<f32>(-0.03, -0.004, 0.05), vec3<f32>(0.055, 0.012, -0.055), smoothstep(0.2, 0.8, toneT));
  let tonedGray = max(grayVec + toneTint * (4.0 * toneT * (1.0 - toneT) + 0.3), vec3<f32>(0.0));
  // ── Idea 5: hand-tint wash ──
  // Inside the islands the colour is a colourist's wash over the mono print: chroma comes from
  // a soft 4-tap brush on a slightly misregistered plate, luma stays the sharp photo, so the
  // tint softly overruns fine edges. Brush width follows Edge Softness; bass widens it.
  let brush = 0.006 + softness * 0.12 + 0.006 * audio.x;
  let plate = uv + vec2<f32>(0.003, -0.002);
  let washRGB = (textureSampleLevel(readTexture, u_sampler, plate + vec2<f32>(brush, brush * aspect), 0.0).rgb
               + textureSampleLevel(readTexture, u_sampler, plate + vec2<f32>(-brush, brush * aspect), 0.0).rgb
               + textureSampleLevel(readTexture, u_sampler, plate + vec2<f32>(brush, -brush * aspect), 0.0).rgb
               + textureSampleLevel(readTexture, u_sampler, plate - vec2<f32>(brush, brush * aspect), 0.0).rgb) * 0.25;
  let washChroma = washRGB - vec3<f32>(dot(washRGB, vec3<f32>(0.299, 0.587, 0.114)));
  let caChroma = caColor - vec3<f32>(dot(caColor, vec3<f32>(0.299, 0.587, 0.114)));
  let tinted = max(caColor + (washChroma - caChroma) * 0.6, vec3<f32>(0.0));
  // ── Idea 7: hand-tint wash lingers (THE READ) ──
  // A colourist's dye does not vanish the instant the brush moves on: the wash lifts off the
  // print over ~0.35 s. C holds last frame's wash state (not colour; tag -72.5, frame clock in
  // A.y): the island coverage H (A.x) and the hue-window tint weight K (A.z), each held as
  // max(now, prev * exp(-dt / 0.35 s)) in real time. When the pointer's key hue moves to other
  // pixels, or an island drifts on, the tint lingers and lifts off instead of snapping to the
  // print. The lingering wash is THIS frame's tint path (no colour is reused: a still frame
  // cannot smear). Zero C / another effect's C / a stale clock -> held = now: frame 1 is HEAD.
  let prevWash = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
  let clockNow = time - 8.0 * floor(time / 8.0);
  let dtWash = fract((time - prevWash.y) / 8.0) * 8.0;
  let washOk = prevWash.w <= -72.0 && prevWash.w > -73.0 && dtWash <= 0.5;
  let washDecay = select(0.0, exp(-dtWash / 0.35), washOk);
  let tintNow = mix(0.25, 1.0, hueGate);
  let heldWash = max(combinedMask, clamp(prevWash.x, 0.0, 1.0) * washDecay);
  let heldTint = max(tintNow, clamp(prevWash.z, 0.0, 1.0) * washDecay);
  let lingerWash = max(heldWash * 0.75 - combinedMask, 0.0);
  let lingerTint = max(heldTint * 0.75 - tintNow, 0.0);
  let selective = mix(tonedGray, tinted, tintNow + lingerTint);
  let desatColor = mix(caColor, tonedGray, desatStrength);
  var finalRGB = mix(desatColor, selective, combinedMask + lingerWash);
  // ── Idea 8: watercolour tide line ──
  // As the lifted wash dries its pigment gathers at the drying edge: a thin darker rim on the
  // fading band, tracing where the wash edge was a moment ago.
  let linger = max(lingerWash, lingerTint * combinedMask);
  let tide = smoothstep(0.06, 0.12, linger) * (1.0 - smoothstep(0.16, 0.28, linger));
  finalRGB = finalRGB * mix(vec3<f32>(1.0), vec3<f32>(0.80, 0.76, 0.70), tide * 0.6);
  // Idea 4 — mono-stock grain (§12.2A density-weighted grain) in the removed-colour field only.
  // Film grain peaks in the midtones and vanishes in clear base and dense shadow; it runs at
  // film cadence (24 fps, the one place a quantised seed is native) and stays out of the
  // colour islands, which read as clean digital against it.
  let grainLuma = clamp(dot(finalRGB, vec3<f32>(0.299, 0.587, 0.114)), 0.0, 1.0);
  let grainDensity = sqrt(max(grainLuma * (1.0 - grainLuma), 0.0)) * 2.0;
  let filmFrame = floor(time * 24.0);
  let grainNoise = hash12(vec2<f32>(global_id.xy) + vec2<f32>(filmFrame * 13.7, filmFrame * 7.1)) - 0.5;
  let removedColour = (1.0 - min(combinedMask + lingerWash, 1.0)) * desatStrength;
  finalRGB += vec3<f32>(grainNoise) * 0.14 * (1.0 + 0.6 * audio.z) * grainDensity * removedColour;
  // Idea 2 — mask contour.
  finalRGB = mix(finalRGB, finalRGB * vec3<f32>(0.32, 0.30, 0.27), boundary * 0.85);
  let edgeTint = vec3<f32>(1.0, 0.92, 0.75) * edgeMag * combinedMask * 0.4;
  let finalAlpha = clamp(mix(color.a * (1.0 - desatStrength * 0.2), color.a, combinedMask) + boundary * 0.15, 0.0, 1.0);
  let display = aces(max(finalRGB + edgeTint, vec3<f32>(0.0)));
  let finalColor = vec4<f32>(display, finalAlpha);
  let pixel = vec2<i32>(global_id.xy);

  textureStore(writeTexture, pixel, finalColor);
  textureStore(dataTextureA, pixel, vec4<f32>(heldWash, clockNow, heldTint, -72.5));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
