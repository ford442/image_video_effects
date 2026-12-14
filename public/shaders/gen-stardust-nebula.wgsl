// ═══════════════════════════════════════════════════════════════════
//  Stardust Nebula
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium-High
//  Created: 2026-05-30
//  Upgraded: 2026-11-01, 2026-12-07, 2026-12-13
//  Ideas: Beer-Lambert pillar (§12.2F); ionization rim; flare stars; recombination afterglow; dust reddening (blue dies first); single-scattering glow inside the cloud
//  A packing: state — r = held ionization (Hα emission + flare-halo ionization), g = b = 0,
//             a = -191 - 0.99*fract(t/8) (band (-192,-191] tag + frame clock). C (previous A) is read at the same texel.
//             writeTexture = display RGBA (HEAD colour + recombination deficit), alpha = luma coverage.
//  Clouds of stellar nursery gas lit from within: emission nebula
//  colours, dark absorption pillars, and nascent star sparkle.
//  Bass swells the pillars, treble ignites proto-star flares.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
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
  let flare = flareStar(uv, starDens, t);
  col += vec3<f32>(1.0, 0.92, 0.85) * flare.x * 1.6 + vec3<f32>(0.9, 0.22, 0.35) * flare.y * 0.35 * emission;

  // Deep space background
  let bgStars = starField(uv * 3.7 + vec2<f32>(13.3, 7.1), 20.0, 0.0) * 0.15;
  let spaceCol = vec3<f32>(0.01, 0.01, 0.04);
  col = mix(spaceCol + bgStars, col, smoothstep(0.0, 0.25, gas + oiii * 0.3));

  col = aces(col);
  let luma = dot(col, vec3<f32>(0.299, 0.587, 0.114));
  let alpha = clamp(luma * 0.85 + stars * 0.1, 0.0, 1.0);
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
  let recomb = clamp(heldIon - ionNow, 0.0, 1.0) * 0.9;
  let glowRGB = mix(finalColor.rgb, vec3<f32>(0.85, 0.12, 0.22), recomb);

  textureStore(writeTexture,      coord, vec4<f32>(glowRGB, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA,      coord, vec4<f32>(heldIon, 0.0, 0.0, -191.0 - 0.99 * (clock / 8.0)));
}
