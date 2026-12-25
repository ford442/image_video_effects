// ═══════════════════════════════════════════════════════════════════
//  Icicle Organ Chimes
//  Category: generative
//  Features: audio-reactive, mouse-driven, click-reactive, held-drag, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-25
//  Upgraded: 2026-12-25
//  Ideas (second pass): sympathetic overtones (a struck pipe sends a front along the
//         wind-chest, and the pipes it reaches answer on a higher partial, as fine nodes
//         in the colour of the pipe that woke them); refracting melt-drops (a strike
//         lets one clear drop swell and fall, with the hall upside down inside it and a
//         rainbow arc on the pane beside it, red outside); bow drag (a held stroke bows
//         every pipe it crosses, and friction bands creep out from the contact height);
//         frost-chord rose window (a click freezes a twelve-petal window outward, lit by
//         the pipes that ring, and its tracery stays as frost).
//  Ideas: icicles hung like an organ facade (long centre pipes are the bass, short
//         outer ones the treble, each with its own FFT bin); every pipe is a struck
//         bar with real state (energy, sway, time since the strike), and rings at its
//         own mode, so the light inside gathers at the antinodes; internal spectral
//         dispersion that a strike sends down the pipe from root to tip; the frost
//         pane behind, a wave field the ringing pipes drive, which leaves crystals
//         where it shook hardest; melt sparks thrown from the tips.
//  A packing: raw state, never tone-mapped. Rows 1 and up: r = pane wave height,
//             g = pane wave velocity, b = frost laid down by the wave 0..1, a = 0.
//             Row 0 holds state texels (all values survive rgba16float):
//             (0) = (time fraction, magic, last pointer x, last pointer y);
//             (1 + i) = (energy 0..2, tip sway, sway velocity, seconds since the
//             strike 0..4) for pipe i;
//             (16 + i) = (overtone 0..1.5, distance in pipes to the one that woke it,
//             drop age in seconds, 0 = no drop, drop x offset);
//             (31 + i) = (bow charge 0..1, contact height, 0, 0).
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Dispersion   width and strength of the spectrum inside the ice
//    p2 Resonance    how long a pipe rings, and how hard it shakes the pane
//    p3 Melt Sparks  how many motes the tips throw
//    p4 Frost        cloudy cores, rime and the crystals on the pane
//  Pointer: sweep across the pipes to pluck each one as it is crossed; hold to keep
//  the pipe under the pointer singing, hold and drag to bow a row of them. Click: a full-organ chime that spreads from
//  the click.
//  Audio: plasmaBuffer bass / mids / treble drive the long / middle / short pipes,
//  each pipe's own FFT bin (extraBuffer[5..132], read only) picks out the chord.
//
//  Space: p = centred storage uv in frame heights, y up on screen (storage row 0 is
//  the bottom). Pointer and clicks come from _gen_pointer.wgsl.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

const IC_TAU: f32 = 6.2831853;
const IC_MAGIC: f32 = 12.5;
const IC_PIPES: i32 = 15;
const IC_ROOT: f32 = 0.355;
const IC_CLICKS: u32 = 5u;
const IC_OVER: i32 = 16;     // row 0: overtone and drop texels start here
const IC_BOW: i32 = 31;      // row 0: bow texels start here
const IC_CHEST: f32 = 0.055; // seconds for a strike to pass one pipe along the wind-chest
const IC_DROP: f32 = 2.1;    // seconds a melt-drop lives
const IC_BLUE: vec3<f32> = vec3<f32>(0.45, 0.72, 1.0);

fn icAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn icHash(p: vec2<f32>) -> f32 {
  // Integer avalanche hash on the float bits: no lattice period, same on every GPU.
  let b = bitcast<vec2<u32>>(p);
  var x = (b.x * 2376431431u) ^ (b.y * 3625718849u) ^ 0x9e3779b9u;
  x = x ^ (x >> 15u);
  x = x * 739982445u;
  x = x ^ (x >> 12u);
  x = x * 695872825u;
  x = x ^ (x >> 15u);
  return f32(x >> 8u) / 16777216.0;
}

fn icNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = icHash(i);
  let b = icHash(i + vec2<f32>(1.0, 0.0));
  let c = icHash(i + vec2<f32>(0.0, 1.0));
  let d = icHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

// Fern frost: thin bright ridges of stretched noise in two directions, bent by a slow warp.
fn icFern(p: vec2<f32>) -> f32 {
  let w = vec2<f32>(icNoise(p * 9.0), icNoise(p * 9.0 + vec2<f32>(5.2, 1.3))) - 0.5;
  let q = p + w * 0.09;
  let a = icNoise(vec2<f32>(q.x * 0.87 + q.y * 0.5, q.y * 0.87 - q.x * 0.5) * vec2<f32>(22.0, 86.0));
  let b = icNoise(vec2<f32>(q.x * 0.5 - q.y * 0.87, q.y * 0.5 + q.x * 0.87) * vec2<f32>(26.0, 98.0) + vec2<f32>(9.0, 4.0));
  let ra = 1.0 - abs(2.0 * a - 1.0);
  let rb = 1.0 - abs(2.0 * b - 1.0);
  return max(ra * ra * ra * ra, 0.8 * rb * rb * rb * rb);
}

