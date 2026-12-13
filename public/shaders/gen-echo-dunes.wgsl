// ═══════════════════════════════════════════════════════════════════
//  Echo Dunes
//  Category: generative
//  Features: procedural, audio-reactive, mouse-driven, temporal, chromatic,
//            upgraded-rgba, depth-aware, aces-tone-map, domain-warping,
//            ridge-sdf-shadows, sunset-palette
//  Complexity: High
//  Created: 2026-05-31
//  Upgraded: 2026-10-25, 2026-12-13
//  Ideas: leeward slipface shade; along-wind sand streaks; crest saltation; avalanche tongue; stoss ripples; cornice lip;
//         rolling skyline of distant dunes; sky-lit cool shadows; spindrift plumes streaming off the crests; echo returns flaring on crests
//  Rescue 2026-12-13: echo rings and click ripples took the pointer without the generative y flip; ridge phase and echo-ring phase multiplied absolute time by audio
//  A packing: HDR display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn sat(x: f32) -> f32 {
  return clamp(x, 0.0, 1.0);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn noise2(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u2 = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u2.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u2.x),
    u2.y
  );
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var value = 0.0;
  var amplitude = 0.5;
  var frequency = 1.0;
  for (var i: i32 = 0; i < octaves; i = i + 1) {
    value = value + amplitude * noise2(p * frequency);
    amplitude = amplitude * 0.5;
    frequency = frequency * 2.0;
  }
  return value;
}

fn bass_env(prev: f32, bass: f32, attack: f32, release: f32) -> f32 {
  let k = select(release, attack, bass > prev);
  return mix(prev, bass, k);
}

fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
  return a + b * cos(6.28318 * (c * t + d));
}

