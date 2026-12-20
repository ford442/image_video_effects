// ═══════════════════════════════════════════════════════════════════
//  Tinsel Caustics
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//  Ideas: scalloped foil garland of twisting strips; icicle tinsel that
//         swings from the swags; foil caustics thrown on the picture;
//         drifting reflection flecks; a held pointer is a draft, a click
//         is a tug; prismatic grating fringe on the foil edges (§12.9M
//         grating equation); breeze front that flutters the strands, with
//         pointer turbulence; audio caustic focus sweep (§12.9K); sparkle
//         afterglow in A -> C (§12.9K envelope in history)
//  A packing: A.rgb = display RGB (not read back); A.a = 2 + sparkle memory
//         (0..1), read back from C.a. Values of C.a below 1.99 are not
//         trusted as memory. writeTexture alpha stays semantic coverage.
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid. Swags of foil tinsel garland hang across the picture in
//  scallops, with icicle tinsel dangling under them. Every strip twists
//  on its own, so it flashes when it faces the light, and the light it
//  bounces lands on the picture as a dancing caustic net and a scatter
//  of bright flecks, strongest just under the garland.
//
//  Sliders:
//    p1 Tinsel     how much tinsel: one swag at 0, three rows near 1,
//                  with denser strips and more icicles
//    p2 Caustics   strength of the reflected light on the picture
//    p3 Sway       how much the garland and the icicles swing
//    p4 Foil       silver at 0, gold at 0.5, mixed party colours at 1
//
//  Pointer: hovering stirs the strips near it, holding blows them aside
//  like a draft. A click tugs the garland there and sends a wobble along
//  it. Audio: bass swings the swags, mids brighten the caustics, treble
//  sparkles the foil. Every audio term is a bounded offset.
//
//  Second pass (2026-12-20). Prismatic tinsel is embossed with a diffraction
//  grating, so the strip edges and the icicle strands split the light into a
//  rainbow that sweeps blue -> green -> red as the strip twists through its
//  flash. A breeze front (9 s period) runs along the garland: icicle tips
//  flutter inside it, the strips' twist races as it passes, and it scales with
//  Sway; where the pointer blows, short-wavelength turbulence joins in. On
//  music a focal band sweeps across the wall and swells the caustic net and
//  the flecks inside it. Every flash leaves a short afterglow: a decaying
//  memory in A (read back as C) re-emits the spark in its own colour.
//
//  Screen space below is `scr` (y = 0 at the top). With a picture bound
//  this is the storage uv; with no picture (generator stage, row 0 shown
//  at the bottom) it is flipped, and a papered living-room wall with a
//  fireplace stands in for the picture. The picture is only relit, never
//  tone-mapped; the added light and the foil glints go through ACES.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.2831853;
const ROWS: i32 = 3;

