// ═══════════════════════════════════════════════════════════════════
//  Aerogel Smoke
//  Category: image
//  Features: mouse-driven, audio-reactive, volumetric-transport, temporal-feedback, click-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-15, 2026-12-29
//  Ideas: sub-pixel exact-load advection & vorticity confinement (§12.2D); dichroic Rayleigh Beer-Lambert extinction (§12.2F)
//  Ideas (2026-12-29): lamp-side shading through the stored density; milky haze over the photo; Stardust capture tracks
//  A packing: raw [density, scattering energy, velocity.x, velocity.y]
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) /
               (x * (2.43 * x + 0.59) + 0.14),
               vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let cell = floor(p);
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(cell), hash21(cell + vec2<f32>(1.0, 0.0)), s.x),
             mix(hash21(cell + vec2<f32>(0.0, 1.0)), hash21(cell + vec2<f32>(1.0)), s.x), s.y);
}

fn phaseHG(cosTheta: f32, anisotropy: f32) -> f32 {
  let g2 = anisotropy * anisotropy;
  let denominator = max(pow(1.0 + g2 - 2.0 * anisotropy * cosTheta, 1.5), 0.001);
  return (1.0 - g2) / (4.0 * PI * denominator);
}

fn stateAt(pixel: vec2<i32>, size: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(pixel, vec2<i32>(0), size - vec2<i32>(1)), 0);
}

fn curlAt(pixel: vec2<i32>, size: vec2<i32>) -> f32 {
  let r = stateAt(pixel + vec2<i32>(1, 0), size).w;
  let l = stateAt(pixel + vec2<i32>(-1, 0), size).w;
  let b = stateAt(pixel + vec2<i32>(0, 1), size).z;
  let t = stateAt(pixel + vec2<i32>(0, -1), size).z;
  return 0.5 * ((r - l) - (b - t));
}

const TRACK_LIFE: f32 = 2.8;

