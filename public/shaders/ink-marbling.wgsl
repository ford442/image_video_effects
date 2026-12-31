// ═══════════════════════════════════════════════════════════════════
//  Ink Marbling — Batch 68 persistent pigment/thickness simulation.
//  Category: liquid-effects
//  Upgraded: 2026-09-21, 2026-10-26, 2026-12-30
//  Ideas: Jaffer drop spread; comb rake; gall; stone outline
//  Ideas (2026-12-30): sprinkled ground; suminagashi rings; shadow on the tray floor
//  A packing: raw pigment.rgb + thickness; B is intentionally unwritten.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn historyCoord(uv: vec2<f32>, dims: vec2<i32>) -> vec2<i32> {
  return clamp(vec2<i32>(uv * vec2<f32>(dims)), vec2<i32>(0), dims - vec2<i32>(1));
}
fn rot(v: vec2<f32>, angle: f32) -> vec2<f32> {
  let s = sin(angle); let c = cos(angle); return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}
fn palette(t: f32) -> vec3<f32> {
  return vec3<f32>(0.5) + vec3<f32>(0.5) * cos(6.2831853 * (vec3<f32>(t) + vec3<f32>(0.0, 0.33, 0.67)));
}

fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}
// Jaffer's area-preserving drop map, for the radius a drop grew by this frame.
fn dropPush(dv: vec2<f32>, age: f32, rMax: f32) -> vec2<f32> {
  let r2 = dot(dv, dv);
  let dropR = rMax * (1.0 - exp(-age * 2.5));
  let dropRPrev = rMax * (1.0 - exp(-max(age - 0.0166667, 0.0) * 2.5));
  let dR2 = dropR * dropR - dropRPrev * dropRPrev;
  let outside = r2 > dropR * dropR && r2 > 1e-6;
  return select(vec2<f32>(0.0), dv * (sqrt(max(1.0 - dR2 / max(r2, 1e-6), 0.0)) - 1.0), outside);
}
// The bath's own turbulence at a point, before pointer, comb and drops.
fn bathWaves(p: vec2<f32>, time: f32, flowSpeed: f32, flowScale: f32, mids: f32) -> vec4<f32> {
  let waveA = sin(p.yx * flowScale + vec2<f32>(time * flowSpeed, -time * flowSpeed * 0.7));
  let waveB = cos((p.xy + waveA * 0.3) * flowScale * 1.7 + mids * 3.0);
  return vec4<f32>(waveA, waveB);
}
// ── Idea (2026-12-30): suminagashi rings ─────────────────────────
// Ink and clear gall touch the same spot in turn. Every touch has the same
// area, so the phase runs with r squared and rings thin out toward the rim;
// each new touch pushes the older ones outward. 1 = ink, 0 = gall.
fn sumiRings(touches: f32, r2: f32, ringArea: f32) -> f32 {
  return smoothstep(0.22, 0.78, 0.5 + 0.5 * cos(6.2831853 * (touches - r2 / ringArea)));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let res = u.config.zw; let pixel = vec2<i32>(gid.xy);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(pixel) + 0.5) / res; let time = u.config.x;
  let dims = vec2<i32>(textureDimensions(dataTextureC));
  let aspectVec = vec2<f32>(res.x / max(res.y, 1.0), 1.0);
  let bass = plasmaBuffer[0].x; let mids = plasmaBuffer[0].y; let treble = plasmaBuffer[0].z;
  // Saved slots: intensity, speed, scale, detail.
  let warpStrength = u.zoom_params.x * (0.018 + bass * 0.012);
  let flowSpeed = 0.15 + u.zoom_params.y * 0.85;
  let flowScale = mix(2.0, 10.0, u.zoom_params.z);
  let detail = mix(0.3, 1.0, u.zoom_params.w);

  let rawMouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let p = uv * aspectVec; let centerDelta = p - rawMouse * aspectVec; let centerDist = length(centerDelta);
  let swirlMask = smoothstep(0.45, 0.0, centerDist) * (0.25 + 0.75 * u.zoom_config.w);
  let swirlDir = select(vec2<f32>(0.0), vec2<f32>(-centerDelta.y, centerDelta.x) / centerDist, centerDist > 0.001) / aspectVec;
  let waves = bathWaves(p, time, flowSpeed, flowScale, mids);
  let waveA = waves.xy; let waveB = waves.zw;
  var flow = (waveA + waveB * detail) * warpStrength * (1.0 + treble * 0.5);
  flow += swirlDir * swirlMask * 0.015;

  // ── Idea 2: comb rake ─────────────────────────────────────────────
  // The tool that defines marbling. A comb of tines is drawn through the
  // bath on a slow cycle, alternating direction each pass — that
  // back-and-forth is the classic nonpareil pattern. Jaffer's tine-line
  // displacement alpha * lambda / (d + lambda), d = distance to the nearest
  // tine. Spacing rides the scale slot, rate the speed slot, strength the
  // intensity slot, so a preset at zero intensity never rakes.
  let rakeCycle = time * (0.04 + u.zoom_params.y * 0.08);
  let rakePass = floor(rakeCycle);
  let rakePhase = fract(rakeCycle);
  let rakeActive = smoothstep(0.0, 0.08, rakePhase) * smoothstep(0.42, 0.34, rakePhase);
  let tineSpacing = 1.0 / mix(4.0, 14.0, u.zoom_params.z);
  let tineDist = abs(fract(p.x / tineSpacing + 0.5) - 0.5) * tineSpacing;
  let tineLambda = tineSpacing * 0.09;
  let rakeDir = select(1.0, -1.0, (i32(rakePass) & 1) == 1);
  flow.y += rakeDir * rakeActive * u.zoom_params.x * 0.0012 * tineLambda / (tineDist + tineLambda);

  var drop = 0.0; var dropColor = vec3<f32>(0.0); var jaffer = vec2<f32>(0.0); var stone = 0.0; var gall = 0.0;
  let ringCount = mix(1.5, 4.0, u.zoom_params.w);
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i++) {
    let ripple = u.ripples[i]; let age = time - ripple.z;
    if (age < 0.0 || age > 3.0) { continue; }
    let d = length((uv - ripple.xy) * aspectVec);
    let coreFull = exp(-d * d * 90.0) * exp(-age * 1.1);
    let inkRing = sumiRings(age * ringCount * 0.75, d * d, 0.012);
    let core = coreFull * mix(0.1, 1.0, inkRing);
    gall += coreFull * (1.0 - inkRing);
    let ringArg = (d - age * 0.09) * 35.0;
    let ring = exp(-ringArg * ringArg) * (1.0 - age / 3.0);
    drop += core + ring * 0.45;
    stone += ring;
    dropColor += palette(fract(ripple.z * 0.17 + f32(i) * 0.13)) * (core + ring * 0.25);
    // ── Idea 1: area-preserving drop spread ──────────────────────────
    // In real marbling a new drop PUSHES every existing ring outward — that
    // is how the concentric "stone" pattern forms. Jaffer's marbling map
    // does it exactly: p <- c + (p - c) * sqrt(1 - R^2 / |p - c|^2). Applied
    // per frame, as the inverse lookup, for the radius the drop grew by this
    // frame. It replaces HEAD's ring-front push (dir * ring * warp * 1.5),
    // which approximated the same motion and would double-count it.
    jaffer += dropPush((uv - ripple.xy) * aspectVec, age, 0.035 + u.zoom_params.x * 0.06) / aspectVec;
  }

  // ── Idea (2026-12-30): sprinkled ground ──────────────────────────
  // Before any comb touches it, the bath is covered by flicking a horsehair
  // brush. Every patch of the bath gets a small drop now and then, each at a
  // new place, in the colour of the photo where it lands. The clock runs at a
  // fixed rate; Intensity only sets how much ink a drop carries.
  let patchSize = 0.27; let period = 3.0; let home = floor(p / patchSize);
  let inkLoad = min(u.zoom_params.x * 1.7, 1.0);
  for (var j = -1; j <= 1; j++) {
    for (var k = -1; k <= 1; k++) {
      let cell = home + vec2<f32>(f32(k), f32(j));
      let clock = time / period + hash21(cell + 3.7);
      let turn = floor(clock); let age = (clock - turn) * period;
      let seed = cell + turn * vec2<f32>(17.0, 59.0);
      let landing = (cell + 0.1 + 0.8 * vec2<f32>(hash21(seed + 1.3), hash21(seed + 7.9))) * patchSize;
      let size = mix(0.4, 1.0, hash21(seed + 12.1));
      if (age < 0.16) {
        // The drop is laid down in a sixth of a second and rides the bath's
        // current meanwhile, so its rings stay round until the flow bends them.
        // The ride is capped so that a drop never leaves the 3 x 3 patches searched.
        let w = bathWaves(landing, time, flowSpeed, flowScale, mids);
        let current = (w.xy + w.zw * detail) * warpStrength * (1.0 + treble * 0.5) * aspectVec;
        let ride = current * age * 60.0;
        let fromCentre = p - landing - ride * min(1.0, 0.19 / max(length(ride), 1e-5));
        let r2 = dot(fromCentre, fromCentre);
        let radius2 = 0.0095 * size * size;
        let laid = smoothstep(0.0, 0.05, age) * smoothstep(0.16, 0.09, age);
        let coreFull = smoothstep(1.0, 0.8, r2 / radius2) * laid;
        if (coreFull > 0.0) {
          let inkRing = sumiRings(0.0, r2, radius2 / ringCount);
          let core = coreFull * inkRing * inkLoad;
          let under = textureSampleLevel(readTexture, u_sampler, clamp(landing / aspectVec, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
          let grey = vec3<f32>(dot(under, vec3<f32>(0.2126, 0.7152, 0.0722)));
          let ink = clamp(mix(grey, under, 1.9), vec3<f32>(0.02), vec3<f32>(1.0));
          dropColor += mix(ink, palette(hash21(seed + 21.4)), 0.4) * core;
          drop += core;
          gall += coreFull * (1.0 - inkRing) * inkLoad;
        }
      }
      jaffer += dropPush(p - landing, age, (0.02 + u.zoom_params.x * 0.04) * size) / aspectVec;
    }
  }

  let advectedUV = clamp(uv - flow + jaffer, vec2<f32>(0.0), vec2<f32>(1.0));
  let advectedCoord = historyCoord(advectedUV, dims);
  let previous = textureLoad(dataTextureC, advectedCoord, 0);
  let prevL = textureLoad(dataTextureC, clamp(advectedCoord + vec2<i32>(-1, 0), vec2<i32>(0), dims - vec2<i32>(1)), 0);
  let prevR = textureLoad(dataTextureC, clamp(advectedCoord + vec2<i32>(1, 0), vec2<i32>(0), dims - vec2<i32>(1)), 0);
  let prevD = textureLoad(dataTextureC, clamp(advectedCoord + vec2<i32>(0, -1), vec2<i32>(0), dims - vec2<i32>(1)), 0);
  let prevU = textureLoad(dataTextureC, clamp(advectedCoord + vec2<i32>(0, 1), vec2<i32>(0), dims - vec2<i32>(1)), 0);
  // The five taps also carry the sub-texel part of the step. Rounding it off
  // left saw-tooth edges on every moving sheet.
  let frac2 = clamp(advectedUV * vec2<f32>(dims) - vec2<f32>(advectedCoord) - 0.5, vec2<f32>(-0.5), vec2<f32>(0.5));
  let part = abs(frac2);
  let carried = previous * (1.0 - part.x - part.y)
    + select(prevL, prevR, frac2.x > 0.0) * part.x + select(prevD, prevU, frac2.y > 0.0) * part.y;
  // Viscosity-dependent pigment diffusion broadens marbled veins without
  // filtering the rgba32float state texture.
  let neighborState = (prevL + prevR + prevD + prevU) * 0.25;
  // ── Idea: gall ─────────────────────────────────────────────────
  // Surfactant thins the paint on a vein. Detail still sets the
  // base rate; a steep pigment gradient diffuses less.
  let pigmentGrad = length(previous.rgb - neighborState.rgb);
  let diffusion = (0.008 + detail * 0.032 + mids * 0.004) * (1.0 - smoothstep(0.04, 0.28, pigmentGrad) * 0.75);
  let diffusedState = mix(carried, neighborState, diffusion);
  let source = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let sourcePigment = mix(source.rgb, palette(fract(time * 0.025 + dot(uv, vec2<f32>(0.7, 0.3)))), 0.35 + treble * 0.2);
  let injection = clamp(swirlMask * u.zoom_params.x * (0.08 + bass * 0.08) + drop, 0.0, 1.0);
  let retainedThickness = diffusedState.a * (0.988 - flowSpeed * 0.006);
  // ── Idea: stone outline ────────────────────────────────────────
  // The drop ring already pushes pigment. It also leaves a dark,
  // thicker front — the stone edge.
  let thickness = clamp(max(retainedThickness, injection) + abs(waveA.x * waveB.y) * 0.002 * detail + stone * 0.4, 0.0, 1.0) * (1.0 - clamp(gall, 0.0, 1.0) * 0.3);
  let injectedPigment = select(sourcePigment, dropColor / max(drop, 0.001), drop > 0.001);
  let basePigment = clamp(mix(diffusedState.rgb * 0.995, injectedPigment, injection), vec3<f32>(0.0), vec3<f32>(1.5));
  let pigment = mix(basePigment, basePigment * vec3<f32>(0.42, 0.38, 0.5), clamp(stone * 2.0, 0.0, 0.65));
  let state = vec4<f32>(pigment, thickness);
  textureStore(dataTextureA, pixel, state);

  let effectRgb = pigment * (0.5 + thickness * 0.9) + palette(fract(thickness + time * 0.02)) * thickness * 0.18;
  let alpha = clamp(source.a + (1.0 - source.a) * thickness, 0.0, 1.0);
  // ── Idea (2026-12-30): shadow on the tray floor ──────────────────
  // The ink floats on a deep tray of clear size and the photo lies at the
  // bottom, so the film throws a soft shadow down and to the right.
  var film = 0.0;
  for (var i = 1; i <= 3; i++) {
    let off = vec2<f32>(0.0045, 0.0075) * f32(i) / aspectVec;
    film += textureLoad(dataTextureC, historyCoord(uv - off, dims), 0).a;
  }
  let traySource = source.rgb * (1.0 - 0.6 * smoothstep(0.03, 0.6, film / 3.0) * (1.0 - 0.7 * thickness));
  let displayRgb = acesToneMap(traySource * (1.0 - thickness * 0.72) + effectRgb * thickness);
  textureStore(writeTexture, pixel, vec4<f32>(displayRgb, alpha));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
