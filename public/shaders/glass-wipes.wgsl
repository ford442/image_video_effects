// Rainy Window — persistent wetness/rivulet field with a sprung hand wiper.
// Raw A ownership: R=wetness, G=downward flow, B=thickness, A=coverage.
// Upgraded: 2026-11-10, 2026-12-28
// Ideas: inverted drop-lens on falling beads (§12.2F thin-lens inversion); squeegee residue line on the sweep's trailing edge
// Ideas (2026-12-28): breath fog cleared by beads and blade; pinned beads that hang, dart and wander; headlight smear behind the blade
// A packing: raw (wetness, flow, thickness, coverage); ACES only on writeTexture
//
// Batch 67 — fast motion / psychedelic / high energy:
//   A. Elastic wiper sweep. An autonomous blade crosses the glass on a timed
//      stroke and overshoots at each end, recovering through
//      exp(-t * 6) * sin(34 t) — a damped elastic snap-back rather than a
//      linear return. Closed form in config.x; the sweep rate is clamped.
//   B. Bead conveyor. Rain cells fall at deterministic per-cell phases (the
//      hash keys on the CELL, never on time), so beads travel instead of
//      re-rolling every frame.
//   Colour: thin-film iridescence on the water layer keyed to film thickness,
//   with per-band FFT hue offsets and prismatic dispersion along the sweep.

#include "_prelude.wgsl"

fn clampPixel(p: vec2<i32>, dims: vec2<i32>) -> vec2<i32> { return clamp(p, vec2<i32>(0), dims - vec2<i32>(1)); }
fn hash21(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123); }
// IQ cosine palette — vivid ramp keyed to a scalar quantity.
fn filmSpectrum(t: f32) -> vec3<f32> {
  return vec3<f32>(0.5) + vec3<f32>(0.5) * cos(6.2831853 * (
    vec3<f32>(1.0, 1.0, 1.0) * t + vec3<f32>(0.05, 0.38, 0.70)));
}

// One of the 128 FFT bins the engine writes to extraBuffer[5..132]; 0 when the buffer is short.
fn fftBin(i: u32) -> f32 {
  let k = 5u + min(i, 127u);
  if (k >= arrayLength(&extraBuffer)) { return 0.0; }
  return clamp(extraBuffer[k], 0.0, 1.0);
}

// Idea 4: sideways wander of a bead track, in uv. A bead follows the wet patches it finds, so
// its path bends; the bend depends on place only, so every bead in a column takes the same path.
fn trackWander(uv: vec2<f32>) -> f32 {
  return 0.011 * sin(uv.y * 8.0 + 2.3 * sin(uv.x * 6.0))
       + 0.0045 * sin(uv.y * 23.0 + uv.x * 31.0);
}

// Blade position (uv.x) of the autonomous sweep at a phase in cycles: a triangle stroke with the
// damped elastic recoil at its start.
fn sweepBladeX(cycle: f32) -> f32 {
  let phase = fract(cycle);
  let ring = exp(-phase * 6.0) * sin(phase * 34.0) * 0.06;
  return clamp(1.0 - abs(phase * 2.0 - 1.0) + ring, -0.1, 1.1);
}

