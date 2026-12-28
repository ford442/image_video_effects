// ═══════════════════════════════════════════════════════════════════
//  Bubble Lens — Thin-Film Marangoni Soap Bubble
//  Category: distortion
//  Features: mouse-driven, audio-reactive, upgraded-rgba, thin-film,
//            marangoni-convection, membrane-resonance, ACES
//  Complexity: Very High
//  Upgraded: 2026-10-18, 2026-12-28
//  Ideas: inverted rear-wall reflection by sphere-incidence Fresnel (IOR-driven);
//         Marangoni vortices curl the film thickness;
//         Airy diffraction specular glint & Plateau-border capillary rim meniscus (§12.2F Airy ring);
//         3-wavelength spherical Snell vector refraction (§12.2F Snell vector refraction)
//  Ideas (2026-12-28): the room's window seen twice (upright on the convex front wall, inverted on
//         the concave rear wall); marginal regeneration (thin film patches climb from the rim);
//         two- and three-lobed shape modes of the outline, struck by clicks
//  2026-12-28 rescue: drum modes and shimmers read the FFT bins (plasmaBuffer[1..] does not exist);
//         display history is max-blended after ACES, not run through it again
//  A packing: ACES display RGBA (max-blended with C)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=BubbleSize, y=Magnification, z=FilmThickness, w=IOR