fn ridgeHeight(x: f32, scale: f32, time: f32, wind: f32, bass: f32) -> f32 {
  // Audio nudges the phase by a bounded offset; it never scales the clock (time * bass jumps at late t).
  return sin(x * scale + time * wind + bass * 2.0) * 0.12;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dims.x || gid.y >= dims.y) { return; }

  let uv = (vec2<f32>(gid.xy) + 0.5) / vec2<f32>(dims);
  let coord = vec2<i32>(gid.xy);
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // ═══ CHUNK: bass_env smoothing (replaces raw-bass strobing) ═══
  var smoothBass = bass;
  if (arrayLength(&extraBuffer) > 133u) {
    let prevBass = extraBuffer[133];
    smoothBass = bass_env(prevBass, bass, 0.8, 0.15);
  }
  if (gid.x == 0u && gid.y == 0u && arrayLength(&extraBuffer) > 133u) {
    extraBuffer[133] = smoothBass;
  }

  let duneScale = mix(1.0, 10.0, clamp(u.zoom_params.x, 0.0, 1.0));
  let windSpeed = mix(0.05, 1.4, clamp(u.zoom_params.y, 0.0, 1.0));
  let mirage = clamp(u.zoom_params.z, 0.0, 1.0);
  let echo = clamp(u.zoom_params.w, 0.0, 1.0);

  let aspect = f32(dims.x) / max(f32(dims.y), 1.0);
  // Generative rows run bottom-up while the pointer's y runs top-down: flip the pointer into the shader's frame.
  let mouse = (vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z) * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
  var p = uv * 2.0 - 1.0;
  p.x = p.x * aspect;

  // ═══ Domain warping: dunes distorted by low-frequency FBM ═══
  let warp = vec2<f32>(
    fbm(p * 1.5 + vec2<f32>(time * 0.1, 0.0), 4),
    fbm(p * 1.5 + vec2<f32>(3.2, 6.1) - time * 0.08, 4)
  );
  let warpedP = p + (warp - 0.5) * 0.45;

  let ridgeA = sin(warpedP.x * duneScale * 5.0 + time * windSpeed + smoothBass * 2.0);
  let ridgeB = sin(warpedP.x * duneScale * 2.8 + warpedP.y * 3.0 - time * windSpeed * 0.7);
  let ridgeC = sin((warpedP.x + warpedP.y * 0.25) * duneScale * 7.0 + time * 0.3);
  let dunes = ridgeA * 0.5 + ridgeB * 0.35 + ridgeC * 0.15;
  let duneHeight = sat(0.5 + 0.5 * dunes);
  // Idea 1 — slipface: leeward (negative d(ridgeA)/dx) is the steep dark face
  let ridgePhase = warpedP.x * duneScale * 5.0 + time * windSpeed + smoothBass * 2.0;
  let slipface = sat(-cos(ridgePhase));
  // Idea 2 — wind streaks along +x (grain varies in y)
  let windStreaks = pow(abs(sin(warpedP.y * 42.0 + warp.x * 6.0)), 8.0) * duneHeight * (0.35 + 0.65 * sat(dunes));

  // ═══ Ridge SDF shadows: march toward the light, occluded by ridge height ═══
  let lightDir = normalize(vec2<f32>(0.7, 0.5));
  var shadow = 1.0;
  let shadowSteps = 10;
  for (var i: i32 = 1; i <= shadowSteps; i = i + 1) {
    let t = f32(i) * 0.04;
    let sx = p.x + lightDir.x * t;
    let sy = p.y + lightDir.y * t;
    let sh = ridgeHeight(sx, duneScale * 5.0, time, windSpeed, smoothBass);
    shadow = shadow * (0.88 + 0.12 * sat((sy - sh) * 8.0));
  }

  let shimmer = noise2(p * 14.0 + vec2<f32>(time * 0.4, -time * 0.23));
  let mirageWarp = vec2<f32>(sin(p.y * 18.0 + time * 2.0), cos(p.x * 14.0 + time * 1.6)) * mirage * 0.025;
  let warped = noise2((p + mirageWarp) * 9.0);

  let md = length(p - mouse);
  let echoRings = sin(md * 50.0 - time * 2.0 - mids * 8.0);
  var echoField = smoothstep(0.6, 1.0, echoRings) * exp(-md * 3.0) * echo;
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var ri = 0u; ri < rippleCount; ri++) {
    let ripple = u.ripples[ri];
    let age = time - ripple.z;
    if (age > 0.0 && age < 4.0) {
      let center = (vec2<f32>(ripple.x, 1.0 - ripple.y) * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
      echoField += exp(-abs(distance(p, center) - age * 0.24) * 65.0) * exp(-age * 1.15) * echo;
    }
  }

  // ═══ Sunset palette: warm horizon to cool zenith ═══
  let yNorm = sat(0.5 + p.y * 0.5);
  let skyColor = palette(yNorm,
    vec3<f32>(0.5, 0.4, 0.5),
    vec3<f32>(0.5, 0.5, 0.5),
    vec3<f32>(1.0, 1.0, 1.0),
    vec3<f32>(0.0, 0.08, 0.18)
  );
  let sandLow = vec3<f32>(0.48, 0.26, 0.10);
  let sandHigh = vec3<f32>(0.95, 0.72, 0.35);
  let sandColor = mix(sandLow, sandHigh, duneHeight);

  // Idea 7 — rolling skyline: the distant dunes undulate the sky / sand boundary instead of a straight band.
  let skylineY = p.y + 0.10 * sin(p.x * 2.1 + 0.7) + 0.05 * sin(p.x * 5.3 + 2.0) + 0.04 * (noise2(vec2<f32>(p.x * 3.7, 2.3)) - 0.5);
  let horizon = smoothstep(-0.1, 0.35, skylineY);
  var color = mix(skyColor, sandColor, horizon);
  color = color * (0.55 + 0.45 * shadow);
  color = color * (1.0 - slipface * 0.28 * horizon);
  // Idea 8 — sky-lit shadows: shade is lit by the sky, not by nothing, so shadows and slipfaces go cool.
  let shade = sat((1.0 - shadow) * 4.0 + slipface * 0.85);
  color = mix(color, color * vec3<f32>(0.50, 0.64, 1.18) + skyColor * 0.10, shade * 0.9 * horizon);
  color = color + vec3<f32>(1.0, 0.82, 0.45) * slipface * horizon * 0.06;
  color = color + vec3<f32>(0.92, 0.78, 0.48) * windStreaks * 0.14 * horizon;
  // Idea: crest saltation — grains only on the ridge crest.
  let crest = pow(sat(0.5 + 0.5 * ridgeA), 10.0);
  color = color + vec3<f32>(1.0, 0.92, 0.62) * crest * shimmer * 0.28 * horizon;
  // ── Idea: stoss ripples — fine ridges on the windward face only ──
  let stoss = sat(cos(ridgePhase));
  let stossRipple = pow(abs(sin(warpedP.x * duneScale * 22.0 + time * windSpeed * 1.7)), 8.0);
  color = color + vec3<f32>(0.85, 0.62, 0.28) * stossRipple * stoss * (1.0 - slipface) * 0.18 * horizon;
  // ── Idea: cornice — bright lip where the crest becomes the slipface ──
  let cornice = crest * smoothstep(0.2, 0.55, slipface) * (1.0 - smoothstep(0.55, 0.9, slipface));
  color = color + vec3<f32>(1.0, 0.92, 0.72) * cornice * 0.4 * horizon;
  // Idea 9 — spindrift plumes: wind lifts sand off each crest and streams it downwind in thin streamers that fade.
  let downwind = fract((ridgePhase - 1.5708) / 6.28318);
  let plumeBody = (1.0 - exp(-downwind * 30.0)) * exp(-downwind * 4.5);
  let plumeStreak = smoothstep(0.38, 0.8, noise2(vec2<f32>(downwind * 7.0 - time * 1.3, warpedP.y * 26.0 + warp.y * 4.0)));
  let gust = 0.65 + 0.35 * sin(time * 0.5 + p.y * 2.0);
  color = color + vec3<f32>(1.0, 0.86, 0.58) * plumeBody * plumeStreak * gust * 0.95 * horizon;
  // Idea: avalanche tongue — a darker grainflow down the existing slipface.
  let tongue = slipface * smoothstep(0.62, 0.9, noise2(warpedP * vec2<f32>(2.5, 14.0) + vec2<f32>(time * windSpeed, 0.0)));
  color = color * (1.0 - tongue * 0.38 * horizon);
  color = color + vec3<f32>(1.0, 0.85, 0.55) * shimmer * 0.18;
  color = color + vec3<f32>(0.4, 0.7, 1.0) * warped * mirage * 0.35 * (1.0 + treble * 0.15);
  color = color + vec3<f32>(0.65, 0.9, 1.0) * echoField * (0.4 + treble * 0.9);
  // Idea 10 — echo returns: an acoustic ring flares warm-white where it crosses a crest or cornice lip.
  color = color + vec3<f32>(1.0, 0.9, 0.7) * echoField * (crest * 5.0 + cornice * 3.0) * horizon * (0.6 + treble * 0.8);

  // Temporal echo persistence: rings decay slowly
  let prev = textureLoad(dataTextureC, coord, 0);
  let hdrColor = clamp(mix(color, prev.rgb * 0.9, echo * 0.06 + bass * 0.01), vec3<f32>(0.0), vec3<f32>(6.0));

  color = acesToneMap(hdrColor * 1.1);
  let alpha = clamp(duneHeight * 0.58 + echoField * 0.24 + mirage * shimmer * 0.12, 0.04, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(color, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(duneHeight, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(hdrColor, alpha));
}
