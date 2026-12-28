// CRT Magnet - Phase B Hybrid Edition
// Category: retro-glitch
// Techniques: crt-magnet distortion + feedback echo + audio-driven palette + sdf mask
// Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba, aces-tone-map,
//           feedback-echo, audio-palette, sdf-mask
// Complexity: Medium
// Upgraded: 2026-11-08, 2026-12-28
// Ideas: tangential convergence error (gun ring, not one axis); warped
//        shadow-mask moire; purity stain erased by the degauss ring;
//        raster scan lines bowing and bunching through the field;
//        magnet-induced rolling hum bar with row wobble
// Ideas (2026-12-28): beam landing walk (each gun lights the next phosphor stripe as the
//        field rises); raster pull-in to bare glass at the end of the sweep; eddy-current
//        wake in the steel mask behind a moving magnet
// 2026-12-28 rescue: bass no longer multiplies absolute time in the hum bar
// A packing: (0,0) = (springPos.xy, springVel.xy); (1,0) = (bassEnv, 0, 0, sentinel -7);
//            elsewhere ACES display RGBA (C is read as a displaced colour echo)
// Transform: canonical noise/fbm, 16x16 workgroup, unified envelope/mouse state,
//            branchless aperture grille, hex-bloom, beam-purity RGB separation,
//            ACES tone map, temporal feedback echo, audio-driven cosine palette,
//            domain-warped FBM, and smooth SDF mask.

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn hashf(n: f32) -> f32 { return fract(sin(n * 127.1) * 43758.5453); }
fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
  var s = 0.0; var a = 0.5; var f = 1.0;
  for (var i = 0; i < oct; i++) { s += a * valueNoise(p * f); f *= 2.0; a *= 0.5; }
  return s;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn bass_env(prev: f32, bass: f32, attack: f32, release: f32) -> f32 {
  let k = select(release, attack, bass > prev);
  return mix(prev, bass, k);
}

fn barrel(uv: vec2<f32>, k: f32) -> vec2<f32> {
  let d = uv - 0.5;
  let r2 = dot(d, d);
  return 0.5 + d * (1.0 + k * r2 + k * k * r2 * r2);
}

fn curl2(p: vec2<f32>, t: f32) -> vec2<f32> {
  let e = 0.02;
  let n1 = fbm(p + vec2<f32>(e, 0.0) + t, 4);
  let n2 = fbm(p - vec2<f32>(e, 0.0) + t, 4);
  let n3 = fbm(p + vec2<f32>(0.0, e) + t, 4);
  let n4 = fbm(p - vec2<f32>(0.0, e) + t, 4);
  return vec2<f32>((n3 - n4) / (2.0 * e), (n2 - n1) / (2.0 * e));
}

fn warpedFBM(p: vec2<f32>, t: f32) -> f32 {
  let q = vec2<f32>(fbm(p + vec2<f32>(0.0, t * 0.1), 3),
                     fbm(p + vec2<f32>(5.2, 1.3 + t * 0.1), 3));
  return fbm(p + 4.0 * q + t * 0.2, 4);
}

fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
  return a + b * cos(TAU * (c * t + d));
}

fn luma(rgb: vec3<f32>) -> f32 { return dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722)); }