fn hash12(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  let a = hash12(i);
  let b = hash12(i + vec2<f32>(1.0, 0.0));
  let c = hash12(i + vec2<f32>(0.0, 1.0));
  let d = hash12(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn safeNormalize(v: vec2<f32>) -> vec2<f32> {
  let lenSq = max(dot(v, v), 1e-6);
  return v * inverseSqrt(lenSq);
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ── Idea 3 helper: Airy diffraction ring (§12.2F Airy ring) ──
fn airyDisc(r: f32) -> f32 {
  let x = max(r, 1e-4);
  let s = sin(x) / x;
  return s * s;
}

// Mean of four FFT bins (extraBuffer[5..132], read only) for drum band 0..7, spaced by octaves.
fn drumBand(band: u32) -> f32 {
  let first = 5u + u32(exp2(f32(min(band, 7u)) * 0.85)) - 1u;
  return clamp((extraBuffer[first] + extraBuffer[first + 1u] + extraBuffer[first + 2u] + extraBuffer[first + 3u]) * 0.25, 0.0, 1.0);
}

// ── Idea 5 helper: a two-by-two paned window, 1 inside the glass, soft edges ──
fn paneWindow(p: vec2<f32>, soft: f32) -> f32 {
  let a = abs(p);
  let frame = (1.0 - smoothstep(1.0 - soft, 1.0 + soft, a.x)) * (1.0 - smoothstep(1.0 - soft, 1.0 + soft, a.y));
  let bars = smoothstep(0.09 - soft * 0.4, 0.09 + soft * 0.4, a.x) * smoothstep(0.09 - soft * 0.4, 0.09 + soft * 0.4, a.y);
  return frame * bars;
}

struct BubbleEval {
  color: vec3<f32>,
  inside: f32,
  drainedThickness: f32,
  spec: f32,
  alpha: f32,
  warpedUV: vec2<f32>,
};

fn evalBubble(
  uv: vec2<f32>,
  src: vec4<f32>,
  center: vec2<f32>,
  restRadius: f32,
  magnification: f32,
  filmThickness: f32,
  ior: f32,
  aspect: f32,
  time: f32,
  audio: vec3<f32>,
  broadShimmer: f32,
  fineShimmer: f32,
  filmShock: f32,
  strike: vec2<f32>
) -> BubbleEval {
  let delta = (uv - center) * vec2<f32>(aspect, 1.0);
  let dist = length(delta);

  // ── Idea 7: shape modes ───────────────────────────────────────────
  // Surface tension rings the outline through its two- and three-lobed modes.
  // cos(2a) and cos(3a) come from the direction itself, so there is no angle
  // seam. strike = (l=2, l=3) amplitudes: zero unless something was clicked.
  let dirN = safeNormalize(delta);
  let c2 = dirN.x * dirN.x - dirN.y * dirN.y;
  let s2 = 2.0 * dirN.x * dirN.y;
  let c3 = dirN.x * (4.0 * dirN.x * dirN.x - 3.0);
  let lobes = c2 * (0.012 * sin(time * 1.3) + strike.x) + s2 * 0.008 * sin(time * 0.97 + 1.0)
            + c3 * (0.006 * sin(time * 2.1 + 0.6) + strike.y);
  let bubbleRadius = restRadius * (1.0 + lobes * smoothstep(0.0, 0.5, dist / max(restRadius, 1e-4)));
  let inside = 1.0 - smoothstep(bubbleRadius, bubbleRadius + 0.02, dist);
  let factor = clamp(dist / max(bubbleRadius, 1e-4), 0.0, 1.0);
  let direction = safeNormalize(delta);

  let lensStrength = (1.0 - factor * factor) * (magnification - 1.0);
  let displacement = direction * lensStrength * bubbleRadius * (1.0 - factor);
  let warpedUV = clamp(uv - displacement / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));

  // ── Idea 4: 3-Wavelength Spherical Snell Vector Refraction (§12.2F Snell vector refraction) ──
  let cosInc = sqrt(max(1.0 - factor * factor, 0.02));
  let sphereN = normalize(vec3<f32>(direction * factor, cosInc));
  let snellR = refract(vec3<f32>(0.0, 0.0, -1.0), sphereN, 1.0 / max(ior - 0.035, 1.02)).xy;
  let snellG = refract(vec3<f32>(0.0, 0.0, -1.0), sphereN, 1.0 / ior).xy;
  let snellB = refract(vec3<f32>(0.0, 0.0, -1.0), sphereN, 1.0 / (ior + 0.045)).xy;
  let dispScale = bubbleRadius * 0.14 / vec2<f32>(aspect, 1.0);
  let sampleR = textureSampleLevel(readTexture, u_sampler, clamp(warpedUV + (snellR - snellG) * dispScale, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let bubbleSample = textureSampleLevel(readTexture, u_sampler, warpedUV, 0.0);
  let sampleB = textureSampleLevel(readTexture, u_sampler, clamp(warpedUV + (snellB - snellG) * dispScale, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  let dispersedSample = vec3<f32>(sampleR, bubbleSample.g, sampleB);

  // Idea 2 — Marangoni vortices.
  let local = delta / max(bubbleRadius, 1e-4);
  var swirled = local;
  for (var k = 0; k < 2; k = k + 1) {
    let sgn = select(-1.0, 1.0, k == 0);
    let vc = vec2<f32>(cos(time * 0.21 + f32(k) * 3.1), sin(time * 0.17 + f32(k) * 2.3)) * 0.45;
    let dv = swirled - vc;
    let spin = sgn * (1.8 + 0.7 * sin(time * 0.3 + f32(k))) * exp(-dot(dv, dv) * 5.0);
    let cs = cos(spin);
    let sn = sin(spin);
    swirled = vc + vec2<f32>(dv.x * cs - dv.y * sn, dv.x * sn + dv.y * cs);
  }
  let filmUV = warpedUV + (swirled - local) * bubbleRadius / vec2<f32>(aspect, 1.0) * inside;

  let drainage = clamp(0.5 + delta.y / max(bubbleRadius, 1e-4) * 0.5 + sin(time * 0.45) * 0.04, 0.0, 1.0);
  let turbulence = noise(filmUV * 8.0 + vec2<f32>(0.0, -time * 0.25)) * 0.6 * (1.0 + broadShimmer)
                 + noise(filmUV * 15.0 - vec2<f32>(time * 0.1, 0.0)) * 0.4 * (1.0 + fineShimmer);
  var drainedThickness = filmThickness * (0.14 + drainage * 1.6) * (0.75 + turbulence * 0.6);
  drainedThickness = drainedThickness * (1.0 + filmShock);

  // Marangoni convection
  let tangent = vec2<f32>(-direction.y, direction.x);
  let tensionGrad = 1.0 - clamp(drainedThickness * 1.4, 0.0, 1.0);
  let marangoni = dot(tangent, vec2<f32>(cos(time * 0.6), sin(time * 0.47))) * tensionGrad * (0.35 + audio.y * 0.9);
  drainedThickness = drainedThickness * (1.0 + marangoni * 0.28);

  // Per-band membrane resonance drum modes
  var membrane = 0.0;
  let drumModes = select(0u, 8u, inside > 0.0);           // outside the bubble the result is never seen
  for (var m = 0u; m < drumModes; m = m + 1u) {
    let fm = f32(m);
    let energy = drumBand(m);
    let radialMode = cos(factor * (3.0 + fm * 2.4) * 3.14159265);
    let azimuthMode = cos(atan2(delta.y, delta.x) * (fm + 1.0) + time * (1.4 + fm * 0.5));
    membrane += radialMode * azimuthMode * energy / (1.0 + fm * 0.5);
  }
  drainedThickness = max(drainedThickness * (1.0 + membrane * 0.16), 0.0);

  // ── Idea 6: marginal regeneration ─────────────────────────────────
  // Fluid is sucked out of the film at the bottom rim, and the thinned patches
  // are lighter than the film around them: they break off and climb the wall
  // on both sides to the top. They only thin the film, so they show as colour.
  var plume = 0.0;
  let patches = select(0, 9, inside > 0.0);
  for (var k = 0; k < patches; k = k + 1) {
    let fk = f32(k);
    let seed = hash12(vec2<f32>(fk, 3.7));
    let cycle = time * (0.045 + 0.03 * seed) + seed * 7.0;
    let rise = fract(cycle);
    let birth = hash12(vec2<f32>(fk, floor(cycle) % 64.0));
    let side = select(-1.0, 1.0, (k & 1) == 0);
    let ang = 1.35 - rise * 2.7;                         // bottom (+y) to top (-y)
    let hug = 0.86 - 0.16 * birth - 0.12 * sin(rise * 3.14159265);
    let at = vec2<f32>(cos(ang) * side, sin(ang)) * hug;
    let rel = local - at;
    let along = vec2<f32>(-sin(ang) * side, cos(ang));
    let u1 = dot(rel, along) / (0.15 + 0.10 * rise);     // stretched along the climb
    let v1 = (rel.x * along.y - rel.y * along.x) / (0.055 + 0.03 * birth);
    let life = smoothstep(0.0, 0.12, rise) * (1.0 - smoothstep(0.8, 1.0, rise));
    plume = max(plume, exp(-(u1 * u1 + v1 * v1)) * life);
  }
  drainedThickness = drainedThickness * (1.0 - plume * 0.5);
  let phase = drainedThickness * 9.0 * (1.0 - factor * 0.45) + audio.z * 2.0;

  var interference = vec3<f32>(
    0.5 + 0.5 * cos(phase),
    0.5 + 0.5 * cos(phase + 2.09),
    0.5 + 0.5 * cos(phase + 4.18)
  );
  let blackSpot = smoothstep(0.12, 0.0, drainedThickness);
  interference = mix(interference, vec3<f32>(0.03, 0.03, 0.04), blackSpot);

  let fresnelBase = pow((ior - 1.0) / (ior + 1.0), 2.0);
  let cosTheta = max(dot(-direction, vec2<f32>(0.0, 1.0)), 0.0);
  let fresnel = fresnelBase + (1.0 - fresnelBase) * pow(1.0 - cosTheta, 5.0);
  let rim = smoothstep(0.65, 1.0, factor) * inside;

  // ── Idea 3: Airy Diffraction Specular Glint & Plateau-Border Capillary Rim Meniscus (§12.2F Airy ring) ──
  let specSpotDist = length(local - vec2<f32>(-0.34, -0.34));
  let airySpec = airyDisc(specSpotDist * 18.0) * 0.45;
  let plateauMeniscus = exp(-(factor - 0.94) * (factor - 0.94) * 784.0) * inside;
  let spec = pow(max(0.0, 1.0 - factor), 4.0) * (0.25 + audio.y * 0.6) + airySpec * (0.6 + audio.z * 0.5);

  var bubbleColor = dispersedSample;
  bubbleColor = mix(bubbleColor, dispersedSample * interference * 1.25, 0.35 + fresnel * 0.35);

  // Idea 1 — rear-wall reflection.
  let sphereFresnel = fresnelBase + (1.0 - fresnelBase) * pow(1.0 - cosInc, 5.0);
  let reach = bubbleRadius * (0.35 + 2.4 * factor * factor);
  let reflUV = clamp(center - direction * reach / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));
  let reflCol = textureSampleLevel(readTexture, u_sampler, reflUV, 0.0).rgb;
  let reflW = clamp(0.06 + sphereFresnel * 0.9, 0.0, 0.7) * (1.0 - blackSpot * 0.8);
  bubbleColor = mix(bubbleColor, reflCol * mix(vec3<f32>(1.0), interference * 1.3, 0.5), reflW);
  bubbleColor = bubbleColor + vec3<f32>(1.0, 0.95, 0.92) * spec + interference * (rim * 0.2 + plateauMeniscus * 0.45 + plume * 0.14);

  // ── Idea 5: the window, twice ─────────────────────────────────────
  // The front wall is a convex mirror: the room's window stands upright at the
  // upper left, bowed by the sphere. The rear wall is concave: the same window
  // comes back smaller, dimmer and turned over at the lower right.
  let bow = 1.0 + 0.55 * dot(local, local);
  let frontP = (local * bow - vec2<f32>(-0.62, -0.66)) / vec2<f32>(0.19, 0.25);
  let rearP = (local * bow - vec2<f32>(0.66, 0.70)) / vec2<f32>(-0.12, -0.16);
  let frontWin = paneWindow(frontP + vec2<f32>(frontP.y * 0.22, 0.0), 0.10) * mix(0.55, 1.0, clamp(0.5 - frontP.y * 0.5, 0.0, 1.0));
  let rearWin = paneWindow(rearP + vec2<f32>(rearP.y * 0.22, 0.0), 0.16) * mix(0.55, 1.0, clamp(0.5 - rearP.y * 0.5, 0.0, 1.0));
  let winGain = (0.55 + sphereFresnel * 1.2) * (1.0 - blackSpot * 0.8);
  let window = clamp((frontWin * 0.95 + rearWin * 0.6) * winGain, 0.0, 0.85);
  bubbleColor = mix(bubbleColor, mix(vec3<f32>(0.94, 0.98, 1.06), interference * 1.3, 0.28) * 1.7, window);

  let transmittance = exp(-drainedThickness * 0.35) * (0.85 + fresnel * 0.15);
  let finalColor = mix(src.rgb, bubbleColor, inside);
  let finalAlpha = clamp(mix(src.a, transmittance, inside) + inside * (0.14 + rim * 0.08 + plateauMeniscus * 0.12 + window * 0.15), 0.08, 0.98);

  var out: BubbleEval;
  out.color = finalColor;
  out.inside = inside;
  out.drainedThickness = drainedThickness;
  out.spec = spec;
  out.alpha = finalAlpha;
  out.warpedUV = warpedUV;
  return out;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) { return; }

  let coord = vec2<i32>(gid.xy);
  let uv = vec2<f32>(gid.xy) / dims;
  let time = u.config.x;
  let rawMouse = u.zoom_config.yz;
  let aspect = dims.x / max(dims.y, 1.0);
  let audio = plasmaBuffer[0].xyz;

  // Exact parameter contracts
  let bubbleRadius = mix(0.10, 0.42, u.zoom_params.x);
  let magnification = mix(1.05, 4.0, u.zoom_params.y);
  let filmThickness = mix(0.25, 2.5, u.zoom_params.z) * (1.0 + audio.x * 0.25);
  let ior = mix(1.15, 1.65, u.zoom_params.w);

  let broadShimmer = (drumBand(1u) - 0.5) * 0.3;
  let fineShimmer = (drumBand(5u) - 0.5) * 0.3;

  // Critically-damped spring in extraBuffer[133..138]
  let isWriter = (gid.x == 0u && gid.y == 0u);
  let hasState = (arrayLength(&extraBuffer) > 138u);
  var springPos = rawMouse;
  if (hasState && extraBuffer[138] > 0.5) {
    springPos = vec2<f32>(extraBuffer[133], extraBuffer[134]);
  }

  if (isWriter && hasState) {
    let lastTime = extraBuffer[137];
    let dt = clamp(time - lastTime, 0.0, 0.05);
    var sPos = springPos;
    var sVel = vec2<f32>(extraBuffer[135], extraBuffer[136]);
    if (extraBuffer[138] < 0.5) {
      sPos = rawMouse;
      sVel = vec2<f32>(0.0);
    }
    let stiffness = 90.0;
    let damping = 18.97; // 2 * sqrt(90)
    let accel = (rawMouse - sPos) * stiffness - sVel * damping;
    sVel += accel * dt;
    sPos += sVel * dt;
    extraBuffer[133] = sPos.x;
    extraBuffer[134] = sPos.y;
    extraBuffer[135] = sVel.x;
    extraBuffer[136] = sVel.y;
    extraBuffer[137] = time;
    extraBuffer[138] = 1.0;
  }
  let bubbleCenter = springPos;

  let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let rippleCount = min(u32(u.config.y), 50u);

  // Film shockwaves
  var filmShock = 0.0;
  var strike = vec2<f32>(0.0);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (age < 0.0 || rp.z <= 0.0) { continue; }
    // Idea 7: a click near the bubble strikes its shape modes (l=3 rings faster than l=2, dies sooner)
    let hit = length((bubbleCenter - rp.xy) * vec2<f32>(aspect, 1.0)) / max(bubbleRadius, 1e-4);
    let reach = exp(-hit * 0.9) * smoothstep(0.0, 0.08, age);
    strike += reach * vec2<f32>(0.075 * exp(-age * 1.5) * sin(age * 11.0), 0.045 * exp(-age * 2.3) * sin(age * 21.3));
    if (age > 1.2) { continue; }
    let clickDist = length((uv - rp.xy) * vec2<f32>(aspect, 1.0));
    let wavefront = age * 0.55;
    let ring = exp(-(clickDist - wavefront) * (clickDist - wavefront) * 256.0);
    filmShock += ring * (1.0 - age / 1.2) * 0.45;
  }

  strike = clamp(strike, vec2<f32>(-0.12), vec2<f32>(0.12));
  let mainEval = evalBubble(uv, src, bubbleCenter, bubbleRadius, magnification, filmThickness, ior, aspect, time, audio, broadShimmer, fineShimmer, filmShock, strike);

  var finalColor = mainEval.color;
  var finalAlpha = mainEval.alpha;

  // Satellite bubbles on clicks
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = time - rp.z;
    if (age < 0.0 || age > 1.2) { continue; }
    let grow = smoothstep(0.0, 0.18, age);
    let pop = 1.0 - smoothstep(0.85, 1.2, age);
    let env = grow * pop;
    if (env <= 0.001) { continue; }
    let satRadius = 0.06 * (0.4 + 0.6 * grow);
    let satDistance = length((uv - rp.xy) * vec2<f32>(aspect, 1.0));
    if (satDistance > satRadius + 0.02) { continue; }
    let sat = evalBubble(uv, src, rp.xy, satRadius, 1.0 + (magnification - 1.0) * 0.5, filmThickness * 0.7, ior, aspect, time, audio, broadShimmer, fineShimmer, 0.0, vec2<f32>(0.0));
    let blend = sat.inside * env * 0.85;
    finalColor = mix(finalColor, sat.color, blend);
    finalAlpha = clamp(mix(finalAlpha, sat.alpha, blend), 0.08, 0.98);
  }

  let baseDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, mainEval.warpedUV, 0.0).r;
  let outDepth = clamp(mix(textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r, baseDepth, mainEval.inside), 0.0, 1.0);

  // Exact load from dataTextureC
  let prevFrame = textureLoad(dataTextureC, coord, 0);
  // C holds ACES display colour, so it is blended after the tone map. Feeding it back
  // through ACES every frame latched the mid-tones onto one flat grey.
  finalColor = max(acesFilm(max(finalColor, vec3<f32>(0.0))), prevFrame.rgb * (0.72 + mainEval.inside * 0.14));

  let outColor = vec4<f32>(finalColor, finalAlpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(dataTextureA, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
