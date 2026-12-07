// ═══════════════════════════════════════════════════════════════════
//  Fluid Coupling
//  Category: interactive-mouse
//  Features: mouse-driven, fluid-simulation, temporal, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-26, 2026-12-06, 2026-12-07
//  Ideas: speed-thinning (§12.2C); Kármán street; vorticity confinement; film rim; contact line; streamwise draft
//  A packing: raw vel.xy, packed pointer, density
// ═══════════════════════════════════════════════════════════════════
//  The mouse drags a viscous fluid over the image. Fluid thickness
//  determines color absorption and blur. Fast movement sheds a street.
//  Alpha carries fluid density. A is the sim, not display.

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// 11 bits each. +1 so a zero texel means "no previous pointer yet".
fn packMouse(m: vec2<f32>) -> f32 {
  let q = floor(clamp(m, vec2<f32>(0.0), vec2<f32>(1.0)) * 2047.0);
  return q.x + q.y * 2048.0 + 1.0;
}

fn unpackMouse(p: f32) -> vec2<f32> {
  let s = max(p - 1.0, 0.0);
  let y = floor(s / 2048.0);
  let x = s - y * 2048.0;
  return vec2<f32>(x, y) / 2047.0;
}

fn loadC(pixel: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(pixel, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

fn historyBilinear(uv: vec2<f32>, dims: vec2<i32>) -> vec4<f32> {
  let p = clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)) * vec2<f32>(dims) - vec2<f32>(0.5);
  let base = vec2<i32>(floor(p));
  let f = fract(p);
  let s00 = loadC(base, dims);
  let s10 = loadC(base + vec2<i32>(1, 0), dims);
  let s01 = loadC(base + vec2<i32>(0, 1), dims);
  let s11 = loadC(base + vec2<i32>(1, 1), dims);
  return mix(mix(s00, s10, f.x), mix(s01, s11, f.x), f.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  let dims = vec2<i32>(resolution);
  let uv = vec2<f32>(global_id.xy) / resolution;
  let aspect = resolution.x / max(resolution.y, 1.0);
  let time = u.config.x;

  let viscosity = mix(0.92, 0.99, u.zoom_params.x);
  let mouseRadius = mix(0.03, 0.15, u.zoom_params.y);
  let colorShift = u.zoom_params.z;
  let vortexStrength = u.zoom_params.w * 2.0;

  // extraBuffer is cleared every frame, so a pointer stored there never
  // survived. C.z was a fake curl nothing read. It now carries the pointer
  // from last frame (every texel writes the same value).
  let mousePos = u.zoom_config.yz;
  let prevPack = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0).z;
  let prevMouse = select(mousePos, unpackMouse(prevPack), prevPack > 0.5);
  let mouseVel = (mousePos - prevMouse) * 60.0;
  let mouseSpeed = length(mouseVel);

  let px = vec2<f32>(1.0) / resolution;
  let prevState = historyBilinear(uv, dims);
  let prevVel = prevState.xy;

  let backUV = clamp(uv - prevVel * px * 2.0, vec2<f32>(0.0), vec2<f32>(1.0));
  let advected = historyBilinear(backUV, dims);

  var vel = advected.xy * viscosity;
  var dens = advected.w * viscosity;

  let toMouse = (uv - mousePos) * vec2<f32>(aspect, 1.0);
  let dist = length(toMouse);
  let influence = smoothstep(mouseRadius, 0.0, dist);

  vel = vel + mouseVel * influence * 0.5;

  let vortexDir = vec2<f32>(-mouseVel.y, mouseVel.x);
  vel = vel + vortexDir * influence * vortexStrength * mouseSpeed;

  // ── Idea 1: speed-thinning (§12.2C) ────────────────────────────
  // A slow stroke pools. A fast stroke leaves a thread. Viscosity
  // still decays whatever was deposited.
  let thin = 1.0 / (1.0 + mouseSpeed * 2.2);
  // The old 0.018 deposit left a film too thin to tint or rim the photo,
  // so a drag read as the untouched picture. Speed-thinning still scales it.
  dens = dens + influence * thin * 0.07;

  // ── Idea 2: Kármán street ──────────────────────────────────────
  // Alternating shed vortices in the wake behind the pointer.
  // Quiet when the pointer is still. Vortex strength still scales it.
  let wakeSpeed = max(mouseSpeed, 0.001);
  let wakeDir = mouseVel / wakeSpeed;
  let behind = (mousePos - uv) * vec2<f32>(aspect, 1.0);
  let along = dot(behind, wakeDir);
  let across = abs(dot(behind, vec2<f32>(-wakeDir.y, wakeDir.x)));
  let streetPhase = sin(along * 42.0 - time * 7.0);
  let streetMask = smoothstep(0.0, 0.015, along) * exp(-along * 2.4) * exp(-across * 16.0);
  let shedding = smoothstep(0.05, 0.22, mouseSpeed);
  vel = vel + vec2<f32>(-wakeDir.y, wakeDir.x) * streetPhase * streetMask * vortexStrength * shedding * 0.15;

  // ── Idea: streamwise draft. A steady tail behind the pointer, along its heading.
  // The street stays the cross-wake. Stir Radius scales the draft. Still when parked.
  let draft = smoothstep(0.0, 0.02, along) * exp(-along * 1.3) * exp(-across * across * 90.0);
  vel = vel + wakeDir * draft * mouseRadius * shedding * 0.8;

  // ── Idea 3: vorticity confinement ───────────────────────────────
  // The grid damps the small eddies. Curl of the stored velocity, then
  // a push along the gradient of |curl|, puts them back. Vortex Strength
  // still scales it. C.z is the pointer, so curl is computed from vel.
  let pix = vec2<i32>(global_id.xy);
  let vr = loadC(pix + vec2<i32>(1, 0), dims).y;
  let vl = loadC(pix + vec2<i32>(-1, 0), dims).y;
  let vb = loadC(pix + vec2<i32>(0, 1), dims).x;
  let vt = loadC(pix + vec2<i32>(0, -1), dims).x;
  let curlC = 0.5 * ((vr - vl) - (vb - vt));
  let curlR = 0.5 * ((loadC(pix + vec2<i32>(2, 0), dims).y - loadC(pix, dims).y) - (loadC(pix + vec2<i32>(1, 1), dims).x - loadC(pix + vec2<i32>(1, -1), dims).x));
  let curlL = 0.5 * ((loadC(pix, dims).y - loadC(pix + vec2<i32>(-2, 0), dims).y) - (loadC(pix + vec2<i32>(-1, 1), dims).x - loadC(pix + vec2<i32>(-1, -1), dims).x));
  let curlB = 0.5 * ((loadC(pix + vec2<i32>(1, 1), dims).y - loadC(pix + vec2<i32>(-1, 1), dims).y) - (loadC(pix + vec2<i32>(0, 2), dims).x - loadC(pix, dims).x));
  let curlT = 0.5 * ((loadC(pix + vec2<i32>(1, -1), dims).y - loadC(pix + vec2<i32>(-1, -1), dims).y) - (loadC(pix, dims).x - loadC(pix + vec2<i32>(0, -2), dims).x));
  let curlG = vec2<f32>(abs(curlR) - abs(curlL), abs(curlB) - abs(curlT));
  let curlN = curlG / max(length(curlG), 1e-4);
  vel = vel + vec2<f32>(curlN.y, -curlN.x) * curlC * vortexStrength * 0.06;

  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let elapsed = time - ripple.z;
    if (elapsed > 0.0 && elapsed < 2.0) {
      let rToMouse = (uv - ripple.xy) * vec2<f32>(aspect, 1.0);
      let rDist = length(rToMouse);
      let rInfluence = smoothstep(0.2, 0.0, rDist) * exp(-elapsed * 1.5);
      let outward = select(vec2<f32>(0.0), normalize(rToMouse / vec2<f32>(aspect, 1.0)), rDist > 0.001);
      vel = vel + outward * rInfluence * 0.3;
      dens = dens + rInfluence * 0.5;
    }
  }

  let edgeDist = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
  let edgeDamp = smoothstep(0.05, 0.1, edgeDist);
  vel = vel * edgeDamp;

  vel = clamp(vel, vec2<f32>(-0.5), vec2<f32>(0.5));
  dens = clamp(dens, 0.0, 2.0);

  // vel is in pixels (the advection step is vel * px). Carry the photo by
  // that same pixel velocity, more where the film is thick. Color
  // Absorption still scales how strongly the film drags the picture.
  let grab = colorShift * max(dens, influence * 0.45);
  let carry = vel * px * (6.0 + 48.0 * grab);
  let blurUV = clamp(uv - carry, vec2<f32>(0.0), vec2<f32>(1.0));
  let baseColor = textureSampleLevel(readTexture, u_sampler, blurUV, 0.0);

  let fluidTint = mix(vec3<f32>(1.0, 1.0, 1.0), vec3<f32>(0.95, 0.7, 0.32), clamp(grab * 1.8, 0.0, 1.0));
  let tinted = baseColor.rgb * fluidTint;

  let specNoise = hash12(uv * 180.0);
  let specPulse = 0.65 + 0.35 * sin(time * 1.1 + specNoise * 6.28318);
  let specular = pow(specNoise, 20.0) * specPulse * influence * dens * 3.0;
  var outColor = tinted + vec3<f32>(0.9, 0.95, 1.0) * specular;

  // ── Idea 4: film rim ────────────────────────────────────────────
  // The wet edge of the film is where thickness changes. Color
  // Absorption still scales how the film shows on the photo.
  let dR = loadC(pix + vec2<i32>(1, 0), dims).w;
  let dL = loadC(pix + vec2<i32>(-1, 0), dims).w;
  let dB = loadC(pix + vec2<i32>(0, 1), dims).w;
  let dT = loadC(pix + vec2<i32>(0, -1), dims).w;
  let rim = smoothstep(0.004, 0.03, length(vec2<f32>(dR - dL, dB - dT)));
  // ── Idea: contact line. A dark band on the inner shoulder of the rim.
  let gradLen = length(vec2<f32>(dR - dL, dB - dT));
  let contact = smoothstep(0.001, 0.01, gradLen) * (1.0 - smoothstep(0.02, 0.055, gradLen));
  outColor = outColor * (1.0 - contact * (0.35 + colorShift * 0.65));
  outColor = outColor + vec3<f32>(0.75, 0.9, 1.0) * rim * colorShift * dens * 0.45;

  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(vel, packMouse(mousePos), dens));

  let alpha = clamp(dens * 0.45 + influence * 0.12 + baseColor.a * 0.35, 0.0, 1.0);
  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(aces(max(outColor, vec3<f32>(0.0))), alpha));

  let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(d, 0.0, 0.0, 0.0));
}