// Visible spectrum, x = 0 red to 1 violet, dark outside.
fn icSpectrum(x: f32) -> vec3<f32> {
  let d = (vec3<f32>(x) - vec3<f32>(0.2, 0.47, 0.76)) / vec3<f32>(0.2, 0.18, 0.2);
  return exp(-d * d) + vec3<f32>(0.35, 0.0, 0.0) * exp(-(x - 0.97) * (x - 0.97) / 0.008);
}

// Anti-aliased line of half-width w around distance d.
fn icLine(d: f32, w: f32, px: f32) -> f32 {
  return 1.0 - smoothstep(max(w - 0.6 * px, 0.0), w + 0.8 * px, abs(d));
}

// ── The organ: geometry of pipe i.
fn icSpacing(aspect: f32) -> f32 {
  return min(aspect * 0.92, 1.9) / f32(IC_PIPES);
}

fn icPipeX(i: i32, sp: f32) -> f32 {
  return (f32(i) - 0.5 * f32(IC_PIPES - 1)) * sp;
}

fn icLength(i: i32) -> f32 {
  let c = abs(f32(i) - 0.5 * f32(IC_PIPES - 1)) / (0.5 * f32(IC_PIPES - 1));
  // The mitre of an organ facade: a tall centre tower and two smaller side towers.
  let tower = mix(0.68, 0.3, smoothstep(0.0, 0.62, c)) + 0.17 * exp(-(c - 0.85) * (c - 0.85) * 42.0);
  return tower + 0.055 * (icHash(vec2<f32>(f32(i), 2.7)) - 0.5);
}

// Pitch 0 (longest) to 1 (shortest).
fn icPitch(i: i32) -> f32 {
  return clamp((0.7 - icLength(i)) / 0.42, 0.0, 1.0);
}

fn icFft(bin: u32) -> f32 {
  return clamp(extraBuffer[5u + min(bin, 127u)], 0.0, 1.0);
}

// How hard the music pushes pipe i right now.
fn icDrive(i: i32, bands: vec3<f32>, t: f32) -> f32 {
  let f = icPitch(i);
  let w = vec3<f32>(1.0 - smoothstep(0.05, 0.5, f), exp(-(f - 0.5) * (f - 0.5) * 14.0), smoothstep(0.5, 0.95, f));
  let band = dot(w, bands);
  let bin = u32(2.0 + 62.0 * f * f + 8.0 * f + f32(i % 3));
  let own = max(icFft(bin), icFft(bin + 1u));
  // The chord walks outward from the centre pipes.
  let walk = 0.5 + 0.5 * cos(t * 3.1 - abs(f32(i - IC_PIPES / 2)) * 1.05);
  return band * (0.25 + 0.55 * walk * walk) + own * (0.35 + 0.55 * min(band, 1.0));
}

fn icState(i: i32) -> vec4<f32> {
  return textureLoad(dataTextureC, vec2<i32>(i, 0), 0);
}

// How far a melt-drop of this age has moved from the tip: it swells for 0.35 s, then falls.
fn icFall(age: f32) -> f32 {
  let g = max(age - 0.35, 0.0);
  return -0.006 * smoothstep(0.0, 0.35, age) - 0.34 * g * g;
}

fn icPane(q: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(q, vec2<i32>(0, 1), dims - 1), 0);
}