// ── Idea 3 (2026-12-29): Stardust tracks ──
// Aerogel flown on the Stardust probe stopped comet grains: each left a hollow, wide at the entry
// and tapering to the grain at its tip, with crushed gel packed round it.
// p and entry are aspect-corrected uv, age is seconds since the hit. x = hollow, y = wall, z = grain.
fn captureTrack(p: vec2<f32>, entry: vec2<f32>, heading: f32, reach: f32, age: f32) -> vec3<f32> {
  let dir = vec2<f32>(cos(heading), sin(heading));
  let rel = p - entry;
  let along = dot(rel, dir);
  let across = abs(dot(rel, vec2<f32>(-dir.y, dir.x)));
  let head = reach * (1.0 - exp(-age * 9.0));
  let healed = smoothstep(0.6, TRACK_LIFE, age);
  let x = clamp(along / reach, 0.0, 1.0);
  let radius = (0.028 * sqrt(sqrt(x)) * (1.0 - x) + 0.0012) * (1.0 - 0.6 * healed);
  let cut = smoothstep(-0.004, 0.004, along) * (1.0 - smoothstep(head - 0.006, head, along));
  let hollow = cut * (1.0 - smoothstep(radius * 0.7, radius, across));
  let wall = cut * exp(-pow((across - radius * 1.2) / (0.0022 + radius * 0.16), 2.0));
  let tip = rel - dir * head;
  let grain = exp(-dot(tip, tip) * 60000.0);
  return vec3<f32>(hollow, wall, grain) * (1.0 - healed);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let size = vec2<i32>(resolution);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution;
  let aspectVec = vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
  let time = u.config.x;
  let densityGain = 0.35 + u.zoom_params.x * 2.15;
  let blueScatter = 0.15 + u.zoom_params.y * 2.35;
  let lightPower = 0.15 + u.zoom_params.z * 1.35;
  let backgroundVisibility = u.zoom_params.w;
  let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let held = u.zoom_config.w > 0.5;

  let centerState = stateAt(coord, size);
  let velocityPixels = centerState.zw * resolution * (1.0 / 60.0);
  // ── Idea 1: sub-pixel exact-load advection & vorticity confinement (§12.2D) ──
  let backPos = vec2<f32>(coord) - velocityPixels;
  let baseCoord = vec2<i32>(floor(backPos));
  let fracPos = fract(backPos);
  let s00 = stateAt(baseCoord, size);
  let s10 = stateAt(baseCoord + vec2<i32>(1, 0), size);
  let s01 = stateAt(baseCoord + vec2<i32>(0, 1), size);
  let s11 = stateAt(baseCoord + vec2<i32>(1, 1), size);
  let advected = mix(mix(s00, s10, fracPos.x), mix(s01, s11, fracPos.x), fracPos.y);

  let north = stateAt(coord + vec2<i32>(0, -1), size);
  let south = stateAt(coord + vec2<i32>(0, 1), size);
  let east = stateAt(coord + vec2<i32>(1, 0), size);
  let west = stateAt(coord + vec2<i32>(-1, 0), size);
  let northeast = stateAt(coord + vec2<i32>(1, -1), size);
  let southwest = stateAt(coord + vec2<i32>(-1, 1), size);
  let neighborAverage = (north + south + east + west) * 0.25;

  var density = mix(advected.x, neighborAverage.x, 0.045 + audio.y * 0.012);
  var energy = mix(advected.y, neighborAverage.y, 0.07);
  var velocity = mix(advected.zw, neighborAverage.zw, 0.035);

  let omega = 0.5 * ((east.w - west.w) - (south.z - north.z));
  let vortGrad = 0.5 * vec2<f32>(
    abs(curlAt(coord + vec2<i32>(1, 0), size)) - abs(curlAt(coord + vec2<i32>(-1, 0), size)),
    abs(curlAt(coord + vec2<i32>(0, 1), size)) - abs(curlAt(coord + vec2<i32>(0, -1), size))
  );
  let vortDir = vortGrad / max(length(vortGrad), 1e-5);
  let confinement = vec2<f32>(vortDir.y, -vortDir.x) * omega * (0.045 + audio.y * 0.025);

  let densityGradient = vec2<f32>(east.x - west.x, south.x - north.x);
  let curlDriver = vec2<f32>(densityGradient.y, -densityGradient.x);
  let diagonalShear = vec2<f32>(northeast.x - southwest.x, northeast.y - southwest.y);
  let ambient = valueNoise(uv * 7.0 + vec2<f32>(time * 0.035, -time * 0.021));
  let micro = valueNoise(uv * 19.0 - vec2<f32>(time * 0.018, time * 0.027));
  let seed = smoothstep(0.48, 0.82, ambient * 0.72 + micro * 0.28);
  density += seed * (0.0028 + audio.x * 0.0035) * densityGain;
  energy += seed * (0.0018 + audio.z * 0.0045) * lightPower;
  velocity += curlDriver * (0.11 + audio.y * 0.04) + diagonalShear * 0.012 + confinement;
  velocity += vec2<f32>(0.006 * sin(time * 0.37 + uv.y * 19.0), -0.008 - audio.x * 0.004);

  let mouseDelta = (uv - mouse) * aspectVec;
  let mouseDistance = length(mouseDelta);
  let mouseDirection = mouseDelta / max(mouseDistance, 0.0001);
  let hoverLight = exp(-mouseDistance * mouseDistance * 13.0);
  let heldPlume = select(0.0, exp(-mouseDistance * mouseDistance * 180.0), held);
  density += heldPlume * (0.035 + audio.x * 0.055) * densityGain;
  energy += heldPlume * (0.06 + audio.z * 0.1) * lightPower;
  velocity += heldPlume * (-mouseDirection * (0.10 + audio.y * 0.05) + vec2<f32>(0.0, -0.12));

  let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let age = time - ripple.z;
    if (age >= 0.0 && age < 2.8) {
      let delta = (uv - ripple.xy) * aspectVec;
      let distanceToClick = length(delta);
      let plumeRadius = age * (0.12 + audio.x * 0.025);
      let shell = exp(-pow((distanceToClick - plumeRadius) * 34.0, 2.0)) * exp(-age * 0.85);
      let core = exp(-distanceToClick * distanceToClick * 95.0) * exp(-age * 1.45);
      density += (shell * 0.045 + core * 0.025) * densityGain;
      energy += (shell * 0.08 + core * 0.04) * lightPower * (0.6 + audio.z);
      velocity += (delta / max(distanceToClick, 0.0001)) * shell * 0.09 + vec2<f32>(0.0, -core * 0.12);
    }
  }

  // Idea 3: gather the tracks alive now, one from the calendar and one per click
  let trackP = uv * aspectVec;
  var track = vec3<f32>(0.0);
  for (var k = 0; k < 2; k = k + 1) {
    let beat = time / 6.0 + f32(k) * 0.5;
    let age = fract(beat) * 6.0;
    if (age >= TRACK_LIFE) { continue; }
    let id = floor(beat) + f32(k) * 71.0;
    let h = vec4<f32>(hash21(vec2<f32>(id, 3.7)), hash21(vec2<f32>(id, 11.9)), hash21(vec2<f32>(id, 23.1)), hash21(vec2<f32>(id, 41.3)));
    track = max(track, captureTrack(trackP, (0.12 + 0.76 * h.xy) * aspectVec, h.z * 2.0 * PI, 0.16 + 0.12 * h.w, age));
  }
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let ripple = u.ripples[i];
    let age = time - ripple.z;
    if (age >= 0.0 && age < TRACK_LIFE) {
      track = max(track, captureTrack(trackP, ripple.xy * aspectVec, hash21(ripple.xy * 57.0) * 2.0 * PI, 0.24, age));
    }
  }
  // The impact leaves its heat in the stored energy, where the smoke carries it off
  energy += track.z * 0.12 * lightPower;

  density = clamp(density * exp(-0.006 - 0.004 * backgroundVisibility), 0.0, 2.5);
  energy = clamp(energy * exp(-0.014), 0.0, 3.0);
  velocity = clamp(velocity * 0.985, vec2<f32>(-0.75), vec2<f32>(0.75));
  textureStore(dataTextureA, coord, vec4<f32>(density, energy, velocity));

  let sourceUV = clamp(uv + velocity * 0.012, vec2<f32>(0.0), vec2<f32>(1.0));
  let sharpSource = textureSampleLevel(readTexture, u_sampler, sourceUV, 0.0);
  // Idea 3: what the light sees. Tracks only show where there is smoke to be cut.
  let gel = smoothstep(0.01, 0.1, density);
  let seen = density * (1.0 - 0.85 * track.x) + gel * track.y * 0.55;
  let opticalDepth = seen * (0.65 + densityGain * 0.85);
  let transmittance = exp(-opticalDepth);
  // ── Idea 2 (2026-12-29): milky haze ──
  // Silica scatters by small angles too, so the photo loses its edges behind thick smoke
  let haze = 1.0 - exp(-opticalDepth * 1.6);
  var hazed = sharpSource.rgb;
  let taps = select(0, 12, haze > 0.02); // clear air needs no blur
  for (var k = 0; k < taps; k = k + 1) {
    let angle = f32(k) * 2.39996;
    let offset = vec2<f32>(cos(angle), sin(angle)) * sqrt((f32(k) + 0.5) / 12.0) * haze * 0.012 / aspectVec;
    hazed += textureSampleLevel(readTexture, u_sampler, clamp(sourceUV + offset, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  }
  let source = vec4<f32>(hazed / f32(taps + 1), sharpSource.a);
  // ── Idea 2: dichroic Rayleigh Beer-Lambert extinction (§12.2F) ────────────
  // Silica aerogel scatters short blue wavelengths out of the beam, leaving
  // transmitted background silhouettes warm amber-orange.
  let dichroicMix = clamp(blueScatter / 2.5, 0.0, 1.0);
  let spectralSigma = mix(vec3<f32>(1.0), vec3<f32>(0.36, 0.88, 1.92), dichroicMix);
  let spectralTrans = exp(-opticalDepth * spectralSigma);
  let normal = normalize(vec3<f32>(-densityGradient * 4.0, 1.0));
  let lightVector = normalize(vec3<f32>((mouse - uv) * aspectVec, 0.22 + hoverLight * 0.35));
  let cosTheta = clamp(dot(vec3<f32>(0.0, 0.0, 1.0), lightVector), -1.0, 1.0);
  let rayleighPhase = 0.75 * (1.0 + cosTheta * cosTheta);
  let hgPhase = phaseHG(cosTheta, 0.68);
  let surfaceScatter = pow(clamp(dot(normal, lightVector), 0.0, 1.0), 2.0);
  let rayleigh = vec3<f32>(0.18, 0.62, 1.75) * rayleighPhase * blueScatter;
  let mie = vec3<f32>(1.35, 1.05, 0.72) * hgPhase * (0.65 + audio.x * 0.7);
  // ── Idea 1 (2026-12-29): lamp-side shading ──
  // Smoke between this pixel and the lamp dims the light that gets here
  let toLamp = (mouse - uv) * aspectVec;
  let reach = min(length(toLamp), 0.26);
  let lampStep = toLamp / max(length(toLamp), 0.0001) * reach / 6.0 / aspectVec * resolution;
  var between = 0.0;
  for (var k = 1; k <= 6; k = k + 1) {
    between += stateAt(coord + vec2<i32>(round(lampStep * f32(k))), size).x;
  }
  let lampReach = exp(-between * reach * 6.0 * (0.65 + densityGain * 0.85));
  let shading = mix(0.42, 1.3, lampReach);
  let cursorLight = (0.18 + hoverLight * 1.8 + heldPlume * 2.4) * lightPower;
  let inScatter = (rayleigh + mie) * seen * (0.08 + surfaceScatter * 0.65) * cursorLight * shading;
  let multipleScatter = vec3<f32>(0.16, 0.48, 1.1) * energy * (0.35 + audio.y * 0.4) * mix(1.0, shading, 0.6) + vec3<f32>(0.55, 0.75, 1.0) * gel * (track.y * 0.22 + track.z * 1.6) * lightPower;
  var hdr = source.rgb * mix(vec3<f32>(1.0), spectralTrans, 0.45 + 0.55 * backgroundVisibility);
  hdr += inScatter + multipleScatter + density * audio * vec3<f32>(0.05, 0.08, 0.12);
  let alpha = clamp(source.a * 0.15 + (1.0 - transmittance) * (0.78 + blueScatter * 0.08) + energy * 0.045, 0.0, 1.0);
  let result = vec4<f32>(aces(max(hdr, vec3<f32>(0.0))), alpha);
  textureStore(writeTexture, coord, result);

  let sourceDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let volumetricDepth = mix(sourceDepth, 0.5, alpha * 0.5);
  textureStore(writeDepthTexture, coord, vec4<f32>(volumetricDepth, 0.0, 0.0, 0.0));
}
