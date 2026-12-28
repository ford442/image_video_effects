// ═══════════════════════════════════════════════════════════════════
//  Stardust Nebula
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-05-30
//  Upgraded: 2026-11-01, 2026-12-07, 2026-12-13, 2026-12-28
//  Ideas: Beer-Lambert pillar (§12.2F); ionization rim; flare stars; recombination afterglow; dust reddening (blue dies first); single-scattering glow inside the cloud
//  Ideas (2026-12-28): dark Bok globule in front of the pillar (mids); flare shock seen only where it meets dust (treble; a click lights its own flare); pillar rim eroded by the held ionization, hard knots left as fingers (bass)
//    All three are zero in silence with no click: there the picture is the one it was.
//  A packing: state — r = held ionization (Hα emission + flare-halo ionization), g = b = 0,
//             a = -191 - 0.99*fract(t/8) (band (-192,-191] tag + frame clock). C (previous A) is read at the same texel.
//             writeTexture = display RGBA (HEAD colour + recombination deficit), alpha = luma coverage.
//  Clouds of stellar nursery gas lit from within: emission nebula
//  colours, dark absorption pillars, and nascent star sparkle.
//  Bass swells the pillars, treble ignites proto-star flares.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Density, y=Emission, z=StarField, w=Drift

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
  let q = vec3<f32>(p.x, p.y, p.x);
  var q2 = fract(q * vec3<f32>(0.1031, 0.1030, 0.0973));
  q2 += dot(q2, q2.yzx + 33.33);
  return fract((q2.xx + q2.yz) * q2.zy);
}

fn noise2(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u2 = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u2.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u2.x),
    u2.y
  );
}

// Curl noise for gas drift
fn curlNoise(p: vec2<f32>, t: f32, speed: f32) -> vec2<f32> {
  let eps = 0.01;
  let n0 = noise2(p + vec2<f32>(t * speed * 0.04, 0.0));
  let nx = noise2(p + vec2<f32>(eps, 0.0) + vec2<f32>(t * speed * 0.04, 0.0));
  let ny = noise2(p + vec2<f32>(0.0, eps) + vec2<f32>(t * speed * 0.04, 0.0));
  return vec2<f32>(ny - n0, n0 - nx) / eps * 0.02;
}

fn fbm5(p: vec2<f32>, t: f32, speed: f32) -> f32 {
  var v = 0.0; var amp = 0.5; var pp = p;
  pp += curlNoise(pp, t, speed) * 5.0;
  for (var i = 0u; i < 6u; i++) {
    v += amp * noise2(pp);
    pp = pp * 2.0 + curlNoise(pp, t + f32(i), speed) * 2.0;
    amp *= 0.48;
  }
  return v;
}

// Proto-star field: discrete bright points
fn starField(uv: vec2<f32>, density: f32, treble: f32) -> f32 {
  let cell = floor(uv * density);
  let local = fract(uv * density);
  let h = hash22(cell);
  let starPos = h * 0.8 + 0.1;
  let d = length(local - starPos);
  let size = 0.04 * (1.0 + treble * 0.6) * (0.5 + h.x * 0.5);
  return exp(-d * d / (size * size)) * (0.4 + h.y * 0.6);
}

// ── Idea 3 helper: flare stars — a quarter of the proto-stars are UV-Ceti-type flare stars: every ~3 s at their own
// phase they brighten with a fast rise and an exponential decay (tau 0.15 s) and briefly ionize a small halo of gas.
// Returns (core flare, halo ionization) for this cell; same cell layout as starField().
fn flareStar(uv: vec2<f32>, density: f32, t: f32) -> vec2<f32> {
  let cell = floor(uv * density);
  let local = fract(uv * density);
  let k = hash21(cell + vec2<f32>(7.3, 1.9));
  if (k > 0.25) { return vec2<f32>(0.0); }
  let h = hash22(cell);
  let starPos = h * 0.8 + 0.1;
  let d = length(local - starPos);
  let phase = fract(t / 3.0 + k * 4.0) * 3.0;
  let curve = smoothstep(0.0, 0.05, phase) * exp(-max(phase - 0.05, 0.0) / 0.15);
  let edgeWin = smoothstep(0.0, 0.2, min(min(local.x, local.y), min(1.0 - local.x, 1.0 - local.y)));
  let core = exp(-d * d / (0.05 * 0.05));
  let halo = exp(-d * d / (0.24 * 0.24)) * edgeWin;
  return vec2<f32>(core, halo) * curve;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// 0 in silence, close to 1 once music plays. It saturates, so an idea stays in instead of flickering with the beat.
fn musicGate(level: f32) -> f32 {
  return 1.0 - exp(-7.0 * max(level, 0.0));
}

// Held ionization stored by the previous frame at a texel (0 when the texel does not carry this file's tag).
fn storedIon(at: vec2<i32>, dims: vec2<u32>) -> f32 {
  let c = textureLoad(dataTextureC, clamp(at, vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1)), 0);
  return select(0.0, clamp(c.r, 0.0, 2.0), c.a <= -191.0 && c.a > -192.0);
}

