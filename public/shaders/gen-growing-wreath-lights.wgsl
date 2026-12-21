// ═══════════════════════════════════════════════════════════════════════════════
//  gen-growing-wreath-lights
//
//  Category: generative
//  Features: procedural, temporal, mouse-driven, click-reactive, audio-reactive,
//            generated-depth
//  Created: 2026-12-13
//  Upgraded: 2026-12-13, 2026-12-21
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//  Ideas: growing sprigs; ripening berries; C9 bulbs switching on from the bow; twinkle; mids chase;
//         frosted-tip glitter; Kajiya-Kay needle glint (each herringbone needle catches the nearby bulbs
//         along its own axis, frost glints white and tighter); filament heat (cold-filament inrush flare as
//         the switch-on front passes each bulb, a three-harmonic audio chase with thermal lag that droops
//         amber when a bulb cools); hand through the boughs (the pointer pushes needles and swings the
//         ribbon tails, the hovered bulb throws a warm cross-filter star)
//
//  An illuminated Christmas wreath that grows itself, then lights up.
//    - Fir sprigs in three overlapping layers grow out from the red bow at the
//      bottom and climb both sides of the ring until they meet at the top.
//      Each sprig is a herringbone of needles with lighter tips; some are
//      frosted and glitter.
//    - Holly-red berry clusters ripen behind the growth front.
//    - Once the greenery closes, a wire of C9 bulbs wraps the ring and the bulbs
//      switch on one by one from the bow upward, then twinkle.
//    - The lit bulbs light the needles around them and throw soft bokeh on the
//      wall behind.
//    - Click to make the wreath grow again from the bow; hover a bulb to
//      brighten it.
//  Audio: bass lifts every bulb, mids send a chase around the wire, treble
//  sparkles the frost. All audio terms are bounded offsets.
//
//  State: previous frame's A arrives as C. Texel (0,0) of A holds
//    x = growth 0..1, y = last time, z = newest ripple start seen, w = sentinel.
//  Every invocation advances the same state the same way, so the whole frame
//  draws one growth value; only texel (0,0) stores it.
//  Orientation: generator stage, storage row 0 at the screen bottom, so +y in
//  storage is screen-up and the pointer acts at 1 - mouse.y.
//  A packing: texel (0,0) state; elsewhere HDR display RGB + coverage alpha (unchanged).
//  Depth: 0 on the wall, rising through the greenery to the bulbs.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Growth Speed, y=Light Density, z=Twinkle, w=Glow

const TAU: f32 = 6.2831853;
const SENT: f32 = 7.25;          // marks a valid state texel
const RING_R: f32 = 0.29;        // wreath centre-line radius (screen heights)
const SPRIGS: f32 = 46.0;        // sprigs per layer
const WRAPS: f32 = 9.0;          // turns of the light wire around the ring
const WIRE_AMP: f32 = 0.048;     // how far the wire swings across the ring
const GREEN_END: f32 = 0.8;      // growth at which the greenery has closed

