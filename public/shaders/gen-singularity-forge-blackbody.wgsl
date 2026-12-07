// ═══════════════════════════════════════════════════════════════════
//  Singularity Forge Blackbody
//  Category: advanced-hybrid
//  Features: generative, raymarched, blackbody-radiation, HDR, audio-reactive, upgraded-rgba
//  Complexity: Very High
//  Chunks From: gen-singularity-forge.wgsl, spec-blackbody-thermal.wgsl
//  Created: 2026-04-18
//  Upgraded: 2026-09-15, 2026-10-27, 2026-11-29, 2026-12-07
//  Ideas: orbiting thermal disk hotspots; cooling ballistic jet knots; lensed far-side arc (secondary disk image over and under the shadow); Keplerian-sheared turbulence lanes; synchrotron-cooling jet outflow (C read advected along the jet, per-channel lag); Doppler-boosted photon ring
//  Rescue (2026-11-29): photon ring and jets were summed per march step and washed the frame white; both are now evaluated once per ray
//  Rescue (2026-11-29): blackbody fit units fixed (hard red/white step at 6500 K);
//    temperature ramp spread over the visible disk radii (white to deep red)
//  A packing: ACES display RGBA (C read back as display colour for the jet outflow)
// ═══════════════════════════════════════════════════════════════════
//  Raymarched black hole with accretion disk where thermal energy is
//  rendered via physically-accurate blackbody radiation. Disk
//  temperatures range from cool red dwarfs to blazing blue giants.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn rotate2D(angle: f32) -> mat2x2<f32> {
  let c = cos(angle);
  let s = sin(angle);
  return mat2x2<f32>(c, -s, s, c);
}

fn hash3(p: vec3<f32>) -> vec3<f32> {
  var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
  q += dot(q, q.yxz + 33.33);
  return fract((q.xxy + q.yxx) * q.zyx);
}

fn noise(p: vec3<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(mix(dot(hash3(i + vec3<f32>(0.0,0.0,0.0)), f - vec3<f32>(0.0,0.0,0.0)), dot(hash3(i + vec3<f32>(1.0,0.0,0.0)), f - vec3<f32>(1.0,0.0,0.0)), u.x),
        mix(dot(hash3(i + vec3<f32>(0.0,1.0,0.0)), f - vec3<f32>(0.0,1.0,0.0)), dot(hash3(i + vec3<f32>(1.0,1.0,0.0)), f - vec3<f32>(1.0,1.0,0.0)), u.x), u.y),
    mix(mix(dot(hash3(i + vec3<f32>(0.0,0.0,1.0)), f - vec3<f32>(0.0,0.0,1.0)), dot(hash3(i + vec3<f32>(1.0,0.0,1.0)), f - vec3<f32>(1.0,0.0,1.0)), u.x),
        mix(dot(hash3(i + vec3<f32>(0.0,1.0,1.0)), f - vec3<f32>(0.0,1.0,1.0)), dot(hash3(i + vec3<f32>(1.0,1.0,1.0)), f - vec3<f32>(1.0,1.0,1.0)), u.x), u.y), u.z);
}

fn fbm(p: vec3<f32>) -> f32 {
  var f = 0.0;
  var bp = p;
  var amp = 0.5;
  for(var i=0; i<4; i++) {
    f += amp * noise(bp);
    bp *= 2.0;
    amp *= 0.5;
  }
  return f;
}

fn sdTorus(p: vec3<f32>, t: vec2<f32>) -> f32 {
  let q = vec2<f32>(length(p.xz) - t.x, p.y);
  return length(q) - t.y;
}

// Chromaticity of a blackbody (peak channel 1).
fn blackbodyChroma(temperatureK: f32) -> vec3<f32> {
  let t = clamp(temperatureK / 1000.0, 0.5, 30.0);
  var r: f32;
  var g: f32;
  var b: f32;
  // The fit is written in hundreds of kelvin (t * 10). Fed in kilokelvin it
  // jumped from deep red to white at 6500 K.
  let h = t * 10.0;
  if (h <= 66.0) {
    r = 1.0;
    g = clamp(0.39 * log(h) - 0.632, 0.0, 1.0);
    b = clamp(0.543 * log(max(h - 10.0, 0.001)) - 1.196, 0.0, 1.0);
  } else {
    r = clamp(1.293 * pow(h - 60.0, -0.1332), 0.0, 1.0);
    g = clamp(1.13 * pow(h - 60.0, -0.0755), 0.0, 1.0);
    b = 1.0;
  }
  return vec3<f32>(r, g, b);
}

