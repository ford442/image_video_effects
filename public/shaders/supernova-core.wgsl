// ═══ Supernova Core — Advanced Alpha Compositor Upgrade ═══
// Category: generative
// Features: generative, audio-reactive, sedov-taylor, rayleigh-taylor,
//   radioactive-decay, chromatic-aberration, upgraded-rgba,
//   blackbody-cooling, volumetric-fog, ign-dither, alpha-layered,
//   physical-transmittance, luminance-key, depth-layered,
//   spectrum-rays, click-sedov-rings, pointer-companion
// Upgraded: 2026-10-19, 2026-11-28, 2026-11-30, 2026-12-06
// Ideas: dust light echoes beyond the shock; companion shadow cone carved in the
//   ejecta; inward reverse shock that ignites the RT fingers it crosses;
//   limb-brightened O III / S II filament shell (front and back faces of the
//   blast sphere, Doppler-split and counter-drifting); pulsar lighthouse whose
//   tilted beams sweep the ejecta; circumstellar string of pearls (a tilted,
//   non-expanding pre-explosion ring whose knots ignite one by one as the forward
//   shock arrives); ejecta bullets outrunning the shock with bow shocks and wakes; shock-heated afterglow (lit gas
//   cools redward over the next frames, read from C); pulsar wind nebula (tilted
//   synchrotron torus with outward wisps and a polar jet)
// A packing: premultiplied ACES display RGBA (C read back as the same display colour)

#include "_prelude.wgsl"

const TAU: f32 = 6.28318530718;

// Idea 7 clump table: flight direction (x, y), reach / shock radius, size.
const BULLETS = array<vec4<f32>, 7>(
  vec4<f32>(0.9781, 0.2079, 1.22, 1.05),
  vec4<f32>(0.4540, 0.8910, 1.14, 0.65),
  vec4<f32>(-0.8572, 0.5150, 1.19, 1.40),
  vec4<f32>(-0.9925, -0.1219, 1.31, 0.70),
  vec4<f32>(-0.7431, -0.6691, 1.13, 1.00),
  vec4<f32>(0.5736, -0.8192, 1.30, 0.85),
  vec4<f32>(0.9613, -0.2756, 1.12, 1.15));

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>, oct: i32) -> f32 {
  var s = 0.0; var a = 0.5; var f = 1.0;
  for (var i = 0; i < oct; i++) { s += a * valueNoise(p * f); f *= 2.0; a *= 0.5; }
  return s;
}

// Angle-periodic twin of fbm for polar coordinates: lattice x wraps at `per`
// (doubling with each octave), so there is no seam at atan2's branch cut.
fn wrapNoise(p: vec2<f32>, per: f32) -> f32 {
  let i = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f);
  let x0 = i.x - per * floor(i.x / per);
  let x1 = (i.x + 1.0) - per * floor((i.x + 1.0) / per);
  return mix(mix(hash21(vec2<f32>(x0, i.y)), hash21(vec2<f32>(x1, i.y)), u.x),
             mix(hash21(vec2<f32>(x0, i.y + 1.0)), hash21(vec2<f32>(x1, i.y + 1.0)), u.x), u.y);
}

fn wrapFbm(p: vec2<f32>, per: f32, oct: i32) -> f32 {
  var s = 0.0; var a = 0.5; var f = 1.0;
  for (var i = 0; i < oct; i++) { s += a * wrapNoise(p * f, per * f); f *= 2.0; a *= 0.5; }
  return s;
}

fn hash31(q: vec3<f32>) -> f32 {
  var h = fract(q * 0.1031);
  h += dot(h, h.zyx + 31.32);
  return fract((h.x + h.y) * h.z);
}