// ── Idea 5: Bok globule. Optical depth of one small cold cloud and two crumbs in front of the pillar. Its lit side
// is firm; the far side frays into a tail. It drifts at a constant, very slow rate.
fn globuleDepth(p: vec2<f32>, t: f32) -> f32 {
  let c = vec2<f32>(0.17 + 0.05 * sin(t * 0.043), -0.16 + 0.04 * sin(t * 0.031));
  let v = p - c;
  if (dot(v, v) > 0.7) { return 0.0; }
  let billow = (noise2(v * 7.0 + vec2<f32>(3.7, t * 0.02)) - 0.5) * 0.15 + (noise2(v * 19.0 + 8.1) - 0.5) * 0.07;
  let fluff = (noise2(v * 47.0 + 2.3) - 0.5) * 0.03;
  let tilt = vec2<f32>(v.x * 0.87 + v.y * 0.49, v.y * 0.87 - v.x * 0.49);
  let body = length(tilt * vec2<f32>(0.85, 1.3)) - 0.13 + billow + fluff;
  // Tail: down and to the left, widening and thinning, broken into strands along its own length.
  let axis = vec2<f32>(-0.62, -0.785);
  let along = dot(v, axis);
  let across = dot(v, vec2<f32>(-axis.y, axis.x)) + 0.05 * sin(along * 9.0);
  let strands = noise2(vec2<f32>(along * 6.0 - t * 0.03, across * 24.0 + 5.0)) * 0.6 + noise2(vec2<f32>(along * 14.0, across * 40.0)) * 0.4;
  let wide = 0.09 + 0.22 * max(along, 0.0);
  let tail = smoothstep(0.0, 0.14, along) * exp(-(across * across) / (wide * wide)) * exp(-max(along, 0.0) * 4.0)
           * smoothstep(0.30, 0.72, strands);
  let crumbA = length(v - vec2<f32>(0.20, 0.085)) - 0.022 + billow * 0.35 + fluff;
  let crumbB = length(v - vec2<f32>(0.15, 0.17)) - 0.010 + billow * 0.25 + fluff;
  // The edge is wide, so it passes through red and brown before it goes dark.
  let core = 4.6 * smoothstep(0.05, -0.09, body) + 0.7 * smoothstep(0.13, 0.0, body);
  return core + 2.4 * tail + 2.6 * smoothstep(0.022, -0.026, crumbA) + 2.0 * smoothstep(0.018, -0.018, crumbB);
}

// ── Idea 6: one shell. x = bright front, y = dark swept-up line just ahead of it. d, radius and width in one unit.
fn shockShell(d: f32, radius: f32, width: f32) -> vec2<f32> {
  let s = (d - radius) / width;
  let trail = select(1.0, 0.45, s < 0.0);              // sharp ahead, a longer wake behind
  return vec2<f32>(exp(-s * s * trail), exp(-(s - 2.3) * (s - 2.3) * 0.7));
}

