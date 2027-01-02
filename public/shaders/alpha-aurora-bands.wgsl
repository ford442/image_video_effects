// ═══════════════════════════════════════════════════════════════════
//  Alpha Aurora Bands
//  Category: lighting-effects
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-11, 2026-10-31, 2027-01-01
//  Ideas: field-aligned curtain folds; green-line treble shimmer; lower-border brightening; Rayleigh limb (§12.2F)
//  Ideas (2027-01-01): edge-on folds; travelling substorm surge; forbidden-line afterglow
//  A packing: ACES display RGBA; texel (0,0) = ownership mark
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// Texel (0,0) holds this mark instead of light. Display colour is never negative, so a C that
// another effect wrote is never taken for this sky's past.
const AURORA_MARK = vec4<f32>(-2.75, 5.5, -1.25, 8.25);
const RED_FADE: f32 = 0.45;   // share of the red line lost per second

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u_val = f * f * (3.0 - 2.0 * f);
  let a = hash12(i + vec2<f32>(0.0, 0.0));
  let b = hash12(i + vec2<f32>(1.0, 0.0));
  let c = hash12(i + vec2<f32>(0.0, 1.0));
  let d = hash12(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, u_val.x), mix(c, d, u_val.x), u_val.y);
}

fn fbm2(p: vec2<f32>, octaves: i32) -> f32 {
  var value = 0.0;
  var amplitude = 0.5;
  var frequency = 1.0;
  for (var i: i32 = 0; i < octaves; i = i + 1) {
    value += amplitude * valueNoise(p * frequency);
    amplitude *= 0.5;
    frequency *= 2.0;
  }
  return value;
}

fn auroraEmission(altitude: f32, particleEnergy: f32) -> vec3<f32> {
  // Oxygen green line: 100-200 km altitude (normalized 0.3-0.6)
  let greenLine = exp(-pow((altitude - 0.45) / 0.12, 2.0)) * particleEnergy;
  // Oxygen red line: 200-400 km altitude (normalized 0.6-0.9)
  let redLine = exp(-pow((altitude - 0.75) / 0.18, 2.0)) * particleEnergy * 0.65;
  // Nitrogen blue/violet line: 80-100 km altitude (normalized 0.1-0.3)
  let blueLine = exp(-pow((altitude - 0.22) / 0.11, 2.0)) * particleEnergy * 0.45;
  return vec3<f32>(redLine, greenLine, blueLine);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
               (x * (2.43 * x + 0.59) + 0.14),
               vec3<f32>(0.0), vec3<f32>(1.0));
}

fn historyAt(uv: vec2<f32>, resolution: vec2<f32>) -> vec4<f32> {
  let hi = vec2<i32>(resolution) - vec2<i32>(1);
  let coord = clamp(vec2<i32>(clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * resolution), vec2<i32>(0), hi);
  return textureLoad(dataTextureC, max(coord, vec2<i32>(0, 1 - min(coord.x, 1))), 0);
}

// Where the surge head is (1 = right edge, 0 = left edge) and how far uv.x lies behind it.
// x = brightness of the bulge: steep front, long tail. y = depth it adds to the folds.
// z = the same bulge in oxygen red, which fades later.
fn surgeAt(x: f32, layer: f32, time: f32) -> vec3<f32> {
  let head = 1.25 - 2.9 * fract(time / 26.0);
  let behind = x - head - layer * 0.035;
  let front = smoothstep(-0.05, 0.015, behind);
  let tail = exp(-max(behind, 0.0) * 3.2);
  return vec3<f32>(front * tail, front * exp(-max(behind, 0.0) * 6.0), front * exp(-max(behind, 0.0) * 2.0));
}

