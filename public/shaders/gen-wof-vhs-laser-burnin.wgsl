// ═══════════════════════════════════════════════════════════════════
//  WoF VHS Laser Burn-In
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md): FaceGuard, faceGuardAmount, dropFromClicks,
//           segmentPhase, segmentDrop.
//  Ideas: phosphor scorch (cyan/magenta stage-laser sweeps and porchlight-bright
//         highlights burn persistent afterimages into the CRT phosphor kept in A,
//         which cool slowly from white-hot through amber to a dim green ghost);
//         analog chroma bleed (luma stays sharp, chroma smears horizontally and
//         lags, harder on snare/treble peaks); tracking-head flutter (a noise band
//         rolls through the frame on transients, tearing rows sideways but never far
//         enough to lose the subject); overload burn sweep (the drop sends a
//         full-screen scorch bar down the tube); horizontal sync snap (a click jerks
//         the raster sideways and rolls it); laser wand (holding the pointer burns
//         a live trace into the phosphor); face guard (default off).
//  A packing: raw state. rgb = phosphor burn energy per gun (not tone-mapped),
//             a = burn age heat (1 = white hot, decays toward 0).
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Burn Persistence  how long scorched afterimages linger
//    p2 Laser Power       laser sweep count and brightness
//    p3 Tape Wear         chroma bleed, flutter and noise
//    p4 Face Radius       face guard, default 0 = off
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const VHS_CYAN = vec3<f32>(0.1, 0.95, 1.0);
const VHS_MAGENTA = vec3<f32>(1.0, 0.12, 0.8);
const VHS_PORCH = vec3<f32>(1.0, 0.7, 0.35);

fn vhsLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.299, 0.587, 0.114));
}

fn vhsAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn vhsHash(p: vec2<f32>) -> f32 {
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x85ebca6bu;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 13u);
  return f32(x >> 8u) / 16777216.0;
}

fn vhsNoise1(x: f32) -> f32 {
  let i = floor(x);
  let f = fract(x);
  return mix(vhsHash(vec2<f32>(i, 3.0)), vhsHash(vec2<f32>(i + 1.0, 3.0)), f * f * (3.0 - 2.0 * f));
}

fn vhsRgbToYiq(c: vec3<f32>) -> vec3<f32> {
  return vec3<f32>(dot(c, vec3<f32>(0.299, 0.587, 0.114)),
                   dot(c, vec3<f32>(0.596, -0.274, -0.322)),
                   dot(c, vec3<f32>(0.211, -0.523, 0.312)));
}

fn vhsYiqToRgb(y: vec3<f32>) -> vec3<f32> {
  return vec3<f32>(y.x + 0.956 * y.y + 0.621 * y.z,
                   y.x - 0.272 * y.y - 0.647 * y.z,
                   y.x - 1.106 * y.y + 1.703 * y.z);
}

// Procedural musical cutaway: a singer silhouette on a dim stage, a porch-light
// bulb, two laser emitters. scr y = 0 at the top.
fn vhsStage(scr: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.06, 0.03, 0.08), vec3<f32>(0.02, 0.02, 0.03), scr.y);
  let back = (scr - vec2<f32>(0.5, 0.45)) * vec2<f32>(aspect, 1.0);
  col += vec3<f32>(0.25, 0.12, 0.2) * exp(-dot(back, back) * 4.0);
  let bulb = exp(-length((scr - vec2<f32>(0.85, 0.2)) * vec2<f32>(aspect, 1.0)) * 60.0);
  col += VHS_PORCH * bulb * 4.0;
  let p = vec2<f32>((scr.x - 0.45) * aspect, scr.y - 0.55 - 0.01 * sin(t * 1.7));
  let head = length(p - vec2<f32>(0.0, -0.22)) - 0.06;
  let body = length(max(abs(p - vec2<f32>(0.0, 0.15)) - vec2<f32>(0.08, 0.28), vec2<f32>(0.0))) - 0.03;
  let mic = length(max(abs(p - vec2<f32>(0.07, -0.13)) - vec2<f32>(0.006, 0.05), vec2<f32>(0.0)));
  let fig = min(min(head, body), mic - 0.004);
  col = mix(col, vec3<f32>(0.6, 0.45, 0.4) * (0.4 + 0.6 * smoothstep(0.1, -0.3, p.x)), 1.0 - smoothstep(0.0, 0.004, fig));
  return col;
}

fn vhsSource(scr: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> vec3<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
  }
  return vhsStage(scr, aspect, t);
}