fn rot2(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

// Share of a beam that lands on phosphor stripe `stripe` of the R-G-B triad when it
// arrives at position `at` (in stripes). Triangular; the three shares always sum to 1.
fn landing(at: f32, stripe: vec3<f32>) -> vec3<f32> {
  let d = fract((vec3<f32>(at) - stripe) / 3.0 + 0.5) * 3.0 - 1.5;
  return max(vec3<f32>(1.0) - abs(d), vec3<f32>(0.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let time = u.config.x;
  let uv01 = vec2<f32>(pixel) / res;
  let mousePos = u.zoom_config.yz;
  let held = f32(u.zoom_config.w > 0.5);
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let magnetStrength = u.zoom_params.x;
  let bloomIntensity = u.zoom_params.y;
  let colorShift = u.zoom_params.z;
  let distortionRadius = u.zoom_params.w;

  // Spring cursor + bass envelope live in two state texels of A/C. HEAD kept
  // them in extraBuffer[133..139], which the CPU zeroes every frame, so the
  // "spring" never ran and env was raw bass.
  let s0Raw = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let s1Raw = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let s0 = select(vec4<f32>(0.0), s0Raw, s0Raw == s0Raw);
  let s1 = select(vec4<f32>(0.0), s1Raw, s1Raw == s1Raw);
  let stateValid = s1.w == -7.0;
  var springPos = select(mousePos, clamp(s0.xy, vec2<f32>(-0.5), vec2<f32>(1.5)), stateValid);
  var springVel = select(vec2<f32>(0.0), clamp(s0.zw, vec2<f32>(-10.0), vec2<f32>(10.0)), stateValid);
  let env = bass_env(select(0.0, clamp(s1.x, 0.0, 2.0), stateValid), bass, 0.8, 0.15);
  let dtS = 1.0 / 60.0;
  let omega = 8.0;
  let accel = (mousePos - springPos) * (omega * omega) - springVel * (2.0 * omega * 0.85);
  springVel += accel * dtS;
  springPos += springVel * dtS;
  let smoothMouse = springPos;

  let uv = barrel(uv01, 0.15);
  let aspect = res.x / res.y;
  let dVec = uv - smoothMouse;
  let dist = length(vec2<f32>(dVec.x * aspect, dVec.y));

  // SDF mask: combine mouse field with an orbiting audio blob.
  let blobPos = smoothMouse + vec2<f32>(cos(time * 0.7), sin(time * 0.5)) * 0.15 * (0.3 + env);
  let blobDist = length(vec2<f32>((uv - blobPos).x * aspect, (uv - blobPos).y));
  let sdf = smin(dist, blobDist, 0.25);
  let sdfMask = 1.0 - smoothstep(0.0, distortionRadius * 0.6 + 0.15, sdf);

  let fbmWarp = warpedFBM(uv * 6.0, time * 0.3) * 0.3 + 0.7;
  let radius = distortionRadius * 0.4 + 0.05;
  let falloff = exp(-dist * dist / (radius * radius * fbmWarp));

  let depth = textureLoad(readDepthTexture, pixel, 0).r;
  let depthAtten = mix(0.7, 1.0, depth);

  // Smooth degauss rings and rolling beam sweeps keep the tube in motion.
  let screenRadius = length((uv01 - 0.5) * vec2<f32>(aspect, 1.0));
  let degauss = exp(-abs(screenRadius - (0.24 + 0.16 * sin(time * 1.7))) * 38.0);
  let beamSweep = exp(-abs(uv01.y - (0.5 + 0.48 * sin(time * 2.3 + uv01.x * 3.0))) * 90.0);

  var clickWave = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 1.4) {
      let ring = exp(-abs(distance(uv01, rp.xy) - age * 0.5) * 75.0) * (1.0 - age / 1.4);
      clickWave = max(clickWave, ring);
    }
  }

  let field = magnetStrength * falloff * sdfMask * depthAtten
            * (1.0 + env * 2.0 + held * 0.8 + degauss * 0.45 + clickWave);

  let curl = curl2(uv * 6.0 + smoothMouse * 3.0, time * 0.2);
  var displacement = dVec * field * 4.0 + curl * field * 0.4;

  // ── Idea 8: eddy wake ─────────────────────────────────────────────
  // A moving magnet drives currents in the steel shadow mask, and they oppose
  // the motion. The lobe trails the sprung cursor by its own velocity and
  // drags the picture along the sweep. At rest the velocity is 0 and so is it.
  let speed = length(springVel);
  let sweepDir = springVel / max(speed, 1e-4);
  let wakeAmt = magnetStrength * depthAtten * smoothstep(0.05, 1.6, speed);
  let wakeVec = (uv - (smoothMouse - sweepDir * min(speed * 0.13, 0.22))) * vec2<f32>(aspect, 1.0);
  let wakeR = radius * 0.8 + 0.03;
  let wake = exp(-dot(wakeVec, wakeVec) / (wakeR * wakeR)) * wakeAmt;
  displacement += sweepDir * wake * 0.11;

  let purityErr = field * (0.25 + clickWave * 0.55 + degauss * 0.35);
  // ── Idea 1: tangential convergence error ──────────────────────────
  // The three guns sit on a ring 120 degrees apart, so a magnet throws each
  // one off along its own axis and the fringing swirls around the field
  // centre. HEAD scaled one shared displacement by 1.35 / 1.00 / 0.70,
  // which can only ever smear the guns along a single line. Green stays the
  // reference gun, exactly as a real convergence spec treats it.
  let gunSwing = (0.45 + purityErr * 1.4) * clamp(field, 0.0, 1.5);
  let beamR = clamp(uv - rot2(displacement, gunSwing * 2.0944) * (1.18 + purityErr * 0.3), vec2<f32>(0.0), vec2<f32>(1.0));
  let beamG = clamp(uv - displacement * (1.00 + purityErr * 0.1), vec2<f32>(0.0), vec2<f32>(1.0));
  let beamB = clamp(uv - rot2(displacement, gunSwing * -2.0944) * (0.85 - purityErr * 0.2), vec2<f32>(0.0), vec2<f32>(1.0));
  var color = vec3<f32>(
    textureSampleLevel(readTexture, u_sampler, beamR, 0.0).r,
    textureSampleLevel(readTexture, u_sampler, beamG, 0.0).g,
    textureSampleLevel(readTexture, u_sampler, beamB, 0.0).b
  );

  // ── Idea 6: beam landing walk ─────────────────────────────────────
  // The bent beam misses its own phosphor stripe and lights the next one. The
  // guns sit at different angles, so they walk round the triad at different
  // rates and even a grey picture breaks into nested colour contours. Shares
  // sum to 1: light is handed from stripe to stripe, never added.
  // The walk uses the smooth field profile (no fbm) so the contours stay clean.
  let pull = magnetStrength * exp(-dist * dist / (radius * radius * 1.1)) * depthAtten
           * (1.0 + env * 0.5 + held * 0.6 + clickWave * 0.5);
  let walk = (clamp(pull, 0.0, 1.6) + wake * 0.6) * (4.2 + colorShift * 4.0);
  let landed = color.r * landing(walk * 1.15, vec3<f32>(0.0, 1.0, 2.0))
             + color.g * landing(1.0 + walk, vec3<f32>(0.0, 1.0, 2.0))
             + color.b * landing(2.0 + walk * 0.85, vec3<f32>(0.0, 1.0, 2.0));
  color = mix(color, landed, 0.55);

  let tint = vec3<f32>(1.0 + colorShift * 0.3, 1.0, 1.0 - colorShift * 0.3);
  color = mix(color, color * tint, field * 0.5);

  const HEX_TAPS = array<vec2<f32>, 7>(
    vec2<f32>(0.0, 0.0),
    vec2<f32>(1.0, 0.0), vec2<f32>(0.5, 0.866),
    vec2<f32>(-0.5, 0.866), vec2<f32>(-1.0, 0.0),
    vec2<f32>(-0.5, -0.866), vec2<f32>(0.5, -0.866)
  );
  let bloomSize = (1.0 + bloomIntensity * 5.0) / max(res.x, res.y);
  var bloom = vec3<f32>(0.0);
  for (var i: i32 = 0; i < 7; i++) {
    let tapUV = clamp(uv - displacement + HEX_TAPS[i] * bloomSize, vec2<f32>(0.0), vec2<f32>(1.0));
    bloom += textureSampleLevel(readTexture, u_sampler, tapUV, 0.0).rgb;
  }
  bloom *= 0.142857;

  let bloomThreshold = smoothstep(0.6, 1.0, luma(color));
  color += bloom * bloomThreshold * bloomIntensity * (2.0 + mids * 1.5) + vec3<f32>(treble * 0.05);
  color += vec3<f32>(0.18, 0.55, 1.0) * beamSweep * (0.08 + bloomIntensity * 0.22);
  color += bloom * clickWave * (0.35 + bloomIntensity * 0.5) * vec3<f32>(0.9, 0.95, 1.1);
  color += palette(time * 0.12 + screenRadius * 1.8,
                   vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.0, 0.33, 0.67))
         * (degauss * 0.18 + clickWave * 0.3);

  // Audio-driven palette: shift hues based on bass envelope and mids.
  let pal = palette(luma(color) * 0.7 + env * 0.6 + mids * 0.2 + time * 0.03,
                    vec3<f32>(0.5), vec3<f32>(0.5),
                    vec3<f32>(1.0, 1.0, 0.7), vec3<f32>(0.0, 0.33, 0.67));
  color = mix(color, color * pal * 1.2, clamp(field * 0.8 + env * 0.3, 0.0, 0.55));

  // Temporal feedback echo from the previous frame's color buffer.
  let echoUV = clamp(uv - displacement * 0.6, vec2<f32>(0.0), vec2<f32>(1.0));
  let echoPixel = vec2<i32>(clamp(echoUV * res, vec2<f32>(0.0), res - 1.0));
  let echo = textureLoad(dataTextureC, echoPixel, 0).rgb;
  color = mix(color, echo, 0.2 * field + 0.04 * env);

  // ── Idea 3: purity stain, erased by the degauss ring ──────────────
  // Magnetisation leaves a colour stain on the mask, and a degauss coil is
  // the thing that clears it. Retaining the echo's CHROMA (not its luma)
  // where the field is strong builds that stain into the history this file
  // already keeps; multiplying the retention by (1 - degauss) finally gives
  // the degauss ring a job, instead of it being one more additive glow.
  let echoLuma = luma(echo);
  let stainChroma = echo - vec3<f32>(echoLuma);
  let stainHold = clamp(field * 0.9 + purityErr * 0.5, 0.0, 0.85) * (1.0 - clamp(degauss * 1.8, 0.0, 1.0));
  color = color + stainChroma * stainHold * 0.75;

  // ── Idea 2: warped shadow-mask moire ──────────────────────────────
  // HEAD locked the grille to global_id.x % 3 — to the pixel grid — so it
  // could never beat against anything and read as a flat RGB overlay.
  // Phasing it off the DISPLACED screen position makes the mask bunch up
  // wherever the raster is pulled and interfere with the scan, which is the
  // moire a magnet actually produces on a tube.
  let maskX = (uv01.x - displacement.x * 1.6) * res.x;
  let stripe = fract(maskX / 3.0) * 3.0;
  let grille = mix(mix(vec3<f32>(0.8, 0.8, 1.15), vec3<f32>(0.8, 1.15, 0.8), step(1.0, stripe)),
                   vec3<f32>(1.15, 0.8, 0.8), step(2.0, stripe));
  color *= mix(vec3<f32>(1.0), grille, clamp(field * 1.2, 0.0, 0.5));

  // ── Idea 4: bent raster ───────────────────────────────────────────
  // The tube had a grille but no scan lines. Lines are phased off the
  // DISPLACED y, so where the magnet pulls the beam the raster visibly bows
  // and bunches (bright where lines crowd), flat elsewhere.
  let lineY = (uv01.y - displacement.y * 1.6) * res.y * 0.5;
  let crowd = 1.0 + clamp(abs(displacement.y) * res.y * 0.004, 0.0, 0.6);
  let scan = 0.5 + 0.5 * cos(lineY * TAU);
  color *= mix(1.0, mix(0.72, 1.08, scan) * crowd, 0.35 + clamp(field, 0.0, 0.5));

  // ── Idea 5: induced hum bar ───────────────────────────────────────
  // A magnet near the yoke couples mains hum into the deflection: a soft
  // dark bar rolls up the screen, and inside the field its rows wobble
  // sideways. Bass nudges the bar up the screen.
  let barY = fract(uv01.y + time * 0.07 + env * 0.12);
  let humBar = exp(-(barY - 0.5) * (barY - 0.5) * 25.0);
  let wobble = sin(uv01.y * res.y * 0.25 + time * 40.0) * humBar * clamp(field, 0.0, 1.0);
  let wobUV = clamp(uv - displacement + vec2<f32>(wobble * 0.006, 0.0), vec2<f32>(0.0), vec2<f32>(1.0));
  color = mix(color, color * 0.5 + textureSampleLevel(readTexture, u_sampler, wobUV, 0.0).rgb * 0.5,
              clamp(abs(wobble) * 3.0, 0.0, 0.5));
  color *= 1.0 - humBar * (0.12 + magnetStrength * 0.12);

  // ── Idea 7: raster pull-in ────────────────────────────────────────
  // Where the field drags the scan past the end of its sweep no beam arrives:
  // bare dark glass, with the last line overdriven because the sweep turns
  // round there. Uses the smooth pull, so the raster ends in one clean curve.
  // An undisturbed picture never leaves the sweep.
  let sweepPos = uv01 - dVec * pull * 3.2 - sweepDir * wake * 0.11;
  let past = max(max(-sweepPos.x, sweepPos.x - 1.0), max(-sweepPos.y, sweepPos.y - 1.0));
  let bare = smoothstep(0.0, 0.012, past);
  let lastLine = exp(-abs(past) * 160.0) * clamp(length(dVec) * pull * 12.0, 0.0, 1.0);
  color = mix(color, vec3<f32>(0.012, 0.016, 0.020) + color * 0.04, bare);
  color += vec3<f32>(0.55, 0.75, 0.90) * lastLine * 0.5;

  let vigUV = uv01 - 0.5;
  color *= 1.0 - smoothstep(0.25, 0.55, dot(vigUV, vigUV)) * 0.6;

  color = acesToneMap(max(color, vec3<f32>(0.0)) * (0.9 + mids * 0.2));

  // HEAD alpha was field*1.5 + env*0.3 — the whole tube image went
  // transparent outside the magnet. The screen is opaque; the field only
  // thickens it.
  let alpha = clamp(0.82 + field * 0.4 + env * 0.06, 0.0, 1.0);

  textureStore(writeTexture, pixel, vec4<f32>(color, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));

  if (pixel.x == 0 && pixel.y == 0) {
    textureStore(dataTextureA, pixel, vec4<f32>(springPos, springVel));
  } else if (pixel.x == 1 && pixel.y == 0) {
    textureStore(dataTextureA, pixel, vec4<f32>(env, 0.0, 0.0, -7.0));
  } else {
    textureStore(dataTextureA, pixel, vec4<f32>(color, alpha));
  }
}