// Chromaticity times a Stefan-Boltzmann radiance (1 at 6500 K).
fn blackbodyColor(temperatureK: f32) -> vec3<f32> {
  let t = clamp(temperatureK / 1000.0, 0.5, 30.0);
  return blackbodyChroma(temperatureK) * pow(t / 6.5, 4.0);
}

fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// 0 at the innermost radius the eye can see, 1 at the outer rim. The torus
// shows radii of about 1.8..2.4 at default density, so the ramp spans those.
fn diskRadial(diskDist: f32, diskDensity: f32) -> f32 {
  let inner = 1.97 - 0.34 * diskDensity;
  let outer = 2.03 + 0.66 * diskDensity;
  return clamp((diskDist - inner) / (outer - inner), 0.0, 1.0);
}

fn diskTemperature(diskDist: f32, diskDensity: f32, jetIntensity: f32) -> f32 {
  let innerTemp = 7600.0;
  let outerTemp = 1300.0;
  // geometric ramp: equal steps in radius give equal steps in colour
  let temp = innerTemp * pow(outerTemp / innerTemp, diskRadial(diskDist, diskDensity));
  return temp * (0.94 + jetIntensity * 0.16 * exp(-abs(diskDist - 2.0)));
}

// Differential rotation that never winds up: two copies of the Keplerian shear,
// each restarted every SHEAR_PERIOD and cross-faded so the restart is invisible.
// Returns (hotspot weight, turbulence lane 0..1) in disk coordinates.
const SHEAR_PERIOD: f32 = 7.0;
fn diskShear(angle: f32, r: f32, time: f32) -> vec2<f32> {
  let omega = pow(max(r, 0.6), -1.5);
  var hot = 0.0;
  var lane = 0.0;
  for (var k = 0; k < 2; k++) {
    let ph = fract(time / SHEAR_PERIOD + f32(k) * 0.5);
    let w = 1.0 - abs(2.0 * ph - 1.0);
    let a = angle - time * 0.35 - (omega - 0.35) * (ph - 0.5) * SHEAR_PERIOD;
    hot += w * pow(0.5 + 0.5 * cos(3.0 * a), 8.0);
    // ── Idea 4: Keplerian-sheared turbulence lanes ───────────────
    // Noise stretched along the orbit (low angular, high radial frequency),
    // carried at the local orbital rate so it shears into trailing streaks.
    // Sampled on (cos, sin) so there is no seam at the atan2 branch cut.
    let q = vec3<f32>(cos(a) * 2.2, sin(a) * 2.2, r * 7.0 + f32(k) * 7.3);
    lane += w * (noise(q) + 0.5 * noise(q * 2.3));
  }
  return vec2<f32>(hot, clamp(0.5 + lane * 1.5, 0.0, 1.0));
}

