// ═══════════════════════════════════════════════════════════════════
//  Aurora Borealis
//  Category: lighting-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-11, 2026-10-31, 2026-12-29
//  Ideas: corona discharge crown at ribbon crest; magnetic reconnection sparks from C/bass; equatorward proton arc; star occultation
//  Ideas (2026-12-29): field-aligned rays with flaming; black aurora curls in the glow; picket fence under the southern arc
//  A packing: ACES display RGBA (A channel stores smoothed bass envelope for reconnection)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn hash2(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let cell = floor(p);
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash2(cell), hash2(cell + vec2<f32>(1.0, 0.0)), s.x),
             mix(hash2(cell + vec2<f32>(0.0, 1.0)), hash2(cell + vec2<f32>(1.0, 1.0)), s.x), s.y);
}

// Curl of a smooth potential. The potential has to be continuous, or its slope is only cuts.
fn curlNoise(p: vec2<f32>, time: f32) -> vec2<f32> {
  let eps = 0.05;
  let q = p + vec2<f32>(0.0, time * 0.1);
  let n = valueNoise(q);
  let nx = valueNoise(q + vec2<f32>(eps, 0.0));
  let ny = valueNoise(q + vec2<f32>(0.0, eps));
  return vec2<f32>(ny - n, n - nx) / eps;
}

// ── Idea 1 (2026-12-29): field-aligned rays ──
// Light rising from a ribbon's lower edge along the magnetic field, ray by ray.
// up = height above the ribbon. x = brightness, y = how far up its own ray (0 foot, 1 top).
fn curtainRay(x: f32, up: f32, width: f32, ribbonId: f32, time: f32) -> vec2<f32> {
  if (up < -width * 0.25 || up > width * 11.0) { return vec2<f32>(0.0, 1.0); }
  let seed = ribbonId * 17.3;
  let tall = valueNoise(vec2<f32>(x * 9.0 + seed, time * 0.11));
  let fine = valueNoise(vec2<f32>(x * 62.0 + seed * 3.0, time * 0.35 + seed));
  let hair = valueNoise(vec2<f32>(x * 170.0 - seed, time * 0.5));
  let reach = width * (2.0 + 6.0 * tall * tall + 3.0 * fine);
  let rise = clamp(up / reach, 0.0, 1.0);
  // Flaming: slow waves of brightness run up the rays
  let flame = 0.72 + 0.28 * sin(up * 30.0 - time * 2.2 + tall * 9.0);
  let body = smoothstep(-width * 0.25, width * 0.2, up) * (1.0 - rise) * (1.0 - rise);
  return vec2<f32>(body * (0.25 + 1.1 * fine * fine + 0.35 * hair) * flame, rise);
}

// ── Idea 2 (2026-12-29): black aurora ──
// Thin dark curls where the current flows back down. 1 = the glow is gone.
fn blackAurora(p: vec2<f32>, time: f32) -> f32 {
  let bend = vec2<f32>(valueNoise(p * 3.1 + vec2<f32>(time * 0.05, 4.0)), valueNoise(p * 3.1 + vec2<f32>(9.0, -time * 0.04)));
  let field = valueNoise(p * vec2<f32>(3.4, 6.5) + bend * 2.6 + vec2<f32>(time * 0.07, 0.0));
  let patches = smoothstep(0.35, 0.65, valueNoise(p * 2.3 + vec2<f32>(-time * 0.03, 21.0)));
  return (1.0 - smoothstep(0.0, 0.17, abs(field - 0.5))) * patches;
}

fn auroraRibbon(x: f32, t: f32, ribbonId: f32) -> vec2<f32> {
  let freq1 = 1.0 + ribbonId * 0.45;
  let freq2 = 2.0 + ribbonId * 0.3;
  let y1 = sin(x * freq1 * PI * 2.0 + t * 0.35) * 0.14;
  let y2 = sin(x * freq2 * PI * 2.0 + t * 0.5 + ribbonId) * 0.09;
  return vec2<f32>(x, 0.48 + y1 + y2);
}

fn auroraColor(height: f32, intensity: f32, treble: f32) -> vec3<f32> {
  let green = vec3<f32>(0.18, 0.95, 0.42);
  let red = vec3<f32>(0.92, 0.28, 0.22);
  let purple = vec3<f32>(0.65, 0.22, 0.88) * (1.0 + treble * 0.3);
  var col = green;
  if (height < 0.3) {
    col = green;
  } else if (height < 0.6) {
    col = mix(green, red, (height - 0.3) / 0.3);
  } else {
    col = mix(red, purple, (height - 0.6) / 0.4);
  }
  return col * intensity;
}

