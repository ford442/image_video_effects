// ═══════════════════════════════════════════════════════════════════
//  atmos_volumetric_fog
//  Category: atmospheric
//  Features: upgraded-rgba, depth-aware, physical-transmittance, volumetric-fog,
//            audio-reactive, aces-tone-map, temporal-feedback, chromatic-aberration,
//            mouse-light, god-ray-march, fbm-breakup, treble-motes, shockwave,
//            video-luma, bass-envelope
//  Upgraded: 2026-10-27, 2026-12-29
//  Ideas: depth-occluded shafts; forward-scattering phase
//  Ideas (2026-12-29): Kelvin-Helmholtz billows on the fog top; cleared lanes that close from their edges; lamp relief on the stored density
//  A packing: raw bass envelope, density, interaction and output alpha
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

// Fixed constants freed up by rewiring the sliders to light-transport params.
const RAY_STEPS: i32 = 10;          // radial god-ray march steps
const DEPTH_WEIGHT: f32 = 0.55;     // fixed depth-layering of fog alpha
const FOG_HEIGHT: f32 = 0.45;       // fixed height-fog falloff scale

fn physicalTransmittance(baseColor: vec3<f32>, opticalDepth: f32, absorptionCoeff: vec3<f32>) -> vec3<f32> {
  let transmittance = exp(-absorptionCoeff * opticalDepth);
  return baseColor * transmittance;
}

fn volumetricAlpha(density: f32, thickness: f32) -> f32 {
  return 1.0 - exp(-density * thickness);
}

fn depthLayeredAlpha(uv: vec2<f32>, depthWeight: f32) -> f32 {
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depthAlpha = mix(0.2, 1.0, depth);
  return mix(1.0, depthAlpha, depthWeight);
}

fn calculateFogAlpha(uv: vec2<f32>, opticalDepth: f32, density: f32) -> f32 {
  let volAlpha = volumetricAlpha(density, opticalDepth);
  let depthAlpha = depthLayeredAlpha(uv, DEPTH_WEIGHT);
  return clamp(volAlpha * depthAlpha, 0.0, 1.0);
}

fn hash(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash(i + vec2<f32>(0.0, 1.0)), hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var value = 0.0;
  var amplitude = 0.5;
  var frequency = 1.0;
  for (var i: i32 = 0; i < octaves; i++) {
    value += amplitude * noise(p * frequency);
    frequency *= 2.0;
    amplitude *= 0.5;
  }
  return value;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn bass_env(prev: f32, bass: f32, attack: f32, release: f32) -> f32 {
  let k = select(release, attack, bass > prev);
  return mix(prev, bass, k);
}

// ── Idea 1 (2026-12-29): Kelvin-Helmholtz billows ──
// Wind shear across the top of the bank rolls it into a row of vortices. Each one winds the lid
// round its centre, so the crests overhang. Storage row 0 is the ground: "up" is larger y.
// Returns 1 inside the bank, 0 above it.
fn billowLid(uv: vec2<f32>, aspect: f32, time: f32) -> f32 {
  let x = uv.x * aspect;
  let lid = 0.45 + 0.035 * sin(x * 2.1 + time * 0.05) + 0.02 * sin(x * 4.7 - time * 0.031);
  let roll = (x - time * 0.018) / 0.36;
  let cell = floor(roll);
  let local = vec2<f32>(fract(roll) - 0.5, (uv.y - lid) / 0.2);
  // Each crest curls up and relaxes on its own clock; the winding is gone at the cell border
  let curl = 1.5 + 3.4 * (0.5 + 0.5 * sin(time * 0.13 + hash(vec2<f32>(cell, 7.0)) * 6.2831853));
  let r2 = dot(local, local);
  let angle = curl * exp(-r2 * 14.0) * (1.0 - smoothstep(0.16, 0.25, r2));
  let height = local.y * cos(angle) + local.x * sin(angle);
  // Wind tears the edge into wisps, so it stays fog and not a cut-out
  let torn = (fbm(vec2<f32>(x * 8.0 - time * 0.12, uv.y * 11.0), 3) - 0.44) * 0.62;
  return 1.0 - smoothstep(-0.16, 0.2, height + torn);
}

fn storedDensity(p: vec2<i32>, size: vec2<i32>) -> f32 {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), size - vec2<i32>(1)), 0).g;
}