// Thermal emission of one point of the disk, shared by the direct hit and the
// lensed secondary image. `p` is the disk point, `los` points back to the eye.
fn diskEmission(p: vec3<f32>, diskAngle: f32, diskDist: f32, los: vec3<f32>,
                diskDensity: f32, jetIntensity: f32, time: f32, laneAmt: f32) -> vec3<f32> {
  let temp = diskTemperature(diskDist, diskDensity, jetIntensity);
  // Idea 1 — Keplerian Doppler: v_phi around Y; approaching side hotter
  let vPhi = vec3<f32>(-p.z, 0.0, p.x);
  let vLen = max(length(vPhi), 0.001);
  let betaDoppler = clamp(dot(vPhi / vLen, los) * 0.35 / max(sqrt(diskDist), 0.4), -0.6, 0.6);
  let shear = diskShear(diskAngle, diskDist, time);
  let tempD = temp * (1.0 + 0.7 * betaDoppler) * (1.0 + shear.x * 0.18) *
              mix(1.0, mix(0.86, 1.14, shear.y), laneAmt);
  // The tone map pales every hue, so the chromaticity is deepened beforehand.
  let thermal = pow(blackbodyChroma(tempD), vec3<f32>(1.9));
  // radiance compressed so the red rim stays visible beside the white inner edge
  let inward = 1.0 - diskRadial(diskDist, diskDensity);
  let level = 0.42 + 2.0 * inward * inward * inward + 0.5 * shear.x * inward;
  return thermal * level * (1.0 + max(betaDoppler, 0.0) * 0.5) *
         mix(1.0 - 0.7 * laneAmt, 1.0 + 0.5 * laneAmt, shear.y * shear.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
  let res = vec2<f32>(u.config.z, u.config.w);
  if (f32(id.x) >= res.x || f32(id.y) >= res.y) { return; }
  let fragCoord = vec2<f32>(f32(id.x), f32(id.y));
  let uv = (fragCoord * 2.0 - res) / max(res.y, 0.001);
  let screenUV = fragCoord / res;

  let diskDensity = u.zoom_params.x;
  let jetIntensity = u.zoom_params.y;
  let gravityWarp = u.zoom_params.z;
  let timeDilation = u.zoom_params.w;
  let spaghettification = u.config.y;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let time = u.config.x * timeDilation * 0.5;
  // Audio is a bounded phase offset. Multiplying it into absolute time made the
  // turbulence jump further the longer the shader had been running.
  let audioPhase = bass * 0.45 + mids * 0.2;

  var ro = vec3<f32>(0.0, 1.5, -4.0);
  var rd = normalize(vec3<f32>(uv, 1.0));

  let camRotX = rotate2D(0.3);
  let camRotY = rotate2D(time * 0.1 + audioPhase * 0.15);
  let temp_ro_yz = camRotX * ro.yz;
  ro.y = temp_ro_yz.x;
  ro.z = temp_ro_yz.y;
  let temp_rd_yz = camRotX * rd.yz;
  rd.y = temp_rd_yz.x;
  rd.z = temp_rd_yz.y;
  let temp_ro_xz = camRotY * ro.xz;
  ro.x = temp_ro_xz.x;
  ro.z = temp_ro_xz.y;
  let temp_rd_xz = camRotY * rd.xz;
  rd.x = temp_rd_xz.x;
  rd.z = temp_rd_xz.y;

  // Generative mode presents row 0 at the screen bottom, so pointer y is flipped
  // into the y-up scene; the pointer plane turns with the orbiting camera so the
  // lens stays under the cursor through the whole orbit. Centre = unchanged.
  let mouseX = (u.zoom_config.y * 2.0 - 1.0) * res.x / max(res.y, 0.001);
  let mouseY = 1.0 - u.zoom_config.z * 2.0;
  var mousePos = vec3<f32>(mouseX * 5.0, mouseY * 5.0, 0.0);
  let mouseXZ = camRotY * mousePos.xz;
  mousePos = vec3<f32>(mouseXZ.x, mousePos.y, mouseXZ.y);
  let mouseDist = distance(ro, mousePos);
  let mousePull = select(0.0, 1.0, mouseDist > 0.1);
  rd = normalize(rd + (mousePos - ro) * (0.5 * mousePull / max(mouseDist * mouseDist, 0.01)));

  var col = vec3<f32>(0.0);
  var t = 0.0;
  var glow = vec3<f32>(0.0);
  let horizonR = 0.8;
  let photonR = horizonR * 1.5;

  // Impact parameter: the ray's closest approach to the singularity. It decides
  // capture, the photon ring and the lensed secondary image analytically.
  let tca = max(-dot(ro, rd), 0.0);
  let closest = ro + rd * tca;
  let impact = length(closest);
  var tHorizon = 1e9;
  if (impact < horizonR && tca > 0.0) { tHorizon = tca - sqrt(horizonR * horizonR - impact * impact); }
  var tHit = 1e9; // distance of a direct disk hit (occludes what lies behind it)
  var nearD = 1e9; // closest graze past the disk surface, for a soft rim
  var nearP = vec3<f32>(0.0);

  for(var i=0; i<100; i++) {
    if (t >= tHorizon) {
      col = vec3<f32>(0.0);
      break;
    }
    var p = ro + rd * t;
    let distToOrigin = length(p);
    if (distToOrigin > 0.01) {
      p += normalize(p) * (gravityWarp * 0.5 / distToOrigin);
    }

    let dBlackHole = length(p) - horizonR;
    var pDisk = p;
    pDisk.y *= 5.0;
    var dDisk = sdTorus(pDisk, vec2<f32>(2.0, 0.4 * diskDensity));
    // The 4-octave displacement only matters near the disk; far away use its bound.
    if (dDisk < 0.9) {
      let drift = time * 2.0 + audioPhase * 0.6;
      dDisk += fbm(pDisk * 2.0 + vec3<f32>(drift, spaghettification * 5.0, drift)) * 0.5;
    } else {
      dDisk -= 0.45;
    }

    if (dBlackHole < 0.01 || dDisk < 0.01) {
      if (dBlackHole < dDisk) {
        col = vec3<f32>(0.0);
      } else {
        let diskDist = length(pDisk.xz);
        let diskAngle = atan2(pDisk.z, pDisk.x);
        col = diskEmission(p, diskAngle, diskDist, -rd, diskDensity, jetIntensity, time, 1.0);
        tHit = t;
      }
      break;
    }

    if (dDisk < nearD) {
      nearD = dDisk;
      nearP = p;
    }

    // y is squashed 5x, so the torus distance overestimates: step conservatively.
    let ds = max(min(dBlackHole, dDisk * 0.55) * 0.5, 0.012);
    // gas haze round the disk takes the cool outer-rim colour
    glow += vec3<f32>(1.0, 0.26, 0.04) * 0.012 * min(ds, 0.35) / (abs(dDisk) + 0.1);

    t += ds;
    if (t > tca + 3.6 || t > 20.0) { break; } // past the far rim of the disk
  }

  // Rays that graze the thin disk pick up a feathered share of its light.
  if (tHit > 1e8 && nearD < 0.3) {
    let graze = exp(-(nearD - 0.01) * 16.0);
    let pN = vec3<f32>(nearP.x, nearP.y * 5.0, nearP.z);
    glow += diskEmission(nearP, atan2(pN.z, pN.x), length(pN.xz), -rd,
                         diskDensity, jetIntensity, time, 1.0) * graze * 0.8;
  }

  // Soft halo around the hole; rays that fall in carry almost none of it.
  let shadow = mix(0.12, 1.0, smoothstep(horizonR - 0.03, horizonR + 0.06, impact));
  glow += vec3<f32>(1.0, 0.5, 0.2) * 0.05 * exp(-max(impact - horizonR, 0.0) * 1.5) * shadow;

  // Idea 2 — photon-ring caustic, thin ring at 1.5 Rs. Evaluated once per ray in
  // impact parameter (summing it per step filled a solid white ball).
  let ringOff = impact - photonR;
  let ring = exp(-ringOff * ringOff * 420.0) * select(1.0, 0.25, tHit < tca) *
             mix(0.3, 1.0, smoothstep(-0.7, 0.5, closest.y / max(impact, 0.001)));
  // ── Idea 6: Doppler-boosted photon ring ───────────────────────
  // The ring is lit by gas orbiting with the disk: on the side moving toward
  // the eye it is beamed brighter (~δ³), on the receding side dimmer — the
  // lopsided crescent of a real black-hole image. Velocity of that orbit at
  // the ray's closest approach, against the line of sight; mean kept ≈ 1.
  let vRing = vec3<f32>(-closest.z, 0.0, closest.x);
  let cosBeam = dot(vRing, -rd) / max(length(vRing), 0.001);
  let beaming = pow(1.0 + 0.32 * cosBeam, 3.0) / 1.15;
  glow += blackbodyChroma(5600.0) * ring * 0.85 * beaming * (1.0 + treble * 0.4);

  // ── Idea 3: lensed far-side arc ──────────────────────────────
  // Light from the disk behind the hole is bent over and under the shadow: a
  // ray just outside the photon ring sees the far side of the same disk.
  let cy = closest.y / max(impact, 0.001);
  // the image seen underneath is the secondary one: thinner and much fainter
  let imageS = (impact - 1.21) / ((0.56 + 0.25 * diskDensity) * select(0.45, 1.0, cy > 0.0));
  if (tHit > 1e8 && imageS > 0.0 && imageS < 1.0) {
    let farDir = normalize(vec3<f32>(-ro.x, 0.0, -ro.z));
    let side = vec3<f32>(farDir.z, 0.0, -farDir.x);
    let cx = dot(closest, side);
    let around = side * cx + farDir * abs(closest.y);
    let imgDir = around / max(length(around), 0.001);
    let imgR = mix(1.97 - 0.34 * diskDensity, 2.03 + 0.66 * diskDensity, imageS);
    let lat = select(0.13 * smoothstep(0.0, 0.5, -cy), smoothstep(0.0, 0.35, cy), cy > 0.0);
    let band = smoothstep(0.0, 0.06, imageS) * (1.0 - smoothstep(0.7, 1.0, imageS));
    if (lat * band > 0.001) {
      // lensing smears the lanes: at full strength they read as tree rings
      let img = diskEmission(imgDir * imgR, atan2(imgDir.z, imgDir.x), imgR, -rd,
                             diskDensity, jetIntensity, time, 0.4);
      glow += img * lat * band * 0.6;
    }
  }

  // Idea (2026-10-27) — cooling ballistic jet knots. The beam is evaluated where
  // the ray passes closest to the spin axis (no 1/r skirt, no step banding).
  var jetMask = 0.0; // this frame's jet column, for Idea 5
  var jetSide = 1.0; // +1 upper lobe, -1 lower lobe (scene y-up = higher storage rows)
  let axisLen2 = max(dot(rd.xz, rd.xz), 0.02);
  let tAxis = -dot(ro.xz, rd.xz) / axisLen2;
  if (tAxis > 0.0 && tAxis < min(tHorizon, tHit)) {
    var pJet = ro + rd * tAxis;
    let jr = max(length(pJet), 0.2);
    pJet *= 1.0 + gravityWarp * 0.5 / (jr * jr); // same radial warp as the march
    let jetAge = abs(pJet.y);
    let dJet = length(pJet.xz) - 0.1 / (jetAge + 0.1);
    let knotPhase = jetAge * 1.8 - time * 2.0;
    let jetKnot = pow(0.5 + 0.5 * cos(knotPhase), 8.0);
    let jetTemp = mix(15000.0, 6000.0, clamp(jetAge / 5.0, 0.0, 1.0));
    // the lobe on the far side of the hole only emerges outside the photon ring
    let lensed = select(1.0, smoothstep(photonR + 0.15, photonR + 0.95, impact), dot(pJet, ro) < 0.0);
    let beam = exp(-max(dJet, 0.0) * 9.0) * smoothstep(horizonR * 1.2, horizonR * 2.5, jetAge) * exp(-jetAge * 0.08) * lensed;
    glow += blackbodyColor(jetTemp) * jetIntensity * (0.25 + 1.8 * jetKnot) * beam * 0.13 / sqrt(axisLen2);
    jetMask = smoothstep(0.02, 0.3, beam) * smoothstep(0.0, 0.1, jetIntensity);
    jetSide = select(-1.0, 1.0, pJet.y >= 0.0);
  }

  col = max(col + glow, vec3<f32>(0.0));
  let maxChannel = max(col.r, max(col.g, col.b));
  let exposure = max(0.0, maxChannel - 1.0);
  col = toneMapACES(col * 1.5);

  // ── Idea 5: synchrotron-cooling jet outflow (THE READ) ────────
  // The bright knots are quasi-stationary shocks; the jet plasma streams
  // through them near light speed and cools by synchrotron losses, the
  // high-energy (blue) end first. Each frame the jet column takes last
  // frame's display colour from 2 px upstream (toward the hole) — exact load,
  // clamped in bounds — scaled by a per-channel lag < 1, so every knot sheds a
  // reddening plume downstream. max() never darkens the present; outside the
  // jet column nothing changes; an all-zero C is a no-op and foreign history
  // is carried out of the column and decays geometrically.
  if (jetMask > 0.0) {
    let up = vec2<i32>(i32(id.x), i32(id.y) - i32(2.0 * jetSide));
    let pc = clamp(up, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
    let prev = textureLoad(dataTextureC, pc, 0).rgb;
    let held = clamp(prev, vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(0.92, 0.84, 0.72) * jetMask;
    col = max(col, held);
  }
  let alpha = clamp(exposure + length(col) * 0.45 + 0.12, 0.0, 1.0);

  textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(col, alpha));
  textureStore(writeTexture, vec2<i32>(id.xy), vec4<f32>(col, alpha));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, screenUV, 0.0).r;
  textureStore(writeDepthTexture, vec2<i32>(id.xy), vec4<f32>(depth, 0.0, 0.0, 0.0));
}