// Shells of the flare stars of Idea 3: same cells, same star, same 3 s clock. A shell crosses its cell's edge, so
// the neighbours are read too; it stays shorter than one cell.
fn flareShocks(uv: vec2<f32>, density: f32, t: f32, aspect: f32) -> vec2<f32> {
  let here = floor(uv * density);
  var shells = vec2<f32>(0.0);
  for (var j = -1; j <= 1; j++) {
    for (var i = -1; i <= 1; i++) {
      let cell = here + vec2<f32>(f32(i), f32(j));
      let k = hash21(cell + vec2<f32>(7.3, 1.9));
      if (k > 0.25) { continue; }
      let star = cell + hash22(cell) * 0.8 + 0.1;
      let age = fract(t / 3.0 + k * 4.0) * 3.0;
      let radius = 0.10 + 0.72 * (1.0 - exp(-age * 1.1));
      let life = smoothstep(0.03, 0.2, age) * exp(-age * 0.75) * (1.0 - smoothstep(2.3, 2.9, age));
      shells += shockShell(length((uv * density - star) * vec2<f32>(aspect, 1.0)), radius, 0.035) * life;
    }
  }
  return shells;
}

// ── Idea 7: rim erosion. The ionized gas wears the soft dust off the rim; harder knots shade what is behind them, so
// they are left as ragged fingers leaning outward and up. x = extra optical depth (negative where soft dust is
// gone), y = lit finger tips. `out` is the distance from the axis in pillar widths, `side` is -1 or 1.
fn erodedRim(out: f32, y: f32, side: f32, t: f32) -> vec2<f32> {
  let lean = y - out * 0.10;
  let q = vec2<f32>(out * 0.9 + side * 31.0 + t * 0.011, lean * 6.5);      // t: the wear moves inward, one width in 90 s
  let warp = noise2(vec2<f32>(out * 3.0 + side * 7.0, y * 9.0)) - 0.5;
  let hard = 0.58 * noise2(q + vec2<f32>(0.0, warp * 0.9)) + 0.27 * noise2(vec2<f32>(q.x * 1.7, lean * 17.0 + warp))
           + 0.15 * noise2(vec2<f32>(out * 9.0, lean * 41.0));
  let need = 0.30 + 0.30 * out;                      // the further out, the harder a knot must be to survive
  let knot = smoothstep(need, need + 0.24, hard);
  let zone = smoothstep(0.15, 0.55, out) * (1.0 - smoothstep(1.35, 1.8, out));
  let edge = 4.0 * knot * (1.0 - knot);
  return vec2<f32>(zone * (knot * 1.25 - (1.0 - knot) * 0.9), zone * edge * smoothstep(0.6, 1.1, out));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dims.x || gid.y >= dims.y) { return; }
  let coord = vec2<i32>(gid.xy);
  let uv = vec2<f32>(gid.xy) / vec2<f32>(dims);
  let t = u.config.x;

  let bass   = plasmaBuffer[0].x;
  let mids   = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  let density   = mix(1.0, 5.0, u.zoom_params.x) * (1.0 + bass * 0.3);
  let emission  = mix(0.3, 2.0, u.zoom_params.y);
  let starDens  = mix(4.0, 16.0, u.zoom_params.z);
  let drift     = mix(0.1, 1.0, u.zoom_params.w);

  let mouse = u.zoom_config.yz * 2.0 - 1.0;
  let aspect = u.config.z / max(u.config.w, 1.0);
  var p = (uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
  p -= mouse * 0.3 * u.zoom_config.w;

  // Nebula gas density
  let gas = fbm5(p * density * 0.5, t, drift);

  // Pillar of creation: dense vertical absorption column driven by bass
  let pillarX = 0.15 * (1.0 + bass * 0.5);
  let pillar = smoothstep(pillarX, 0.0, abs(p.x + mids * 0.1)) * fbm5(p * 2.0, t * 0.3, 0.3);

  // Emission nebula colours (HII region palette: magenta H-alpha, cyan OIII, blue SII)
  let halpha = smoothstep(0.3, 0.8, gas) * (1.0 - pillar * 0.7);
  let oiii   = smoothstep(0.2, 0.7, fbm5(p * density * 0.6 + vec2<f32>(3.1, 1.7), t * 0.8, drift));
  let sii    = smoothstep(0.25, 0.75, fbm5(p * density * 0.4 + vec2<f32>(-2.3, 0.8), t * 0.6, drift));

  var col = vec3<f32>(
    halpha * 0.9 + sii * 0.4,     // red-magenta (H-alpha + SII)
    oiii * 0.6 + halpha * 0.1,    // green-cyan (OIII)
    oiii * 0.9 + sii * 0.1        // blue (OIII / SII blend)
  ) * emission * (1.0 + mids * 0.2);

  // ── Idea 1: Beer-Lambert extinction through the pillar (§12.2F)
  let tau = pillar * (1.35 + bass * 0.45);
  col *= exp(-tau);
  // Idea: reddening — the same dust removes blue faster than red, so what
  // gets through the pillar is Hα-heavy. Grey extinction above is unchanged
  // at tau = 0.
  let redden = clamp(tau * 0.5, 0.0, 1.0);
  col *= mix(vec3<f32>(1.0), vec3<f32>(1.22, 0.74, 0.4), redden);
  // Idea: single scattering. tau·e^{-tau} peaks inside the cloud, a pale
  // blue glow of starlight the dust throws aside, wider than the rim.
  let scatter = tau * exp(-tau);
  col += vec3<f32>(0.55, 0.68, 1.0) * scatter * emission * 0.42 * (0.65 + treble * 0.35);
  // ── Idea 2: ionization rim — OIII cyan on the dust boundary
  let rim = clamp(pillar * (1.0 - pillar) * 4.0, 0.0, 1.0);
  col += vec3<f32>(0.25, 0.78, 0.95) * rim * emission * (0.45 + mids * 0.3);

  // Proto-star sparkle on treble
  let stars = starField(uv, starDens, treble);
  col += vec3<f32>(1.0, 0.95, 0.85) * stars * (1.0 + treble * 0.5);

  // ── Idea 3: flare stars — white-hot flare on the star, Hα-pink ionization halo in the surrounding gas
  var flare = flareStar(uv, starDens, t);
  // Idea 6: a click lights a flare star of its own. It goes through the same two channels as the others, so it
  // ionizes the gas and leaves the same afterglow.
  var shells = vec2<f32>(0.0);
  let clicks = min(u32(u.config.y), 50u);
  for (var i = 0u; i < clicks; i++) {
    let age = t - u.ripples[i].z;
    if (age < 0.0 || age > 6.0) { continue; }
    let d = length((uv - genRippleUv(i)) * vec2<f32>(aspect, 1.0));
    let curve = smoothstep(0.0, 0.05, age) * exp(-max(age - 0.05, 0.0) / 0.28);
    flare += vec2<f32>(exp(-d * d / (0.010 * 0.010)), exp(-d * d / (0.055 * 0.055))) * curve;
    let life = smoothstep(0.03, 0.2, age) * exp(-age * 0.45) * (1.0 - smoothstep(4.5, 6.0, age));
    shells += shockShell(d, 0.015 + 0.30 * (1.0 - exp(-age * 0.55)), 0.0075) * life * 1.4;
  }
  flare = min(flare, vec2<f32>(1.5));
  col += vec3<f32>(1.0, 0.92, 0.85) * flare.x * 1.6 + vec3<f32>(0.9, 0.22, 0.35) * flare.y * 0.35 * emission;

  // Deep space background
  let bgStars = starField(uv * 3.7 + vec2<f32>(13.3, 7.1), 20.0, 0.0) * 0.15;
  let spaceCol = vec3<f32>(0.01, 0.01, 0.04);
  col = mix(spaceCol + bgStars, col, smoothstep(0.0, 0.25, gas + oiii * 0.3));

  // ── Ideas 5 to 7 act on the finished light, in front of everything above. ionNow below still uses the pillar's own
  // tau, so the stored ionization follows the law it always had.
  let axisX = p.x + mids * 0.1;
  let side = select(-1.0, 1.0, axisX >= 0.0);
  let outX = abs(axisX) / pillarX;
  let erodeGate = musicGate(bass);
  var tipLight = 0.0;
  if (erodeGate > 0.0 && outX < 1.9) {
    // Idea 7: the gas just outside this point does the eroding, as strong as the ionization stored there.
    let reach = vec2<i32>(i32(side * 0.05 * u.config.w), 0);
    let ion = 0.5 * (storedIon(coord + reach, dims) + storedIon(coord + reach * 2, dims));
    let e = erodeGate * smoothstep(0.12, 0.55, ion);
    let rimWear = erodedRim(outX, p.y, side, t);
    col *= exp(-e * select(rimWear.x * tau, rimWear.x, rimWear.x > 0.0) * vec3<f32>(0.75, 1.0, 1.3));
    tipLight = e * rimWear.y;
  }

  // Idea 6: a shell is invisible in clear gas. It shows in the pillar and in thin sheets of dust seen no other way.
  let globGate = musicGate(mids);
  var globTau = 0.0;
  if (globGate > 0.0) { globTau = globuleDepth(p, t) * globGate; }
  let shockGate = musicGate(treble);
  if (shockGate > 0.0) { shells += flareShocks(uv, starDens, t, aspect) * shockGate; }
  if (shells.x + shells.y > 0.0) {
    let sheet = noise2(p * 3.3 + vec2<f32>(17.0, 4.0)) * 0.65 + noise2(p * 11.0 + vec2<f32>(2.0, 9.0)) * 0.35;
    let torn = 0.55 + 0.45 * smoothstep(0.3, 0.7, noise2(p * 27.0));
    let dust = clamp(tau * 1.3 * smoothstep(1.0, 0.5, outX) + smoothstep(0.50, 0.68, sheet), 0.0, 1.0) * torn;
    let seen = min(shells, vec2<f32>(1.5)) * dust;
    col *= exp(-seen.y * vec3<f32>(1.3, 1.7, 2.1));
    col = mix(col, vec3<f32>(0.75, 1.9, 2.6), clamp(seen.x * 0.7, 0.0, 0.8));
  }

  // Idea 5: the globule hides the pillar, the stars and the shells behind it. Blue goes first, so its edge is red.
  let globThrough = exp(-globTau * vec3<f32>(0.70, 1.0, 1.45));
  if (globTau > 0.0) { col *= globThrough; }
  if (tipLight > 0.0) { col += vec3<f32>(0.35, 0.95, 1.1) * tipLight * emission * 0.35 * globThrough; }

  col = aces(min(col, vec3<f32>(40.0)));
  let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
  // The globule is dark but solid, so it covers what lies under this layer.
  let alpha = max(clamp(luma * 0.85 + stars * 0.1, 0.0, 1.0), 0.9 * (1.0 - globThrough.g));
  let depth = clamp(gas * 0.7 + 0.1, 0.0, 1.0);

  let finalColor = vec4<f32>(acesToneMap(col * 1.1), alpha);

  // ── Idea 4: recombination afterglow — ionized hydrogen keeps glowing in Hα while it recombines, longer than the
  // ionizing flash. Held ionization decays in real time (tau 0.5 s, valid only for this file's tag and dt <= 0.5 s);
  // only the deficit (held - now) is drawn, mixed toward Hα crimson in display space after ACES, on writeTexture only.
  let ionNow = clamp(halpha * exp(-tau) * emission * 0.5 + flare.y * 1.5, 0.0, 2.0);
  let clock = fract(t / 8.0) * 8.0;
  let prevIon = textureLoad(dataTextureC, coord, 0);
  let ionInBand = prevIon.a <= -191.0 && prevIon.a > -192.0;
  let prevClock = clamp(-191.0 - prevIon.a, 0.0, 0.99) / 0.99 * 8.0;
  let ionDt = fract((clock - prevClock) / 8.0) * 8.0;
  let ionPrev = select(0.0, clamp(prevIon.r, 0.0, 2.0) * exp(-ionDt / 0.5), ionInBand && ionDt <= 0.5);
  let heldIon = max(ionNow, ionPrev);
  let recomb = clamp(heldIon - ionNow, 0.0, 1.0) * 0.9 * globThrough.g;
  let glowRGB = mix(finalColor.rgb, vec3<f32>(0.85, 0.12, 0.22), recomb);

  textureStore(writeTexture,      coord, vec4<f32>(glowRGB, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA,      coord, vec4<f32>(heldIon, 0.0, 0.0, -191.0 - 0.99 * (clock / 8.0)));
}