fn valueNoise3(q: vec3<f32>) -> f32 {
  let i = floor(q); let f = fract(q); let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash31(i), hash31(i + vec3<f32>(1.0, 0.0, 0.0)), u.x),
                 mix(hash31(i + vec3<f32>(0.0, 1.0, 0.0)), hash31(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
             mix(mix(hash31(i + vec3<f32>(0.0, 0.0, 1.0)), hash31(i + vec3<f32>(1.0, 0.0, 1.0)), u.x),
                 mix(hash31(i + vec3<f32>(0.0, 1.0, 1.0)), hash31(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}

// Knotty filament web on the unit sphere: ridges of two-octave noise, frozen
// into the gas so homologous expansion carries them outward.
fn filamentWeb(n: vec3<f32>) -> f32 {
  let v = valueNoise3(n * 4.2 + vec3<f32>(11.3)) * 0.67 + valueNoise3(n * 9.1 + vec3<f32>(3.7)) * 0.33;
  let ridge = clamp(1.0 - abs(v - 0.5) * 6.5, 0.0, 1.0);
  return ridge * ridge * ridge;
}

fn linear_srgb_to_oklab(c: vec3<f32>) -> vec3<f32> {
  let l = pow(0.4122214708 * c.r + 0.5363325363 * c.g + 0.0514459929 * c.b, 1.0 / 3.0);
  let m = pow(0.2119034982 * c.r + 0.6806995451 * c.g + 0.1073969566 * c.b, 1.0 / 3.0);
  let s = pow(0.0883024619 * c.r + 0.2817188376 * c.g + 0.6299787005 * c.b, 1.0 / 3.0);
  return vec3<f32>(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                   1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                   0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s);
}

fn oklab_to_linear_srgb(c: vec3<f32>) -> vec3<f32> {
  let l_ = c.x + 0.3963377774 * c.y + 0.2158037573 * c.z;
  let m_ = c.x - 0.1055613458 * c.y - 0.0638541728 * c.z;
  let s_ = c.x - 0.0894841775 * c.y - 1.2914855480 * c.z;
  let l = l_ * l_ * l_; let m = m_ * m_ * m_; let s = s_ * s_ * s_;
  return vec3<f32>(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                  -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                  -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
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
  return c * min(1.0, max_lum / max(dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)), 1e-4));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn ign(p: vec2<f32>) -> f32 {
  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}

// Advanced alpha compositor helpers
fn luminanceKey(color: vec3<f32>, low: f32, high: f32) -> f32 {
  let luma = dot(color, vec3<f32>(0.2126, 0.7152, 0.0722));
  return smoothstep(low, high, luma);
}

fn beerLambertAlpha(density: f32, thickness: f32) -> f32 {
  return 1.0 - exp(-density * thickness);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = u.config.zw;
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
  let uv01 = vec2<f32>(pixel) / res; let time = u.config.x;
  let bass = plasmaBuffer[0].x; let mids = plasmaBuffer[0].y; let treble = plasmaBuffer[0].z;
  let mouse = u.zoom_config.yz;
  let depth = textureLoad(readDepthTexture, pixel, 0).r;

  // ── Slider wiring (saved-preset contract: zoom_params.x/y/z/w) ──
  let expansion = u.zoom_params.x;                    // blast + ray reach scale
  let rayCount = 6 + i32(u.zoom_params.y * 18.0);     // spectrum ray count 6..24
  let shockwaves = u.zoom_params.z;                   // Sedov rate (main + click rings)
  let chromatic = u.zoom_params.w;                    // prism split on rays

  let aspect = res.x / res.y;
  let p = (uv01 - 0.5) * vec2<f32>(aspect, 1.0); let dist = length(p); let angle = atan2(p.y, p.x);

  // ── Companion star at the pointer ───────────────────────────────
  // Rescue (2026-11-28): HEAD eased it through extraBuffer[133..134], which the
  // engine zeroes every frame, so it never reached the cursor. Generative
  // present shows storage row 0 at the screen bottom, so pointer y is flipped.
  let mouseWorld = vec2<f32>((mouse.x - 0.5) * aspect, 0.5 - mouse.y);
  let asymmetry = 1.0 + smoothstep(0.15, 0.0, length(p - mouseWorld)) * 0.6;

  // Sedov-Taylor main blast: r ~ t^0.4, driven by shockwaves + bass.
  // Rescue (2026-11-28): the radius grew with absolute time and the remnant left
  // the frame for good; it now re-detonates every two 56Ni cycles (25 s), the old
  // ejecta fading out over the last 3 s. The first epoch is timed as before.
  let blastAge = time - floor(time / 25.0) * 25.0;
  let epoch = 1.0 - smoothstep(22.0, 25.0, blastAge);
  let blastRadius = pow(blastAge * 0.12 * (1.0 + shockwaves) * (1.0 + bass), 0.4) * 0.5 * (1.0 + expansion);

  // Radioactive decay luminosity: 56Ni -> 56Co -> 56Fe.
  let decayTime = fract(time * 0.08);
  let nickelMass = 1.0 - decayTime * 0.7;
  let cobaltLum = sin(decayTime * TAU) * 0.5 + 0.5;
  let flareTrigger = step(1.0 - treble * 0.15, hash21(vec2<f32>(floor(time * 5.0), 0.0))) * cobaltLum;

  // [idea 2] Companion shadow cone: the companion star blocks ejecta behind it
  // (as seen from the core), carving a widening conical hole downstream.
  let compLen = max(length(mouseWorld), 1e-3);
  let coneAxis = mouseWorld / compLen;
  let alongC = dot(p, coneAxis);
  let perpC = length(p - coneAxis * alongC);
  let coneHalf = 0.012 + max(alongC - compLen, 0.0) * 0.32;
  let shadowCone = smoothstep(coneHalf, coneHalf * 0.4, perpC) * smoothstep(compLen - 0.01, compLen + 0.03, alongC)
                 * smoothstep(0.02, 0.06, compLen);
  let ejectaPass = 1.0 - shadowCone * 0.85;
  let shellPass = ejectaPass * epoch;

  var hdr = vec3<f32>(0.0);
  var ejectaDensity = 0.0;
  var shockTemp = 0.0;

  // ── Nickel core ─────────────────────────────────────────────────
  let coreTemp = 30000.0 * nickelMass * (1.0 + bass * 0.5);
  let core = smoothstep(0.025 * asymmetry, 0.0, dist) * (1.0 + flareTrigger * 2.0);
  hdr += blackbodyRGB(coreTemp) * 2.5 * core;
  shockTemp += core * coreTemp;
  ejectaDensity += core;

  // ── Cooling shock shells ────────────────────────────────────────
  for (var wi = 0; wi < 4; wi++) {
    let wf = f32(wi);
    let waveRadius = blastRadius * (0.25 + wf * 0.25);
    let waveWidth = 0.006 * (1.0 + treble * 0.5) * asymmetry;
    let wave = smoothstep(waveRadius + waveWidth, waveRadius, dist) * smoothstep(waveRadius - waveWidth, waveRadius, dist);
    // Rescue: Chromatic Shift also splits the shock fronts (it moved only the
    // faint rays before, ~0.2 % of pixels across its whole range).
    let split = chromatic * chromatic * 0.045 * waveRadius;
    let waveR = smoothstep(waveRadius + split + waveWidth, waveRadius + split, dist) * smoothstep(waveRadius + split - waveWidth, waveRadius + split, dist);
    let waveB = smoothstep(waveRadius - split + waveWidth, waveRadius - split, dist) * smoothstep(waveRadius - split - waveWidth, waveRadius - split, dist);
    let cooling = 1.0 - wf / 4.0 - dist * 0.8;
    let tempK = mix(15000.0, 2500.0, smoothstep(0.0, 1.0, cooling));
    let shell = mixOkLab(blackbodyRGB(tempK), blackbodyRGB(tempK * 0.6), wf / 4.0) * (1.2 + mids * 0.8);
    hdr += shell * vec3<f32>(waveR, wave, waveB) * shellPass;
    shockTemp += wave * coreTemp * (1.0 - wf * 0.2) * shellPass;
    ejectaDensity += wave * 0.3 * shellPass;
  }

  // ── Rayleigh-Taylor instability fingers (iron emission) ─────────
  // Rescue: 19 whole noise cells round the circle (was angle * 3.0, seam at ±π).
  let rtCoord = vec2<f32>(angle / TAU * 19.0, dist * 8.0 - time * 0.5);
  let rtFingers = smoothstep(0.45, 0.65, wrapFbm(rtCoord * vec2<f32>(1.0, 2.0 + mids * 2.0), 19.0, 3)) * smoothstep(blastRadius + 0.05, blastRadius - 0.05, dist) * epoch;
  let ironColor = mixOkLab(vec3<f32>(0.55, 0.75, 0.85), vec3<f32>(0.25, 0.45, 0.65), mids);
  hdr += ironColor * rtFingers * mids * 1.5 * ejectaPass;
  ejectaDensity += rtFingers * 0.2 * ejectaPass;

  // [idea 3] Reverse shock: a shell that sweeps inward through the ejecta each
  // cycle; where it crosses an RT finger the iron reheats to a hot white-blue.
  let rsPhase = fract(time * 0.07 * (1.0 + shockwaves));
  let rsRadius = blastRadius * mix(0.85, 0.2, rsPhase);
  let rsX = (dist - rsRadius) * 70.0;
  let rsRing = exp(-rsX * rsX) * (1.0 - rsPhase) * shellPass;
  hdr += blackbodyRGB(mix(9000.0, 4000.0, rsPhase)) * rsRing * (0.25 + rtFingers * 2.2) * (1.0 + mids * 0.5);
  shockTemp += rsRing * coreTemp * 0.3;
  ejectaDensity += rsRing * 0.15;

  // [idea 1] Light echoes: flash light scattered by interstellar dust sheets
  // outside the shock, racing ahead of it; dust fbm makes the rings patchy.
  for (var ei = 0; ei < 3; ei++) {
    let ef = f32(ei);
    let echoR = blastRadius * (1.35 + ef * 0.5) + fract(time * 0.03 + ef * 0.33) * 0.06;
    let echoX = (dist - echoR) * 85.0;
    let echoRing = exp(-echoX * echoX) * epoch;
    let dust = smoothstep(0.4, 0.75, fbm(p * 5.5 + vec2<f32>(ef * 3.1, ef * 1.7), 3));
    hdr += blackbodyRGB(mix(9000.0, 5000.0, ef / 2.0)) * echoRing * dust * (0.4 - ef * 0.1) * (1.0 + bass * 0.4);
    ejectaDensity += echoRing * dust * 0.05;
  }

  // ── Neutrino-driven convection cells ────────────────────────────
  let cellMask = smoothstep(0.08, 0.0, abs(dist - blastRadius * 0.6)) * fbm(p * 6.0 + vec2<f32>(cos(time * 0.3), sin(time * 0.25)) * 0.5, 3) * fbm(p * 13.8 + vec2<f32>(10.0, 20.0), 2);
  hdr += vec3<f32>(0.45, 0.25, 0.65) * cellMask * 0.45 * shellPass;

  // ── Idea 4: limb-brightened filament shell ──────────────────────
  // The blast front is a thin sphere (radius R, inner radius 0.86 R). Along each
  // sight line the emitting chord is longest at the limb; the near face
  // approaches (O III, blue-shifted teal) and the far face recedes (S II red).
  // A slow spin about the vertical axis drifts the two faces against each other.
  var shellWeb = 0.0;
  let shellR = max(blastRadius, 1e-3);
  if (dist < shellR) {
    let chord = sqrt(shellR * shellR - dist * dist) - sqrt(max(0.7396 * shellR * shellR - dist * dist, 0.0));
    let limb = clamp(chord / (shellR * 0.51), 0.0, 1.0);
    let sx = p / shellR;
    let sz = sqrt(max(1.0 - dot(sx, sx), 0.0));
    let spin = time * 0.07;
    let cs3 = cos(spin); let sn3 = sin(spin);
    let nNear = vec3<f32>(cs3 * sx.x + sn3 * sz, sx.y, cs3 * sz - sn3 * sx.x);
    let nFar = vec3<f32>(cs3 * sx.x - sn3 * sz, sx.y, -cs3 * sz - sn3 * sx.x);
    let near = filamentWeb(nNear);
    let far = filamentWeb(nFar);
    let oiii = vec3<f32>(0.02, 0.85, 0.62);
    let sii = vec3<f32>(0.95, 0.07, 0.10);
    let shellGain = (0.08 + 0.72 * limb) * (1.0 + mids * 0.6) * shellPass * smoothstep(0.03, 0.2, dist);
    hdr += (oiii * near + sii * far * 0.8) * shellGain;
    shellWeb = max(near, far * 0.8) * limb * shellPass;
    ejectaDensity += (near + far) * limb * 0.16 * shellPass;
  }

  // ── Idea 5: pulsar lighthouse ───────────────────────────────────
  // The remnant neutron star spins about an axis tipped toward the viewer with its
  // magnetic axis tilted off it; two synchrotron cones sweep the ejecta, shorten
  // when they swing along the sight line and flash the core when they point here.
  let psr = time * (1.4 + shockwaves * 2.6);
  let mag = vec3<f32>(0.87 * cos(psr), 0.49 * 0.8 - 0.87 * sin(psr) * 0.6, 0.49 * 0.6 + 0.87 * sin(psr) * 0.8);
  let magLen = length(mag.xy);
  let beamDir = mag.xy / max(magLen, 1e-3);
  let radialDir = p / max(dist, 1e-4);
  let along = abs(dot(radialDir, beamDir));
  let coneW = 0.012 + 0.05 * (1.0 - magLen);
  let cone = exp(-(1.0 - along) / coneW);
  // Soft inverse-square from the star, reach foreshortened with the beam.
  let reach = 0.06 + 0.2 * magLen;
  let beam = cone * (reach * reach / (dist * dist + reach * reach)) * ejectaPass * (1.0 + bass * 0.5);
  let synch = vec3<f32>(0.06, 0.28, 1.0);
  hdr += synch * beam * (0.95 + shellWeb * 2.6 + rtFingers * 1.4);
  let pulse = pow(clamp(abs(mag.z), 0.0, 1.0), 24.0);
  hdr += synch * pulse * exp(-dist * 32.0) * 1.6;
  ejectaDensity += beam * 0.3;

  // ── Idea 9: pulsar wind nebula ──────────────────────────────────
  // The pulsar inflates a Crab-like synchrotron nebula: an equatorial torus seen
  // tilted (perpendicular to the spin axis above), with bright wisps that travel
  // outward across it, and a short polar jet along the spin axis. Bass lights wisps.
  let pwnAxis = vec2<f32>(0.5, 0.866);                     // projected spin axis
  let pa = dot(p, pwnAxis);
  let pe = p.x * pwnAxis.y - p.y * pwnAxis.x;
  let pwnR = 0.06 + 0.03 * expansion;
  let tor = length(vec2<f32>(pe, pa / 0.42)) / pwnR;      // torus ellipse, tilt 0.42
  let torBand = exp(-(tor - 1.0) * (tor - 1.0) * 9.0) + 0.35 * exp(-tor * tor * 1.5);
  let wisp = 0.5 + 0.5 * sin(tor * 18.0 - time * 2.2);
  let wisps = pow(wisp, 6.0) * smoothstep(2.2, 0.6, tor);
  let jetX = pe / (0.004 + abs(pa) * 0.06);
  let jet = exp(-jetX * jetX) * smoothstep(0.11, 0.01, abs(pa)) * (0.6 + 0.4 * sin(abs(pa) * 120.0 - time * 5.0));
  let pwn = (torBand * 0.5 + wisps * (0.6 + bass * 0.9) * smoothstep(2.4, 1.0, tor) + jet * 0.9) * epoch;
  hdr += vec3<f32>(0.42, 0.38, 1.0) * pwn * 1.2;
  ejectaDensity += pwn * 0.25;

  // ── Companion-star rim light ────────────────────────────────────
  let toCompanion = normalize(mouseWorld - p + vec2<f32>(0.001));
  let normal = normalize(p + vec2<f32>(0.001));
  // Rescue: a working pointer exposes HEAD's (1 + dot)³ term as a half-disc
  // white-out; keep it to the outer ejecta facing the star, brightest near it.
  let toStar = length(mouseWorld - p);
  let rim = pow(max(0.0, dot(normal, toCompanion)), 2.0) * smoothstep(blastRadius + 0.04, blastRadius - 0.04, dist)
          * smoothstep(blastRadius * 0.15, blastRadius * 0.8, dist) * (0.35 + 0.65 * 0.09 / (toStar * toStar + 0.09))
          * smoothstep(0.02, 0.1, compLen) * (1.0 + treble);
  hdr += blackbodyRGB(6500.0) * rim * 0.9 * epoch;

  // ── Idea 6: circumstellar string of pearls ─────────────────────
  // An equatorial ring of slow wind shed before the explosion, tilted in space
  // (SN 1987A). It does not expand. It glows faintly until the forward shock
  // reaches it; each inward-pointing knot then ignites on its own delay.
  let ringCs = vec2<f32>(0.9211, -0.3894);                 // position angle -0.4 rad
  let ringTilt = 0.52;                                     // minor / major axis
  let rq = vec2<f32>(p.x * ringCs.x + p.y * ringCs.y, p.y * ringCs.x - p.x * ringCs.y);
  let ringPlane = vec2<f32>(rq.x, rq.y / ringTilt);
  let ringR0 = 0.43;
  let ringRho = length(ringPlane);
  // Screen-space distance to the ellipse (implicit value over its gradient).
  let ringGrad = length(vec2<f32>(ringPlane.x, ringPlane.y / ringTilt)) / max(ringRho, 1e-4);
  let ringDist = (ringRho - ringR0) / max(ringGrad, 1e-3);
  let ringLine = exp(-ringDist * ringDist * 9000.0);
  let ringHit = smoothstep(ringR0 - 0.05, ringR0 + 0.05, blastRadius);
  hdr += mix(vec3<f32>(0.10, 0.22, 0.30), vec3<f32>(0.55, 0.16, 0.22), ringHit) * ringLine * (0.45 + ringHit * 0.4) * shellPass;
  ejectaDensity += ringLine * 0.12 * shellPass;
  let pearlN = 19.0;
  let pearlF = atan2(ringPlane.y, ringPlane.x + 1e-6) / TAU * pearlN;
  let pearlBand = smoothstep(0.12, 0.08, abs(ringDist));
  for (var pk = -1; pk <= 1 && pearlBand > 0.0; pk++) {
    let cell = floor(pearlF) + f32(pk);
    let id = cell - pearlN * floor(cell / pearlN);
    let h1 = hash21(vec2<f32>(id, 41.0));
    let h2 = hash21(vec2<f32>(id, 53.0));
    let a = (cell + 0.25 + 0.5 * h1) / pearlN * TAU;
    let knotQ = vec2<f32>(cos(a), sin(a) * ringTilt) * ringR0 * (0.985 + 0.03 * h2);
    let d = rq - knotQ;
    // The shock meets the deepest protrusions first.
    let lit = smoothstep(0.0, 0.07, blastRadius - ringR0 * (0.86 + 0.55 * h2));
    if (lit > 0.0) {
      let d2 = dot(d, d);
      let size = 0.008 + 0.007 * h1;
      let knot = exp(-d2 / (size * size));
      let halo = exp(-d2 / (size * size * 6.0));
      let flicker = 0.85 + 0.15 * sin(time * (2.0 + 3.0 * h1) + id);
      hdr += (vec3<f32>(3.2, 2.1, 1.5) * knot + vec3<f32>(0.65, 0.09, 0.30) * halo)
           * lit * flicker * (0.65 + 0.6 * h1) * (1.0 + treble * 0.4) * shellPass * pearlBand;
      ejectaDensity += (knot * 0.9 + halo * 0.18) * lit * shellPass * pearlBand;
    }
  }

  // ── Idea 7: ejecta bullets ──────────────────────────────────────
  // Dense clumps are slowed less than the gas around them and run ahead of the
  // forward shock (Vela shrapnel), each pushing a parabolic bow shock that opens
  // backward, with a thin wake down to the shell.
  var bulletLight = vec3<f32>(0.0);                       // outside the ejecta: not fogged
  var bulletCover = 0.0;
  for (var bi = 0; bi < 7; bi++) {
    let bf = f32(bi);
    let clump = BULLETS[bi];
    let dir = clump.xy;
    let reachR = blastRadius * clump.z;
    let sz = clump.w;                                      // clump size
    let rel = p - dir * reachR;
    let back = -dot(rel, dir);                             // positive behind the head
    let side = abs(rel.y * dir.x - rel.x * dir.y);
    let wakeLen = max(reachR - blastRadius, 0.02);
    if (back > -0.045 && back < wakeLen + 0.09 && side < 0.095) {
      // Soft window so the cull box never cuts through a beam or another glow.
      let window = smoothstep(0.095, 0.05, side) * smoothstep(wakeLen + 0.09, wakeLen + 0.04, back)
                 * smoothstep(-0.045, -0.018, back);
      // Clumpy gas: both the bow and the wake break up along the flight path.
      let grain = clamp(0.5 + 0.3 * sin(back * 131.0 - time * 6.0 + side * 60.0 + bf * 5.3)
                      + 0.22 * sin(back * 57.0 - side * 173.0 - time * 2.0 + bf * 2.1), 0.0, 1.0);
      let s = max(back + 0.014 * sz, 0.0);                 // standoff ahead of the head
      let bowHalf = sqrt(s * 0.030 * sz) + s * 0.10;
      let bowW = 0.005 + s * 0.16;
      let bowX = (side - bowHalf) / bowW;
      let bow = exp(-bowX * bowX) * exp(-s * 30.0 / sz) * smoothstep(-0.022, -0.006, back) * (0.45 + 0.9 * grain);
      let headD2 = dot(rel, rel) / (sz * sz);
      let head = exp(-headD2 / (0.0085 * 0.0085)) + 0.22 * exp(-headD2 / (0.022 * 0.022));
      let wakeW = 0.004 + back * 0.11;
      let wake = exp(-side * side / (wakeW * wakeW)) * smoothstep(0.0, 0.025, back)
               * smoothstep(wakeLen + 0.01, wakeLen * 0.25, back) * (0.5 + 0.5 * grain)
               * exp(-back * 9.0);
      // Nothing to see until the clumps have cleared the young, bright core.
      let launched = smoothstep(0.14, 0.34, blastRadius);
      let gain = shellPass * window * launched * (0.33 + 0.6 * sz) * (1.0 + bass * 0.3);
      bulletLight += (vec3<f32>(0.32, 0.58, 1.1) * bow * 1.9 + vec3<f32>(1.6, 1.2, 0.8) * head * 1.6
                    + vec3<f32>(1.0, 0.46, 0.18) * wake * 1.5) * gain;
      bulletCover += (bow * 1.2 + head + wake * 1.0) * shellPass * window * launched;
      shockTemp += head * coreTemp * 0.4 * epoch;
    }
  }

  // ── Spectrum-driven rays ────────────────────────────────────────
  // Ray i reads one of 8 bands of the engine FFT (extraBuffer[5..132], read
  // only) so the light echo decomposes into the audio spectrum; the per-ray hash
  // shimmer stays as the floor. Rescue: plasmaBuffer[1..8] is never uploaded.
  for (var ri = 0; ri < rayCount; ri++) {
    let rf = f32(ri);
    let rayAngle = rf / f32(rayCount) * TAU + hash21(vec2<f32>(rf, 0.0)) * 0.35;
    let angleDiff = abs(fract((angle - rayAngle) / TAU + 0.5) - 0.5) * TAU;
    let rayWidth = 0.015 + hash21(vec2<f32>(rf, 1.0)) * 0.035;
    let binVal = clamp(extraBuffer[u32(ri % 8) * 16u + 6u], 0.0, 1.0);
    // Rescue (2026-12-06): hash21(rf, time) re-rolled every frame (white-noise strobe);
    // the shimmer is now value noise in time, ~3 Hz, still independent per ray.
    let shimmer = 0.3 + valueNoise(vec2<f32>(time * 3.0, rf * 7.3)) * 0.7;
    let spectral = 0.45 + binVal * 1.4;
    let ray = smoothstep(rayWidth, 0.0, angleDiff) * smoothstep(0.35 * (1.0 + expansion) * asymmetry, 0.0, dist) * shimmer * spectral;
    let cs = chromatic * 0.025 * dist * (1.0 + treble);
    let rayR = smoothstep(rayWidth * 1.3, 0.0, angleDiff + cs) * ray;
    let rayB = smoothstep(rayWidth * 1.3, 0.0, angleDiff - cs) * ray;
    let h = abs(fract(vec3<f32>(fract(rf / f32(rayCount) + bass * 0.12 + decayTime * 0.2)) + vec3<f32>(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - vec3<f32>(3.0));
    hdr += clamp(h - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0)) * vec3<f32>(rayR, ray, rayB) * (1.0 + treble * 0.5);
    ejectaDensity += ray * 0.08;
  }

  // ── Click Sedov rings ───────────────────────────────────────────
  // Each click spawns a secondary blast wave whose radius follows the
  // Sedov-Taylor self-similar solution (r ~ t^0.4), cooling and fading
  // with age. Shockwave Speed slider scales their expansion rate.
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ci: u32 = 0u; ci < rippleCount; ci = ci + 1u) {
    let click = u.ripples[ci];
    let clickAge = time - click.z;
    if (clickAge > 0.0 && clickAge < 6.0) {
      let clickWorld = vec2<f32>((click.x - 0.5) * aspect, 0.5 - click.y);
      let clickDist = length(p - clickWorld);
      let ringRadius = pow(clickAge * 0.30 * (1.0 + shockwaves * 0.8), 0.4) * 0.6;
      let ringWidth = 0.008 + clickAge * 0.004;
      let ring = smoothstep(ringRadius + ringWidth, ringRadius, clickDist) * smoothstep(ringRadius - ringWidth, ringRadius, clickDist);
      let ringDecay = exp(-clickAge * 1.1);
      let ringTemp = mix(12000.0, 2800.0, clamp(clickAge / 5.0, 0.0, 1.0));
      hdr += blackbodyRGB(ringTemp) * ring * ringDecay * (1.0 + mids * 0.6);
      shockTemp += ring * ringTemp * ringDecay;
      ejectaDensity += ring * ringDecay * 0.35;
    }
  }

  // ── Cobalt flare + bass shock glint ─────────────────────────────
  hdr += blackbodyRGB(8000.0) * flareTrigger * core * 1.2;
  shockTemp += flareTrigger * coreTemp * 0.5;
  hdr += vec3<f32>(0.5, 0.55, 0.65) * smoothstep(0.02, 0.0, abs(dist - blastRadius)) * bass * 0.8 * epoch;

  // ── Volumetric ejecta fog + depth light-echo tint ───────────────
  let fogDensity = ejectaDensity * 2.5;
  let fogAtten = exp(-fogDensity * dist * (1.0 + depth));
  let fogColor = mixOkLab(blackbodyRGB(4000.0), blackbodyRGB(12000.0), nickelMass);
  hdr = hdr * fogAtten + fogColor * (1.0 - fogAtten) * 0.4;
  hdr += vec3<f32>(0.25, 0.20, 0.35) * smoothstep(0.0, 0.5, depth) * 0.2 * (1.0 + bass * 0.2);

  hdr += bulletLight;                                      // idea 7, in clear space
  hdr = hue_preserve_clamp(hdr, 8.0);
  let mapped = acesToneMap(hdr * 1.5); let dither = (ign(vec2<f32>(global_id.xy)) - 0.5) / 255.0;
  let color = pow(mapped, vec3<f32>(1.0 / 2.2)) + vec3<f32>(dither);
  let tempNorm = clamp(shockTemp / 30000.0, 0.0, 1.0);

  // ── Advanced Alpha Composition ─────────────────────────────────
  // 1. Luminance key: dark outer ejecta becomes transparent.
  let lumaAlpha = luminanceKey(color, 0.04, 0.32);
  // 2. Depth-layered: far depth planes reduce opacity for parallax light echoes.
  let depthAlpha = mix(0.22, 1.0, depth);
  // 3. Physical transmittance: denser ejecta blocks more background light.
  let physicalAlpha = beerLambertAlpha(ejectaDensity * (1.0 + tempNorm * 0.5), 1.6 * dist);
  // 4. Edge preserve: retain opacity at sharp shock fronts and ray boundaries.
  let edgeAlpha = smoothstep(0.0, 0.06, ejectaDensity + tempNorm * 0.25);
  // Blend modes: luma key + depth layered, then reinforced by physical density.
  var alpha = mix(lumaAlpha, depthAlpha, 0.3);
  alpha = mix(alpha, physicalAlpha, 0.45);
  alpha = alpha * edgeAlpha;
  alpha = clamp(max(alpha, min(bulletCover, 1.0) * 0.9), 0.0, 1.0);
  // Pre-multiplied RGB for correct compositing in the 3-slot chain.
  var finalColor = color * alpha;

  // ── Idea 8: shock-heated afterglow (reads C) ──────────────────
  // Gas a shock, beam or flare has just lit keeps radiating and cools: last
  // frame's display colour (premultiplied, same space as A) decays with blue
  // fastest, and a texel keeps whichever is brighter. Static light: C = now,
  // no change. Empty C (first frame / slot switch): max(now, 0) = now.
  let prev = textureLoad(dataTextureC, pixel, 0);
  // Only hot light (bright last frame) lingers; dim filaments do not fill holes.
  let hot = smoothstep(0.18, 0.45, dot(prev.rgb, vec3<f32>(0.2126, 0.7152, 0.0722)));
  let cool = vec4<f32>(0.86, 0.74, 0.58, 0.80) * epoch * hot;
  let held = clamp(prev * cool, vec4<f32>(0.0), vec4<f32>(1.0));
  finalColor = max(finalColor, held.rgb);
  alpha = max(alpha, held.a);

  textureStore(writeTexture, pixel, vec4<f32>(finalColor, alpha));
  textureStore(dataTextureA, pixel, vec4<f32>(finalColor, alpha));
  textureStore(writeDepthTexture, pixel, vec4<f32>((ejectaDensity + min(bulletCover, 1.0) * 0.4) * 0.5 + tempNorm * 0.3, 0.0, 0.0, 0.0));
}
