// ═══════════════════════════════════════════════════════════════════
//  Fractal Image Surf v2
//  Category: distortion
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Chunks From: fractal-image-surf
//  Upgraded: 2026-10-27, 2026-11-29
//  Ideas: Burning Ship surf; escape-lip foam; cardioid walk; orbit-trap veins (§12.2E); calm interior lake; shoreward swell along the escape-time normal; Cauchy spray prism (§12.2F); lake ripples from orbit convergence
//  A packing: ACES display RGBA (nothing reads C; HEAD stored det/warp/spec/alpha)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn hash33(p: vec3<f32>) -> vec3<f32> {
  let q = vec3<f32>(dot(p, vec3<f32>(127.1, 311.7, 74.7)),
                    dot(p, vec3<f32>(269.5, 183.3, 246.1)),
                    dot(p, vec3<f32>(113.5, 271.9, 124.6)));
  return fract(sin(q) * 43758.5453);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

// Floor: interpolated value noise (HEAD's fbm was per-pixel white noise,
// which made dwarp a random jitter instead of a domain warp).
fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), s.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), s.x), s.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var val = 0.0;
  var amp = 0.5;
  var freq = 1.0;
  for (var i: i32 = 0; i < octaves; i = i + 1) {
    let i2 = vec2<f32>(f32(i) * 37.0, f32(i) * 93.0);
    let n = valueNoise(p * freq + i2);
    val = val + n * amp;
    amp = amp * 0.5;
    freq = freq * 2.03;
  }
  return val;
}

fn cmul(a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
  return vec2<f32>(a.x * b.x - a.y * b.y, a.x * b.y + a.y * b.x);
}

// Idea 2: smooth (fractional) escape count; interior stays at maxIter.
fn smoothEscape(p: vec2<f32>, i: u32) -> f32 {
  let log2Mod = max(0.5 * log2(max(dot(p, p), 1.0001)), 1.0001);
  return max(f32(i) + 1.0 - log2(log2Mod), 0.0);
}

// Helpers keep HEAD's iterations. Besides (final z, smooth escape count, orbit
// trap) they carry dz/d(pixel) for the exterior normal, a refined count `nu`
// taken two steps past the bailout (continuous enough to draw wave crests
// with), and the last interior step length.
struct Orbit {
  z: vec2<f32>,
  n: f32,
  trap: f32,
  normal: vec2<f32>,
  nu: f32,
  settle: f32,
}

// Gradient direction of log|z| : Jᵀz, scaled first so large derivatives cannot overflow.
fn escapeNormal(z: vec2<f32>, jx: vec2<f32>, jy: vec2<f32>) -> vec2<f32> {
  let jm = max(max(max(abs(jx.x), abs(jx.y)), max(abs(jy.x), abs(jy.y))), 1e-12);
  let zm = max(max(abs(z.x), abs(z.y)), 1e-12);
  let g = vec2<f32>(dot(jx / jm, z / zm), dot(jy / jm, z / zm));
  return g * inverseSqrt(max(dot(g, g), 1e-12));
}

// z² + k, with k = c (Julia) or the pixel (Mandelbrot, dk = 1). Loop state stays
// in locals (struct members in the loop are slow); the two extra steps for `nu`
// run once, after it.
fn analyticOrbit(z0: vec2<f32>, k: vec2<f32>, d0: vec2<f32>, dk: vec2<f32>, maxIter: u32) -> Orbit {
  var p = z0;
  var last = z0;
  var d = d0;
  var trap = 1e9;
  var at = maxIter;
  for (var i: u32 = 0u; i < maxIter; i = i + 1u) {
    last = p;
    d = 2.0 * cmul(p, d) + dk;
    p = cmul(p, p) + k;
    trap = min(trap, length(p));
    if (dot(p, p) > 16.0) { at = i; break; }
  }
  if (at >= maxIter) {
    return Orbit(p, f32(maxIter), trap, vec2<f32>(0.0), f32(maxIter), length(p - last));
  }
  let d1 = 2.0 * cmul(p, d) + dk;
  let q1 = cmul(p, p) + k;
  let d2 = 2.0 * cmul(q1, d1) + dk;
  let q2 = cmul(q1, q1) + k;
  return Orbit(p, smoothEscape(p, at), trap,
               escapeNormal(q2, d2, vec2<f32>(-d2.y, d2.x)), smoothEscape(q2, at + 2u), 0.0);
}

fn julia_iter(z: vec2<f32>, c: vec2<f32>, maxIter: u32) -> Orbit {
  return analyticOrbit(z, c, vec2<f32>(1.0, 0.0), vec2<f32>(0.0), maxIter);
}