fn stars(uv: vec2<f32>, time: f32) -> vec3<f32> {
  let starUV = uv * 120.0;
  let starHash = hash2(floor(starUV));
  let star = step(0.988, starHash);
  let twinkle = sin(time * 3.5 + starHash * 10.0) * 0.5 + 0.5;
  return vec3<f32>(star * twinkle);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
               (x * (2.43 * x + 0.59) + 0.14),
               vec3<f32>(0.0), vec3<f32>(1.0));
}

fn bassEnv(prev: f32, curr: f32) -> f32 {
  let k = select(0.12, 0.75, curr > prev);
  return mix(prev, curr, k);
}

fn historyAt(uv: vec2<f32>, resolution: vec2<f32>) -> vec4<f32> {
  let hi = vec2<i32>(resolution) - vec2<i32>(1);
  let coord = clamp(vec2<i32>(clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * resolution), vec2<i32>(0), hi);
  return textureLoad(dataTextureC, coord, 0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let aspect = resolution.x / max(resolution.y, 1.0);
  let aspectVec = vec2<f32>(aspect, 1.0);
  let time = u.config.x;

  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let bass = audio.x;
  let mids = audio.y;
  let treble = audio.z;

  let numRibbons = i32(3.0 + u.zoom_params.x * 5.0);
  let flowSpeed = 0.2 + u.zoom_params.y * 0.6;
  let ribbonWidth = 0.02 + u.zoom_params.z * 0.06;
  let glowIntensity = (0.4 + u.zoom_params.w * 1.5) * (1.0 + bass * 0.35);

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let prevHistory = textureLoad(dataTextureC, coord, 0);
  let bassSmooth = bassEnv(prevHistory.a, bass);
  let reconnectionBurst = smoothstep(bassSmooth + 0.04, bassSmooth + 0.18, bass);

  let rawMouse = u.zoom_config.yz;
  let hasMouse = rawMouse.x >= 0.0 && rawMouse.x <= 1.0 && rawMouse.y >= 0.0 && rawMouse.y <= 1.0;
  let mousePos = select(vec2<f32>(0.5, 0.5), rawMouse, hasMouse);
  let held = u.zoom_config.w > 0.5;

  // Click ripple interactions = geomagnetic shock pulses
  var ripplePerturb = vec2<f32>(0.0);
  var rippleGlow = 0.0;
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var r = 0u; r < rippleCount; r = r + 1u) {
    let ripple = u.ripples[r];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 2.5) {
      let rDelta = (uv - ripple.xy) * aspectVec;
      let rd = length(rDelta);
      let front = age * (0.35 + bass * 0.12);
      let wave = sin((rd - front) * 52.0) * exp(-abs(rd - front) * 22.0) * exp(-age * 1.1);
      ripplePerturb += rDelta / max(rd, 0.0001) * wave * 0.035;
      rippleGlow += abs(wave) * 0.25;
    }
  }

  let mouseInfluence = smoothstep(0.55, 0.0, length((uv - mousePos) * aspectVec));

  let voids = blackAurora(uv * aspectVec + ripplePerturb, time);

  // Starfield in background
  let starField = stars(uv + ripplePerturb * 0.2, time) * (0.6 + treble * 0.4);

  var auroraRGB = vec3<f32>(0.0);
  var auroraCoverage = 0.0;
  var reconnectionSparks = 0.0;
  var firstRibbonY = 0.55;

  for (var i: i32 = 0; i < numRibbons; i = i + 1) {
    let fi = f32(i);
    let ribbonBase = auroraRibbon(uv.x + ripplePerturb.x, time * flowSpeed + mids * 0.8, fi);

    let curl = curlNoise(vec2<f32>(uv.x * 2.2, time * 0.2 + fi * 5.3), time);
    var ribbonPos = ribbonBase + curl * 0.035 * (1.0 + bass * 0.4);

    if (hasMouse) {
      let toMouse = mousePos - ribbonPos;
      ribbonPos += toMouse * mouseInfluence * select(0.2, 0.45, held);
    }

    firstRibbonY = select(firstRibbonY, ribbonPos.y, i == 0);
    let dist = abs(uv.y + ripplePerturb.y - ribbonPos.y);
    let width = ribbonWidth * (1.0 + fi * 0.25);
    let ribbonShape = smoothstep(width, 0.0, dist);

    let intensityMod = (sin(uv.x * 10.0 + fi * 1.5 + time * 1.2) * 0.5 + 0.5) * (1.0 + bass * 0.3);
    let height = clamp((uv.y - 0.3) / 0.45, 0.0, 1.0);
    let color = auroraColor(height, intensityMod * glowIntensity, treble);

    let glow = smoothstep(width * 3.5, width, dist) * glowIntensity * 0.45 * (1.0 - 0.72 * voids);

    // Corona discharge crown at each ribbon crest (local max of ribbonShape)
    let crestMask = ribbonShape * smoothstep(width * 1.8, width * 0.35, dist);
    let corona = pow(crestMask, 2.2) * glowIntensity * vec3<f32>(0.55, 0.95, 0.72);

    // Magnetic reconnection sparks along ribbon longitude when bass exceeds smoothed C history
    let sparkLon = sin(uv.x * 95.0 + fi * 13.7 + time * 9.0);
    let sparkLat = smoothstep(width * 2.2, width * 0.4, dist);
    let sparkCell = pow(max(0.0, sparkLon), 22.0) * sparkLat * ribbonShape;
    reconnectionSparks += sparkCell * reconnectionBurst;

    // Idea 1: green at the foot, red where the air is thin. Rays use up coverage like the rest,
    // so overlapping curtains hide each other instead of adding up to white.
    let ray = curtainRay(uv.x + ripplePerturb.x, ribbonPos.y - uv.y - ripplePerturb.y, width, fi, time);
    let rayLight = ray.x * (1.0 - 0.72 * voids);
    let rayColor = mix(vec3<f32>(0.16, 0.92, 0.40), vec3<f32>(0.80, 0.16, 0.24), smoothstep(0.2, 0.75, ray.y));

    let contribution = color * (ribbonShape + glow) + corona + rayColor * rayLight * glowIntensity * (0.85 + treble * 0.3);
    let alpha = ribbonShape * 0.8 + glow * 0.25 + crestMask * 0.2 + rayLight * 0.4;

    auroraRGB += contribution * (1.0 - auroraCoverage);
    auroraCoverage = min(auroraCoverage + alpha, 1.0);
  }

  // Curtain ray modulation
  let curtainRays = sin((uv.x + uv.y * 0.5) * 45.0 + time * 0.4) * 0.5 + 0.5;
  auroraRGB *= 0.85 + curtainRays * 0.25;

  // ── Idea 1: equatorward proton arc ────────────────────────────────
  // A thin red line south of the first ribbon. Width still comes from the slider.
  let arcDist = abs(uv.y + ripplePerturb.y - (firstRibbonY + ribbonWidth * 3.4));
  let proton = smoothstep(ribbonWidth * 0.65, 0.0, arcDist);
  auroraRGB += vec3<f32>(0.78, 0.16, 0.12) * proton * glowIntensity * 0.42;

  // ── Idea 3 (2026-12-29): picket fence ─────────────────────────────
  // Green stripes standing in a row under the southern arc, drifting west. Only part of the arc
  // carries them, and that part wanders.
  let fenceX = uv.x * aspect * 34.0 + time * 0.22;
  let picket = floor(fenceX);
  let picketLen = ribbonWidth * (1.5 + 1.9 * hash2(vec2<f32>(picket, 5.0)));
  let hang = uv.y + ripplePerturb.y - (firstRibbonY + ribbonWidth * 3.9);
  let stripe = (1.0 - smoothstep(0.0, 0.46, abs(fract(fenceX) - 0.5))) * (0.45 + 0.75 * hash2(vec2<f32>(picket, 9.0)));
  let fenceSpan = smoothstep(0.42, 0.66, valueNoise(vec2<f32>(uv.x * 2.6 + time * 0.02, time * 0.03 + 40.0)));
  let fence = stripe * smoothstep(-ribbonWidth * 0.2, ribbonWidth * 0.25, hang) * (1.0 - smoothstep(0.0, picketLen, hang)) * fenceSpan;
  auroraRGB += vec3<f32>(0.22, 0.95, 0.36) * fence * glowIntensity * (0.62 + 0.4 * mids);

  // ── Idea 2: star occultation ──────────────────────────────────────
  let visibleStars = starField * (1.0 - auroraCoverage);
  let bg = mix(src.rgb, src.rgb * 0.65 + visibleStars * 0.35, 0.4);
  let sparkColor = vec3<f32>(0.75, 0.92, 1.0) * reconnectionSparks * glowIntensity * 2.8;
  let hdr = bg + auroraRGB + vec3<f32>(rippleGlow) + sparkColor;

  // Exact previous frame history load for continuous atmospheric persistence
  // It holds display colour, so it is mixed in after the tone curve, not before it
  let history = historyAt(uv - ripplePerturb * 0.5, resolution);

  let displayAlpha = clamp(src.a * 0.7 + auroraCoverage * 0.6 + length(visibleStars) * 0.2 + proton * 0.12 + fence * 0.1 + reconnectionSparks * 0.15, 0.0, 1.0);
  let toneMapped = mix(aces(max(hdr, vec3<f32>(0.0))), clamp(history.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), select(0.0, 0.06, any(history.rgb > vec3<f32>(0.0))));

  textureStore(writeTexture, coord, vec4<f32>(toneMapped, displayAlpha));
  textureStore(dataTextureA, coord, vec4<f32>(toneMapped, bassSmooth));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
