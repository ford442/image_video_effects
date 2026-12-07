// ═══════════════════════════════════════════════════════════════════
//  Radial Pixel Stretch
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-09, 2026-11-01, 2026-12-07
//  Ideas: radial Asendorf interval; ring seam at run close; spoke gutter; inward stack; sorted-run relaxation
//  A packing: state — r = held sort pressure (0..1), g = b = 0, a = -227 - 0.99*fract(t/8) (band (-228,-227] tag + clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGBA.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash22(p: vec2<f32>) -> vec2<f32> {
  var pp = p;
  let k1 = vec3<f32>(0.3183099, 0.3678794, 0.7071068);
  let k2 = vec2<f32>(0.27182818, 0.57721566);
  pp = fract(pp * k1.xy + dot(pp, k1.yz) + k2);
  return fract(pp * (k1.z + dot(pp, k2)));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let coord = vec2<i32>(global_id.xy);
  let uv = vec2<f32>(global_id.xy) / max(resolution, vec2<f32>(1.0));

  let stretchAmt = mix(0.0, 1.0, clamp(u.zoom_params.x, 0.0, 1.0));
  let threshold = mix(0.0, 1.0, clamp(u.zoom_params.y, 0.0, 1.0));
  let radius = mix(0.1, 0.9, clamp(u.zoom_params.z, 0.0, 1.0));
  let direction = mix(0.0, 1.0, clamp(u.zoom_params.w, 0.0, 1.0));
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);

  let aspect = resolution.x / max(resolution.y, 1.0);
  let mousePos = u.zoom_config.yz;
  let dist = distance(uv * vec2<f32>(aspect, 1.0), mousePos * vec2<f32>(aspect, 1.0));

  let breathe = radius * (1.0 + sin(time * (1.5 + bass)) * 0.15);
  let influenceNow = smoothstep(breathe, 0.0, dist);

  // ── Idea 5: sorted-run relaxation ──────────────────────────────
  // A sorted run that loses its pressure (the breathing rim shrinks, or the pointer moves on) does not snap back
  // to the photo: it relaxes. A.r holds the sort pressure as state and lets it fall in real time (tau 0.2 s),
  // accepted only with this file's band tag and dt <= 0.5 s. The stretched colour is still re-sampled from the
  // live photo below, so no colour is reused and a still frame stays sharp.
  let prevS = textureLoad(dataTextureC, coord, 0);
  let clock = fract(time / 8.0) * 8.0;
  let inBand = prevS.a <= -227.0 && prevS.a > -228.0;
  let prevClock = clamp(-227.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
  let dtS = fract((clock - prevClock) / 8.0) * 8.0;
  let validS = inBand && dtS > 0.0 && dtS <= 0.5;
  let influence = max(influenceNow, select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.3), validS));
  var clickFront = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let event = u.ripples[i];
    let age = max(time - event.z, 0.0);
    clickFront += exp(-age * 1.8) * exp(-abs(length((uv - event.xy) * vec2<f32>(aspect, 1.0)) - age * 0.42) * 58.0);
  }

  let color = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let luma = dot(color.rgb, vec3<f32>(0.299, 0.587, 0.114));
  let inRun = luma >= threshold;

  let audioStretch = stretchAmt * (1.0 + bass * 0.8 + held * 1.2 + clickFront);
  let stretchFactor = select(0.0, 1.0, inRun) * audioStretch * influence;
  let dirToMouse = normalize(mousePos - uv + vec2<f32>(0.0001));
  let jitter = hash22(uv * 1000.0 + time) * 0.08 - 0.04;
  let dir = mix(dirToMouse + jitter, -dirToMouse + jitter, step(0.5, direction));

  let twistAngle = influence * (0.2 + mids * 0.6);
  let cs = cos(twistAngle);
  let sn = sin(twistAngle);
  let tangent = vec2<f32>(-dir.y * cs - dir.x * sn, dir.x * cs - dir.y * sn);

  let isActive = select(0.0, 1.0, influence > 0.001);
  let radialRunner = sin(dist * 95.0 - time * (5.0 + mids * 7.0)) * influence;

  // Idea 1 — radial Asendorf: walk along radius, close when luma drops, keep brightest.
  var best = color.rgb;
  var bestL = luma;
  var closed = 0.0;
  let stepLen = 0.012 * (0.4 + stretchAmt);
  if (inRun && isActive > 0.0) {
    for (var i = 1; i <= 10; i = i + 1) {
      let sUV = clamp(uv - dir * stepLen * f32(i), vec2<f32>(0.0), vec2<f32>(1.0));
      let sCol = textureSampleLevel(readTexture, u_sampler, sUV, 0.0).rgb;
      let sL = dot(sCol, vec3<f32>(0.299, 0.587, 0.114));
      if (sL < threshold) {
        closed = 1.0;
        break;
      }
      if (sL > bestL) {
        bestL = sL;
        best = sCol;
      }
    }
  }

  // Idea 2 — ring seam at the closed end of the radial run.
  let nextUV = clamp(uv - dir * stepLen, vec2<f32>(0.0), vec2<f32>(1.0));
  let nextL = dot(textureSampleLevel(readTexture, u_sampler, nextUV, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
  let ringSeam = select(0.0, 1.0, inRun && nextL < threshold) * influence;

  // ── Idea 3: spoke gutter ───────────────────────────────────────
  // Angular bins around the pointer. The boundary between spokes is a
  // dark ray, gated by the existing influence and the luma run.
  let spokeAng = atan2(dirToMouse.y, dirToMouse.x);
  let spokePhase = fract(spokeAng * (24.0 / 6.2831853));
  let spoke = smoothstep(0.93, 1.0, spokePhase) * influence * select(0.0, 1.0, inRun);

  let finalUV = clamp(mix(uv, uv - dir * stretchFactor * 0.2 + tangent * isActive * (0.015 + radialRunner * 0.012), isActive), vec2<f32>(0.0), vec2<f32>(1.0));
  let caStrength = stretchFactor * 0.015;
  let rUV = finalUV + dir * caStrength;
  let bUV = finalUV - dir * caStrength;
  let r = textureSampleLevel(readTexture, u_sampler, rUV, 0.0).r;
  let g = textureSampleLevel(readTexture, u_sampler, finalUV, 0.0).g;
  let b = textureSampleLevel(readTexture, u_sampler, bUV, 0.0).b;
  let stretched = mix(vec3<f32>(r, g, b), best, 0.55 * f32(inRun) * isActive);
  // ── Idea 4: inward stack ───────────────────────────────────────
  // Direction below 0.5 pulls toward the pointer and piles the
  // brightest sample there. Outward runs spend saturation with stretch.
  let inward = 1.0 - step(0.5, direction);
  let pile = inward * influence * (1.0 - smoothstep(0.0, max(breathe, 0.001), dist)) * select(0.0, 1.0, inRun);
  let stacked = mix(stretched, best, pile * 0.55);
  let spentL = dot(stacked, vec3<f32>(0.299, 0.587, 0.114));
  let stretchedOut = mix(stacked, vec3<f32>(spentL), clamp((1.0 - inward) * stretchFactor * 0.35, 0.0, 0.45));

  let bloom = max(dot(stretchedOut, vec3<f32>(0.299, 0.587, 0.114)) - 0.8, 0.0) * 2.0;
  let alpha = mix(color.a, clamp(color.a + stretchFactor * 0.3 + bloom + ringSeam * 0.2 + spoke * 0.12 + pile * 0.1, 0.0, 1.0), isActive);
  let spectral = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + dist * 24.0 - time * (0.8 + treble));
  var rgb = mix(color.rgb, stretchedOut, isActive) + spectral * (abs(radialRunner) * 0.1 + clickFront * 0.2);
  rgb = rgb * (1.0 - 0.28 * spoke);
  rgb = rgb + vec3<f32>(0.16, 0.14, 0.11) * ringSeam * (0.5 + treble * 0.5);
  rgb = rgb * (1.0 + closed * mids * 0.04);
  let finalColor = vec4<f32>(acesToneMap(rgb), alpha);
  textureStore(writeTexture, coord, finalColor);
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(select(0.0, influence, influence > 0.001), 0.0, 0.0, -227.0 - 0.99 * (clock / 8.0)));
}
