// ═══════════════════════════════════════════════════════════════════
//  Gen Raptor Mini Flow
//  Category: advanced-hybrid
//  Features: generative, mouse-driven, flow-field, cellular, audio-reactive, upgraded-rgba
//  Complexity: Very High
//  Chunks From: gen-raptor-mini.wgsl, conv-structure-tensor-flow.wgsl
//  Created: 2026-04-18
//  By: Agent CB-5 — Generative & Hybrid Enhancer
//  Upgraded: 2026-11-20, 2026-11-29, 2026-12-07
//  Ideas: streamlined body along heading (structure-tensor orientation, §12.2A); pursuit wake (soft inverse-square, §12.2F); lane sense toward the prey; stalk-and-pounce gait; eyeshine; pounce dust (C read: the launch kicks up dust that hangs and settles where it was kicked); leap shadow (a ground shadow that separates from the body and shrinks mid-pounce)
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = -26 - 0.98*D, D = pounce-dust density 0..1
//             (C.a in (-27, -26] = ours; zero C / any alpha in [0,1] reads D = 0). writeTexture alpha unchanged.
// ═══════════════════════════════════════════════════════════════════
//  Predatory raptor agents navigate structure-tensor flow fields,
//  hunting along image edges and orientations. Their trails follow
//  dominant eigenvectors while audio rage pulses through the swarm.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ CHUNK: hash21 (from gen-raptor-mini.wgsl) ═══
fn hash21(p: vec2<f32>) -> vec2<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  p3 += vec3<f32>(dot(p3, p3.yzx + vec3<f32>(33.33)));
  return fract((p3.xx + p3.yz) * p3.zy);
}

