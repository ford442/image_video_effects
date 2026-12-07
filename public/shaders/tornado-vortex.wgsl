// ═══════════════════════════════════════════════════════════════════
//  Tornado Vortex
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-26, 2026-11-29, 2026-12-07
//  Ideas: clear eye; breakdown bulb; hollow-shell optics (limb-brightened wall, near-wall helical streaks
//         counter-drifting against soft far-wall billows); multiple suction vortices; wall-cloud base (lowered rotating
//         cloud deck the funnel hangs from); lofted-debris wake (C read one updraft step below, warm dust/debris hues
//         held with per-channel lag, §12.9I)
//  Rescue (2026-11-29): Rankine core/outer branches were swapped; funnel was a screen-centred ring (now a side
//         view: radius = distance from the axis, height = row); debris moved per pixel; ground dust and the FFT
//         voices were dead; pointer/click y mirrored; spin phases wound up with absolute time; alpha ~0
//  A packing: ACES display RGBA (C read back as display colour for the lofted-debris wake)
// ═══════════════════════════════════════════════════════════════════
// tornado-vortex.wgsl — Interactivist upgrade (Batch 16)
// Rankine vortex with OkLab mixing, blackbody lightning, volumetric fog.
// Radial inflow / vertical updraft advect the debris. Clicks spawn decaying
// satellite vortices via ripples[]. Upper FFT bins drive lightning branch count
// so strikes follow hi-hats.

#include "_prelude.wgsl"

fn hash21(p: vec2<f32>) -> f32 {
  let h = dot(p, vec2<f32>(127.1, 311.7));
  return fract(sin(h) * 43758.5453123);
}

fn hash31(p: vec3<f32>) -> f32 {
  let h = dot(p, vec3<f32>(127.1, 311.7, 74.7));
  return fract(sin(h) * 43758.5453123);
}

fn linear_srgb_to_oklab(c: vec3<f32>) -> vec3<f32> {
    let l = 0.4122214708*c.r + 0.5363325363*c.g + 0.0514459929*c.b;
    let m = 0.2119034982*c.r + 0.6806995451*c.g + 0.1073969566*c.b;
    let s = 0.0883024619*c.r + 0.2817188376*c.g + 0.6299787005*c.b;
    let l_ = pow(l, 1.0/3.0); let m_ = pow(m, 1.0/3.0); let s_ = pow(s, 1.0/3.0);
    return vec3<f32>(0.2104542553*l_+0.7936177850*m_-0.0040720468*s_,
                     1.9779984951*l_-2.4285922050*m_+0.4505937099*s_,
                     0.0259040371*l_+0.7827717662*m_-0.8086757660*s_);
}

fn oklab_to_linear_srgb(c: vec3<f32>) -> vec3<f32> {
    let l_ = c.x+0.3963377774*c.y+0.2158037573*c.z;
    let m_ = c.x-0.1055613458*c.y-0.0638541728*c.z;
    let s_ = c.x-0.0894841775*c.y-1.2914855480*c.z;
    let l = l_*l_*l_; let m = m_*m_*m_; let s = s_*s_*s_;
    return vec3<f32>(4.0767416621*l-3.3077115913*m+0.2309699292*s,
                    -1.2684380046*l+2.6097574011*m-0.3413193965*s,
                    -0.0041960863*l-0.7034186147*m+1.7076147010*s);
}

fn mixOkLab(a: vec3<f32>, b: vec3<f32>, t: f32) -> vec3<f32> {
    return oklab_to_linear_srgb(mix(linear_srgb_to_oklab(a), linear_srgb_to_oklab(b), t));
}

fn blackbodyRGB(T: f32) -> vec3<f32> {
    let t = clamp(T, 1000.0, 40000.0) / 100.0;
    var r = 0.0; var g = 0.0; var b = 0.0;
    if (t <= 66.0) { r = 1.0; }
    else { r = clamp(329.698727446 * pow(t - 60.0, -0.1332047592) / 255.0, 0.0, 1.0); }
    if (t <= 66.0) { g = clamp((99.4708025861 * log(t) - 161.1195681661) / 255.0, 0.0, 1.0); }
    else { g = clamp(288.1221695283 * pow(t - 60.0, -0.0755148492) / 255.0, 0.0, 1.0); }
    if (t >= 66.0) { b = 1.0; }
    else if (t <= 19.0) { b = 0.0; }
    else { b = clamp((138.5177312231 * log(t - 10.0) - 305.0447927307) / 255.0, 0.0, 1.0); }
    return vec3<f32>(r, g, b);
}