fn mandelbrot_iter(z: vec2<f32>, maxIter: u32) -> Orbit {
  return analyticOrbit(vec2<f32>(0.0), z, vec2<f32>(0.0), vec2<f32>(1.0, 0.0), maxIter);
}

// Jacobian of one Burning Ship step, (x² − y², 2|x||y|).
fn shipJacobian(p: vec2<f32>) -> mat2x2<f32> {
  let a = abs(p);
  let s = select(vec2<f32>(-1.0), vec2<f32>(1.0), p >= vec2<f32>(0.0));
  return mat2x2<f32>(vec2<f32>(2.0 * p.x, 2.0 * s.x * a.y), vec2<f32>(-2.0 * p.y, 2.0 * s.y * a.x));
}

fn burning_ship_iter(z: vec2<f32>, c: vec2<f32>, maxIter: u32) -> Orbit {
  var p = z;
  var J = mat2x2<f32>(vec2<f32>(1.0, 0.0), vec2<f32>(0.0, 1.0));
  var trap = 1e9;
  var at = maxIter;
  for (var i: u32 = 0u; i < maxIter; i = i + 1u) {
    J = shipJacobian(p) * J;
    p = cmul(vec2<f32>(abs(p.x), abs(p.y)), vec2<f32>(abs(p.x), abs(p.y))) + c;
    trap = min(trap, length(p));
    if (dot(p, p) > 16.0) { at = i; break; }
  }
  if (at >= maxIter) {
    return Orbit(p, f32(maxIter), trap, vec2<f32>(0.0), f32(maxIter), 0.0);
  }
  let J1 = shipJacobian(p) * J;
  let q1 = cmul(abs(p), abs(p)) + c;
  let J2 = shipJacobian(q1) * J1;
  let q2 = cmul(abs(q1), abs(q1)) + c;
  return Orbit(p, smoothEscape(p, at), trap,
               escapeNormal(q2, J2[0], J2[1]), smoothEscape(q2, at + 2u), 0.0);
}

// ── Idea 6: shoreward swell ─────────────────────────────────────────────────
// Equipotential crests (phase = the escape count) that march toward the set.
// Returns (height, slope, exterior weight); fades where the crests crowd.
fn swell(o: Orbit, maxIter: u32, time: f32) -> vec3<f32> {
  if (o.n >= f32(maxIter) - 0.001) { return vec3<f32>(0.0); }
  let amp = 1.0 - smoothstep(0.62, 0.95, o.nu / f32(maxIter));
  let phase = 6.28318 * fract(o.nu * 0.7 - time * 0.35);
  return vec3<f32>(sin(phase), cos(phase), 1.0) * amp;
}

// ── Idea 8: lake ripples ────────────────────────────────────────────────────
// Inside the set the orbit settles on an attractor; level sets of how far it
// still moves on the last step are rings around it. Light only: the water
// stays still. Masked where the orbit is still wandering or fully asleep.
// Julia and Mandelbrot only (the Burning Ship interior has no clean attractor,
// which reads as scattered bubbles). Spacing is scaled to a 12-step orbit so
// more iterations do not crowd the rings; the fade-out sits on the raw step, so
// rounding noise in a fully settled orbit never draws.
fn lakeRing(o: Orbit, maxIter: u32, time: f32) -> f32 {
  if (o.n < f32(maxIter) - 0.5) { return 0.0; }
  let raw = log2(max(o.settle, 1e-9));
  let l = raw * 12.0 / f32(maxIter);
  let mask = (1.0 - smoothstep(-4.0, -1.5, l)) * smoothstep(-20.0, -15.0, raw);
  let w = 0.5 + 0.5 * cos(6.28318 * (l * 0.42 + time * 0.22));
  return w * w * w * w * w * w * mask;
}

// Escape-lip: escaped late (near the set boundary) but not interior.
fn escapeLip(n: f32, maxIter: u32) -> f32 {
  let s = clamp(n / f32(maxIter), 0.0, 1.0);
  let inside = select(0.0, 1.0, n >= f32(maxIter) - 0.001);
  return smoothstep(0.3, 0.9, s) * (1.0 - inside);
}