fn hash11(x: f32) -> f32 {
  return fract(sin(x * 127.1 + 11.7) * 43758.5453);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn hash31(p: vec2<f32>) -> vec3<f32> {
  return fract(sin(vec3<f32>(dot(p, vec2<f32>(127.1, 311.7)),
                             dot(p, vec2<f32>(269.5, 183.3)),
                             dot(p, vec2<f32>(419.2, 371.9)))) * 43758.5453);
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Angle measured from the bow (straight down) as a 0..1 fraction of the ring.
fn ringFrac(p: vec2<f32>) -> f32 {
  return fract(atan2(p.x, -p.y) / TAU);
}

// How far round from the bow (0 at the bow, 1 at the top), from a ring fraction.
fn fromBow(a01: f32) -> f32 {
  return 1.0 - abs(1.0 - 2.0 * a01);
}

fn ringPoint(a01: f32, r: f32) -> vec2<f32> {
  let a = a01 * TAU;
  return r * vec2<f32>(sin(a), -cos(a));
}

fn wireRadius(a01: f32) -> f32 {
  return RING_R + WIRE_AMP * sin(a01 * TAU * WRAPS);
}

fn bulbPalette(i: f32) -> vec3<f32> {
  let k = i32(floor(hash11(i * 3.17) * 5.0));
  switch k {
    case 0: { return vec3<f32>(1.0, 0.12, 0.08); }
    case 1: { return vec3<f32>(0.15, 0.9, 0.25); }
    case 2: { return vec3<f32>(0.2, 0.35, 1.0); }
    case 3: { return vec3<f32>(1.0, 0.62, 0.12); }
    default: { return vec3<f32>(0.95, 0.2, 0.75); }
  }
}

struct Sprig {
  rgb: vec3<f32>,
  a: f32,
  glint: f32,
};

// One fir sprig layer. Returns needle colour (rgb), coverage (a) and the
// Kajiya-Kay needle glint (a scalar the caller colours with the bulb light).
// lightDir is the brightness-weighted direction to the nearby lit bulbs.
fn sprigLayer(p: vec2<f32>, layer: f32, greenGrowth: f32, px: f32, treble: f32, time: f32, lightDir: vec2<f32>) -> Sprig {
  let lightLen = length(lightDir);
  let L2 = lightDir / max(lightLen, 1e-5);
  let Lv = normalize(vec3<f32>(L2 * 0.8, 0.6));
  let Hv = normalize(Lv + vec3<f32>(0.0, 0.0, 1.0));
  var needleGlint = 0.0;
  let a01 = ringFrac(p);
  let shift = layer * 0.37;
  let k = floor(a01 * SPRIGS + shift);
  var col = vec3<f32>(0.0);
  var cov = 0.0;
  for (var j: i32 = -1; j <= 1; j = j + 1) {
    let kk = k + f32(j);
    let id = vec2<f32>(fract(kk / SPRIGS) * SPRIGS, layer);
    let h = hash31(id);
    let c01 = fract((kk + 0.5 - shift + (h.x - 0.5) * 0.6) / SPRIGS);
    let f = fromBow(c01);
    // grow-in: sprigs near the bow appear first
    let sc = smoothstep(f - 0.02, f + 0.1, greenGrowth * 1.1);
    if (sc <= 0.001) {
      continue;
    }
    let ca = c01 * TAU;
    let side = select(-1.0, 1.0, c01 < 0.5);     // sprigs point away from the bow
    let radial = vec2<f32>(sin(ca), -cos(ca));
    let tangent = side * vec2<f32>(cos(ca), sin(ca));
    let r0 = RING_R + (layer - 1.0) * 0.03 + (h.y - 0.5) * 0.022;
    let base = radial * r0;
    let tilt = (h.z - 0.5) * 0.9 - (layer - 1.0) * 0.25;
    let dir = normalize(tangent + radial * tilt);
    let perp = vec2<f32>(-dir.y, dir.x);
    let len = 0.085 * (0.8 + 0.4 * h.x) * sc;
    let d = p - base;
    let x = dot(d, dir);
    let y = dot(d, perp);
    let t = clamp(x / max(len, 1e-4), 0.0, 1.0);
    let halfW = 0.03 * sc * (1.0 - 0.65 * t) * smoothstep(-0.004, 0.01, x);
    let inside = smoothstep(px, -px, abs(y) - halfW) * smoothstep(px, -px, x - len) * step(-0.004, x);
    if (inside <= 0.0) {
      continue;
    }
    // herringbone needles angled toward the tip
    let sp = 0.0068;
    let m = fract((x - abs(y) * 0.9) / sp);
    let needle = smoothstep(0.3, 0.18, abs(m - 0.5));
    let stem = smoothstep(0.0022, 0.0008, abs(y));
    let c = clamp(inside * max(1.0 - needle, stem), 0.0, 1.0);
    let edge = clamp(abs(y) / max(halfW, 1e-4), 0.0, 1.0);
    var g = mix(vec3<f32>(0.02, 0.16, 0.06), vec3<f32>(0.05, 0.3, 0.1), h.y);
    g = g * (0.55 + 0.45 * (1.0 - abs(m - 0.5) * 2.0));        // round needles
    g = mix(g, vec3<f32>(0.22, 0.45, 0.16), edge * edge * 0.6);  // fresh tips
    g = mix(g, vec3<f32>(0.18, 0.11, 0.05), stem * 0.8);
    if (h.z < 0.32) {
      // frosted sprig: white tips with a treble glitter
      let frost = smoothstep(0.55, 1.0, edge) * (0.5 + 0.5 * t);
      let glint = step(0.985, hash21(floor(p / (px * 2.0)) + floor(time * 6.0)));
      g = mix(g, vec3<f32>(0.85, 0.9, 0.95), frost * 0.8) + vec3<f32>(glint * frost * (0.4 + 1.2 * treble));
    }
    // ── Idea 1: Kajiya-Kay needle glint ──────────────────────────────────
    // A needle is a thin cylinder, so a bulb lights it with a highlight that
    // runs along its axis: bright where the needle is perpendicular to the
    // half-vector, sin(T.H)^n. The herringbone iso-lines x -/+ 0.9|y| = const
    // give the needle axis in the sprig frame; frosted sprigs glint tighter.
    let needleT = normalize(vec2<f32>(0.9, select(-1.0, 1.0, y >= 0.0)));
    let T2 = dir * needleT.x + perp * needleT.y;
    let TH = dot(T2, Hv.xy);
    let sinTH = sqrt(max(1.0 - TH * TH, 0.0));
    let frosted = select(0.0, 1.0, h.z < 0.32);
    let spec = pow(sinTH, mix(40.0, 90.0, frosted)) * mix(1.0, 1.8, frosted);
    needleGlint = max(needleGlint, c * spec * (1.0 + 0.8 * treble) * (1.0 - 0.5 * edge * edge));
    col = mix(col, g, c);
    cov = max(cov, c);
  }
  return Sprig(col, cov, needleGlint);
}

fn sdSegment(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
  return length(pa - ba * h);
}

fn rot(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// ── Idea 3: hand through the boughs ──────────────────────────────────────────
// The pointer pushes what it touches away, with a small flutter. A backward warp
// (the content is drawn from p - sway, so it appears pushed to p + sway). The
// footprint is 0.1 of the frame height, clear of the ring while the pointer idles.
fn sway(p: vec2<f32>, mouse: vec2<f32>, time: f32) -> vec2<f32> {
  let d = p - mouse;
  let r2 = dot(d, d);
  let fall = exp(-r2 / 0.0125);
  let flutter = 0.65 + 0.35 * sin(time * 5.0 + r2 * 160.0);
  return d / sqrt(r2 + 0.0009) * fall * 0.02 * flutter;
}

// Ribbon bow at the bottom of the ring. Returns colour and coverage.
fn bow(p: vec2<f32>, px: f32) -> vec4<f32> {
  let c = vec2<f32>(0.0, -RING_R - 0.012);
  let q = p - c;
  let red = vec3<f32>(0.62, 0.02, 0.04);
  var col = vec3<f32>(0.0);
  var cov = 0.0;
  // tails, drawn first so the loops sit over them
  for (var s: i32 = 0; s < 2; s = s + 1) {
    let sg = select(-1.0, 1.0, s == 1);
    let tip = vec2<f32>(sg * 0.055, -0.12);
    let dSeg = sdSegment(q, vec2<f32>(0.0), tip);
    let along = clamp(dot(q, tip) / dot(tip, tip), 0.0, 1.0);
    let w = 0.017 - 0.004 * along;
    // swallowtail notch at the end
    let tq = rot(q - tip, -sg * 0.43);
    let notch = smoothstep(px, -px, 0.012 - abs(tq.x) + max(tq.y, -0.02) * 0.9);
    let tc = smoothstep(px, -px, dSeg - w) * step(along, 0.999) * (1.0 - notch * step(0.85, along));
    let sheen = 0.55 + 0.45 * cos(along * 9.0 + sg * 1.3);
    let tcol = red * (0.55 + 0.6 * sheen);
    col = mix(col, tcol, tc);
    cov = max(cov, tc);
  }
  // two loops
  for (var s: i32 = 0; s < 2; s = s + 1) {
    let sg = select(-1.0, 1.0, s == 1);
    let lq = rot(q - vec2<f32>(sg * 0.05, 0.012), -sg * 0.35);
    let e = length(lq / vec2<f32>(0.058, 0.034));
    let lc = smoothstep(1.0 + px * 25.0, 1.0 - px * 25.0, e);
    let inner = smoothstep(0.62, 0.42, e);
    let fold = 0.5 + 0.5 * cos(atan2(lq.y, lq.x) * 2.0 + 0.6);
    var lcol = red * (0.45 + 0.75 * fold * smoothstep(0.35, 1.0, e));
    lcol = mix(lcol, red * 0.18, inner);
    col = mix(col, lcol, lc);
    cov = max(cov, lc);
  }
  // knot
  let kd = length((q - vec2<f32>(0.0, 0.006)) / vec2<f32>(1.0, 1.25)) - 0.021;
  let kc = smoothstep(px, -px, kd);
  let kshade = 0.65 + 0.35 * clamp(-(q.x - 0.006) / 0.02, -1.0, 1.0) + 0.25 * smoothstep(-0.02, 0.02, q.y);
  col = mix(col, red * kshade * 1.1, kc);
  cov = max(cov, kc);
  return vec4<f32>(col, cov);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= vec2<i32>(dims))) {
    return;
  }
  let res = vec2<f32>(dims);
  let time = u.config.x;
  let growthSpeed = u.zoom_params.x;
  let density = u.zoom_params.y;
  let twinkle = u.zoom_params.z;
  let glowAmt = u.zoom_params.w;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);

  // ── state: advance growth identically in every invocation ──────────────────
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let valid = abs(st.w - SENT) < 0.001;
  var newestRipple = -1.0;
  let rippleCount = clamp(i32(u.config.y), 0, 50);
  for (var i: i32 = 0; i < rippleCount; i = i + 1) {
    newestRipple = max(newestRipple, u.ripples[i].z);
  }
  var growth = select(0.0, clamp(st.x, 0.0, 1.0), valid);
  let prevTime = select(time, st.y, valid);
  let seenRipple = select(newestRipple, st.z, valid);
  let dt = clamp(time - prevTime, 0.0, 0.1);
  if (newestRipple > seenRipple + 0.001) {
    growth = 0.0;                                       // click: grow again
  }
  growth = min(growth + dt * (0.03 + 0.2 * growthSpeed), 1.0);
  let greenGrowth = clamp(growth / GREEN_END, 0.0, 1.0);
  let lightPhase = clamp((growth - GREEN_END) / (1.0 - GREEN_END), 0.0, 1.0);

  // ── geometry ───────────────────────────────────────────────────────────────
  // y up: the generator stage shows storage row 0 at the bottom
  let uv = (vec2<f32>(gid.xy) + 0.5 - 0.5 * res) / res.y;
  let p = uv - vec2<f32>(0.0, 0.03);
  let px = 1.0 / res.y;
  let mouseUv = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
  let mouse = (mouseUv - 0.5) * vec2<f32>(res.x / res.y, 1.0) - vec2<f32>(0.0, 0.03);
  let r = length(p);
  let a01 = ringFrac(p);
  let pixFromBow = fromBow(a01);

  // ── bulbs: emissive light at this pixel, and any bulb glass we are on ──────
  let nb = 16.0 + floor(40.0 * density);
  let idx = floor(a01 * nb);
  var light = vec3<f32>(0.0);          // light falling on nearby greenery
  var halo = vec3<f32>(0.0);           // glow seen directly
  var bulbCol = vec3<f32>(0.0);
  var bulbCov = 0.0;
  var lightDir = vec2<f32>(0.0);       // brightness-weighted direction to the lit bulbs
  for (var j: i32 = -2; j <= 2; j = j + 1) {
    let bi = (idx + f32(j) + nb) % nb;
    let b01 = (bi + 0.5) / nb;
    let f = fromBow(b01);
    let on = clamp((lightPhase * 1.08 - f) * 18.0, 0.0, 1.0);
    let wireOn = clamp((lightPhase * 1.08 - f) * 40.0 + 1.0, 0.0, 1.0);
    if (wireOn <= 0.0) {
      continue;
    }
    let ba = b01 * TAU;
    let radial = vec2<f32>(sin(ba), -cos(ba));
    let socket = radial * wireRadius(b01);
    let centre = socket + radial * 0.014;
    let hb = hash11(bi * 1.93 + 0.4);
    let hue = bulbPalette(bi);
    // brightness: steady glow, gentle twinkle, a mids chase and a bass lift
    let tw = 1.0 - twinkle * 0.75 * (0.5 + 0.5 * sin(time * (1.2 + 2.6 * hb) + hb * TAU));
    let chase = 0.5 + 0.5 * sin(f * 22.0 - time * 4.0);
    let hover = smoothstep(0.09, 0.0, length(mouse - centre));
    // ── Idea 2: filament heat ────────────────────────────────────────────
    // (a) inrush: a cold filament overshoots as its switch-on front passes, then
    //     settles. ageOn is "time since this bulb switched on" in lightPhase
    //     units; the window closes by 0.085 so the last bulb (which only gets
    //     0.108) has settled when growth stops at 1.
    let ageOn = lightPhase * 1.08 - f;
    let inrush = smoothstep(0.0, 0.012, ageOn) * (1.0 - smoothstep(0.0, 0.085, ageOn));
    // (b) a three-harmonic travelling wave (bass 1st, mids 2nd, treble 3rd) with
    //     thermal lag: the filament follows the wave through three earlier
    //     instants, which low-passes the higher harmonics most.
    var harm = 0.0;
    for (var lg: i32 = 0; lg < 3; lg = lg + 1) {
      let lagT = f32(lg) * 0.07;
      let ph = f * TAU - (time - lagT) * 1.3;
      let s1 = sin(ph);
      let c1 = cos(ph);
      let s2 = 2.0 * s1 * c1;
      let s3 = 3.0 * s1 - 4.0 * s1 * s1 * s1;
      let wv = bass * s1 + 0.6 * mids * s2 + 0.4 * treble * s3;
      harm = harm + wv * select(0.2, select(0.3, 0.5, lg == 0), lg < 2);
    }
    harm = clamp(harm * 0.6, -0.5, 0.5);
    let cool = clamp(-harm * 2.0, 0.0, 1.0);
    let hueHeat = mix(hue, mix(hue, vec3<f32>(1.0, 0.5, 0.16), 0.5), cool);
    let bright = on * tw * (1.0 + 0.45 * bass + 0.9 * mids * chase + harm + 1.4 * inrush) + on * 1.4 * hover;
    // C9 bulb: an egg pointing out from the wire, with a green socket
    let lq = vec2<f32>(dot(p - centre, vec2<f32>(radial.y, -radial.x)), dot(p - centre, radial));
    let e = length(lq / vec2<f32>(0.0085, 0.014 + 0.003 * clamp(lq.y * 80.0, 0.0, 1.0)));
    let glass = smoothstep(1.0 + 60.0 * px, 1.0 - 60.0 * px, e) * wireOn;
    let sockD = length(max(abs(lq + vec2<f32>(0.0, 0.011)) - vec2<f32>(0.0045, 0.004), vec2<f32>(0.0)));
    let sock = smoothstep(px, -px, sockD - 0.001) * wireOn;
    let core = 1.0 - clamp(e, 0.0, 1.0);
    let lit = hueHeat * (0.15 + bright * (1.4 + 2.2 * core)) + vec3<f32>(bright * core * core * 1.5);
    let unlit = hue * 0.1 + vec3<f32>(0.05) * core;
    var gc = mix(unlit, lit, on);
    gc = mix(gc, vec3<f32>(0.02, 0.07, 0.03), sock);
    let gcov = max(glass, sock);
    bulbCol = mix(bulbCol, gc, gcov);
    bulbCov = max(bulbCov, gcov);
    // light: tight halo plus a wider spill
    let dd = length(p - centre);
    let tight = (0.011 * 0.011) / (dd * dd + 0.011 * 0.011);
    let wide = exp(-dd * dd / 0.0028);
    halo = halo + hueHeat * bright * glowAmt * (0.5 * tight + 0.12 * wide);
    light = light + hueHeat * bright * (0.9 * wide + 0.6 * tight);
    lightDir = lightDir + (centre - p) / max(dd, 1e-3) * bright * (0.9 * wide + 0.6 * tight);
    // ── Idea 3 (hover): a warm four-point cross-filter star on the hovered bulb ──
    let sq = p - centre;
    let su = (sq.x + sq.y) * 0.70711;
    let sv = (sq.x - sq.y) * 0.70711;
    let star = exp(-abs(sv) / (px * 1.6)) * exp(-abs(su) / 0.07) + exp(-abs(su) / (px * 1.6)) * exp(-abs(sv) / 0.07);
    halo = halo + mix(hueHeat, vec3<f32>(1.0, 0.8, 0.5), 0.6) * star * hover * on * glowAmt * 0.55;
  }

  // ── wall: warm dark plaster, bokeh, the wreath's soft shadow ───────────────
  var col = mix(vec3<f32>(0.035, 0.02, 0.03), vec3<f32>(0.012, 0.01, 0.022), smoothstep(-0.2, 0.7, length(uv)));
  col = col * (0.9 + 0.1 * hash21(floor(uv * res.y * 0.5)));
  {
    let bg = uv * 4.0 + vec2<f32>(time * 0.02, time * 0.012);
    let cell = floor(bg);
    for (var oy: i32 = -1; oy <= 1; oy = oy + 1) {
      for (var ox: i32 = -1; ox <= 1; ox = ox + 1) {
        let cc = cell + vec2<f32>(f32(ox), f32(oy));
        let h = hash31(cc);
        if (h.z < 0.45) {
          continue;
        }
        let ctr = cc + 0.5 + (h.xy - 0.5) * 0.7;
        let rad = 0.22 + 0.25 * h.x;
        let d = length(bg - ctr);
        let disk = smoothstep(rad, rad * 0.85, d) * (0.6 + 0.4 * smoothstep(rad * 0.6, rad, d));
        col = col + bulbPalette(floor(h.y * 97.0)) * disk * 0.05 * lightPhase * glowAmt;
      }
    }
  }
  let shadowP = p - vec2<f32>(0.012, -0.022);
  let shadowR = length(shadowP);
  let shadowF = fromBow(ringFrac(shadowP));
  let shadowReveal = smoothstep(shadowF - 0.05, shadowF + 0.1, greenGrowth * 1.1);
  let shadowK = (shadowR - RING_R) / 0.07;
  col = col * (1.0 - 0.6 * exp(-shadowK * shadowK) * shadowReveal);
  var alpha = 0.0;
  var depth = 0.0;

  // ── greenery: dark moss base, then three sprig layers back to front ───────
  let reveal = smoothstep(pixFromBow - 0.02, pixFromBow + 0.1, greenGrowth * 1.1);
  let baseCov = smoothstep(0.05 + px, 0.05 - px, abs(r - RING_R)) * reveal;
  col = mix(col, vec3<f32>(0.006, 0.03, 0.012), baseCov * 0.95);
  alpha = max(alpha, baseCov);
  depth = max(depth, baseCov * 0.5);
  for (var l: i32 = 0; l < 3; l = l + 1) {
    let lf = f32(l);
    let s = sprigLayer(p - sway(p, mouse, time), lf, greenGrowth, px, treble, time, lightDir);
    let shade = 0.5 + 0.25 * lf;
    let glintCol = mix(light, vec3<f32>(dot(light, vec3<f32>(0.3333))), 0.5);
    let lit = s.rgb * (shade + 0.15 * clamp(p.y / RING_R, -1.0, 1.0)) + s.rgb * light * 1.6 + light * 0.03 + glintCol * s.glint * 0.9;
    col = mix(col, lit, s.a);
    alpha = max(alpha, s.a);
    depth = mix(depth, 0.56 + 0.06 * lf, s.a);
  }

  // ── berries ripen behind the growth front ─────────────────────────────────
  for (var bk: i32 = 0; bk < 14; bk = bk + 1) {
    let cf = (f32(bk) + 0.5) / 14.0;
    let c01 = fract(0.5 + (cf - 0.5) * 0.86);           // keep clear of the bow
    let cfb = fromBow(c01);
    let ripe = smoothstep(cfb + 0.05, cfb + 0.2, greenGrowth * 1.1);
    if (ripe <= 0.0) {
      continue;
    }
    let hc = hash11(f32(bk) * 7.3);
    let cc = ringPoint(c01, RING_R + (hc - 0.5) * 0.04);
    for (var bb: i32 = 0; bb < 3; bb = bb + 1) {
      let ang = f32(bb) * 2.094 + hc * TAU;
      let bc = cc + vec2<f32>(cos(ang), sin(ang)) * 0.009;
      let br = max(0.0075 * ripe, 1e-4);
      let q = (p - bc) / br;
      let d2 = dot(q, q);
      let aa = 2.0 * px / br;
      let bcov = smoothstep(1.0 + aa, 1.0 - aa, sqrt(d2));
      if (bcov <= 0.0) {
        continue;
      }
      let n = vec3<f32>(q, sqrt(max(1.0 - d2, 0.0)));
      let ldir = normalize(vec3<f32>(-0.5, 0.6, 0.65));
      let diff = max(dot(n, ldir), 0.0);
      let spec = pow(max(dot(reflect(-ldir, n), vec3<f32>(0.0, 0.0, 1.0)), 0.0), 24.0);
      let bcol = vec3<f32>(0.55, 0.02, 0.03) * (0.25 + 0.9 * diff) + vec3<f32>(spec * 0.8) + light * 0.25;
      col = mix(col, bcol, bcov);
      alpha = max(alpha, bcov);
      depth = mix(depth, 0.76, bcov);
    }
  }

  // ── the bow is there from the start ────────────────────────────────────────
  // the free ribbon tails swing harder than the knot
  let bowP = p - sway(p, mouse, time) * (1.0 + 2.2 * clamp((-RING_R - p.y) / 0.14, 0.0, 1.0));
  let bw = bow(bowP, px);
  col = mix(col, bw.rgb + bw.rgb * light * 0.8, bw.a);
  alpha = max(alpha, bw.a);
  depth = mix(depth, 0.84, bw.a);

  // ── the wire, then the bulbs, then their glow ─────────────────────────────
  {
    let wr = wireRadius(a01);
    let slope = WIRE_AMP * WRAPS / RING_R * cos(a01 * TAU * WRAPS);
    let wd = abs(r - wr) / sqrt(1.0 + slope * slope);
    let wireShown = clamp((lightPhase * 1.08 - pixFromBow) * 40.0 + 1.0, 0.0, 1.0);
    let wc = smoothstep(0.0016 + px, 0.0016 - px, wd) * wireShown;
    col = mix(col, vec3<f32>(0.03, 0.09, 0.04) + light * 0.05, wc);
    alpha = max(alpha, wc);
    depth = mix(depth, 0.8, wc);
  }
  col = mix(col, bulbCol, bulbCov);
  alpha = max(alpha, bulbCov);
  depth = mix(depth, 0.9, bulbCov);
  col = col + halo;
  // a faint warm wash around the whole ring once it is lit
  let washK = (r - RING_R) / 0.12;
  col = col + vec3<f32>(1.0, 0.55, 0.25) * lightPhase * glowAmt * 0.06 * exp(-washK * washK);
  alpha = max(alpha, clamp(dot(halo, vec3<f32>(0.3333)), 0.0, 1.0) * 0.6);

  col = min(col, vec3<f32>(16.0));   // emissive clamp before ACES
  let display = aces(col);

  // state texel keeps the growth; every other A texel is the HDR frame
  var aOut = vec4<f32>(col, alpha);
  if (gid.x == 0u && gid.y == 0u) {
    aOut = vec4<f32>(growth, time, max(newestRipple, seenRipple), SENT);
  }
  textureStore(dataTextureA, coord, aOut);
  textureStore(writeTexture, coord, vec4<f32>(display, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
