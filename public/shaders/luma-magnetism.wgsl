// ═══════════════════════════════════════════════════════════════════
//  Luma Magnetism
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-05, 2026-10-26, 2026-12-06, 2026-12-07
//  Ideas: bidirectional RK2 streamlines; filings clump; held luma-signed pole; contrast pile; cancellation seam; Bloch wall; Barkhausen twitch; remanent filings print; needle grains
//  A packing: STATE (C = last frame's A): r = held filings coverage (remanence), g = 0,
//             b = frame clock (time mod 8 s), a = -108.5 validity tag (band (-109,-108]).
//             writeTexture keeps ACES display RGBA + HEAD alpha.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=FieldStrength, y=Radius, z=FilamentDensity, w=DepthLayer

const PI: f32 = 3.141592653589793;

// Per-invocation field setup shared by every streamline step
var<private> gAspect: f32 = 1.0;
var<private> gPole: f32 = 0.0;      // 0 = curl swirl, ±1 = radial source / sink

// ═══ CHUNK: aces_tonemap (standard) ═══
fn aces_tonemap(x: vec3<f32>) -> vec3<f32> {
  let a = x * (x * 2.51 + 0.03);
  let b = x * (x * 2.43 + 0.59) + 0.14;
  return clamp(a / max(b, vec3<f32>(0.001)), vec3(0.0), vec3(1.0));
}

// ═══ CHUNK: hash21 ═══
fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// ═══ CHUNK: sample_luma_polarity ═══
fn sampleLuma(uv: vec2<f32>) -> f32 {
  let c = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  return dot(c, vec3(0.299, 0.587, 0.114));
}

fn lumaGradient(pos: vec2<f32>) -> vec2<f32> {
  let ps = vec2(0.003, 0.003);
  let lumL = sampleLuma(pos + vec2(-ps.x, 0.0));
  let lumR = sampleLuma(pos + vec2(ps.x, 0.0));
  let lumUp = sampleLuma(pos + vec2(0.0, -ps.y));
  let lumDn = sampleLuma(pos + vec2(0.0, ps.y));
  return vec2(lumR - lumL, lumDn - lumUp) * 10.0;
}

// ═══ CHUNK: magnetic_field_rk2 ═══
fn magneticField(pos: vec2<f32>, mouse: vec2<f32>, strength: f32, bass: f32) -> vec2<f32> {
  let ps = vec2(0.003, 0.003);
  let lumL = sampleLuma(pos + vec2(-ps.x, 0.0));
  let lumR = sampleLuma(pos + vec2( ps.x, 0.0));
  let lumUp = sampleLuma(pos + vec2(0.0, -ps.y));
  let lumDn = sampleLuma(pos + vec2(0.0,  ps.y));
  let grad = vec2(lumR - lumL, lumDn - lumUp) * 10.0;

  // Aspect-correct cursor term (computed in square space, returned in uv)
  let mouseDelta = vec2(pos.x - mouse.x, pos.y - mouse.y) * vec2(gAspect, 1.0);
  let mouseDist = length(mouseDelta);
  let swirl = vec2(-mouseDelta.y, mouseDelta.x);
  // Idea 3: a held magnet stops swirling and becomes a pole — radial source
  // over bright pixels (N), sink over dark ones (S).
  let dirField = mix(swirl, mouseDelta * gPole, abs(gPole));
  let mouseFieldSq = dirField * strength * (1.0 + bass) / max(mouseDist * mouseDist, 0.0001);
  return grad + vec2(mouseFieldSq.x / gAspect, mouseFieldSq.y);
}

fn rk2Step(pos: vec2<f32>, mouse: vec2<f32>, strength: f32, bass: f32, dt: f32) -> vec2<f32> {
  let k1 = magneticField(pos, mouse, strength, bass);
  let k2 = magneticField(pos + k1 * dt * 0.5, mouse, strength, bass);
  let stepV = k2 * dt;
  // Cap one step at 0.025 uv so the integrator does not jump across the core
  let stepLen = length(stepV);
  return pos + stepV * min(1.0, 0.025 / max(stepLen, 1e-6));
}