fn hue_preserve_clamp(c: vec3<f32>, max_lum: f32) -> vec3<f32> {
    let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
    let s = min(1.0, max_lum / max(l, 1e-4));
    return c * s;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x*(a*x+b))/(x*(c*x+d)+e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ign(p: vec2<f32>) -> f32 {
    return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}

// Eight upper FFT bins, read-only (the engine owns extraBuffer[5..132]).
fn trebleBin(idx: u32) -> f32 {
    return clamp(extraBuffer[69u + idx * 8u], 0.0, 1.0);
}

// Rankine vortex: solid-body rotation inside the core, 1/r outside it.
fn rankine(r: f32, core: f32, circ: f32) -> f32 {
    let outer = circ / (6.28318530718 * max(r, 1e-4));
    let inner = circ * r / (6.28318530718 * core * core);
    return select(outer, inner, r < core);
}

fn vnoise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = u.config.zw;
  if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }

  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let mouse = u.zoom_config.yz;
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

  // Slider wiring (saved-preset contract: ids/defaults unchanged).
  let intensity = u.zoom_params.x;      // Rankine circulation + inflow/updraft strength
  let spinSpeed = u.zoom_params.y * 5.0; // funnel spiral + debris swirl rate
  let debrisAmt = u.zoom_params.z;       // debris count, size, brightness
  let lightningAmt = u.zoom_params.w;    // flash probability + bolt energy

  let aspect = res.x / res.y;
  let p = (uv - 0.5) * vec2<f32>(aspect, 1.0);
  let dist = length(p);
  let angle = atan2(p.y, p.x);

  // Side view: generative present puts row 0 at the screen bottom, so uv.y is height above ground
  // and the Rankine radius is the horizontal distance from the funnel axis.
  let h = uv.y;
  let axisR = abs(p.x);

  // Rankine vortex
  // ── Idea 2: breakdown bulb ─────────────────────────────────────────
  // A strong funnel swells at mid-height. Intensity still owns the circulation.
  let midH = h - 0.42;
  let bulb = exp(-(midH * midH) / 0.028) * intensity;
  let coreBase = 0.04 * (1.0 + mids * 0.5);
  let coreRadius = coreBase * (1.0 + 0.9 * bulb);
  let circulation = 0.15 * intensity * (1.0 + bass * 0.4);
  let flare = 0.22 * (1.0 + mids * 0.4);   // funnel widens toward the cloud base

  // Interactivist: clicks spawn satellite vortices with decaying circulation.
  // Each ripple lives ~2s, spinning its own mini-funnel and tugging the main
  // funnel field while it is alive.
  var satellite = 0.0;
  var satellitePull = vec2<f32>(0.0, 0.0);
  let satCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < satCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    let alive = step(0.0, age) * (1.0 - step(2.0, age));
    let sPos = (vec2<f32>(rp.x, 1.0 - rp.y) - 0.5) * vec2<f32>(aspect, 1.0);
    let rel = p - sPos;
    let sDist = max(length(rel), 1e-3);
    let decay = clamp(1.0 - age * 0.5, 0.0, 1.0) * alive;
    let sCore = 0.025 + max(age, 0.0) * 0.015;
    let sCirc = 0.12 * decay * decay;
    let sVTheta = rankine(sDist, sCore, sCirc);
    let sAngle = atan2(rel.y, rel.x);
    let sBands = sin(sAngle * 3.0 + sVTheta * age * 50.0 - age * 6.0) * 0.5 + 0.5;
    let sMask = smoothstep(0.16, 0.02, sDist) * decay;
    satellite = satellite + sMask * sBands;
    satellitePull = satellitePull - (rel / sDist) * sVTheta * 0.35 * sMask;
  }

  // Volumetric fog density (Beer-Lambert)
  // ── Idea 1: clear eye ──────────────────────────────────────────────
  // Fog used to be densest on axis. Suppress it inside the Rankine core.
  let eye = 1.0 - smoothstep(coreRadius * 0.3, coreRadius, axisR);
  let fogDensity = exp(-axisR * 3.0) * 0.15 * intensity * (1.0 - 0.88 * eye);

  var color = vec3<f32>(0.02, 0.03, 0.06);
  var debrisDensity = 0.0;
  var condensation = 0.0;

  // Funnel condensation (satellite vortices dent the funnel wall while alive)
  let funnelWidth = coreRadius + h * flare;
  let wallR = max(funnelWidth * (0.55 + sin(h * 12.0 + time * 0.8) * 0.08 * intensity) - satellite * 0.018, 0.006);
  let funnelDist = abs(axisR - wallR);
  let funnelGain = mix(0.35, 1.0, smoothstep(0.0, 0.3, intensity));
  condensation = smoothstep(max(0.045 * intensity, 0.006), 0.0, funnelDist) * smoothstep(-0.5, 0.5, h) * funnelGain;

  // ── Idea 3: hollow-shell optics ────────────────────────────────────
  // The condensation funnel is a thin rotating shell. A sight line crosses it twice, and its path
  // through the wall grows as 1/cos toward the silhouette (limb brightening). Turbulent helical
  // streaks on the near wall slide one way across the screen; the soft, dim billows seen on the far
  // wall drift back, so the spin reads.
  let xr = p.x / wallR;
  let inShell = 1.0 - smoothstep(0.84, 1.08, abs(xr));
  let chord = max(sqrt(max(1.0 - xr * xr, 0.0)), 0.3);
  let tau = 0.17 / chord * (0.4 + intensity) * (1.0 - 0.45 * eye);
  let phi = asin(clamp(xr, -0.94, 0.94));           // eased at the limb so streaks never alias
  // Twist from the wall's own Rankine speed is a fixed offset; only the slider-rate term grows with time.
  let twist = rankine(wallR, coreRadius, circulation) * 14.0;
  let spin = time * spinSpeed * 1.3;
  var nearBand = 0.0;
  var farBand = 0.0;
  if (inShell > 0.0 || condensation > 0.0) {
    // Near wall: noise stretched along the helix (one slant), warped so spacing and width wander
    let along = phi - spin * 0.33;
    let warp = vnoise(vec2<f32>(along * 1.6, h * 6.5));
    let across = h * 21.0 + along * 3.2 + twist + warp * 1.8;
    let streak = vnoise(vec2<f32>(along * 0.8 + warp * 0.6, across * 0.66)) * 0.64
               + vnoise(vec2<f32>(along * 2.7, across * 1.5)) * 0.36;
    nearBand = smoothstep(0.27, 0.74, streak);
    // Far wall: broad soft billows only, drifting the opposite way
    let farAlong = (3.14159265 - phi) - spin * 0.33;
    farBand = vnoise(vec2<f32>(farAlong * 1.3, h * 7.0 + 7.0 + warp * 0.8));
    condensation = condensation * (0.55 + 0.4 * warp + 0.35 * nearBand);   // ragged wall
  }
  let sss = condensation * condensation * vec3<f32>(0.35, 0.42, 0.48) * 0.6;
  let shellCov = (1.0 - exp(-tau * (1.7 + 1.3 * nearBand))) * inShell * funnelGain;

  // Spiral streaks (on the funnel wall)
  let spiralMask = condensation * nearBand * (0.4 + mids * 0.4);

  // Debris advection — each particle is placed from its own height and radius: it spirals on the
  // radial inflow, climbs with the updraft and passes in front of and behind the axis.
  let debrisCount = 8 + i32(debrisAmt * 24.0);
  let dSize = 0.0025 * (1.0 + debrisAmt * 2.2) * (1.0 + depth * 0.5);
  let invSize2 = 1.0 / (dSize * dSize);
  let pRel = p - satellitePull * 0.25;
  // No particle ever leaves this box round the foot of the funnel
  let debrisLoop = select(0, debrisCount, abs(pRel.x) < 0.42 && pRel.y < 0.42);
  let dTime = time * 0.08 + bass * 0.12;
  let dSpin = time * spinSpeed;
  let twistK = circulation * (10.0 / 6.28318530718);
  for (var di = 0; di < debrisLoop; di = di + 1) {
    let df = f32(di);
    let seed = hash21(vec2<f32>(df, 0.0));
    let dh = fract(df / f32(debrisCount) + dTime + seed * 0.3);
    if (dh >= 0.6) { continue; }                          // faded out (same for every pixel)
    let partY = -0.47 + dh * 0.85;
    let partW = coreBase + (partY + 0.5) * flare;
    let inflow = -0.02 * intensity * dh;                 // radial inflow
    let dRadius = max(0.015 + dh * partW * 1.1 + inflow * 9.0 + seed * 0.05 * (1.0 - dh), 0.004);
    let lift = 0.2 * intensity * dh;                      // vertical updraft
    let dAngle = df * 2.39996 + dh * 8.0 + dSpin * (0.25 + seed * 0.5) + twistK / max(dRadius, coreBase) + inflow * 20.0;
    let sa = sin(dAngle);
    let off = (pRel - vec2<f32>(cos(dAngle) * dRadius, partY + sa * dRadius * 0.25 + lift)) * vec2<f32>(0.4, 1.0);   // streaked along the orbit
    let fall = max(1.0 - dot(off, off) * invSize2, 0.0);
    let particle = fall * fall * (0.7 - 0.3 * sa);
    let u6 = dh / 0.6;
    let sizeFade = 1.0 - u6 * u6 * (3.0 - 2.0 * u6);
    debrisDensity = debrisDensity + particle * sizeFade;
    color = color + vec3<f32>(0.75, 0.66, 0.55) * particle * (0.4 + debrisAmt) * sizeFade * (1.0 + lift * 4.0) * 1.6;
  }

  // Mouse probe
  let mouseWorld = (vec2<f32>(mouse.x, 1.0 - mouse.y) - 0.5) * vec2<f32>(aspect, 1.0);
  let mouseDist = length(p - mouseWorld);
  // Brightness follows the wind speed where the probe sits: calm in the eye, hottest at the core edge
  let probeSpeed = rankine(abs(mouseWorld.x), coreBase, circulation);
  let fling = smoothstep(0.12, 0.0, mouseDist) * min(probeSpeed * 12.0 * intensity, 0.8);
  color = color + vec3<f32>(0.7, 0.65, 0.55) * fling;

  // Satellite vortex glow (small OkLab-mixed condensation funnel per click)
  let satBody = clamp(satellite, 0.0, 1.0);
  if (satBody > 0.0) {
    let satBase = mixOkLab(vec3<f32>(0.10, 0.12, 0.15), vec3<f32>(0.38, 0.42, 0.48), satellite * 0.5);
    color = mixOkLab(color, satBase, satBody * 0.45);
  }

  // Lightning with blackbody temperature — Interactivist: branch count and
  // strike probability follow the high treble FFT bins (hi-hats), not only
  // the global treble band.
  var binSum = 0.0;
  var hiSum = 0.0;
  for (var bi = 0u; bi < 8u; bi = bi + 1u) {
    let bv = trebleBin(bi);
    binSum = binSum + bv;
    hiSum = hiSum + select(0.0, bv, bi >= 5u);
  }
  binSum = binSum * 0.125;
  hiSum = hiSum * 0.3333;
  let branchCount = 5.0 + floor(clamp(hiSum, 0.0, 1.0) * 7.0);
  let flashTime = floor(time * (6.0 + treble * 8.0));
  let flash = hash31(vec3<f32>(flashTime, 0.0, 0.0));
  var lightning = step(1.0 - lightningAmt * 0.12 - treble * 0.08 - hiSum * 0.10, flash) * smoothstep(0.35, 0.0, dist);
  let lightningBranch = sin(angle * branchCount + flashTime * 3.7) * 0.5 + 0.5;
  lightning = lightning * (0.4 + lightningBranch * 0.6) * (0.5 + lightningAmt * 0.5);
  let lightningTemp = blackbodyRGB(6500.0 + treble * 8000.0 + hiSum * 4000.0);
  color += lightningTemp * lightning * (1.5 + treble * 2.0 + binSum * 1.5);

  // Ground dust: a skirt of dust wrapped round the foot of the funnel and carried by the spin
  var dust = 0.0;
  if (h < 0.3 && axisR < 0.6) {
    let skirtPhi = atan(p.x / 0.16);
    let skirtN = vnoise(vec2<f32>(skirtPhi * 5.0 - spin * 0.45, h * 18.0 - time * 0.7)) * 0.65
               + vnoise(vec2<f32>(skirtPhi * 11.0 - spin * 0.8, h * 39.0 - time * 1.1)) * 0.35;
    let skirtTop = 0.05 + 0.15 * skirtN * exp(-axisR * axisR * 24.0);
    dust = smoothstep(skirtTop + 0.08, skirtTop - 0.07, h) * exp(-axisR * axisR * 18.0) * (0.35 + 0.65 * skirtN) * intensity * (0.4 + 1.5 * debrisAmt);
    color = mix(color, vec3<f32>(0.27, 0.22, 0.17) * (0.7 + 0.6 * skirtN), clamp(dust * 1.35, 0.0, 0.85));
  }

  // Build final color with OkLab mixing for funnel
  if (condensation > 0.0) {
    let funnelBase = mixOkLab(vec3<f32>(0.12, 0.14, 0.16), vec3<f32>(0.35, 0.40, 0.45), spiralMask);
    color = mixOkLab(color, funnelBase, condensation * 0.6);
  }
  color += sss;

  // Idea 3: composite the shell — dark far-wall bands show through, bright near-wall bands on top
  let shellLit = 0.82 + 0.22 * clamp(xr, -1.0, 1.0);
  let shellCol = (vec3<f32>(0.18, 0.21, 0.26) + vec3<f32>(0.10, 0.12, 0.15) * farBand
                + vec3<f32>(0.37, 0.40, 0.44) * nearBand * (0.8 + mids * 0.4)) * shellLit;
  color = mix(color, shellCol, shellCov);

  // ── Idea 4: suction vortices ───────────────────────────────────────
  // A high-swirl tornado breaks into several thin sub-vortices orbiting inside the core near the
  // ground. Seen side-on they are helical ropes crossing in front of and behind the axis.
  var suction = 0.0;
  let orbitR = 0.052 + wallR * 0.6;
  let ropeW = 0.0085 + h * 0.008;
  let ropeFade = smoothstep(0.55, 0.12, h) * smoothstep(0.0, 0.05, h);
  let ropeCount = select(0, 3, ropeFade > 0.0 && axisR < orbitR * 1.2 + ropeW * 5.0);
  for (var k = 0; k < ropeCount; k = k + 1) {
    let sPhi = f32(k) * 2.0943951 + h * 5.0 + spin * 1.15;
    let dx = (p.x - sin(sPhi) * orbitR * (0.85 + 0.15 * f32(k))) / (ropeW * (1.0 + 0.45 * sin(h * 23.0 - spin + f32(k) * 1.7)));
    let front = cos(sPhi) * 0.5 + 0.5;
    suction = suction + exp(-dx * dx) * (0.06 + 0.94 * front * front);   // the far side all but hides
  }
  suction = clamp(suction * ropeFade * intensity * (1.0 + mids * 0.8), 0.0, 1.0);
  color = mix(color, vec3<f32>(0.62, 0.66, 0.72), suction * 0.85);

  // ── Idea 5: wall-cloud base ────────────────────────────────────────
  // The funnel hangs from a lowered, rotating wall cloud. A dark deck closes the top of the frame,
  // sagging round the axis; its scud striations turn with the same spin phase as the funnel wall.
  let deckBase = 0.86 - 0.09 * exp(-axisR * axisR * 9.0) * (0.5 + intensity);
  var deck = 0.0;
  if (h > deckBase - 0.06) {
    let deckPhi = atan(p.x / 0.35) - spin * 0.12;
    let scud = vnoise(vec2<f32>(deckPhi * 4.0, (h - deckBase) * 14.0 - time * 0.05)) * 0.6
             + vnoise(vec2<f32>(deckPhi * 9.0 + 3.0, (h - deckBase) * 31.0)) * 0.4;
    deck = smoothstep(deckBase - 0.05 + scud * 0.04, deckBase + 0.05, h);
    let underside = 1.0 - smoothstep(0.0, 0.12, h - deckBase);   // lit ragged lower edge
    let deckCol = vec3<f32>(0.07, 0.08, 0.10) + vec3<f32>(0.10, 0.11, 0.13) * scud * (0.4 + 0.6 * underside);
    color = mix(color, deckCol, deck * 0.92);
  }

  // HDR bloom on lightning
  color += lightningTemp * lightning * lightning * 0.6;

  // Fog attenuation
  color = mix(color, vec3<f32>(0.04, 0.05, 0.08) * blackbodyRGB(3500.0), fogDensity);

  // Tonemap & Dither Stack
  color = hue_preserve_clamp(max(color, vec3<f32>(0.0)), 8.0);
  color = aces(color * 1.5);
  let dither = (ign(vec2<f32>(global_id.xy)) - 0.5) / 255.0;
  color += vec3<f32>(dither);

  // Depth fade
  let depthFade = 1.0 - depth * 0.2;
  color = max(color * depthFade, vec3<f32>(0.0));

  // ── Idea 6: lofted-debris wake (THE READ, §12.9I per-channel lag) ──
  // Debris and the dust skirt are carried up by the updraft, so each grain leaves a short rising
  // smear: last frame's picture is read one updraft step below (storage row 0 is the ground) and
  // only its warm dust/debris part is held, browns lingering after blue, so plume wisps rise off
  // the skirt (dust and debris animate with time at every slider setting: no static frame).
  // Display space, gain < 1, max() never darkens; cool funnel/sky and foreign colours rejected.
  if (h < 0.62 && abs(p.x) < 0.45) {
    let gx = i32(global_id.x);
    let gy = i32(global_id.y);
    // updraft step ~1.5 storage rows per frame (debris rises faster than the funnel turns); the two
    // rows are averaged so odd and even rows mix (a whole-row step leaves interlace combing)
    // the rising air also swirls with the funnel: a +-1 texel sideways sway per row breaks the plume
    // into wisps instead of a solid column
    let sway = i32(round(sin(f32(gy) * 0.21 + f32(gx) * 0.05) * 1.2));
    let cx = clamp(gx + sway, 0, i32(u.config.z) - 1);
    let below = 0.5 * (textureLoad(dataTextureC, vec2<i32>(cx, max(gy - 1, 0)), 0).rgb
                     + textureLoad(dataTextureC, vec2<i32>(cx, max(gy - 2, 0)), 0).rgb);
    let warm = smoothstep(0.004, 0.03, below.r - below.b) * smoothstep(0.03, 0.10, below.r);
    let held = below * vec3<f32>(0.95, 0.93, 0.88);
    // lead gate: a wisp is a little brighter than the sky it rises into; history far brighter than
    // this frame is not debris (another effect left in C after a slot switch) and is dropped at once
    let lead = dot(held - color, vec3<f32>(0.2126, 0.7152, 0.0722));
    // feathered column around the funnel foot (no hard box edge)
    // thins out with height, so plumes taper into wisps instead of stacking into columns
    let region = (1.0 - smoothstep(0.12, 0.55, h)) * (1.0 - smoothstep(0.30, 0.45, abs(p.x)));
    color = mix(color, max(color, held), 0.75 * warm * region * (1.0 - smoothstep(0.08, 0.16, lead)));
  }

  // Coverage alpha (funnel wall and shell, ropes, debris, dust) plus bloom weight
  let luma = dot(color, vec3<f32>(0.2126, 0.7152, 0.0722));
  let hot = max(0.0, luma - 0.45);
  let bloomWeight = hot * hot * 2.5 + lightning * 0.3 + satBody * 0.45;
  let coverage = condensation * 0.6 + shellCov * 0.85 + suction * 0.7 + debrisDensity * 0.8 + dust + fling + deck * 0.8;
  let a = clamp(bloomWeight + coverage, 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(color, a));
  textureStore(dataTextureA, global_id.xy, vec4<f32>(color, a));
  textureStore(writeDepthTexture, vec2<i32>(global_id.xy), vec4<f32>(clamp(condensation * 0.4 + shellCov * 0.4 + debrisDensity * 0.2 + satBody * 0.1, 0.0, 1.0), 0.0, 0.0, 0.0));
}
