// ═══════════════════════════════════════════════════════════════════
//  Volumetric Spiral Galaxy
//  Category: simulation
//  Features: simulation, procedural, volumetric, spiral-galaxy, audio-reactive, upgraded-rgba
//  Complexity: Very High
//  Upgraded: 2026-10-25, 2026-12-07
//  Ideas: trailing dust lane; core blackbody (§12.2F); core-flare light echo; HII star-forming knots
//  A packing: uniform state (bass EMA, flare energy, flare age s, tag+clock -147 - 0.99*fract(t/8)); C = previous A
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn valueNoise2D(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i + vec2<f32>(0.0, 0.0)), hash12(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var v = 0.0;
  var a = 0.5;
  var rot = mat2x2<f32>(cos(0.5), sin(0.5), -sin(0.5), cos(0.5));
  var pos = p;
  for(var i: i32 = 0; i < octaves; i = i + 1) {
    v = v + a * valueNoise2D(pos);
    pos = rot * pos * 2.0 + 100.0;
    a = a * 0.5;
  }
  return v;
}

fn spiralArmDensity(p: vec2<f32>, arms: f32, tightness: f32) -> f32 {
  let r = length(p);
  let angle = atan2(p.y, p.x);
  let spiralAngle = log(max(r, 0.001)) * tightness;
  let armPhase = (angle - spiralAngle) * arms;
  let armDist = abs(fract(armPhase / 6.2831853) - 0.5) * 2.0;
  let radialFalloff = exp(-r * 2.5);
  let armWidth = 0.12 + radialFalloff * 0.15;
  var density = smoothstep(armWidth, 0.0, armDist) * radialFalloff;
  let bulge = exp(-r * r * 5.0);
  density = density + bulge * 0.4;
  return density;
}

fn nebulaClouds(p: vec2<f32>, time: f32) -> f32 {
  let warp = vec2<f32>(
    fbm(p * 1.5 + time * 0.08, 4),
    fbm(p * 1.5 + vec2<f32>(5.2, 1.3) + time * 0.1, 4)
  );
  let warped = p + warp * 0.5;
  let clouds = fbm(warped * 2.5 + vec2<f32>(time * 0.03, 0.0), 5);
  return clouds * clouds;
}

fn keplerianOrbit(ringIndex: f32, time: f32) -> vec2<f32> {
  let baseRadius = 0.08 + ringIndex * 0.06;
  let orbitSpeed = 0.15 / sqrt(max(baseRadius, 0.02));
  let angle = time * orbitSpeed + ringIndex * 2.4;
  return vec2<f32>(cos(angle), sin(angle)) * baseRadius;
}

fn starParticleGlow(p: vec2<f32>, time: f32) -> vec3<f32> {
  var glow = vec3<f32>(0.0);
  let armCount = 3.0;
  for(var arm: i32 = 0; arm < 3; arm = arm + 1) {
    let fArm = f32(arm);
    let armOffset = fArm * 6.2831853 / armCount;
    for(var ring: i32 = 0; ring < 8; ring = ring + 1) {
      let fRing = f32(ring);
      let pos = keplerianOrbit(fRing, time + armOffset * 0.3);
      let rot = mat2x2<f32>(cos(armOffset), -sin(armOffset), sin(armOffset), cos(armOffset));
      let worldPos = rot * pos;
      let d = length(p - worldPos);
      let mass = 1.0 / (1.0 + fRing * 0.25);
      let brightness = mass / (1.0 + d * d * 1500.0);
      let temp = 1.0 - fRing * 0.1;
      let starColor = vec3<f32>(1.0, 0.75 + temp * 0.2, 0.5 + temp * 0.3);
      glow = glow + starColor * brightness;
    }
  }
  return glow;
}

fn galaxyHalo(p: vec2<f32>, time: f32) -> f32 {
  let r = length(p);
  let halo = exp(-r * 1.8) * 0.15;
  let turbulence = fbm(p * 4.0 + time * 0.05, 3) * 0.08;
  return halo + turbulence;
}