fn aces_tone_map(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  // Pixel centres: HEAD sampled texel corners, so even the still lake was a 2×2 blur.
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let time = u.config.x;
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let depth = clamp(textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r, 0.0, 1.0);

  let iterations = u32(clamp(u.zoom_params.x * 28.0 + 4.0, 4.0, 32.0));
  let zoom = max(u.zoom_params.y * 1.5 + 0.1, 0.1);
  let offset = vec2<f32>(u.zoom_params.z - 0.5, u.zoom_params.w - 0.5) * 0.6;

  let centered = (uv - 0.5) * zoom * (1.0 + bass * 0.3) + offset + (mouse - 0.5) * 0.6;
  let cHead = vec2<f32>((mouse.x - 0.5) * 0.85 + 0.18, (mouse.y - 0.5) * 0.7 - 0.22 + sin(time * 0.9) * 0.07);

  // Idea 3: cardioid walk — mids pull Julia c onto the Mandelbrot main-cardioid
  // boundary c = e^{iθ}/2 − e^{2iθ}/4 (just inside it), so the Julia set stays
  // connected and spiral-rich while mids slide θ along the rim. mids = 0 → HEAD c.
  let theta = -1.25 + (mouse.x - 0.5) * 1.6 + mids * 2.2 + sin(time * 0.13) * 0.5;
  let eiT = vec2<f32>(cos(theta), sin(theta));
  let ei2T = vec2<f32>(cos(2.0 * theta), sin(2.0 * theta));
  let cCard = (eiT * 0.5 - ei2T * 0.25) * 0.985;
  let c = mix(cHead, cCard, smoothstep(0.05, 0.6, mids));

  // Idea 1: slow drift of the morph so Julia → Mandelbrot → Burning Ship shows
  // without audio (0 at t=0, so early frames match HEAD); bass still pushes it.
  let morphDrift = 0.5 - 0.5 * cos(time * 0.045);
  let fractalMorph = clamp(bass + morphDrift, 0.0, 1.0);
  let rJ = julia_iter(centered, c, iterations);
  let rM = mandelbrot_iter(centered, iterations);
  let rB = burning_ship_iter(centered, c, iterations);
  let zJ = rJ.z;
  let zM = rM.z;
  let zB = rB.z;

  let fj = 1.0 / (1.0 + dot(zJ, zJ));
  let fm = 1.0 / (1.0 + dot(zM, zM));
  let fb = 1.0 / (1.0 + dot(zB, zB));
  let w1 = smoothstep(0.0, 0.5, fractalMorph);
  let w2 = smoothstep(0.5, 1.0, fractalMorph);
  let det = fj * (1.0 - w1) + fm * (w1 - w2) + fb * w2;

  // Idea 2: crest height + escape lip, blended with the same morph weights.
  let maxN = f32(iterations);
  let crest = clamp(rJ.n / maxN, 0.0, 1.0) * (1.0 - w1)
            + clamp(rM.n / maxN, 0.0, 1.0) * (w1 - w2)
            + clamp(rB.n / maxN, 0.0, 1.0) * w2;
  let lip = escapeLip(rJ.n, iterations) * (1.0 - w1)
          + escapeLip(rM.n, iterations) * (w1 - w2)
          + escapeLip(rB.n, iterations) * w2;

  let waveJ = swell(rJ, iterations, time) * (1.0 - w1);
  let waveM = swell(rM, iterations, time) * (w1 - w2);
  let waveB = swell(rB, iterations, time) * w2;
  let wave = waveJ + waveM + waveB;
  let nSum = rJ.normal * waveJ.z + rM.normal * waveM.z + rB.normal * waveB.z;
  let normal = nSum * inverseSqrt(max(dot(nSum, nSum), 1e-8));
  let crestPeak = pow(max(wave.x, 0.0), 4.0);

  let warp = fbm(centered * 3.0 + vec2<f32>(time * 0.1), 5);
  let dwarp = vec2<f32>(
    fbm(centered * 3.0 + vec2<f32>(0.01, 0.0) + vec2<f32>(time * 0.1), 5) - warp,
    fbm(centered * 3.0 + vec2<f32>(0.0, 0.01) + vec2<f32>(time * 0.1), 5) - warp
  ) * 50.0;
  let jac = abs(1.0 + dwarp.x * dwarp.y - dot(dwarp, dwarp) * 0.25);
  let safeJac = max(jac, 0.3);

  let parallax = depth * 0.012;
  let layer1 = uv + (vec2<f32>(zJ.x, zJ.y) * 0.008 + dwarp * 0.005) / safeJac;
  let layer2 = uv + (vec2<f32>(zM.x, zM.y) * 0.006 + dwarp * 0.004) / safeJac + parallax;
  // Idea 1: the Burning Ship z now displaces UV too (HEAD computed zB but only
  // used it in det); weighted by w2 so the third surf layer actually moves the image.
  let layer3 = uv + (vec2<f32>(zB.x, zB.y) * 0.007 + dwarp * 0.0045) / safeJac + parallax * 0.5;
  // Idea 2: wave crest lifts the surf slightly (escape-time height field).
  let crestLift = vec2<f32>(0.0, -0.006) * crest * (1.0 - lip * 0.5);
  let surfUV = layer1 * (1.0 - w1) + layer2 * (w1 - w2) + layer3 * w2 + crestLift;
  // ── Idea: calm lake — an orbit that never escaped holds the photo still.
  let lake = select(0.0, 1.0, rJ.n >= maxN - 0.5) * (1.0 - w1)
           + select(0.0, 1.0, rM.n >= maxN - 0.5) * (w1 - w2)
           + select(0.0, 1.0, rB.n >= maxN - 0.5) * w2;
  let calmUV = mix(surfUV, uv, lake * 0.82);

  // ── Idea 7: Cauchy spray prism (§12.2F) ───────────────────────────────
  // The swell face refracts the photo along the escape normal, and each
  // wavelength by its own amount (offset ∝ 1/λ² at 650/550/450 nm, opened up
  // so it reads: 0.62 / 1 / 1.7). The spread opens widest where a crest is
  // breaking on the lip, and the crest's own glint splits the same way: red
  // leads, blue trails (spray bow).
  let spray = crestPeak * lip;
  // sin(phase + δλ) from the blended wave: red δ = −0.6 rad, blue δ = +1.0.
  let crestRGB = pow(max(vec3<f32>(wave.x * 0.825 - wave.y * 0.565, wave.x,
                                   wave.x * 0.540 + wave.y * 0.842), vec3<f32>(0.0)), vec3<f32>(4.0));
  let bend = normal * (wave.y * 0.012 + spray * 0.022);
  let tapR = textureSampleLevel(readTexture, u_sampler, clamp(calmUV + bend * 0.62, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0);
  let tapG = textureSampleLevel(readTexture, u_sampler, clamp(calmUV + bend, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0);
  let tapB = textureSampleLevel(readTexture, u_sampler, clamp(calmUV + bend * 1.7, vec2<f32>(0.001), vec2<f32>(0.999)), 0.0);
  let baseColor = vec4<f32>(tapR.r, tapG.g, tapB.b, tapG.a);
  let spec = pow(max(det - 0.4, 0.0), 3.0) * (0.6 + treble * 0.6);
  // ── Idea: orbit-trap veins from the closest approach inside the existing loops (§12.2E).
  let trap = rJ.trap * (1.0 - w1) + rM.trap * (w1 - w2) + rB.trap * w2;
  let vein = exp(-trap * 7.0);
  let hdrSpec = vec3<f32>(0.75, 0.88, 1.0) * spec + vec3<f32>(0.62, 0.8, 1.0) * vein * 0.42;

  // Idea 2: escape-lip foam — broken up by the (now smooth) FBM so it reads as
  // spray on the fractal's breaking edge, plus a glint along the lip itself.
  // The break surges as each swell crest arrives (idea 6).
  let foam = lip * smoothstep(0.38, 0.62, warp + lip * 0.15) * (0.75 + 0.9 * crestPeak);
  let lipGlint = lip * lip * (0.25 + treble * 0.35);
  let foamRGB = vec3<f32>(0.92, 0.97, 1.0) * (foam * 0.55 + lipGlint);

  let grain = hash33(vec3<f32>(uv * resolution, time * 60.0)).x * 0.04 - 0.02;
  // Idea 6: wave faces lit from the upper left, a pale line along each crest.
  let face = 1.0 + 0.3 * wave.y * dot(normal, vec2<f32>(-0.6, -0.8));
  let crestLine = vec3<f32>(0.62, 0.78, 1.0) * crestPeak * crestPeak * (0.2 + treble * 0.12) * wave.z;
  // Idea 7: red and blue fringes either side of the crest, toward the lip only.
  let sprayBow = max(crestRGB - vec3<f32>(crestPeak), vec3<f32>(0.0))
               * (smoothstep(0.0, 0.45, lip) * (0.34 + treble * 0.12)) * wave.z;
  // Idea 8: still-water rings in the lake.
  let ring = lakeRing(rJ, iterations, time) * (1.0 - w1)
           + lakeRing(rM, iterations, time) * (w1 - w2);
  let ringRGB = vec3<f32>(0.55, 0.82, 1.0) * ring * (0.10 + treble * 0.09);
  let hdr = baseColor.rgb * (0.8 + det * 0.35) * face + hdrSpec + foamRGB + crestLine + sprayBow + ringRGB + grain;
  let finalColor = aces_tone_map(max(hdr, vec3<f32>(0.0)));

  // Semantic alpha: source coverage, thickened by fractal density and foam.
  let alpha = clamp(baseColor.a * (0.82 + det * 0.18) + foam * 0.3 + spec * 0.15, 0.0, 1.0);
  let outDepth = clamp(depth + det * 0.05 + warp * 0.03 + crest * 0.04, 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(finalColor, alpha));
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(finalColor, alpha));
}