fn safeNorm(v: vec2<f32>, fallback: vec2<f32>) -> vec2<f32> {
  let l2 = dot(v, v);
  return select(fallback, v * inverseSqrt(max(l2, 1e-12)), l2 > 1e-10);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn sampleLuma(uv: vec2<f32>, pixelSize: vec2<f32>, dx: i32, dy: i32) -> f32 {
  let offset = vec2<f32>(f32(dx), f32(dy)) * pixelSize;
  return dot(textureSampleLevel(readTexture, u_sampler, uv + offset, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
}

// ═══ CHUNK: structureTensor (from conv-structure-tensor-flow.wgsl) ═══
// Sobel tensor of one 3×3 neighbourhood (reading order, centre unused).
fn sobelTensor(a: f32, b: f32, c: f32, d: f32, f: f32, g: f32, h: f32, i: f32) -> vec3<f32> {
  let gx = -a - 2.0 * d - g + c + 2.0 * f + i;
  let gy = -a - 2.0 * b - c + g + 2.0 * h + i;
  return vec3<f32>(gx * gx, gy * gy, gx * gy);
}

// 3×3 Sobel tensors averaged over a 3×3 window. Same numbers as before from the
// 25 distinct taps (the old form fetched 108, mostly repeats).
fn smoothTensor(uv: vec2<f32>, pixelSize: vec2<f32>) -> vec3<f32> {
  let p00 = sampleLuma(uv, pixelSize, -2, -2);
  let p01 = sampleLuma(uv, pixelSize, -1, -2);
  let p02 = sampleLuma(uv, pixelSize, 0, -2);
  let p03 = sampleLuma(uv, pixelSize, 1, -2);
  let p04 = sampleLuma(uv, pixelSize, 2, -2);
  let p10 = sampleLuma(uv, pixelSize, -2, -1);
  let p11 = sampleLuma(uv, pixelSize, -1, -1);
  let p12 = sampleLuma(uv, pixelSize, 0, -1);
  let p13 = sampleLuma(uv, pixelSize, 1, -1);
  let p14 = sampleLuma(uv, pixelSize, 2, -1);
  let p20 = sampleLuma(uv, pixelSize, -2, 0);
  let p21 = sampleLuma(uv, pixelSize, -1, 0);
  let p22 = sampleLuma(uv, pixelSize, 0, 0);
  let p23 = sampleLuma(uv, pixelSize, 1, 0);
  let p24 = sampleLuma(uv, pixelSize, 2, 0);
  let p30 = sampleLuma(uv, pixelSize, -2, 1);
  let p31 = sampleLuma(uv, pixelSize, -1, 1);
  let p32 = sampleLuma(uv, pixelSize, 0, 1);
  let p33 = sampleLuma(uv, pixelSize, 1, 1);
  let p34 = sampleLuma(uv, pixelSize, 2, 1);
  let p40 = sampleLuma(uv, pixelSize, -2, 2);
  let p41 = sampleLuma(uv, pixelSize, -1, 2);
  let p42 = sampleLuma(uv, pixelSize, 0, 2);
  let p43 = sampleLuma(uv, pixelSize, 1, 2);
  let p44 = sampleLuma(uv, pixelSize, 2, 2);
  var sum = vec3<f32>(0.0);
  sum += sobelTensor(p00, p01, p02, p10, p12, p20, p21, p22);
  sum += sobelTensor(p01, p02, p03, p11, p13, p21, p22, p23);
  sum += sobelTensor(p02, p03, p04, p12, p14, p22, p23, p24);
  sum += sobelTensor(p10, p11, p12, p20, p22, p30, p31, p32);
  sum += sobelTensor(p11, p12, p13, p21, p23, p31, p32, p33);
  sum += sobelTensor(p12, p13, p14, p22, p24, p32, p33, p34);
  sum += sobelTensor(p20, p21, p22, p30, p32, p40, p41, p42);
  sum += sobelTensor(p21, p22, p23, p31, p33, p41, p42, p43);
  sum += sobelTensor(p22, p23, p24, p32, p34, p42, p43, p44);
  return sum / 9.0;
}

// Coarse tensor of one lattice cell (9 taps spread over half the cell, four
// gradient estimates), so one animal has one heading. The 0.002 floor keeps
// flat sky from reading as perfectly oriented.
// Returns (axis.x, axis.y, coherency); the axis has x ≥ 0 like the HEAD angle.
fn cellTensor(centreUV: vec2<f32>, step: vec2<f32>) -> vec3<f32> {
  let a = sampleLuma(centreUV, step, -1, -1);
  let b = sampleLuma(centreUV, step, 0, -1);
  let c = sampleLuma(centreUV, step, 1, -1);
  let d = sampleLuma(centreUV, step, -1, 0);
  let e = sampleLuma(centreUV, step, 0, 0);
  let f = sampleLuma(centreUV, step, 1, 0);
  let g = sampleLuma(centreUV, step, -1, 1);
  let h = sampleLuma(centreUV, step, 0, 1);
  let i = sampleLuma(centreUV, step, 1, 1);
  let gx = vec4<f32>(b + e - a - d, c + f - b - e, e + h - d - g, f + i - e - h);
  let gy = vec4<f32>(d + e - a - b, e + f - b - c, g + h - d - e, h + i - e - f);
  let J = 0.0625 * vec3<f32>(dot(gx, gx), dot(gy, gy), dot(gx, gy));
  // Half-angle form of θ = ½·atan2(2Jxy, Jxx − Jyy); flat cells give (1, 0).
  let v = vec2<f32>(J.x - J.y, 2.0 * J.z);
  let diff = length(v);
  let c2 = select(1.0, v.x / max(diff, 1e-12), diff > 1e-6);
  let axis = vec2<f32>(sqrt(max(0.5 + 0.5 * c2, 0.0)),
                       sqrt(max(0.5 - 0.5 * c2, 0.0)) * select(1.0, -1.0, v.y < -1e-6));
  return vec3<f32>(axis, diff / (J.x + J.y + 0.002));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coords = vec2<i32>(global_id.xy);
  if (global_id.x >= dims.x || global_id.y >= dims.y) { return; }

  let dimsF = vec2<f32>(dims);
  let uv = (vec2<f32>(coords) - 0.5 * dimsF) / dimsF.y;
  let screen_uv = (vec2<f32>(coords) + 0.5) / dimsF;
  let pixelSize = 1.0 / dimsF;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;

  // Parameters
  let turnSpeed = u.zoom_params.x;
  let maxSpeed = u.zoom_params.y;
  let rageDuration = u.zoom_params.z;
  let flowInfluence = u.zoom_params.w;

  // Audio rage mode
  let rage = bass * 3.0;

  // Structure tensor flow at this pixel (the ground under the swarm)
  let tensor = smoothTensor(screen_uv, pixelSize);
  let Jxx = tensor.x;
  let Jyy = tensor.y;
  let Jxy = tensor.z;

  let trace = Jxx + Jyy;
  let diff = sqrt(max((Jxx - Jyy) * (Jxx - Jyy) + 4.0 * Jxy * Jxy, 0.0));
  let lambda1 = (trace + diff) * 0.5;
  let lambda2 = (trace - diff) * 0.5;

  // Coherency: how strongly oriented
  let coherency = select(0.0, (lambda1 - lambda2) / (lambda1 + lambda2 + 0.0001), lambda1 + lambda2 > 0.0001);

  // Mouse target, in the same space as uv (HEAD mapped it at twice the scale).
  let mouse = (vec2<f32>(u.zoom_config.y, u.zoom_config.z) - 0.5) * vec2<f32>(dimsF.x / dimsF.y, 1.0);

  // Raptor cellular simulation
  let scale_pattern = 4.0;
  let cells = scale_pattern * 5.0;
  let st = uv * cells;
  let cellPx = cells / dimsF.y;                    // one pixel in cell units
  let tapStep = vec2<f32>(0.25 / cells) * vec2<f32>(dimsF.y / dimsF.x, 1.0);

  let bodyRadius = min(0.2 * (1.0 + rage * 0.5), 0.45);
  let glow_radius = 0.15 + rageDuration * 0.3;
  let moving = clamp(maxSpeed * 5.0, 0.0, 1.0);    // speed 0 = resting, centred

  var bodyCol = vec3<f32>(0.0);
  var cover = 0.0;
  var glow = 0.0;
  var wakeRGB = vec3<f32>(0.0);
  var wakeA = 0.0;
  var eyes = 0.0;
  var socket = 0.0;
  var kick = 0.0;     // Idea 6: dust raised this frame by launching hind feet
  var shadow = 0.0;   // Idea 7: ground shadow under the animals

  // Each raptor belongs to one cell and never strays more than a cell from its
  // centre, so the 2×2 block around this pixel holds every animal that can reach it.
  // (HEAD scrolled one shared lattice by a per-pixel direction × time, which
  // tore every animal into noise within seconds.)
  let base = floor(st - 0.5);
  for (var n = 0; n < 4; n++) {
    let id = base + vec2<f32>(f32(n % 2), f32(n / 2));
    let centre = id + 0.5;
    let rel = st - centre;
    let window = smoothstep(1.0, 0.8, max(abs(rel.x), abs(rel.y)));
    if (window <= 0.0) { continue; }

    let cuv = centre / cells;
    let tc = cellTensor((cuv * dimsF.y + 0.5 * dimsF + 0.5) / dimsF, tapStep);
    let axis = tc.xy;
    let coh = tc.z;
    let preyVec = mouse - cuv;
    let toPrey = safeNorm(preyVec, vec2<f32>(0.0));
    let hunger = 1.0 / (1.0 + dot(preyVec, preyVec) * 7.0);

    // ── Idea 3: lane sense toward the prey ──────────────────────────────
    // The tensor gives an AXIS, not a direction. The hunter takes whichever
    // sense of its flow lane closes on the cursor.
    let lane = select(axis, -axis, dot(axis, toPrey) < 0.0);

    // Blend flow direction with mouse direction
    let flowDir = mix(toPrey, lane, flowInfluence);
    // Turn speed controls how intensely they align to flow
    let dir = mix(safeNorm(cuv, vec2<f32>(0.0)), flowDir, turnSpeed);
    let heading = safeNorm(dir, lane);

    let rng = hash21(id);

    // ── Idea 4: stalk-and-pounce gait ───────────────────────────────────
    // One loop: a slow crouched creep, then a lunge. The animal's own speed
    // shortens or lengthens it, and it lunges farther close to the prey.
    let phase = fract(time * maxSpeed * 1.3 + rng.y);
    let lungeX = clamp((phase - 0.55) / 0.38, 0.0, 1.0);
    let travel = 0.35 * phase + 0.65 * lungeX * lungeX * (3.0 - 2.0 * lungeX);
    let burst = 4.0 * lungeX * (1.0 - lungeX) * moving;
    let crouch = (1.0 - smoothstep(0.35, 0.6, phase)) * moving;
    let reach = 0.2 + 0.07 * coh + 0.1 * hunger;
    let env = mix(1.0, smoothstep(0.0, 0.14, phase) * (1.0 - smoothstep(0.88, 1.0, phase)), moving) * window;
    let local = rel - heading * reach * (2.0 * travel - 1.0) * moving;

    // ── Idea 1: streamlined body (structure-tensor orientation → anisotropic kernel, §12.2A)
    // Measure the body SDF in the raptor's heading frame: stretched along dir by
    // 1 + 0.8·coherency, squeezed across by the inverse (area-preserving). Strongly
    // oriented image regions give long slim raptors, flat regions give discs.
    // The stretch is clamped so the body never outgrows its own cell.
    let hFrame = vec2<f32>(dot(local, heading), dot(local, vec2<f32>(-heading.y, heading.x)));
    let gait = 1.0 - 0.18 * crouch + (0.35 + 0.25 * hunger) * burst;
    let stretch = min((1.0 + 0.8 * coh) * gait, max(1.0, 0.48 / bodyRadius));
    let dist = length(vec2<f32>(hFrame.x / stretch, hFrame.y * stretch)) - bodyRadius;

    // cos(θ + π + 2πk) for k = 0, .33, .67 — HEAD's axis-angle hue without trig.
    let flowHue = vec3<f32>(0.5) - 0.5 * vec3<f32>(
      axis.x,
      -0.48175 * axis.x - 0.87631 * axis.y,
      -0.48175 * axis.x + 0.87631 * axis.y
    );

    glow = max(glow, smoothstep(glow_radius, 0.0, dist) * env);

    // ── Idea 6: pounce dust (source). The hind feet push off as the lunge starts (burst rising
    // through its first half): dust is kicked up just behind and under the body.
    let push = burst * (1.0 - lungeX) * 2.0;
    let rearD = length(vec2<f32>((hFrame.x + bodyRadius * stretch * 0.7) / 1.6, hFrame.y)) - bodyRadius * 0.9;
    kick = max(kick, clamp(push, 0.0, 1.0) * smoothstep(0.12, -0.05, rearD) * env);

    // ── Idea 7: leap shadow. Airborne mid-pounce (burst), the animal's shadow stays on the ground
    // under the launch line: it lags behind the body, shrinks and sharpens, and grows back on landing.
    let lift = burst;
    let shLocal = hFrame + vec2<f32>(0.10 * lift + 0.04, -0.05);
    let shR = bodyRadius * (1.0 - 0.3 * lift);
    let shD = length(vec2<f32>(shLocal.x / stretch, shLocal.y * stretch)) - shR;
    shadow = max(shadow, (1.0 - smoothstep(-0.04, 0.10 + 0.08 * (1.0 - lift), shD)) * (0.35 + 0.25 * lift) * env);

    // Animals overlap in one fixed order (by cell), so a body never splits.
    let c = clamp(0.5 - dist / cellPx, 0.0, 1.0) * env;
    // Raptor body with flow-aligned color
    var skin = flowHue * (0.5 + 0.5 * rng.x) + vec3<f32>(rage * 0.8, 0.0, 0.0);
    // Scale pattern on raptor (rides the body)
    skin *= fract(length(local * rageDuration * 10.0));
    bodyCol = mix(bodyCol, skin, select(0.0, c / max(c + cover * (1.0 - c), 1e-4), c > 0.0));
    cover = c + cover * (1.0 - c);
    eyes *= 1.0 - c;
    socket *= 1.0 - c;

    // ── Idea 2: pursuit wake (soft inverse-square, §12.2F) ───────────────
    // A raptor moving at max speed drags a comet tail behind it along −heading.
    // Measured from the body centre so it grows out of the body without a seam;
    // length grows with speed and coherency (and the lunge) but is capped at
    // 0.49 cell. Width tapers to a point; brightness falls as 1/(1+(a/a0)²) —
    // a core radius instead of a singularity.
    let bodyRear = bodyRadius * stretch;
    let behind = max(-hFrame.x, 0.0);
    let tailLen = max(min(bodyRear + (0.12 + 0.26 * maxSpeed) * (1.0 + 0.6 * coh) * (0.75 + 0.6 * burst), 0.49 + 0.24 * burst), 0.05);
    let taper = clamp(1.0 - behind / tailLen, 0.0, 1.0);
    let tailW = 1.0 * bodyRadius / stretch * taper;
    let across = exp(-hFrame.y * hFrame.y / (tailW * tailW + 0.002));
    let a0 = 0.8 * tailLen;
    let rise = smoothstep(0.0, 0.12, -hFrame.x);   // nothing ahead of the body
    let wake = rise * taper * across / (1.0 + (behind * behind) / (a0 * a0)) * env;
    wakeRGB = max(wakeRGB, (flowHue * 0.7 + vec3<f32>(0.3)) * wake);
    wakeA = max(wakeA, wake);

    // ── Idea 5: eyeshine ────────────────────────────────────────────────
    // Two forward eyes. The tapetum throws light back when the animal looks
    // at its prey, so the ones locked on flare and the rest only glint.
    let eyePos = vec2<f32>(0.56 * bodyRadius * stretch, 0.43 * bodyRadius / stretch);
    let eyeRel = vec2<f32>(hFrame.x - eyePos.x, abs(hFrame.y) - eyePos.y);
    let eyeR = max(0.065, 0.8 * cellPx);
    let facing = max(dot(heading, toPrey), 0.0);
    let lock = facing * facing;
    let eyeD = dot(eyeRel, eyeRel) / (eyeR * eyeR);
    socket = max(socket, c * (1.0 - smoothstep(0.0, 7.0, eyeD)));
    eyes = max(eyes, (1.0 - smoothstep(0.15, 1.7, eyeD)) * (0.3 + 0.7 * lock) * env);
  }

  // Trail / Background with flow-aligned glow
  let trail = mix(vec3<f32>(0.01, 0.02, 0.03), vec3<f32>(0.05, 0.1, 0.05), pow(max(0.0, 1.0 - length(uv - mouse)), 2.0));
  // Flow field visualization underneath
  let flowVis = vec3<f32>(
    0.5 + 0.5 * cos(6.28318 * (coherency + 0.0)),
    0.5 + 0.5 * cos(6.28318 * (coherency + 0.33)),
    0.5 + 0.5 * cos(6.28318 * (coherency + 0.67))
  ) * 0.1 * coherency;
  var col = mix(trail + flowVis, vec3<f32>(0.2, 0.8, 0.3), glow * 0.5);
  col += wakeRGB * (2.0 + 0.5 * min(rage, 2.0));
  col *= 1.0 - shadow;   // Idea 7: shadows fall on the ground and the wake, under the bodies

  col = mix(col, bodyCol, cover);
  col *= 1.0 - 0.8 * socket;
  col = mix(col, vec3<f32>(3.2, 3.0, 1.1), clamp(eyes, 0.0, 1.0));
  let alpha = clamp(max(mix(max(glow * 0.35, wakeA * 0.5), 1.0, cover), eyes), 0.0, 1.0);

  // Floor: ACES on display RGB.
  var display = acesToneMap(col);

  // ── Idea 6: pounce dust (THE READ). Dust kicked up by a launch hangs where it was kicked and
  // settles: D = max(kick x grain, D_prev x 0.94), a scalar density at a fixed place, so nothing is
  // dragged across the frame and a resting swarm raises none. D lives in A.a (-26 - 0.98 D); a zero C
  // or another effect's alpha (>= 0) reads D = 0. Shown in display space as a warm haze on the
  // ground; bodies and eyes stay in front of it.
  let prevC = textureLoad(dataTextureC, coords, 0);
  let dPrev = select(0.0, (-26.0 - prevC.a) / 0.98, prevC.a <= -26.0 && prevC.a > -27.0);
  let grain = 0.55 + 0.45 * hash21(floor(vec2<f32>(coords) / 2.0) + vec2<f32>(floor(time * 4.0), 3.0)).x;
  let dust = clamp(max(kick * grain, dPrev * 0.94), 0.0, 1.0);
  display = mix(display, vec3<f32>(0.50, 0.42, 0.31), dust * 0.38 * (1.0 - cover) * (1.0 - clamp(eyes, 0.0, 1.0)));
  textureStore(writeTexture, coords, vec4<f32>(display, alpha));
  textureStore(dataTextureA, coords, vec4<f32>(display, -26.0 - 0.98 * dust));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, screen_uv, 0.0).r;
  textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