fn colorTemperature(t: f32) -> vec3<f32> {
  let r = 1.0;
  let g = mix(0.5, 0.95, t);
  let b = mix(0.25, 0.85, t);
  return vec3<f32>(r, g, b);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
    max(x * (2.43 * x + 0.59) + 0.14, vec3<f32>(0.001)),
    vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }
  let uv = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let zoom = max(u.zoom_params.x, 0.1);
  let pan = vec2<f32>(u.zoom_params.y, u.zoom_params.z);
  let centeredUV = (uv - 0.5) / zoom + 0.5 + (pan - 0.5);
  let aspect = resolution.x / resolution.y;
  let p = (centeredUV - 0.5) * vec2<f32>(aspect, 1.0) * 3.5;

  let armDensity = spiralArmDensity(p, 3.0, 2.2);
  let clouds = nebulaClouds(p, time);
  let stars = starParticleGlow(p, time) * (1.0 + treble * 0.28);
  let halo = galaxyHalo(p, time);

  let integratedDensity = armDensity * (0.6 + clouds * 0.4) + halo;
  let bulge = exp(-length(p) * length(p) * 4.0);

  let hotGas = integratedDensity * 0.9 + bulge * 0.6;
  let dustScattering = integratedDensity * clouds * 0.5 + bulge * 0.25;
  let synchrotron = integratedDensity * clouds * 0.35 + armDensity * 0.2;

  // ── Idea: core blackbody (§12.2F) ──
  // The bulge temperature the shader already feeds to colorTemperature runs hotter, and bass lifts it.
  let temp = clamp(0.5 + bulge * 0.5 + bass * bulge * 0.45, 0.0, 1.0);
  let gasColor = colorTemperature(temp);

  var r = hotGas * gasColor.r + stars.r * 0.6;
  var g = dustScattering * 0.7 + hotGas * gasColor.g * 0.4 + stars.g * 0.5;
  var b = synchrotron * 1.8 + hotGas * gasColor.b * 0.3 + stars.b * 0.35 + bulge * 0.1;

  let opticalDepth = clamp(integratedDensity + bulge * 0.6 + stars.r * 0.3, 0.0, 1.0);
  var galaxyColor = vec3<f32>(r, g, b);

  // ── Idea 4: HII star-forming knots ──
  // Pink H-alpha knots strung along the arm crests, outside the bulge.
  let knotN = valueNoise2D(p * 9.0 + vec2<f32>(3.7, 11.2));
  let knots = smoothstep(0.72, 0.9, knotN) * smoothstep(0.08, 0.3, armDensity) * (1.0 - bulge);
  galaxyColor += vec3<f32>(1.0, 0.32, 0.5) * knots * 0.4;
  galaxyColor += vec3<f32>(1.05, 0.9, 0.7) * bulge * bulge * (0.12 + bass * 0.4);

  // ── Idea: trailing dust lane ──
  // Same log spiral as spiralArmDensity (3 arms, tightness 2.2), phase shifted behind the crest.
  let rG = length(p);
  let armPhase = (atan2(p.y, p.x) - log(max(rG, 0.001)) * 2.2) * 3.0;
  let trailDist = abs(fract((armPhase - 0.62) / 6.2831853) - 0.5) * 2.0;
  let dustLane = smoothstep(0.2, 0.02, trailDist) * exp(-rG * 2.1) * (1.0 - bulge);
  galaxyColor = galaxyColor * (1.0 - dustLane * 0.62);
  galaxyColor = mix(galaxyColor, galaxyColor * vec3<f32>(1.2, 0.68, 0.4), clamp(dustLane * 0.55, 0.0, 0.55));

  let texColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let opacity = clamp(u.zoom_params.w, 0.0, 1.0);
  let cover = clamp(opticalDepth * (1.0 - dustLane * 0.35) * opacity, 0.0, 1.0);
  var finalRGB = aces(max(mix(texColor.rgb, galaxyColor, cover), vec3<f32>(0.0)));

  // ── Idea 3: core-flare light echo ──
  // A bass kick flares the core; its light sweeps outward and lights the dust as an
  // expanding ring (a light echo). Uniform state from ONE previous-frame texel:
  // (bass EMA, flare energy, flare age in s, tag+clock in (-148,-147]).
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let clk = fract(time / 8.0);
  let prevClk = (-147.0 - st.w) / 0.99;
  let dtE = fract(clk - prevClk) * 8.0;
  let okE = st.w > -148.0 && st.w <= -147.0 && dtE <= 0.5;
  let bassEma = select(bass, mix(bass, st.x, exp(-dtE / 0.25)), okE);
  let onset = max(bass - select(bass, st.x, okE), 0.0);
  let ageP = select(99.0, st.z + dtE, okE);
  let eP = select(0.0, st.y, okE);
  let restart = onset > 0.08 && onset > eP * exp(-ageP / 0.9);
  let flareE = select(eP, min(onset, 1.0), restart);
  let flareAge = select(min(ageP, 99.0), 0.0, restart);
  let ringR = 0.9 * flareAge;
  let ringW = 0.06 + 0.1 * flareAge;
  let ringProfile = exp(-pow((rG - ringR) / ringW, 2.0));
  let echo = flareE * exp(-flareAge / 0.9) * ringProfile
           * clamp(dustScattering * 1.5 + integratedDensity * 0.6 + halo * 2.5, 0.0, 1.0) * opacity * 1.5
           * smoothstep(0.04, 0.22, rG);
  finalRGB = clamp(finalRGB + vec3<f32>(0.75, 0.86, 1.0) * echo * (1.0 - finalRGB * 0.5), vec3<f32>(0.0), vec3<f32>(1.0));
  let finalAlpha = mix(texColor.a, cover, 0.85);

  let coord = vec2<i32>(global_id.xy);
  textureStore(writeTexture, coord, vec4<f32>(finalRGB, finalAlpha));
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(bassEma, flareE, flareAge, -147.0 - 0.99 * clk));
}