// ═══ CHUNK: field_line_density ═══
// Idea 1: bidirectional RK2 streamlines — trace the same field line forward and
// backward from the pixel, so every filament band is centred on the pixel's
// own field line instead of smeared downstream only.
fn fieldLineDensity(uv: vec2<f32>, mouse: vec2<f32>, strength: f32, bass: f32, halfSteps: i32) -> f32 {
  var density = 0.0;
  var posF = uv;
  var posB = uv;
  var aliveF = 1.0;
  var aliveB = 1.0;
  for (var i: i32 = 0; i < halfSteps; i = i + 1) {
    if (aliveF > 0.5) {
      posF = rk2Step(posF, mouse, strength, bass, 0.003);
      density = density + sampleLuma(posF) * 0.1;
      if (length(posF - uv) > 0.3) { aliveF = 0.0; }
    }
    if (aliveB > 0.5) {
      posB = rk2Step(posB, mouse, strength, bass, -0.003);
      density = density + sampleLuma(posB) * 0.1;
      if (length(posB - uv) > 0.3) { aliveB = 0.0; }
    }
  }
  return density;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let uv = vec2<f32>(global_id.xy) / resolution;
  let mouse = u.zoom_config.yz;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let treble = plasmaBuffer[0].z;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  let fieldStrength = u.zoom_params.x * 2.0 * (1.0 + bass * 0.5);
  let radius = max(u.zoom_params.y, 0.01);
  let filamentDensity = u.zoom_params.z * 5.0 + 1.0;
  let depthLayer = u.zoom_params.w;

  let aspect = resolution.x / resolution.y;
  gAspect = aspect;
  let diff = uv - mouse;
  let dist = length(vec2(diff.x * aspect, diff.y));

  // Idea 3: pole sign from the luma under the cursor (bright = N source, dark = S sink)
  let mouseLuma = sampleLuma(clamp(mouse, vec2(0.0), vec2(1.0)));
  let poleSign = select(-1.0, 1.0, mouseLuma >= 0.5);
  gPole = select(0.0, poleSign, u.zoom_config.w > 0.5);

  let luma = sampleLuma(uv);
  let polarity = (luma - 0.5) * 2.0;

  let field = magneticField(uv, mouse, fieldStrength, bass);
  let fieldMag = length(field);
  let fieldDir = field / max(fieldMag, 1e-5);   // NaN-safe normalize
  let disc = smoothstep(radius, 0.0, dist);

  let lineDensity = fieldLineDensity(uv, mouse, fieldStrength, bass, 4);

  // Idea 2: filings clump where the field is strong — bands get wider and
  // darker with |B|, thin and faint where it is weak.
  let clump = fieldMag / (fieldMag + 4.0);
  let bandWidth = mix(0.22, 0.7, clump);
  // ── Idea: Barkhausen twitch ──
  // Per-cell phase, continuous in time. Treble raises the amplitude only.
  let bark = sin(time * 1.15 + hash21(floor(uv * vec2(aspect, 1.0) * 18.0)) * 6.2831853)
           * (0.65 + treble * 0.3);
  var filament = smoothstep(bandWidth, 0.0, abs(sin(lineDensity * filamentDensity * PI + depth * 6.2831853 + bark)))
               * disc;
  // Idea 2: bare pole caps — at luma extremes the filings stand off and leave
  // a clean polarity-coloured cap.
  let cap = smoothstep(0.82, 0.95, luma) + smoothstep(0.18, 0.05, luma);
  filament = filament * (1.0 - cap);
  // ── Idea: Bloch wall ──
  // Filings stand where luma crosses 0.5, the boundary between the N and S colours.
  let wall = smoothstep(0.12, 0.0, abs(luma - 0.5)) * disc;

  // ── Idea: contrast pile ────────────────────────────────────────
  // Filings gather on the luma edges that source the field.
  let grad = lumaGradient(uv);
  let pile = smoothstep(0.08, 0.32, length(grad)) * disc;
  filament = min(filament + pile * 0.45, 1.0);

  // ── Idea 9: needle grains ───────────────────────────────────────
  // Filings are short iron needles lying along B: break the band into
  // field-aligned grains (cells stretched along fieldDir, thin across it).
  let gp = uv * vec2(aspect, 1.0) * 320.0;
  let gCell = floor(vec2(dot(gp, fieldDir) / 5.0, dot(gp, vec2(-fieldDir.y, fieldDir.x)) / 1.6));
  let needle = smoothstep(0.3, 0.55, hash21(gCell));
  filament = filament * mix(0.4, 1.0, needle);

  // ── Idea: cancellation seam ────────────────────────────────────
  // Where the image gradient opposes the pointer term, the filament breaks.
  let mouseDelta = vec2(diff.x * aspect, diff.y);
  let swirl = vec2(-mouseDelta.y, mouseDelta.x);
  let dirField = mix(swirl, mouseDelta * gPole, abs(gPole));
  let mouseOnly = dirField * fieldStrength * (1.0 + bass) / max(dot(mouseDelta, mouseDelta), 0.0001);
  let mouseReturned = vec2(mouseOnly.x / aspect, mouseOnly.y);
  let gN = grad / max(length(grad), 1e-5);
  let mN = mouseReturned / max(length(mouseReturned), 1e-5);
  let oppose = smoothstep(0.1, 0.55, -dot(gN, mN)) * pile;
  filament = filament * (1.0 - oppose * 0.72);

  let filingColor = vec3(0.15, 0.12, 0.10);
  let northColor = vec3(0.8, 0.2, 0.1);
  let southColor = vec3(0.1, 0.3, 0.8);
  let polarityColor = mix(southColor, northColor, polarity * 0.5 + 0.5);

  let bloom = fieldMag * 0.15 * disc;
  let hdrBloom = polarityColor * bloom * (1.0 + bass * 0.3);

  let filingGlow = filingColor * filament * (1.2 + 1.6 * clump);
  let capGlow = polarityColor * cap * disc * 0.3;

  let displacedUV = clamp(uv + fieldDir * fieldMag * 0.01 * disc, vec2(0.0), vec2(1.0));
  let displaced = textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0).rgb;

  let depthFade = mix(0.6, 1.0, depth * depthLayer);
  let filingMix = filament * mix(0.25, 0.55, clump);
  let emission_base = mix(displaced, polarityColor, filingMix) + hdrBloom + filingGlow + capGlow + vec3(0.82, 0.86, 0.9) * oppose * 0.14
    + vec3(0.92, 0.93, 0.96) * wall * 0.9;
  let emission = emission_base * depthFade;
  let tonemapped = aces_tonemap(max(emission, vec3(0.0)));

  let noise = hash21(uv * 400.0) * 0.03;
  let alpha = clamp(filament * depth * 2.0 + bloom * depth * 3.0 + cap * disc * 0.5 + wall * 0.45 + noise, 0.0, 1.0);

  // ── Idea 8: remanent filings print (reads dataTextureC) ────────
  // Iron filings do not vanish when the magnet moves on: the pattern they
  // formed stays on the paper and is slowly shaken loose. A.r holds the
  // filings coverage; only the deficit (held - now) is drawn, so a still
  // magnet shows nothing extra. Real-time decay, tau 0.35 s.
  let coord = vec2<i32>(global_id.xy);
  let prevS = textureLoad(dataTextureC, coord, 0);
  let dtR = fract((time - prevS.b) / 8.0) * 8.0;
  let validR = prevS.a > -109.0 && prevS.a <= -108.0 && dtR <= 0.5;
  let heldR = select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtR / 0.35), validR);
  let remanent = max(heldR - filament, 0.0);
  let display = mix(tonemapped, vec3(0.13, 0.11, 0.09), remanent * 0.55);
  let outCol = vec4(display, alpha);

  textureStore(writeTexture, coord, outCol);
  textureStore(writeDepthTexture, coord, vec4(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4(max(filament, heldR), 0.0, fract(time / 8.0) * 8.0, -108.5));
}