// The hall behind the ice: night blue, tall lancets, candles out of focus.
fn icHall(q: vec2<f32>, t: f32) -> vec3<f32> {
  var c = mix(vec3<f32>(0.012, 0.014, 0.036), vec3<f32>(0.002, 0.006, 0.022), smoothstep(-0.5, 0.45, q.y));
  // Lancet windows: pointed arches from two offset circles.
  let bay = 0.34;
  let lx = (fract(q.x / bay + 0.5) - 0.5) * bay;
  let head = max(length(vec2<f32>(abs(lx) + 0.09, max(q.y - 0.02, 0.0))) - 0.225, abs(lx) - 0.135);
  let pane = 1.0 - smoothstep(-0.012, 0.012, head);
  let mull = smoothstep(0.003, 0.009, abs(lx)) * smoothstep(0.003, 0.009, abs(fract(q.y * 7.0) - 0.5) / 7.0);
  c += vec3<f32>(0.004, 0.0165, 0.042) * pane * (0.3 + 0.7 * mull) * (0.35 + 1.1 * smoothstep(-0.45, 0.3, q.y));
  for (var k = 0; k < 9; k++) {
    let fk = f32(k);
    let h = icHash(vec2<f32>(fk, 6.1));
    let pos = vec2<f32>((fk - 4.0) * 0.2 + 0.09 * (h - 0.5), -0.34 + 0.17 * icHash(vec2<f32>(fk, 8.8)));
    let d = length(q - pos);
    let rad = 0.022 + 0.026 * h;
    let flick = 0.85 + 0.15 * sin(t * (1.1 + h) + fk * 2.4);
    let disc = 1.0 - smoothstep(rad * 0.8, rad, d);
    c += mix(vec3<f32>(1.0, 0.3, 0.05), vec3<f32>(1.0, 0.52, 0.16), h) * (disc * 0.12 + 0.07 * exp(-d * d / 0.006)) * flick;
  }
  return c;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsI = vec2<i32>(dims);
  let dimsF = vec2<f32>(dims);
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let px = 1.0 / dimsF.y;
  let p = ((vec2<f32>(coord) + 0.5) / dimsF - 0.5) * vec2<f32>(aspect, 1.0);
  let t = u.config.x;

  let dispAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let resAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let sparkAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let frostAmt = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
  let pointer = (clamp(genPointerUv(), vec2<f32>(0.0), vec2<f32>(1.0)) - 0.5) * vec2<f32>(aspect, 1.0);
  let down = u.zoom_config.w > 0.5;
  let sp = icSpacing(aspect);
  let nClicks = min(u32(u.config.y), 50u);

  let s0 = icState(0);
  let live = abs(s0.y - IC_MAGIC) < 0.01;
  let dtRaw = select(0.0, fract(fract(t) - s0.x + 1.0), live);
  let dt = min(dtRaw, 0.1);

  // ── State row: one texel per pipe, stepped here and nowhere else.
  if (coord.y == 0) {
    var st = vec4<f32>(0.0);
    let i = coord.x - 1;
    if (coord.x == 0) {
      st = vec4<f32>(fract(t), IC_MAGIC, pointer);
    } else if (i < IC_PIPES) {
      let old = select(vec4<f32>(0.0, 0.0, 0.0, 4.0), icState(coord.x), live);
      var energy = clamp(old.x, 0.0, 2.0);
      var sway = clamp(old.y, -0.2, 0.2);
      var vel = clamp(old.z, -4.0, 4.0);
      var since = min(old.w + dt, 4.0);
      let x = icPipeX(i, sp);
      let len = icLength(i);
      let f = icPitch(i);
      // Ring down, with a little sympathetic pull from the neighbours.
      energy *= exp(-dt * mix(2.6, 0.55, resAmt) * (0.7 + 0.8 * f));
      let left = select(0.0, clamp(icState(max(coord.x - 1, 1)).x, 0.0, 2.0), live && i > 0);
      let right = select(0.0, clamp(icState(min(coord.x + 1, IC_PIPES)).x, 0.0, 2.0), live && i < IC_PIPES - 1);
      energy = max(energy, 0.32 * max(left, right) * min(1.0, 0.4 + resAmt));
      let push = icDrive(i, bands, t);
      let onset = push > energy + 0.22;
      energy += max(push - energy, 0.0) * (1.0 - exp(-dt * 14.0));
      // A quiet hall is never quite silent: a slow draught wakes one pipe after another.
      let draught = pow(0.5 + 0.5 * sin(t * 0.55 - f32(i) * 1.3), 10.0) * 0.4;
      energy += max(draught - energy, 0.0) * (1.0 - exp(-dt * 3.0));
      if (onset && since > 0.45) {
        since = 0.0;
        vel += (icHash(vec2<f32>(f32(i), floor(t * 3.0))) - 0.5) * 0.35;
      }
      if (live && dt > 0.0) {
        // Pluck: did the pointer cross this pipe since the last frame, above its tip?
        let was = s0.zw;
        let a = was.x - x;
        let b = pointer.x - x;
        let cross01 = clamp(a / (a - b + select(1e-6, -1e-6, a < b)), 0.0, 1.0);
        let yAt = mix(was.y, pointer.y, cross01);
        if (a * b <= 0.0 && abs(a - b) > 1e-4 && yAt > IC_ROOT - len - 0.05) {
          let speed = clamp(abs(b - a) / max(dtRaw, 1e-3), 0.0, 6.0);
          energy = max(energy, clamp(0.55 + 0.3 * speed, 0.0, 1.6));
          vel += sign(b - a) * clamp(0.25 + 0.3 * speed, 0.0, 1.4);
          since = 0.0;
        }
        // Held: the pipe under the pointer keeps singing.
        if (down && abs(b) < 0.5 * sp && pointer.y > IC_ROOT - len - 0.05) {
          energy += max(0.95 - energy, 0.0) * (1.0 - exp(-dt * 9.0));
          vel += -b * 18.0 * dt;
        }
        // Click: the chime reaches each pipe in turn, spreading from where it was struck.
        for (var k = 0u; k < min(nClicks, IC_CLICKS); k++) {
          let ri = nClicks - 1u - k;
          let start = u.ripples[ri].z;
          let cx = (genRippleUv(ri).x - 0.5) * aspect;
          let age = t - start - abs(x - cx) * 0.55;
          if (start > 0.0 && age >= 0.0 && age < dtRaw + 5e-4) {
            energy = max(energy, 1.75 - 0.35 * f);
            vel += (0.5 + 0.3 * f) * select(-1.0, 1.0, x >= cx);
            since = 0.0;
          }
        }
      }
      // Tip sway: a damped cantilever, stiffer when short.
      let om = mix(7.0, 15.0, f);
      for (var k = 0; k < 2; k++) {
        vel += (-om * om * sway - 1.9 * vel) * dt * 0.5;
        sway += vel * dt * 0.5;
      }
      st = vec4<f32>(energy, clamp(sway, -0.2, 0.2), vel, since);
    }
    // ── Ideas 1 and 2: the overtone each pipe was woken on, and its melt-drop.
    let oi = coord.x - IC_OVER;
    if (oi >= 0 && oi < IC_PIPES && live) {
      let old = icState(coord.x);
      var over = max(clamp(old.x, 0.0, 1.5) * exp(-dt * mix(2.4, 0.8, resAmt)) - 0.01 * dt, 0.0);
      var span = clamp(old.y, 0.0, 8.0);
      // Strikes of the pipes around, each arriving after its trip along the chest.
      for (var d = -5; d <= 5; d++) {
        let j = oi + d;
        if (d == 0 || j < 0 || j >= IC_PIPES) {
          continue;
        }
        let near = icState(j + 1);
        let late = near.w - abs(f32(d)) * IC_CHEST;
        let come = clamp(near.x, 0.0, 1.6) * step(0.0, late) * (1.0 - smoothstep(0.1, 0.35, late)) * pow(0.8, abs(f32(d)) - 1.0) * mix(0.45, 1.0, resAmt);
        if (come > over) {
          over = come;
          span = f32(d);
        }
      }
      // One drop at a time: a fresh strike frees it, then it falls on its own clock.
      let own = icState(oi + 1);
      var age = clamp(old.z, 0.0, 4.0);
      var off = clamp(old.w, -0.2, 0.2);
      if (age > 0.0) {
        age = select(age + dt, 0.0, age > IC_DROP);
        if (age < 0.35) {
          off = own.y;
        }
      } else if (own.w < 0.2 && own.x > 0.4) {
        age = max(dt, 0.001);
        off = own.y;
      }
      st = vec4<f32>(over, span, age, off);
    }
    // ── Idea 3: the bow. A held stroke charges every pipe it passes near.
    let bi = coord.x - IC_BOW;
    if (bi >= 0 && bi < IC_PIPES && live) {
      let old = icState(coord.x);
      var charge = max(clamp(old.x, 0.0, 1.0) * exp(-dt * 0.9) - 0.03 * dt, 0.0);
      var touch = clamp(old.y, -1.0, 1.0);
      let x = icPipeX(bi, sp);
      let travel = abs(pointer.x - s0.z) / max(dtRaw, 1e-3);
      let lo = min(s0.z, pointer.x);
      let gap = max(max(lo - x, x - max(s0.z, pointer.x)), 0.0) / sp;
      let grip = exp(-gap * gap * 1.6) * smoothstep(0.03, 0.5, travel);
      if (down && dt > 0.0 && pointer.y > IC_ROOT - icLength(bi) - 0.08 && grip > 0.02) {
        touch = select(mix(touch, pointer.y, 1.0 - exp(-dt * 14.0)), pointer.y, charge < 0.05);
        charge += max(grip - charge, 0.0) * (1.0 - exp(-dt * 16.0));
      }
      st = vec4<f32>(charge, touch, 0.0, 0.0);
    }
    textureStore(dataTextureA, coord, st);
  }

  // ── The pipes near this pixel.
  let slot = clamp(i32(round(p.x / sp + 0.5 * f32(IC_PIPES - 1))), 0, IC_PIPES - 1);
  var ice = vec3<f32>(0.0);
  var cover = 0.0;
  var glow = vec3<f32>(0.0);
  var sparks = vec3<f32>(0.0);
  var force = 0.0;
  var bodyZ = 0.0;
  var drops = vec4<f32>(0.0);   // light of the melt-drops, and how much of the air they hide
  var arcs = vec3<f32>(0.0);    // their rainbows on the pane
  for (var j = -1; j <= 1; j++) {
    let i = slot + j;
    if (i < 0 || i >= IC_PIPES) {
      continue;
    }
    let fi = f32(i);
    let st = select(vec4<f32>(0.0, 0.0, 0.0, 4.0), icState(i + 1), live);
    let energy = clamp(st.x, 0.0, 2.0);
    let since = st.w;
    let wake = select(vec4<f32>(0.0), icState(IC_OVER + i), live);
    let bow = select(vec2<f32>(0.0), icState(IC_BOW + i).xy, live);
    let len = icLength(i);
    let f = icPitch(i);
    let s = (IC_ROOT - p.y) / len;
    let sc = clamp(s, 0.0, 1.0);
    let bend = clamp(st.y, -0.2, 0.2) * sc * sc;
    let wander = 0.006 * sin(sc * 5.0 + fi * 2.1) * sc;
    let dx = p.x - icPipeX(i, sp) - bend - wander;
    let tint = icSpectrum(0.12 + 0.74 * f);

    // Body: taper, a flared root, and the ripples that real icicles grow every centimetre.
    let w0 = sp * mix(0.36, 0.27, f);
    let rp = s * len * IC_TAU / 0.031 + fi * 1.7 + 2.6 * sin(s * len * 19.0 + fi * 3.3);
    let taper = pow(max(1.0 - sc, 0.0), 0.62);
    let width = w0 * (taper * (1.0 + 0.04 * sin(rp) + 0.05 * sin(s * len * 37.0 + fi)) + 0.3 * exp(-sc * len * 40.0)) + 0.0022 * (1.0 - smoothstep(0.98, 1.0, sc));
    let tipY = IC_ROOT - len;
    let mode = 2.0 + floor(5.0 * f + 0.5);
    let anti = pow(abs(cos(sc * mode * 0.5 * IC_TAU * 0.5)), 1.6);
    let inside = (1.0 - smoothstep(width - 0.7 * px, width + 0.7 * px, abs(dx))) * step(0.0, s) * step(s, 1.0);
    if (inside > 0.0) {
      let nx = clamp(dx / max(width, 1e-4), -1.0, 1.0);
      let nz = sqrt(max(1.0 - nx * nx, 0.0));
      let ny = 0.2 * cos(rp) * nz - 0.12;
      let nrm = normalize(vec3<f32>(nx, ny, nz + 0.12));
      // The hall refracted through the ice, one offset per colour.
      let lens = nrm.xy * vec2<f32>(0.17, 0.12);
      let sep = 0.05 + 0.3 * dispAmt;
      var back = vec3<f32>(icHall(p - lens * (1.0 - sep), t).r, icHall(p - lens, t).g, icHall(p - lens * (1.0 + sep), t).b);
      back = back * 1.5 + vec3<f32>(0.006, 0.014, 0.03);
      // Cloudy core of trapped air: fine vertical threads.
      let threads = icNoise(vec2<f32>(dx * 900.0 / (1.0 + 2.0 * sc) + fi * 9.0, s * len * 34.0)) * icNoise(vec2<f32>(dx * 260.0, s * len * 9.0 + fi * 3.0));
      let core = exp(-nx * nx * 6.0) * (0.35 + 1.3 * threads);
      back += vec3<f32>(0.16, 0.24, 0.36) * core * mix(0.12, 1.0, frostAmt);

      // Internal spectrum: sorted across the pipe, folded by the ripples, gathered at the antinodes.
      let fold = 0.5 + 0.42 * nx + 0.055 * sin(rp) + 0.3 * (icNoise(vec2<f32>(s * len * 13.0 + fi * 5.0, nx * 1.6 + t * 0.12)) - 0.5);
      let wide = mix(0.35, 1.25, dispAmt);
      let spec = icSpectrum(0.5 + (fold - 0.5) * wide + (f - 0.5) * (1.0 - dispAmt) * 0.7);
      let ring = 0.72 + 0.28 * sin(t * (7.0 + 9.0 * f) + s * 9.0);
      let lit = energy * (0.2 + 0.95 * anti * ring);
      back += spec * lit * mix(0.5, 1.15, dispAmt) * (0.35 + 0.75 * nz);
      back += mix(tint, vec3<f32>(1.0), 0.45) * energy * exp(-nx * nx * 9.0) * anti * 0.4;
      // The strike runs from root to tip as one bright front, trailing its colours.
      let run = s - since * (1.5 + 0.8 * f);
      let front = exp(-run * run * 260.0) + 0.5 * exp(run * 9.0) * step(run, 0.0);
      let trail = icSpectrum(clamp(-run * 2.6, 0.0, 1.0));
      back += (vec3<f32>(1.0) * exp(-run * run * 500.0) + trail * front) * exp(-since * 1.6) * min(energy, 1.5) * 0.85;

      // ── Idea 1: the partial this pipe was woken on. More nodes than its own mode, and
      // the colour of the pipe that struck it.
      if (wake.x > 0.0) {
        let far = abs(wake.y);
        let who = clamp(i + i32(round(wake.y)), 0, IC_PIPES - 1);
        let partial = mode + 2.0 + 2.0 * far;
        let node = pow(abs(cos(sc * partial * 0.5 * IC_TAU * 0.5)), 5.0);
        let hum = 0.7 + 0.3 * sin(t * (13.0 + 3.0 * far) + fi * 1.9);
        let caller = icSpectrum(0.12 + 0.74 * icPitch(who));
        back += mix(caller, vec3<f32>(0.85, 0.95, 1.0), 0.3) * wake.x * node * hum * (0.25 + 0.75 * nz) * 0.95;
      }

      // ── Idea 3: friction bands creep up and down the ice from where the bow touched.
      if (bow.x > 0.0) {
        let up = p.y - bow.y;
        let reach = exp(-abs(up) / mix(0.05, 0.15, resAmt));
        let slip = 0.5 + 0.5 * sin(abs(up) * 330.0 - t * 15.0 + nx * 1.6 + fi * 0.8);
        let sheen = icSpectrum(fract(0.5 + 0.5 * sin(abs(up) * 21.0 - t * 1.7 + nx * mix(0.4, 1.3, dispAmt))));
        back += (sheen * 0.95 + 0.25) * bow.x * reach * slip * slip * slip * (0.35 + 0.75 * nz) * 1.15;
        back += vec3<f32>(0.9, 0.97, 1.0) * bow.x * exp(-up * up / 0.00002) * 0.8;
      }

      // Surface: rim light, two long highlights, and a warm one from the candles below.
      let fres = pow(1.0 - nz, 3.0);
      back += vec3<f32>(0.24, 0.42, 0.72) * fres * (0.5 + 0.7 * energy);
      let key = pow(max(dot(nrm, normalize(vec3<f32>(-0.55, 0.35, 0.75))), 0.0), 60.0);
      let side = pow(max(dot(nrm, normalize(vec3<f32>(0.72, 0.1, 0.66))), 0.0), 90.0);
      let warm = pow(max(dot(nrm, normalize(vec3<f32>(0.35, -0.55, 0.75))), 0.0), 40.0);
      back += vec3<f32>(0.9, 0.97, 1.0) * (key * 1.1 + side * 0.4) + vec3<f32>(1.0, 0.55, 0.22) * warm * 0.35;
      // Rime climbs down from the root.
      let rime = smoothstep(0.4, 1.0, 0.3 * icNoise(p * 90.0) + 0.2 * icNoise(p * 210.0) + 0.8 * exp(-s * len * mix(30.0, 9.0, frostAmt))) * frostAmt;
      back = mix(back, vec3<f32>(0.34, 0.45, 0.6) * (0.6 + 0.6 * nz) + tint * energy * 0.2, rime * 0.8);
      ice = mix(ice, back, inside);
      cover = max(cover, inside * clamp(0.62 + 0.3 * fres + 0.35 * core * frostAmt + 0.2 * energy, 0.0, 1.0));
      bodyZ = max(bodyZ, inside * (0.55 + 0.3 * nz));
    }

    // Light leaking into the air, and the force on the pane.
    let away = max(abs(dx) - width, 0.0);
    let along = smoothstep(-0.05, 0.04, s) * (1.0 - smoothstep(0.95, 1.25, s));
    glow += mix(tint, IC_BLUE, 0.35) * energy * along * exp(-away / 0.018) * (0.05 + 0.13 * anti);
    let om = 11.0 + 13.0 * f;
    force += energy * anti * along * exp(-away * away / 0.00012) * sin(t * om + fi);

    // The bow's own line of light, just off the ice.
    if (bow.x > 0.0) {
      let up = p.y - bow.y;
      glow += IC_BLUE * bow.x * exp(-up * up / 0.00001) * exp(-away / (0.3 * sp)) * 0.4;
    }

    // ── Idea 2: the melt-drop, a lens that turns the hall over, and the arc it throws.
    if (wake.z > 0.0) {
      let fit = min(sp / 0.105, 1.0);
      let swell = smoothstep(0.0, 0.35, wake.z);
      let rd = 0.0115 * fit * mix(0.75, 1.2, sparkAmt) * swell;
      // It wobbles between long and flat as it lets go.
      let wob = 0.2 * exp(-wake.z * 1.6) * sin(wake.z * 26.0);
      let at = vec2<f32>(icPipeX(i, sp) + wake.w + 0.006 * sin(5.0 + fi * 2.1), IC_ROOT - len + icFall(wake.z));
      let q = p - at;
      let gone = 1.0 - smoothstep(IC_DROP - 0.4, IC_DROP, wake.z);
      let e = q / max(rd * vec2<f32>(1.0 - wob, 1.0 + wob), vec2<f32>(1e-5));
      let r1 = length(e);
      let soft = px / max(rd, px);
      let m = (1.0 - smoothstep(1.0 - soft, 1.0 + soft, r1)) * gone * smoothstep(0.0, 0.1, wake.z);
      if (m > 0.0) {
        let bulge = 0.10 + 0.16 * r1 * r1;
        let split = 0.05 + 0.14 * dispAmt;
        var inner = vec3<f32>(icHall(at - e * bulge * (1.0 - split), t).r, icHall(at - e * bulge, t).g, icHall(at - e * bulge * (1.0 + split), t).b) * 2.6;
        inner += icSpectrum(clamp(0.5 - 0.55 * e.y, 0.0, 1.0)) * smoothstep(0.45, 0.95, r1) * 0.35 * (0.4 + energy);
        inner += vec3<f32>(0.25, 0.4, 0.62) * smoothstep(0.7, 1.0, r1) * 0.6;
        let hot = e - vec2<f32>(-0.36, 0.42);
        inner += vec3<f32>(1.0, 0.98, 0.94) * (1.7 * exp(-dot(hot, hot) / 0.035) + 0.3 * exp(-dot(e + vec2<f32>(-0.4, 0.45), e + vec2<f32>(-0.4, 0.45)) / 0.05));
        drops = mix(drops, vec4<f32>(inner, 1.0), m);
      }
      // The bow opposite the lamp: red outside, violet inside, as in rain.
      let rr = length(q) / fit;
      let band = (0.06 - rr) / 0.026;
      if (band > -0.3 && band < 1.4) {
        let side = smoothstep(0.35, 1.0, dot(q / max(length(q), 1e-4), vec2<f32>(0.8, -0.6)));
        arcs += icSpectrum(clamp(band, -0.3, 1.4)) * side * gone * swell * smoothstep(0.3, 0.6, wake.z) * mix(0.12, 0.4, dispAmt);
      }
    }

    // Melt sparks: a drop gathers at the tip, breaks, and scatters light as it falls.
    let tip = vec2<f32>(icPipeX(i, sp) + clamp(st.y, -0.2, 0.2) + 0.006 * sin(5.0 + fi * 2.1), tipY);
    let td = p - tip;
    if (abs(td.x) < sp * 1.4 && td.y < 0.12) {
      let hot = smoothstep(0.12, 0.9, energy);
      for (var m = 0; m < 5; m++) {
        let fm = f32(m);
        let h1 = icHash(vec2<f32>(fi * 7.0 + fm, 1.9));
        let cyc = t * (0.55 + 0.35 * h1) + h1 * 7.0 + fm * 0.2;
        let ph = fract(cyc);
        let h2 = icHash(vec2<f32>(floor(cyc), fi * 5.0 + fm));
        let vx = (h2 - 0.5) * 0.16;
        let up = 0.13 * h1;
        let pos = vec2<f32>(vx * ph, up * ph - 0.42 * ph * ph);
        let q = td - pos;
        let r2 = dot(q, q);
        let size = max(0.0019 * (1.0 - 0.5 * ph), px * 0.7);
        let twinkle = 0.45 + 0.55 * pow(0.5 + 0.5 * sin(t * 13.0 * (0.6 + h2) + fm * 9.0), 2.0);
        let show = step(h1, 0.15 + 0.95 * sparkAmt) * hot * sqrt(1.0 - ph) * smoothstep(0.0, 0.05, ph);
        let cc = mix(vec3<f32>(1.0, 0.94, 0.82), icSpectrum(0.1 + 0.8 * h2), 0.6);
        sparks += cc * show * twinkle * (exp(-r2 / (size * size)) * 2.2 + 0.09 * exp(-sqrt(r2) / 0.006)
                + 0.5 * exp(-abs(q.y) / (0.6 * px + 0.0003)) * exp(-abs(q.x) / 0.007));
      }
      // The hanging drop itself.
      let dd = length(td + vec2<f32>(0.0, 0.001)) / 0.0045;
      sparks += (vec3<f32>(0.3, 0.42, 0.6) + mix(tint, vec3<f32>(1.0), 0.5) * energy * 1.6) * exp(-dd * dd) * 0.9;
    }
  }

  // ── The frost pane: a damped wave field, driven at the pipes.
  let stride = max(i32(round(dimsF.y / 270.0)), 1);
  let here = select(vec4<f32>(0.0), icPane(coord, dimsI), live);
  let e1 = icPane(coord + vec2<i32>(stride, 0), dimsI).r;
  let w1 = icPane(coord - vec2<i32>(stride, 0), dimsI).r;
  let n1 = icPane(coord + vec2<i32>(0, stride), dimsI).r;
  let s1 = icPane(coord - vec2<i32>(0, stride), dimsI).r;
  let mean = select(0.0, 0.25 * (e1 + w1 + n1 + s1), live);
  var paneV = clamp(here.g, -1.0, 1.0) + 0.42 * (mean - here.r) + force * mix(0.02, 0.06, resAmt) * min(dt * 30.0, 2.0);
  paneV *= mix(0.95, 0.984, resAmt);
  var paneH = clamp((here.r + paneV) * 0.996, -1.0, 1.0);
  paneV = select(paneV, 0.0, abs(paneV) < 1e-5);
  let shake = abs(paneH);
  // ── Idea 4: the rose window. Each click freezes one outward on the pane; its twelve panes
  // take the colours of the pipes, and shine as far as those pipes are ringing.
  var rose = vec3<f32>(0.0);
  var lead = 0.0;
  for (var k = 0u; k < min(nClicks, 2u); k++) {
    let ri = nClicks - 1u - k;
    let start = u.ripples[ri].z;
    let age = t - start;
    if (start <= 0.0 || age < 0.0 || age > 5.0) {
      continue;
    }
    let q = p - (genRippleUv(ri) - 0.5) * vec2<f32>(aspect, 1.0);
    let r = length(q) / 0.30;
    let grown = 1.08 * (1.0 - exp(-age * 1.9));
    if (r > min(grown, 1.04) + 0.05) {
      continue;
    }
    let turn = atan2(q.y, q.x) / IC_TAU + 0.5;
    let cell = turn * 12.0;
    let id = i32(floor(cell)) % 12;
    let th = (fract(cell) - 0.5) * IC_TAU / 12.0;
    let w = r * vec2<f32>(cos(th), sin(th));   // folded into one petal, axis along x
    let lw = 0.006;
    let pw = px / 0.30;
    // Hub, mullions, a round light at the end of every petal, and the outer ring.
    let mull = r * sin(IC_TAU / 24.0 - abs(th));
    let eye = length(w - vec2<f32>(0.80, 0.0)) - 0.165;
    let hub = r - 0.2;
    var bars = max(icLine(hub, lw, pw), icLine(r - 0.99, lw * 1.6, pw));
    bars = max(bars, icLine(mull, lw * 0.8, pw) * step(0.2, r) * step(r, 0.99));
    bars = max(bars, icLine(eye, lw, pw) * step(r, 0.99));
    bars = max(bars, icLine(length(w - vec2<f32>(0.42, 0.0)) - 0.09, lw * 0.8, pw));
    let edge = r - grown + 0.05 * icNoise(q * 60.0);
    let ice1 = 1.0 - smoothstep(-0.05, 0.02, edge);
    let fade = 1.0 - smoothstep(2.4, 5.0, age);
    // Petal n belongs to a pipe left or right of the centre, so a chord lights a pattern.
    let pipe = clamp(IC_PIPES / 2 + (id - 6) + select(0, 1, id >= 6), 0, IC_PIPES - 1);
    let sing = select(0.0, clamp(icState(pipe + 1).x, 0.0, 1.6), live);
    let glass = icSpectrum(0.12 + 0.74 * select(icPitch(pipe), 0.95 - icPitch(pipe) * 0.8, eye < 0.0));
    let inside = step(r, 0.99) * (1.0 - bars) * mix(0.55, 1.0, step(eye, 0.0)) * select(0.7, 1.0, hub > 0.0);
    rose += (glass * inside * (0.05 + 0.34 * sing) * (0.55 + 0.45 * icNoise(q * 34.0)) + vec3<f32>(0.5, 0.74, 1.0) * bars * 0.5
           + vec3<f32>(0.85, 0.95, 1.0) * exp(-edge * edge / 0.0009) * exp(-age * 1.1) * 0.5 * step(r, 1.04)) * ice1 * fade;
    lead = max(lead, bars * ice1 * fade);
  }

  let laid0 = clamp(here.b + (clamp(shake * 5.0, 0.0, 1.0) - here.b) * select(0.006, 0.05, shake * 5.0 > here.b), 0.0, 1.0);
  let laid = max(laid0, min(laid0 + lead * 1.6 * dt, 0.9));
  let grad = select(vec2<f32>(0.0), vec2<f32>(e1 - w1, n1 - s1), live) * 6.0;

  // ── Picture. The pane bends the hall a little and catches light on its crests.
  var col = icHall(p + clamp(grad, vec2<f32>(-0.5), vec2<f32>(0.5)) * 0.05, t);
  let crest = clamp(dot(grad, vec2<f32>(-0.6, 0.8)), 0.0, 1.5);
  let feather = 0.08 + 0.62 * icFern(p + grad * 0.01);
  col += IC_BLUE * (crest * 0.16 + max(paneH, 0.0) * 0.3);
  let edgeFrost = smoothstep(0.55, 1.05, length(p / vec2<f32>(aspect, 1.0)) * 1.55 + 0.35 * (icNoise(p * 11.0) - 0.5));
  col += vec3<f32>(0.3, 0.46, 0.72) * feather * (laid * (0.25 + 0.7 * frostAmt) + edgeFrost * 0.4 * frostAmt);
  let glitter = icHash(floor((p + 3.0) * 210.0));
  col += vec3<f32>(0.8, 0.92, 1.0) * step(0.985, glitter) * laid * (0.25 + 0.75 * pow(0.5 + 0.5 * sin(t * 2.3 + glitter * 900.0), 6.0)) * 0.55;
  col += rose + arcs;
  col += glow;

  // Under the wind-chest the ice hangs in shadow.
  let shade = mix(0.45, 1.0, smoothstep(0.0, 0.08, IC_ROOT - p.y));
  col = mix(col, ice, step(0.001, cover) * clamp(cover * 1.5, 0.0, 1.0)) * mix(1.0, shade, step(p.y, IC_ROOT));

  // ── Wind-chest: a gilded rail that carries the pipes, with snow on top.
  let snowLine = IC_ROOT + 0.078 + 0.014 * sin(p.x * 7.0 + 1.0) + 0.012 * icNoise(vec2<f32>(p.x * 16.0, 3.0));
  if (p.y > IC_ROOT - 0.012) {
    let y = (p.y - IC_ROOT) / 0.078;
    let own = select(0.0, clamp(icState(slot + 1).x, 0.0, 2.0), live);
    let ownTint = icSpectrum(0.12 + 0.74 * icPitch(slot));
    let lx = (p.x - icPipeX(slot, sp)) / sp;
    let onRail = smoothstep(-0.5 * px, 0.5 * px, p.y - IC_ROOT + 0.006 * smoothstep(0.42, 0.3, abs(lx)));
    // Moulding profile gives the normal, small arches above each pipe the carving.
    let wave = sin(clamp(y, 0.0, 1.0) * IC_TAU * 1.5);
    let arch = abs(length(vec2<f32>(lx * sp, p.y - IC_ROOT - 0.012)) - 0.27 * sp);
    let carve = icLine(arch, 0.0016, px);
    let nr = normalize(vec3<f32>(0.0, wave * 0.8, 1.0));
    let gild = pow(max(dot(nr, normalize(vec3<f32>(-0.2, -0.45, 0.85))), 0.0), 14.0);
    var rail = vec3<f32>(0.035, 0.02, 0.014) + vec3<f32>(0.62, 0.32, 0.09) * (0.12 + 0.55 * gild) * (0.6 + 0.4 * icNoise(vec2<f32>(p.x * 60.0, p.y * 200.0)));
    rail = mix(rail, vec3<f32>(0.85, 0.5, 0.17) * 0.5, carve * 0.8);
    // The strikes themselves, running along the chest from pipe to pipe.
    if (live) {
      var hum = vec3<f32>(0.0);
      for (var j = 0; j < IC_PIPES; j++) {
        let sj = icState(j + 1);
        if (sj.w < 0.6 && sj.x > 0.0) {
          let ahead = (abs(p.x - icPipeX(j, sp)) / sp - sj.w / IC_CHEST) / 0.55;
          hum += icSpectrum(0.12 + 0.74 * icPitch(j)) * exp(-ahead * ahead) * min(sj.x, 1.5) * (1.0 - smoothstep(0.2, 0.6, sj.w));
        }
      }
      rail += hum * (0.35 + 0.65 * gild) * 0.7;
    }
    rail += mix(ownTint, vec3<f32>(1.0, 0.9, 0.7), 0.4) * own * exp(-abs(lx) * 5.0) * exp(-max(y, 0.0) * 2.4) * 0.4;
    let snowMask = smoothstep(-0.004, 0.004, p.y - snowLine + 0.022);
    let bank = icNoise(p * vec2<f32>(24.0, 60.0));
    let snow = mix(vec3<f32>(0.13, 0.2, 0.36), vec3<f32>(0.42, 0.54, 0.74), smoothstep(-0.02, 0.05, p.y - snowLine + 0.022) * (0.7 + 0.4 * bank))
             + vec3<f32>(0.8, 0.9, 1.0) * step(0.982, icHash(floor((p + 5.0) * 300.0))) * 0.35;
    let top = mix(rail, snow, snowMask);
    col = mix(col, top, onRail);
    cover = max(cover, onRail);
    bodyZ = mix(bodyZ, 0.7 + 0.1 * snowMask, onRail);
  }
  if (drops.a > 0.0) {
    col = mix(col, drops.rgb, drops.a * 0.92);
    cover = max(cover, drops.a * 0.8);
    bodyZ = max(bodyZ, drops.a * 0.8);
  }
  col += sparks;

  // ── Display.
  let hdr = min(col, vec3<f32>(6.0));
  let rgb = icAces(hdr * 1.05);
  let lum = dot(rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
  let alpha = clamp(max(cover, 0.3 + 1.5 * lum), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(rgb, alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(max(bodyZ, 0.08 + 0.1 * laid), 0.0, 1.0), 0.0, 0.0, 0.0));
  if (coord.y > 0) {
    textureStore(dataTextureA, coord, vec4<f32>(paneH, paneV, laid, 0.0));
  }
}