// A laser sweep line from an emitter, as thin bright ribbon.
fn vhsLaser(scr: vec2<f32>, emit: vec2<f32>, ang: f32, aspect: f32) -> f32 {
  let a = vec2<f32>(aspect, 1.0);
  let d = (scr - emit) * a;
  let dir = vec2<f32>(cos(ang), sin(ang));
  let along = dot(d, dir);
  if (along < 0.0) {
    return 0.0;
  }
  let perp = abs(d.x * dir.y - d.y * dir.x);
  return exp(-perp * perp / (0.000012 + 0.00002 * along)) * exp(-along * 0.6);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;

  let persistence = clamp(u.zoom_params.x, 0.0, 1.0);
  let power = clamp(u.zoom_params.y, 0.0, 1.0);
  let wear = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 2.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 2.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 2.0);
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let scr0 = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  // ── Sync snap: clicks jerk the raster sideways and roll it.
  let snap = dropFromClicks(t, 0.0, 0.5);
  let roll = snap * 0.12 * sin(t * 30.0);
  // ── Tracking flutter: a noise band triggered by snare/treble transients.
  let transient = smoothstep(0.7, 1.5, treble + 0.3 * mids);
  let bandY = fract(t * 0.23);
  let band = exp(-pow((scr0.y - bandY) * 14.0, 2.0)) * (0.3 + 1.2 * transient) * wear;
  let rowJitter = (vhsNoise1(scr0.y * 120.0 + t * 40.0) - 0.5) * (0.004 * wear + 0.02 * band) + roll * (1.0 - scr0.y);
  let scr = vec2<f32>(fract(scr0.x + rowJitter), fract(scr0.y + snap * 0.08));

  let guard = faceGuardAmount(scr, FaceGuard(vec2<f32>(0.5, 0.34), vec2<f32>(0.18 * faceRadius / aspect, 0.22 * faceRadius), 0.04), select(0.0, 1.0, faceRadius > 0.004));

  // ── Chroma bleed: luma sharp, chroma averaged over a lagging horizontal smear.
  let src = vhsSource(scr, hasSource, aspect, t);
  let yiq = vhsRgbToYiq(src);
  var chroma = vec2<f32>(0.0);
  let smear = (0.002 + 0.01 * wear) * (1.0 + 1.5 * transient);
  for (var k = 1; k <= 5; k++) {
    let c = vhsRgbToYiq(vhsSource(scr - vec2<f32>(smear * f32(k), 0.0), hasSource, aspect, t));
    chroma += c.yz;
  }
  chroma = mix(yiq.yz, chroma / 5.0, 0.8) * (1.0 + 0.4 * mids);
  let tape = clamp(vhsYiqToRgb(vec3<f32>(yiq.x, chroma)), vec3<f32>(0.0), vec3<f32>(1.0));

  // ── Lasers: two emitters sweeping, count and spread scale with power.
  var laserC = 0.0;
  var laserM = 0.0;
  let lines = 2 + i32(power * 4.0);
  for (var k = 0; k < 6; k++) {
    if (k >= lines) {
      break;
    }
    let fk = f32(k);
    let spread = (fk - f32(lines - 1) * 0.5) * 0.18;
    laserC += vhsLaser(scr, vec2<f32>(0.08, 0.05), 0.75 + spread + 0.5 * sin(t * 0.7 + bass), aspect);
    laserM += vhsLaser(scr, vec2<f32>(0.92, 0.05), 2.39 + spread + 0.5 * sin(t * 0.83 + 1.7 + bass), aspect);
  }
  // Laser wand under the pointer (held) — a hot spot that scorches.
  let md = length((scr - mouse) * vec2<f32>(aspect, 1.0));
  let wand = select(0.0, exp(-md * md * 3000.0) * 3.0, down);

  // ── Overload burn sweep: the drop sends a scorch bar down the tube.
  let seg = segmentPhase(t, SEGMENT_15S, 0.0);
  let drop = max(segmentDrop(seg, 0.8, SEGMENT_15S, 0.02, 1.6), smoothstep(1.3, 1.9, bass));
  let sweepY = fract(t * 0.9);
  let overload = drop * exp(-pow((scr.y - sweepY) * 20.0, 2.0)) * 2.0;

  // ── Phosphor burn in A. Highlights burn too (porchlight, bright skin).
  let prev = textureLoad(dataTextureC, coord, 0);
  let decay = mix(0.9, 0.995, persistence);
  let hi = smoothstep(0.75, 1.0, vhsLuma(src));
  let hit = VHS_CYAN * laserC * (1.0 + bass) * mix(0.6, 2.0, power)
          + VHS_MAGENTA * laserM * (1.0 + bass) * mix(0.6, 2.0, power)
          + VHS_PORCH * hi * 0.15
          + vec3<f32>(1.0, 0.95, 0.9) * (wand + overload);
  let burn = clamp(max(prev.rgb * decay, hit * 0.6) + hit * 0.04, vec3<f32>(0.0), vec3<f32>(6.0));
  let heat = clamp(max(prev.a * mix(0.9, 0.985, persistence), min(dot(hit, vec3<f32>(0.33)), 1.0)), 0.0, 1.0);

  // Burn colour cools: white-hot → its gun colour → dim green ghost.
  let ghost = vec3<f32>(0.25, 0.9, 0.35) * dot(burn, vec3<f32>(0.33));
  let scorch = mix(ghost * 0.5, mix(burn, vec3<f32>(dot(burn, vec3<f32>(0.33))) * 1.4, heat * 0.5), 0.3 + 0.7 * heat);
  var emissive = scorch * 0.9 + hit * 0.8;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = vhsAces(emissive);

  // CRT: scanlines + noise, then screen the burn over the tape.
  let scan = 0.85 + 0.15 * sin(suv.y * dimsF.y * 3.14159);
  let snow = (vhsHash(vec2<f32>(vec2<f32>(coord)) + vec2<f32>(fract(t) * 91.0, 0.0)) - 0.5) * (0.04 + 0.2 * band) * wear;
  let crt = clamp(tape * scan + snow, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = crt + light * (vec3<f32>(1.0) - crt);
  let outRgb = mix(src, lit, guard);
  let alpha = clamp(select(0.4 + 0.6 * vhsLuma(light), 1.0, hasSource), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(outRgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.4 + 0.4 * vhsLuma(light) + 0.2 * vhsLuma(src), 0.0, 1.0), 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(burn, heat));
}