// Push channel spread away from luma so the film stays vivid rather than
// averaging into the grey of a rainy window.
fn vivify(c: vec3<f32>, amount: f32) -> vec3<f32> {
  let luma = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  return max(vec3<f32>(0.0), mix(vec3<f32>(luma), c, 1.0 + amount));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let resolution = u.config.zw;
  if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }
  let pixel = vec2<i32>(gid.xy); let dims = vec2<i32>(resolution);
  let uv = (vec2<f32>(gid.xy) + 0.5) / resolution; let time = u.config.x;
  let aspectVec = vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
  let bass = plasmaBuffer[0].x; let mids = plasmaBuffer[0].y; let treble = plasmaBuffer[0].z;
  let rainIntensity = u.zoom_params.x; let wiperRadius = mix(0.035, 0.24, u.zoom_params.y);
  let distortion = u.zoom_params.z; let drySpeed = u.zoom_params.w;

  let c = textureLoad(dataTextureC, pixel, 0);
  let l = textureLoad(dataTextureC, clampPixel(pixel + vec2<i32>(-1, 0), dims), 0);
  let r = textureLoad(dataTextureC, clampPixel(pixel + vec2<i32>(1, 0), dims), 0);
  let d = textureLoad(dataTextureC, clampPixel(pixel + vec2<i32>(0, -1), dims), 0);
  let t = textureLoad(dataTextureC, clampPixel(pixel + vec2<i32>(0, 1), dims), 0);
  var wetness = clamp(c.r, 0.0, 1.0); var flow = clamp(c.g, 0.0, 1.0); var thickness = clamp(c.b, 0.0, 1.0);

  let hasSpring = arrayLength(&extraBuffer) >= 139u;
  var wiper = u.zoom_config.yz; var wiperVelocity = vec2<f32>(0.0);
  if (hasSpring && extraBuffer[138] > 0.5) {
    wiper = vec2<f32>(extraBuffer[133], extraBuffer[134]); wiperVelocity = vec2<f32>(extraBuffer[135], extraBuffer[136]);
  }
  if (hasSpring && gid.x == 0u && gid.y == 0u) {
    var p = wiper; var v = wiperVelocity; let seeded = extraBuffer[138] > 0.5;
    if (!seeded) { p = u.zoom_config.yz; v = vec2<f32>(0.0); }
    let dt = select(0.0, clamp(time - extraBuffer[137], 0.0, 0.05), seeded);
    v += ((u.zoom_config.yz - p) * 210.0 - v * 27.0) * dt; p += v * dt;
    extraBuffer[133] = p.x; extraBuffer[134] = p.y; extraBuffer[135] = v.x; extraBuffer[136] = v.y;
    extraBuffer[137] = time; extraBuffer[138] = 1.0;
  }

  // Stable rain cells fall at deterministic phases instead of frame-hash noise.
  let rainScale = mix(18.0, 42.0, rainIntensity);
  // Idea 4: pinned beads. The lattice is bent by trackWander, so tracks wander down the pane.
  let trackUV = vec2<f32>(uv.x + trackWander(uv), uv.y);
  // Each column starts at its own height, so hanging beads do not line up in rows.
  let columnShift = hash21(vec2<f32>(floor(trackUV.x * rainScale), 17.3));
  let lattice = vec2<f32>(trackUV.x * rainScale, trackUV.y * rainScale * 0.62 + columnShift);
  let cell = floor(lattice);
  let seed = hash21(cell);
  // Rescue: bass multiplied absolute time, so beads teleported on every beat after a few
  // minutes. The rate is constant; bass is a bounded push.
  let fallPhase = fract(seed + time * (0.08 + rainIntensity * 0.18) + bass * 0.08);
  // Contact-line pinning: the bead hangs (slope 0.1) until it is heavy enough, then darts
  // (slope 1.9). Monotone, and equal to fallPhase at both ends of the cell.
  let fall = fallPhase - 0.9 * sin(fallPhase * 6.2831853) / 6.2831853;
  // It swells while it hangs and thins out as it leaves, instead of popping at the cell edge.
  let beadBody = smoothstep(0.0, 0.16, fallPhase) * smoothstep(1.0, 0.93, fallPhase);
  let local = fract(lattice);
  let dropDelta = vec2<f32>(local.x - (0.18 + seed * 0.64), local.y - fall);
  let drop = exp(-dot(dropDelta * vec2<f32>(6.5, 13.0), dropDelta * vec2<f32>(6.5, 13.0)))
    * step(0.72 - rainIntensity * 0.45 - bass * 0.08, seed) * beadBody;
  let tail = exp(-abs(dropDelta.x) * 18.0) * smoothstep(0.0, 0.65, dropDelta.y) * exp(-dropDelta.y * 5.0) * drop;
  // The thread a bead pulls behind it, from where it hung down to where it is now.
  let threadDx = dropDelta.x * 8.0;
  let thread = exp(-threadDx * threadDx) * smoothstep(0.02, -0.06, dropDelta.y) * smoothstep(0.0, 0.1, local.y)
    * step(0.72 - rainIntensity * 0.45 - bass * 0.08, seed) * beadBody;
  let neighborAverage = (l.r + r.r + d.r + t.r) * 0.25;
  wetness = mix(wetness, neighborAverage, 0.015 + mids * 0.005);
  wetness = clamp(wetness + drop * (0.11 + rainIntensity * 0.12) + tail * 0.05 - (0.0008 + drySpeed * 0.008), 0.0, 1.0);
  wetness = max(wetness, thread * 0.5);
  flow = clamp(flow * 0.965 + max(t.r - c.r, 0.0) * 0.16 + tail * 0.08, 0.0, 1.0);

  var splash = 0.0; let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i += 1u) {
    let ripple = u.ripples[i]; let age = time - ripple.z;
    if (age >= 0.0 && age < 1.6) {
      let dist = length((uv - ripple.xy) * aspectVec);
      let core = exp(-dist * dist * 120.0) * exp(-age * 2.2);
      let ring = exp(-pow((dist - age * 0.2) * 45.0, 2.0)) * exp(-age * 1.7);
      splash += core + ring * 0.55;
    }
  }
  wetness = clamp(wetness + splash * (0.24 + rainIntensity * 0.26), 0.0, 1.0);

  let wipeDelta = (uv - wiper) * aspectVec; let wipeDist = length(wipeDelta);
  let blade = smoothstep(wiperRadius, wiperRadius * 0.35, wipeDist);
  let wipeStrength = blade * select(0.12, 0.96, u.zoom_config.w > 0.5);
  wetness *= 1.0 - wipeStrength; flow *= 1.0 - wipeStrength;

  // ── Fast motion A: elastic wiper sweep ───────────────────────────────
  // An autonomous blade sweeps the glass on a timed stroke. At the end of
  // each stroke it overshoots and recovers through a damped elastic ring,
  // exp(-t * 6) * sin(34 t), instead of snapping back linearly. Everything
  // is closed form in time, and the rate is clamped so the blade cannot
  // outrun the wetness field it is clearing.
  // Rescue: mids multiplied absolute time, so the blade teleported with the music. The rate is
  // constant; mids push the stroke forward by a bounded amount.
  let sweepRate = clamp(0.22 + u.zoom_params.y * 0.5, 0.0, 1.1);
  let sweepCycle = time * sweepRate + mids * 0.12;
  let sweepT = fract(sweepCycle);
  let recoil = exp(-sweepT * 6.0) * sin(sweepT * 34.0) * 0.06;
  // Triangle stroke: left-to-right, then back.
  let sweepX = sweepBladeX(sweepCycle);
  let sweepBladeDist = abs(uv.x - sweepX) * aspectVec.x;
  let sweepBlade = smoothstep(wiperRadius * 0.9, 0.0, sweepBladeDist)
                 * smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
  let sweepStrength = sweepBlade * (0.55 + rainIntensity * 0.3);
  wetness *= 1.0 - sweepStrength; flow *= 1.0 - sweepStrength;

  // ── Idea 2: squeegee residue line ────────────────────────────────────
  // A real blade never wipes perfectly: a thin line of water stays along its
  // trailing edge. The stroke is a triangle (right for sweepT < 0.5, then left),
  // so the trailing edge is on the opposite side of the blade's travel. The line
  // is deposited into the raw wetness field, so it persists, runs and dries with
  // the rest of the film. It sits just outside the blade's soft footprint
  // (0.9 * wiperRadius) so the blade does not immediately wipe it away.
  let sweepDir = select(-1.0, 1.0, sweepT < 0.5);
  let trailX = sweepX - sweepDir * (wiperRadius * 0.97 / aspectVec.x);
  let trailDist = abs(uv.x - trailX) * aspectVec.x;
  let residueSigma = max(wiperRadius * 0.08, 0.004);
  let bladeSpan = smoothstep(0.0, 0.08, uv.y) * smoothstep(1.0, 0.92, uv.y);
  let residueLine = exp(-(trailDist * trailDist) / (residueSigma * residueSigma)) * bladeSpan;
  // Rescue: the line was ADDED once per frame at one position, but the blade moves several pixels
  // per frame. That printed a comb of stripes at 30 fps and a solid sheet at 120 fps. The film is
  // now laid over the whole stretch the line crossed in the last 1/20 s, with max(), so
  // the line no longer depends on the frame rate; the wet ridge rides on the drawn film only.
  let trailPrevX = sweepBladeX(sweepCycle - sweepRate * 0.05) - sweepDir * (wiperRadius * 0.97 / aspectVec.x);
  let laidGap = max(max(min(trailX, trailPrevX) - uv.x, uv.x - max(trailX, trailPrevX)), 0.0) * aspectVec.x;
  let laidFilm = exp(-(laidGap * laidGap) / (residueSigma * residueSigma)) * bladeSpan;
  wetness = max(wetness, laidFilm * (0.18 + rainIntensity * 0.2));
  let ridgeFilm = residueLine * (0.4 + rainIntensity * 0.4);
  thickness = clamp(mix(thickness, wetness + flow * 0.22, 0.12) + splash * 0.04, 0.0, 1.0);
  let coverage = clamp(max(c.a * (0.988 - drySpeed * 0.006), wetness), 0.0, 1.0);
  textureStore(dataTextureA, pixel, vec4<f32>(wetness, flow, thickness, coverage));
  thickness = clamp(thickness + ridgeFilm * 0.6, 0.0, 1.0);

  let gradient = vec2<f32>(l.r - r.r, d.r - t.r) * (4.0 + distortion * 16.0);
  let normal = normalize(vec3<f32>(gradient + vec2<f32>(0.0, flow * 0.18), 0.3));
  let sourceUV = clamp(uv + normal.xy * (0.006 + distortion * 0.045) * thickness / aspectVec, vec2<f32>(0.001), vec2<f32>(0.999));
  let sourceSharp = textureSampleLevel(readTexture, u_sampler, sourceUV, 0.0);

  // Coverage fades slowly while a blade cuts wetness at once, so coverage minus wetness is a
  // memory of "this glass was just wiped". Both ideas below read it.
  let wiped = smoothstep(0.08, 0.5, coverage - wetness);

  // ── Idea 3: breath fog ───────────────────────────────────────────────
  // Dry glass mists over: fine droplets scatter the photo into a pale, soft copy of itself.
  // Water clears it (a bead's track is a window), the blade clears it, and it creeps back as
  // the wiped memory fades. Patchy, and thicker near the sill where the glass is coldest.
  let fogPatch = 0.78 + 0.22 * sin(uv.x * 5.0 + 1.7 * sin(uv.y * 4.0 + time * 0.03)) * sin(uv.y * 6.0 - 0.8);
  let fog = (0.30 + 0.38 * uv.y) * fogPatch * (1.0 - smoothstep(0.28, 0.5, wetness)) * (1.0 - wiped)
          * (1.0 - blade * 0.9) * (1.0 - sweepBlade);
  var scatter = sourceSharp.rgb;
  if (fog > 0.004) {
    for (var k = 1; k <= 3; k += 1) {
      let kf = f32(k);
      let ringAngle = kf * 2.3999632;
      let ringOffset = vec2<f32>(cos(ringAngle), sin(ringAngle)) * (0.003 + kf * 0.0055) / aspectVec;
      scatter += textureSampleLevel(readTexture, u_sampler, clamp(sourceUV + ringOffset, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb;
      scatter += textureSampleLevel(readTexture, u_sampler, clamp(sourceUV - ringOffset, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb;
    }
    scatter /= 7.0;
  }

  // ── Idea 5: headlight smear ──────────────────────────────────────────
  // The blade leaves a film ruled with fine horizontal grooves. For a moment behind it, points
  // of light spread across the grooves into vertical streaks. Only light above mid grey counts.
  var smear = vec3<f32>(0.0);
  if (wiped > 0.004) {
    for (var k = 1; k <= 4; k += 1) {
      let kf = f32(k);
      let reach = vec2<f32>(0.0, kf * 0.015);
      let up = textureSampleLevel(readTexture, u_sampler, clamp(sourceUV - reach, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb;
      let down = textureSampleLevel(readTexture, u_sampler, clamp(sourceUV + reach, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0).rgb;
      smear += (max(up - vec3<f32>(0.5), vec3<f32>(0.0)) + max(down - vec3<f32>(0.5), vec3<f32>(0.0))) * exp(-kf * 0.35);
    }
  }
  let mist = mix(scatter, vec3<f32>(0.62, 0.66, 0.70) * (0.35 + 0.65 * dot(scatter, vec3<f32>(0.2126, 0.7152, 0.0722))), 0.45);
  let sourceBase = vec4<f32>(mix(sourceSharp.rgb, mist, fog) + smear * wiped * 0.7, sourceSharp.a);
  // ── Idea 1: inverted drop-lens (§12.2F thin-lens inversion) ──────────
  // Every water bead on glass is a tiny fish-eye lens: it shows the scene
  // upside down and minified. The bead's centre is rebuilt from the same rain
  // cell state that placed it (cell, seed, fall); inside the bead's core the
  // source is sampled mirrored about that centre, 2.6x wider than the bead.
  let dropCentreUV = (cell + vec2<f32>(0.18 + seed * 0.64, fall - columnShift)) / vec2<f32>(rainScale, rainScale * 0.62)
    - vec2<f32>(trackUV.x - uv.x, 0.0);
  let invUV = clamp(dropCentreUV - (uv - dropCentreUV) * 2.6, vec2<f32>(0.001), vec2<f32>(0.999));
  let beadLens = smoothstep(0.35, 0.85, drop);
  let source = mix(sourceBase, textureSampleLevel(readTexture, u_sampler, invUV, 0.0), beadLens * 0.7);
  let fresnel = 0.02 + 0.98 * pow(clamp(1.0 - normal.z, 0.0, 1.0), 5.0);
  let light = normalize(vec3<f32>(-0.45, 0.55, 0.75));
  let specular = pow(max(dot(normal, light), 0.0), 44.0) * thickness;
  let absorption = exp(-thickness * vec3<f32>(0.17, 0.07, 0.025));
  // Thin-film iridescence: hue keyed to film THICKNESS (the physical driver of
  // interference colour), with a per-band FFT offset so the film reacts across
  // the spectrum, and prismatic dispersion along the sweep direction.
  // Rescue: this read plasmaBuffer[1..8], which does not exist. Eight log-spaced FFT bins now,
  // interpolated so the bands do not cut the frame into columns.
  let bandPos = clamp(uv.x * 8.0 - 0.5, 0.0, 7.0);
  let bandIdx = u32(bandPos);
  let band = mix(fftBin(1u << min(bandIdx, 6u)), fftBin(1u << min(bandIdx + 1u, 6u)), fract(bandPos));
  let hue = fract(thickness * 2.4 + flow * 0.6 + time * 0.05 + band * 0.24 + splash * 0.4);
  let disperse = clamp(sweepStrength * 0.05 + abs(recoil) * 0.5, 0.0, 0.06);
  let film = vivify(vec3<f32>(
      filmSpectrum(hue - disperse).r,
      filmSpectrum(hue).g,
      filmSpectrum(hue + disperse).b), 0.65);

  let color = source.rgb * absorption
    + film * fresnel * (0.35 + mids * 0.4)
    + film * thickness * (0.10 + bass * 0.22)
    + vec3<f32>(1.1, 1.02, 0.9) * specular * (0.55 + treble * 0.5)
    + vivify(filmSpectrum(fract(hue + 0.5)), 0.65) * splash * (0.25 + bass * 0.5)
    + film * sweepBlade * (0.18 + treble * 0.35);
  let alpha = clamp(source.a + (1.0 - source.a) * coverage * (0.18 + thickness * 0.58) + fresnel * 0.06, 0.0, 1.0);
  textureStore(writeTexture, pixel, vec4<f32>(acesToneMap(color), alpha));
  let sourceDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, pixel, vec4<f32>(max(sourceDepth * 0.94, thickness * 0.12), 0.0, 0.0, 0.0));
}