// Screen-space radial march from the pixel toward the mouse light. fbm fog
// density sampled along the ray occludes the light, carving visible shafts
// through the volume instead of a flat radial glow.
fn godRayShaft(uv: vec2<f32>, lightPos: vec2<f32>, time: f32, heightFalloff: f32, depth: f32) -> f32 {
  let rayVec = lightPos - uv;
  var occ = 0.0;
  var wsum = 0.0;
  for (var i = 0; i < RAY_STEPS; i++) {
    let t = f32(i) / f32(RAY_STEPS - 1);
    let p = uv + rayVec * t;
    let hFog = exp(-p.y / max(heightFalloff, 0.01));
    let n = fbm(p * 3.5 + vec2<f32>(time * 0.03, time * 0.012), 3);
    let d = max(0.0, hFog * (0.35 + 0.65 * n));
    let w = 1.0 - t * t;  // nearer samples occlude more strongly
    let sampleDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, clamp(p, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let visibility = 1.0 - smoothstep(0.03, 0.25, sampleDepth - depth);
    occ += d * w * visibility;
    wsum += w;
  }
  return occ / max(wsum, 0.0001);
}

// Sparse animated dust motes (hash sparkle). Twinkle is time-phased per cell;
// the motes are scaled by treble and revealed only inside bright shafts.
fn dustMotes(uv: vec2<f32>, time: f32, treble: f32) -> f32 {
  let grid = uv * 48.0;
  let cell = floor(grid);
  let seed = hash(cell);
  let jitter = (hash(cell + vec2<f32>(13.7, 41.3)) - 0.5) * 0.6;
  let moteShape = 1.0 - smoothstep(0.02, 0.09, length(fract(grid) - vec2<f32>(0.5) + jitter));
  let twinkle = 0.5 + 0.5 * sin(time * (2.0 + seed * 7.0) + seed * 39.0);
  let sparse = step(0.96, seed);
  return moteShape * twinkle * sparse * (0.25 + treble);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let aspect = resolution.x / max(resolution.y, 1.0);
  let aspectVec = vec2<f32>(aspect, 1.0);
  let time = u.config.x;
  let rawBass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let prev = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
  let bass = bass_env(prev.r, rawBass, 0.8, 0.15);

  // Generative input shows storage row 0 at the bottom, so the lamp comes from the shared helper
  let mouse = genPointerUv();
  let mouseDown = u.zoom_config.w;

  // ── Slider wiring (saved-preset contract: ids/defaults unchanged) ─────
  // p1 Fog Density     → base fog extinction coefficient
  // p2 Light Intensity → mouse light brightness + glow radius
  // p3 Scattering      → in-scatter gain + shaft cone sharpness + absorption
  // p4 God Rays        → god-ray shaft visibility mask
  let fogDensity = u.zoom_params.x * 3.0 * (1.0 + bass * 0.3);
  let lightIntensity = u.zoom_params.y;
  let scattering = u.zoom_params.z;
  let godRays = u.zoom_params.w;

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  // Mouse-anchored light source for god rays
  let lightDir = (mouse - uv) * aspectVec;
  let lightDist = length(lightDir);
  let shaftSharp = 2.0 + scattering * 6.0;
  let godCone = pow(max(dot(normalize(lightDir + vec2<f32>(0.0001, 0.0)), vec2<f32>(0.0, 1.0)), 0.0), shaftSharp); // shines down
  let glowRadius = 3.0 + lightIntensity * 6.0;
  let lightGlow = exp(-lightDist * lightDist * glowRadius) * (0.4 + lightIntensity * 1.2) * (0.5 + bass * 0.5);

  // Click shockwave clears fog
  let shockDist = lightDist;
  var shockClear = exp(-shockDist * shockDist * 20.0) * mouseDown;
  // Idea 2: every click punches a hole and shoves the fog into a rim round it
  var shoved = 0.0;
  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let age = time - u.ripples[i].z;
    if (age >= 0.0 && age < 1.0) {
      let d = length((uv - genRippleUv(i)) * aspectVec);
      let front = 0.15 * (1.0 - exp(-age * 6.0));
      let fade = 1.0 - smoothstep(0.35, 1.0, age);
      shockClear = max(shockClear, (1.0 - smoothstep(front * 0.45, front + 0.03, d)) * fade * 0.6);
      shoved += exp(-pow((d - front - 0.02) * 32.0, 2.0)) * fade;
    }
  }

  // ── fbm density breakup ────────────────────────────────────────────────
  // A second 3-octave fbm layer tears the uniform height fog into clumps and
  // layers, so the shafts above read volumetric instead of flat.
  let fogUV = uv * 3.0 + vec2<f32>(time * 0.02 + mids * 0.12, 0.0);
  let noiseVal = fbm(fogUV, 4) * (1.0 + treble * 0.2);
  let breakup = fbm(uv * 6.5 + vec2<f32>(time * 0.05, -time * 0.02), 3);
  let densityNoise = (0.5 + noiseVal * 0.5) * (0.55 + 0.9 * breakup);
  let heightFog = exp(-uv.y / FOG_HEIGHT);
  let lid = billowLid(uv, aspect, time);
  let bank = fogDensity * heightFog * densityNoise * mix(0.42, 1.15, lid);
  let wanted = max(0.0, bank * (1.0 + 0.7 * min(shoved, 1.0)) - shockClear * 2.0);

  // ── Idea 2 (2026-12-29): lanes that close ──
  // Fog clears at once but comes back slowly: small gaps to the wanted density are made up right
  // away (that is just drift), deep ones creep shut, fed by the fog beside them.
  let size = vec2<i32>(resolution);
  let coord = vec2<i32>(global_id.xy);
  let near = max(1, i32(round(resolution.y / 200.0)));
  let east = storedDensity(coord + vec2<i32>(near, 0), size);
  let west = storedDensity(coord + vec2<i32>(-near, 0), size);
  let over = storedDensity(coord + vec2<i32>(0, near), size);
  let under = storedDensity(coord + vec2<i32>(0, -near), size);
  let held = mix(prev.g, 0.25 * (east + west + over + under), 0.75);
  let gap = clamp((wanted - held) / max(wanted, 0.001), 0.0, 1.0);
  let refill = mix(0.4, 0.014, smoothstep(0.06, 0.75, gap));
  let started = prev.a > 0.0;
  let density = select(wanted, min(wanted, held + (wanted - held) * refill), started && wanted > held);

  let fogColorShift = 0.5 + mids * 0.1;
  let fogColor = vec3<f32>(
    0.7 + fogColorShift * 0.2,
    0.75 + fogColorShift * 0.1,
    0.85
  );

  let bgSample = textureSampleLevel(readTexture, u_sampler, uv, 0.0);

  // Video luma-keyed emission
  let luma = dot(bgSample.rgb, vec3<f32>(0.299, 0.587, 0.114));
  let vidEmission = smoothstep(0.6, 1.0, luma) * vec3<f32>(0.3, 0.25, 0.2);

  let opticalDepth = density * (1.0 + (1.0 - depth));

  let absorptionCoeff = vec3<f32>(0.3, 0.4, 0.5) * (0.6 + scattering * 0.8);
  let transmitted = physicalTransmittance(bgSample.rgb + vidEmission, opticalDepth, absorptionCoeff);

  // ── Mouse-anchored god rays ────────────────────────────────────────────
  // Radial occlusion march + sharpened cone, masked by fog density, the
  // God Rays slider, and the light intensity so shafts die off in thin fog.
  let shaftDensity = godRayShaft(uv, mouse, time, FOG_HEIGHT, depth);
  let shaftMask = godRays * density * 0.9;
  let shaft = godCone * shaftDensity * lightGlow * shaftMask * 6.0;
  let shaftColor = mix(vec3<f32>(1.0, 0.92, 0.75), fogColor, 0.35);

  // In-scatter glow, now driven by the Scattering slider
  let phaseCos = clamp(1.0 - lightDist * 1.4, -1.0, 1.0);
  let g = 0.45;
  let forwardPhase = (1.0 - g * g) / pow(max(1.0 + g * g - 2.0 * g * phaseCos, 0.01), 1.5);
  let scatter = fogColor * godCone * lightGlow * density * scattering * (0.55 + 0.22 * forwardPhase);

  // ── Treble sparkle motes inside bright shafts ─────────────────────────
  let moteGain = shaft * 2.0 + godCone * lightGlow * godRays;
  let motes = dustMotes(uv, time, treble) * moteGain * lightIntensity;

  // ── Idea 3 (2026-12-29): lamp relief ──
  // The slope of the stored density stands in for a surface: faces turned to the lamp catch it.
  // Two widths, so a hard edge gives one soft rim and not a second outline.
  let mid = near * 3;
  let wide = near * 6;
  let rise = vec2<f32>(storedDensity(coord + vec2<i32>(mid, 0), size) - storedDensity(coord + vec2<i32>(-mid, 0), size),
                       storedDensity(coord + vec2<i32>(0, mid), size) - storedDensity(coord + vec2<i32>(0, -mid), size))
           + vec2<f32>(storedDensity(coord + vec2<i32>(wide, 0), size) - storedDensity(coord + vec2<i32>(-wide, 0), size),
                       storedDensity(coord + vec2<i32>(0, wide), size) - storedDensity(coord + vec2<i32>(0, -wide), size));
  let slope = rise * 0.62 / (density + 0.2);
  let toLamp = lightDir / max(lightDist, 0.0001);
  let lampFall = (0.3 + 1.4 * lightIntensity) * exp(-lightDist * lightDist * 3.5);
  let relief = clamp(-dot(slope, toLamp) * 2.4, -0.8, 1.3) * lampFall;

  // The thin haze round the lamp lights up in every direction, so the lamp shows above the bank too
  let aureole = exp(-lightDist * lightDist * 260.0) * lightIntensity * (0.1 + 0.35 * density);

  let alpha = calculateFogAlpha(uv, opticalDepth, density);
  var finalColor = mix(transmitted, fogColor * (1.0 + relief) + scatter, alpha * 0.7);
  finalColor = finalColor + shaftColor * (shaft + aureole) + vec3<f32>(1.0, 0.97, 0.85) * motes;

  let caStr = 0.003 * (1.0 + bass) + depth * 0.001;
  finalColor = vec3<f32>(finalColor.r + caStr, finalColor.g, finalColor.b - caStr * 0.5);

  finalColor = acesToneMap(max(finalColor, vec3<f32>(0.0)) * 1.1);

  // Alpha encodes fog density + interaction intensity (shafts included)
  let interaction = lightGlow * 0.3 + shockClear * 0.5 + shaft * 0.4;
  let finalAlpha = clamp(bgSample.a + (1.0 - bgSample.a) * (alpha + interaction), 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(bass, density, interaction, finalAlpha));
}