// How much of the sheet lies along the line of sight, for a fold that has turned this far.
// bend = how hard the wide fold squeezes it, pleat = depth of the finer pleats on top,
// soft = how blurred the seam is (0.012 for one that is lit now).
fn edgeOn(turn: f32, wander: f32, bend: f32, pleat: f32, soft: f32) -> f32 {
  let squeeze = 1.0 + cos(turn) * bend + cos(turn * 4.3 + wander) * pleat;
  return min(0.34 / sqrt(squeeze * squeeze + soft), 2.8);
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

  let intensity = (0.3 + u.zoom_params.x * 1.8) * (1.0 + bass * 0.4);
  let curtainFrequency = mix(2.0, 9.0, u.zoom_params.y);
  let turbulence = (0.2 + u.zoom_params.z * 1.6) * (1.0 + mids * 0.35);
  let speed = 0.05 + u.zoom_params.w * 0.35;

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  let rawMouse = u.zoom_config.yz;
  let hasMouse = rawMouse.x >= 0.0 && rawMouse.x <= 1.0 && rawMouse.y >= 0.0 && rawMouse.y <= 1.0;
  let mousePos = select(vec2<f32>(0.5, 0.5), rawMouse, hasMouse);
  let held = u.zoom_config.w > 0.5;

  let windDir = normalize(vec2<f32>(mousePos.x - 0.5, (mousePos.y - 0.5) * 0.5) + vec2<f32>(0.35, 0.0));
  let windStrength = length((mousePos - vec2<f32>(0.5)) * aspectVec) * 2.0 + select(0.5, 1.8, held);

  // Click ripple interactions = auroral substorms
  var ripplePerturb = vec2<f32>(0.0);
  var rippleEnergy = 0.0;
  var rippleEmber = 0.0;
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var r = 0u; r < rippleCount; r = r + 1u) {
    let ripple = u.ripples[r];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 7.0) {
      let rDelta = (uv - ripple.xy) * aspectVec;
      let rd = length(rDelta);
      let front = age * (0.35 + bass * 0.15);
      let substorm = select(0.0, exp(-age * 0.8) * exp(-abs(rd - front) * 24.0), age < 3.0);
      // Red left behind by the front (idea 3): as bright as the front was when it came by, then fading
      let since = age - rd / 0.35;
      rippleEmber += select(0.0, exp(-rd / 0.35 * 0.8 - since * RED_FADE), since > 0.0 && rd < 1.05);
      ripplePerturb += rDelta / max(rd, 0.0001) * substorm * 0.03;
      rippleEnergy += substorm * 1.5;
    }
  }

  var totalEmission = vec3<f32>(0.0);
  var totalAltitude = 0.0;

  // The sky drifts at a constant rate. The pointer's wind and the mids push it by a bounded
  // amount, so a change moves the curtains and does not redraw them.
  let gust = (windDir.x * windStrength - 0.5) * 1.2 + mids * 0.25;

  for (var layer = 0; layer < 5; layer = layer + 1) {
    let layerF = f32(layer);
    let baseAltitude = 0.2 + layerF * 0.15;

    // Field-aligned curtain folds — magnetic draping along wind direction
    let surge = surgeAt(uv.x, layerF, time);
    let foldTurn = (uv.x + layerF * 0.7) * curtainFrequency * 1.8 + time * speed * 1.4 + mids * 0.6;
    let foldReach = windStrength + surge.y * 0.55;
    let foldPhase = sin(foldTurn) * foldReach;
    let foldWarp = windDir * foldPhase * 0.09;
    let noiseUV = vec2<f32>(
      (uv.x + ripplePerturb.x + foldWarp.x) * curtainFrequency + time * speed * 0.5 + gust + layerF * 3.2,
      (uv.y + ripplePerturb.y + foldWarp.y) * 2.2 + time * speed * 0.35 + foldWarp.x * 0.4
    );
    let curtainNoise = fbm2(noiseUV, 3);

    let curtainX = sin(uv.x * curtainFrequency * 3.14159 + layerF * 1.5 + time * 0.2) * 0.5 + 0.5;
    let curtainMask = smoothstep(0.28, 0.72, curtainNoise * curtainX + turbulence * 0.2);

    let altitudeVar = baseAltitude + sin(uv.y * 10.0 + time * 0.25 + layerF) * 0.08 + bass * 0.05;
    let altitude = clamp(altitudeVar, 0.0, 1.0);

    // ── Idea 1 (2027-01-01): edge-on folds ──
    // A curtain is a thin sheet, and its brightness is how much of it lies along the line of
    // sight. Sideways folds squeeze it by the slope of the fold: a bright seam where it turns
    // edge-on, thin cloth where it faces us. The wide fold above carries finer pleats, and the
    // curtain's own noise lets them wander with height.
    let wander = curtainNoise * 6.0 + layerF * 2.1;
    let bend = windDir.x * foldReach * 0.09 * curtainFrequency * 1.8;
    let pleat = 0.85 + surge.y * 0.5;
    let sheet = edgeOn(foldTurn, wander, bend, pleat, 0.012);

    // ── Idea 2 (2027-01-01): travelling surge ──
    // The bulge of a substorm runs along the bands. Inside it the folds are deeper (foldReach).
    let burst = 1.0 + surge.x * 1.5;

    let supply = curtainMask * intensity;
    let stir = 1.0 + rippleEnergy + select(0.0, 0.6, held);
    let particleEnergy = supply * sheet * burst * stir;

    // ── Idea 3 (2027-01-01): forbidden-line afterglow ──
    // Nitrogen blue is over at once. The oxygen atom holds its green line for most of a second and
    // its red line for over a minute (shortened here to a few seconds), so red trails behind every
    // seam, the surge and the click fronts. The folds are a formula of time, so what was lit a moment
    // ago is asked of the formula and not of C: C also holds the photo, and a moving video would
    // leave its own red ghosts. Each earlier moment is blurred into the next, or it would show as a comb.
    let rate = speed * 1.4;
    var greenSheet = max(sheet, edgeOn(foldTurn - rate * 0.4, wander, bend, pleat, 0.09) * 0.8);
    var redSheet = sheet;
    for (var k = 1; k <= 5; k = k + 1) {
      let ago = f32(k) * 0.45;
      redSheet = max(redSheet, edgeOn(foldTurn - rate * ago, wander, bend, pleat, 0.08 + ago * 0.05) *
                               1.6 * exp(-ago * RED_FADE));
    }
    let emberStir = stir + rippleEmber * 1.5;
    let redBurst = 1.0 + surge.z * 1.5;
    var emission = auroraEmission(altitude, supply) *
                   vec3<f32>(redSheet * redBurst * emberStir, greenSheet * burst * stir, sheet * burst * stir);

    // ── Idea 1: lower-border brightening ────────────────────────────
    // The nitrogen foot of each curtain is the bright edge of a real band.
    let lowerBorder = smoothstep(0.40, 0.16, altitude) * curtainMask;
    emission *= 1.0 + lowerBorder * 0.55;

    // Green-line treble shimmer — modulate only the 557.7 nm band
    let greenShimmer = 1.0 + treble * 0.45 * sin(uv.x * 48.0 + layerF * 2.3 + time * 5.5) * curtainMask;
    emission.g *= greenShimmer;

    totalEmission += emission;
    totalAltitude += altitude * particleEnergy;
  }

  totalEmission = clamp(totalEmission, vec3<f32>(0.0), vec3<f32>(4.0));
  let avgAltitude = totalAltitude / (length(totalEmission) + 0.001);

  // Exact previous frame history load for atmospheric glow persistence
  let own = all(textureLoad(dataTextureC, vec2<i32>(0), 0) == AURORA_MARK);
  let history = select(vec4<f32>(0.0), historyAt(uv - ripplePerturb * 0.5, resolution), own);

  var hdr = src.rgb * 0.8 + totalEmission;
  // ── Idea 2: Rayleigh limb (§12.2F) ────────────────────────────────
  // Light under the curtain scatters blue. No emission, no limb.
  let limb = exp(-avgAltitude * 2.6) * clamp(length(totalEmission), 0.0, 2.0);
  hdr += vec3<f32>(0.28, 0.48, 0.95) * limb * 0.14;
  hdr += history.rgb * 0.055;

  let alpha = clamp(src.a * 0.7 + clamp(avgAltitude * 0.4 + length(totalEmission) * 0.25, 0.0, 0.9), 0.0, 1.0);
  let display = aces(max(hdr, vec3<f32>(0.0)));
  let result = vec4<f32>(display, alpha);

  textureStore(writeTexture, coord, result);
  textureStore(dataTextureA, coord, select(result, AURORA_MARK, all(gid.xy == vec2<u32>(0u))));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