fn tnHash(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn tnLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn tnAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Silver at 0, gold at 0.5, party colours (picked by h) at 1.
fn foilColor(mode: f32, h: f32) -> vec3<f32> {
  let silver = vec3<f32>(0.86, 0.9, 0.97);
  let gold = vec3<f32>(1.0, 0.74, 0.28);
  let warm = mix(silver, gold, smoothstep(0.0, 0.5, mode));
  let party = 0.55 + 0.45 * cos(TAU * (h + vec3<f32>(0.0, 0.33, 0.67)));
  return mix(warm, party, smoothstep(0.5, 1.0, mode));
}

// A garland / icicle hit: v = (glint, strip hash, coverage, 0), prism = grating
// fringe colour already weighted by how square the strip is to the light.
struct TinHit {
  v: vec4<f32>,
  prism: vec3<f32>,
};

// Idea 1: the grating equation, first order, sin(theta_m) = lambda/d - sin(theta_i),
// lambda = 0.65 / 0.55 / 0.45 um, d = 1 um. `sinView` is the sine of the viewing
// angle; each channel lights up in a narrow lobe around its own diffraction angle,
// so sweeping sinView runs the rainbow blue -> green -> red.
fn foilGrating(sinView: f32, sinIn: f32) -> vec3<f32> {
  let lam = vec3<f32>(0.65, 0.55, 0.45);
  let d = sinView + sinIn - lam;
  return exp(-d * d / 0.012);
}

// Idea 2: a breeze front, a closed form of t. It enters on the left, crosses the
// frame in 9 s and leaves on the right; sin(pi * phase) fades it in and out so
// nothing pops at the wrap.
fn breeze(x: f32, aspect: f32, t: f32) -> f32 {
  let ph = fract(t / 9.0);
  let xf = ph * (aspect + 0.8) - 0.4;
  let d = (x - xf) / 0.28;
  return exp(-d * d) * sin(3.14159265 * ph);
}

// Bright caustic net (the classic iterated water caustic), 0..~1.
// `body` (0 = as it was) swells the net: Idea 3, the focus band lowers the final
// exponent so the filaments fatten and brighten.
fn causticNet(p: vec2<f32>, t: f32, body: f32) -> f32 {
  let pp = p * TAU - vec2<f32>(250.0);
  var i = pp;
  var c = 1.0;
  let inten = 0.005;
  for (var n = 0; n < 4; n++) {
    let tt = t * (1.0 - 3.5 / f32(n + 1));
    i = pp + vec2<f32>(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
    let sx = max(abs(sin(i.x + tt)), 1e-3);
    let sy = max(abs(cos(i.y + tt)), 1e-3);
    c += 1.0 / max(length(vec2<f32>(pp.x * inten / sx, pp.y * inten / sy)), 1e-4);
  }
  c = c / 4.0;
  c = 1.17 - pow(c, 1.4);
  return pow(abs(c), mix(8.0, 4.0, clamp(body, 0.0, 1.0)));
}

// Scalloped swag for one row: (y of the rope centre, dy/dx, place in scallop -1..1).
fn swagCurve(x: f32, row: f32, aspect: f32, t: f32, swing: f32, tug: f32) -> vec3<f32> {
  let k = 2.0 + row;
  let u = x / aspect * k;
  let w = 2.0 * fract(u) - 1.0;
  let sag = 0.065 + 0.02 * row;
  let y0 = 0.05 + row * 0.27;
  let bob = swing * 0.014 * sin(t * 0.9 + row * 1.7 + floor(u) * 2.3) + tug * 0.03;
  let hang = sag + bob;
  let y = y0 + hang * (1.0 - w * w);
  let slope = hang * (-2.0 * w) * 2.0 * k / aspect;
  return vec3<f32>(y, slope, w);
}

// The fluffy garland rope: three layers of thin foil strips around the rope.
// s = distance along the rope, n = signed distance across it.
// Returns (glint 0..1, strip hash, coverage, 0).
fn garland(s: f32, n: f32, radius: f32, dens: f32, t: f32, row: f32, stir: f32, px: f32) -> TinHit {
  var cov = 0.0;
  var glint = 0.0;
  var hid = 0.0;
  var prism = vec3<f32>(0.0);
  for (var l = 0; l < 3; l++) {
    let lf = f32(l);
    let tilt = (lf - 1.0) * 0.85 + stir;
    let q = (s + n * tilt) * dens + lf * 0.37;
    let id = floor(q);
    let h = tnHash(vec2<f32>(id, row * 7.0 + lf * 3.0));
    let f = fract(q) - 0.5;
    let wq = px * dens;
    let halfW = 0.16;
    let across = smoothstep(halfW + wq, max(halfW - wq, 0.0), abs(f));
    let len = radius * (0.55 + 0.45 * h);
    let along = smoothstep(len + px, len - px, abs(n));
    let c = across * along;
    if (c <= 0.001) {
      continue;
    }
    // Twist: the strip flashes when its face turns to the light; the
    // phase also runs along the strip, so crinkles flash in bands.
    let phase = h * TAU + t * (0.8 + 1.6 * h) + stir * 3.0 + n * 60.0 * (h - 0.5);
    let face = 0.5 + 0.5 * cos(phase);
    let crinkle = tnHash(vec2<f32>(id + 13.0 * lf, floor(abs(n) * 140.0)));
    let g = max(pow(face, 12.0), step(0.9, crinkle) * face * 0.7);
    // ── Idea 1: the grating fringe sits on the outer half of the strip (its edge)
    // and sweeps through the spectrum as the strip twists through its flash.
    let edge = smoothstep(halfW * 0.5, halfW, abs(f));
    let pr = foilGrating(0.55 + 0.22 * sin(phase), 0.0) * edge * pow(face, 2.5);
    if (c >= cov) {
      hid = h;
    }
    glint = mix(glint, g, c);
    prism = mix(prism, pr, c);
    cov = max(cov, c);
  }
  return TinHit(vec4<f32>(glint, hid, cov, 0.0), prism);
}

// Icicle tinsel hanging from one row's swag.
// Returns (glint 0..1, strand hash, coverage, 0).
fn icicles(p: vec2<f32>, row: f32, aspect: f32, t: f32, swing: f32, dens: f32,
           stir: f32, tug: f32, px: f32) -> TinHit {
  var cov = 0.0;
  var glint = 0.0;
  var hid = 0.0;
  var prism = vec3<f32>(0.0);
  let base = floor(p.x * dens);
  for (var j = -4; j <= 4; j++) {
    let id = base + f32(j);
    let h = tnHash(vec2<f32>(id, row * 11.0 + 5.0));
    let h2 = tnHash(vec2<f32>(id * 1.7, row * 3.0 + 1.0));
    let x0 = (id + 0.2 + 0.6 * h) / dens;
    let top = swagCurve(x0, row, aspect, t, swing, tug).x;
    let len = 0.05 + 0.17 * h2;
    let below = p.y - top;
    if (below < 0.0 || below > len) {
      continue;
    }
    // A strand swings from where it hangs; the tip moves the most.
    // ── Idea 2: inside the breeze front the strand flutters, with a wobble that
    // runs down it; the held pointer adds short-wavelength turbulence.
    let gust = breeze(x0, aspect, t);
    let flutter = gust * (0.35 + swing) * 0.01 * sin(t * (7.0 + 3.0 * h) + h * TAU + below * 18.0)
                + abs(stir) * 0.01 * sin(t * 11.0 + h2 * TAU + below * 40.0);
    let sw = swing * 0.008 * sin(t * (1.1 + 0.6 * h) + h * TAU) + stir * 0.015 + flutter;
    let reachT = below / max(len, 1e-3);
    let xs = x0 + sw * reachT * sqrt(reachT) * (len / 0.15);
    let d = abs(p.x - xs);
    let taper = 1.0 - smoothstep(len * 0.7, len, below);
    let w = (0.0011 + 0.0006 * h) * (0.4 + 0.6 * taper);
    let c = smoothstep(w + px, max(w - px, 0.0), d) * smoothstep(0.0, 0.004, below);
    if (c <= 0.001) {
      continue;
    }
    let phase = h * TAU + below * (70.0 + 60.0 * h) - t * (1.4 + h) + stir * 4.0;
    let g = pow(0.5 + 0.5 * cos(phase), 10.0);
    // ── Idea 1: a strand is all edge; its fringe sweeps along its length.
    let pr = foilGrating(0.55 + 0.22 * sin(phase), 0.0) * pow(0.5 + 0.5 * cos(phase), 3.0);
    if (c >= cov) {
      hid = h2;
    }
    glint = mix(glint, g, c);
    prism = mix(prism, pr, c);
    cov = max(cov, c);
  }
  return TinHit(vec4<f32>(glint, hid, cov, 0.0), prism);
}

// Reflection flecks: one moving spot per cell, flashing like the strips.
fn flecks(p: vec2<f32>, t: f32, mode: f32) -> vec3<f32> {
  let scale = 14.0;
  let g = p * scale;
  let cell = floor(g);
  var col = vec3<f32>(0.0);
  for (var dy = -1; dy <= 1; dy++) {
    for (var dx = -1; dx <= 1; dx++) {
      let cid = cell + vec2<f32>(f32(dx), f32(dy));
      let h = tnHash(cid);
      let h2 = tnHash(cid + vec2<f32>(17.3, 4.1));
      let wander = vec2<f32>(sin(t * (0.4 + 0.5 * h) + h2 * TAU), cos(t * (0.3 + 0.4 * h2) + h * TAU)) * 0.35;
      let centre = cid + 0.5 + wander;
      let d = (g - centre) * vec2<f32>(1.0, 0.55);
      let spot = exp(-dot(d, d) * 26.0);
      let flash = pow(0.5 + 0.5 * cos(h * TAU + t * (1.0 + 1.5 * h2)), 6.0);
      col += foilColor(mode, h2) * spot * flash;
    }
  }
  return col;
}

// Stand-in picture: papered living-room wall at night with a fireplace.
fn roomFallback(scr: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  let x = scr.x * aspect;
  let y = scr.y;
  let stripe = smoothstep(0.46, 0.5, fract(x * 5.0)) * smoothstep(1.0, 0.96, fract(x * 5.0));
  var col = mix(vec3<f32>(0.2, 0.035, 0.045), vec3<f32>(0.035, 0.12, 0.065), stripe);
  // damask lozenges
  let col12 = floor(x * 10.0);
  let cell = fract(vec2<f32>(x * 10.0, y * 7.0 + 0.5 * col12)) - 0.5;
  let motif = smoothstep(0.26, 0.2, abs(cell.x) * 1.6 + abs(cell.y));
  col = col * (0.8 + 0.45 * motif);
  // warm lamp pool, upper right
  let lamp = exp(-length(vec2<f32>(x - aspect * 0.82, y - 0.12)) * 2.4);
  col = col * (0.35 + 2.2 * lamp);
  // mantel and fire along the bottom
  let mantel = smoothstep(0.8, 0.805, y) * smoothstep(0.86, 0.855, y);
  col = mix(col, vec3<f32>(0.16, 0.08, 0.04), mantel);
  let open = smoothstep(0.86, 0.87, y) * smoothstep(0.42, 0.4, abs(scr.x - 0.5));
  let flick = 0.8 + 0.2 * sin(t * 7.0 + x * 9.0) * sin(t * 4.3 + x * 3.0);
  let fire = vec3<f32>(1.0, 0.42, 0.1) * flick * smoothstep(1.05, 0.9, y) * (1.0 - abs(scr.x - 0.5) * 2.0);
  col = mix(col, vec3<f32>(0.02, 0.01, 0.01) + fire * 0.9, open);
  col += vec3<f32>(0.5, 0.22, 0.06) * exp(-max(1.0 - y, 0.0) * 6.0) * 0.25 * flick;
  return clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
}

fn picture(scr: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> vec4<f32> {
  if (hasSource) {
    return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0);
  }
  return vec4<f32>(roomFallback(scr, aspect, t), 1.0);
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
  let px = 1.0 / max(dimsF.y, 1.0);

  let amount = clamp(u.zoom_params.x, 0.0, 1.0);
  let causticAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let swayAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let mode = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  // Is a picture bound? (The generator stage clears the source to black.)
  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let p = scr * vec2<f32>(aspect, 1.0);

  // ── Draft from the pointer (hover stirs, holding blows) and click tugs.
  let mp = mouse * vec2<f32>(aspect, 1.0);
  let dxm = p.x - mp.x;
  let near = exp(-dxm * dxm / 0.02) * smoothstep(0.45, 0.0, abs(p.y - mp.y));
  let stir = sign(dxm) * near * select(0.12, 0.7, down);
  var tug = 0.0;
  let nRip = min(u32(u.config.y), 50u);
  for (var i = 0u; i < nRip; i++) {
    let r = u.ripples[i];
    if (r.z <= 0.0) {
      continue;
    }
    let age = t - r.z;
    if (age < 0.0 || age > 3.0) {
      continue;
    }
    let d = abs(p.x - r.x * aspect);
    tug += exp(-age * 1.8) * cos(age * 11.0 - d * 16.0) * exp(-d * 3.0);
  }
  tug = clamp(tug, -1.0, 1.0);
  let swing = swayAmt + 0.6 * bass;

  // ── Tinsel: garland rows and their icicles.
  let strip = mix(150.0, 230.0, amount);
  let iceDens = mix(30.0, 95.0, amount);
  var tCov = 0.0;
  var tGlint = 0.0;
  var tHash = 0.0;
  var nearAbs = 1e3;
  var nearN = 1e3;
  var tNormal = 0.0;
  var tPrism = vec3<f32>(0.0);
  for (var r = 0; r < ROWS; r++) {
    let rf = f32(r);
    // Row 0 is always there; rows 1 and 2 fade in as the slider rises.
    let vis = select(smoothstep(0.3 + 0.33 * (rf - 1.0), 0.45 + 0.33 * (rf - 1.0), amount), 1.0, r == 0);
    if (vis <= 0.001) {
      continue;
    }
    let curve = swagCurve(p.x, rf, aspect, t, swing, tug);
    let slopeN = inverseSqrt(1.0 + curve.y * curve.y);
    let n = (p.y - curve.x) * slopeN;
    if (vis > 0.05 && abs(n) < nearAbs) {
      nearAbs = abs(n);
      nearN = n;
    }
    // Thicker pom-poms where the swags are pinned.
    let radius = (0.026 + 0.01 * amount) * (0.85 + 0.4 * curve.z * curve.z);
    if (abs(n) < radius + 0.01) {
      // Idea 2: the breeze front races the strips' twist as it passes.
      let gP = breeze(p.x, aspect, t) * (0.25 + swing) * 0.5 * sin(t * 8.0 + rf * 2.0);
      let g = garland(p.x, n, radius, strip, t, rf, stir + tug * 0.5 + gP, px);
      let c = g.v.z * vis;
      if (c > 0.001) {
        tGlint = mix(tGlint, g.v.x, c);
        tPrism = mix(tPrism, g.prism, c);
        if (c >= tCov) {
          tHash = g.v.y;
          tNormal = n / radius;
        }
        tCov = max(tCov, c);
      }
    }
    if (n > -0.01) {
      let ic = icicles(p, rf, aspect, t, swing, iceDens, stir, tug, px);
      let c = ic.v.z * vis * smoothstep(0.0, 0.25, amount + 0.15);
      if (c > 0.001) {
        tGlint = mix(tGlint, ic.v.x, c);
        tPrism = mix(tPrism, ic.prism, c);
        if (c >= tCov) {
          tHash = ic.v.y;
          tNormal = 0.0;
        }
        tCov = max(tCov, c);
      }
    }
  }

  // ── Light thrown by the foil onto the picture.
  let src = picture(scr, hasSource, aspect, t);
  // Strongest just under the nearest rope, fading with distance below it.
  let under = smoothstep(-0.08, 0.02, nearN) * exp(-max(nearN, 0.0) * 2.5);
  let reach = 0.25 + 0.75 * under;
  let ct = t * 0.32 + 0.2 * mids + tug * 0.3;
  let drift = vec2<f32>(swing * 0.12 * sin(t * 0.37) + stir * 0.2, 0.0);
  // ── Idea 3: a focal band sweeps across the wall on the music. Its position is
  // time * a constant rate plus a small bounded audio offset (never audio * time);
  // its strength is the music level, so it is zero in silence. Inside it the
  // caustic net swells and brightens and the flecks lift.
  let sweepGain = clamp(0.8 * mids + 0.35 * bass + 0.25 * treble, 0.0, 1.0);
  let xs = (fract(t * 0.06 + 0.06 * mids) * 1.4 - 0.2) * aspect;
  let fq = (p.x - xs) / (0.14 * aspect);
  let focus = exp(-fq * fq) * sweepGain;
  let net = causticNet(vec2<f32>(p.x * 2.4, p.y * 1.3) + drift, ct, focus) * (1.0 + 1.6 * focus);
  let hueField = fract(p.x * 0.6 + p.y * 0.35 + 0.05 * sin(t * 0.2));
  let netCol = foilColor(mode, hueField) * net;
  let fleck = flecks(p + drift * 0.5, t + tug, mode) * (1.0 + 1.2 * focus);
  let thrown = (netCol * 0.9 + fleck * 1.4) * reach * causticAmt * (0.75 + 0.5 * mids);

  // The picture is relit (dimmed a little so the light reads), never tone-mapped.
  let ambient = 1.0 - 0.18 * causticAmt;
  let relit = clamp(src.rgb * (vec3<f32>(ambient) + thrown * 0.9), vec3<f32>(0.0), vec3<f32>(1.0));

  // ── Foil colour: it mirrors the room (the picture, offset), tinted.
  let foil = foilColor(mode, tHash);
  let envScr = clamp(scr + vec2<f32>(tNormal * 0.06, -0.12), vec2<f32>(0.0), vec2<f32>(1.0));
  let env = picture(envScr, hasSource, aspect, t).rgb;
  let envL = tnLuma(env);
  let roundness = 1.0 - 0.5 * tNormal * tNormal;
  let foilBase = clamp(foil * (0.16 + 0.7 * envL * roundness) + foil * tGlint * 0.35, vec3<f32>(0.0), vec3<f32>(1.0));
  let base = mix(relit, foilBase, tCov);

  // ── Emissive: hot caustic spots and foil glints (with treble sparkle).
  let sparkle = 0.6 + 0.9 * treble;

  // ── Idea 4: sparkle afterglow in A -> C. The foil glints, the prism fringe and
  // the flecks leave a memory that decays by a fixed factor per frame (there is no
  // delta-time uniform); the part of it above the current spark is re-emitted in
  // the spark's own colour, so a flash trails off instead of cutting. A.a holds
  // 2 + memory; a C.a below 1.99 is not ours and counts as no memory.
  let prevA = textureLoad(dataTextureC, coord, 0).a;
  let prevMem = select(0.0, clamp(prevA - 2.0, 0.0, 1.0), prevA >= 1.99);
  let sparkNow = clamp(tnLuma(foil * tGlint * tCov + tPrism * tCov * 0.6) * 1.2
                     + tnLuma(fleck) * reach * causticAmt * 0.35, 0.0, 1.0);
  let mem = max(sparkNow, prevMem * 0.93);
  let glowCol = mix(foilColor(mode, hueField), foil, tCov);
  let afterglow = glowCol * max(mem - sparkNow, 0.0) * 1.0 * sparkle;

  var emissive = thrown * 0.45 + foil * tGlint * tCov * 2.6 * sparkle
               + tPrism * tCov * 1.8 * sparkle + afterglow;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = tnAces(emissive);
  let lit = base + light * (vec3<f32>(1.0) - base);

  let lightL = tnLuma(light);
  let alpha = clamp(max(max(src.a, tCov), lightL), 0.0, 1.0);
  let outColor = vec4<f32>(lit, alpha);
  textureStore(writeTexture, coord, outColor);
  let depth = clamp(0.25 + 0.15 * tnLuma(src.rgb) + 0.55 * tCov, 0.0, 1.0);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, vec4<f32>(lit, 2.0 + mem));
}
