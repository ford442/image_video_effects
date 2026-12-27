// ═══════════════════════════════════════════════════════════════════
//  WoF Screen Door Moiré
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-26
//  Upgraded: 2026-12-26
//  Helpers: _wof.wgsl (docs/WOF_HELPERS.md), _gen_pointer.wgsl
//  Ideas: a woven porch screen and its own reflection a finger behind it,
//         so the moiré is the true phase difference of two meshes and
//         parallax slides it; four-point stars along the wires from
//         every highlight in the footage, with diffraction orders that
//         split by wavelength; backyard lasers that pass the mesh and
//         leave ghost orders beside them; a click that fires the full
//         two-dimensional diffraction pattern of the mesh.
//         Second pass: a third mesh beating against the first in amber;
//         tears that gape and leak porch light; a door that swings on its
//         hinges when shoved; a knot flash that runs out from the click
//  A packing: rgb = star light gathered from footage highlights (raw,
//             linear, pre-ACES, capped at 4), a = 1; texel (0,0) =
//             (pointer x, pointer y, hold, 1 + latch); texel (1,0) =
//             (door swing, swing speed, eased mids, eased bass)
// ═══════════════════════════════════════════════════════════════════
//
//  Sliders:
//    p1 Mesh           how solid the screen reads
//    p2 Spike Length   reach and strength of the cross-stars
//    p3 Moiré Shimmer  brightness of the interference bands
//    p4 Face Radius    face guard from _wof.wgsl, default 0 = off
//  Pointer: parallax across the two meshes; hold presses a dent into the
//  screen and the bands curl into rings around it. A quick sweep shoves
//  the door, and the bands race and ring down.
//  Click: chromatic diffraction flash, the drop, and a knot flash weighted
//  by bass, mids and treble. A softer drop swells the stars at 0.7 of
//  every 10 s segment.
//  Audio: bass lengthens the spikes and opens the tears, mids slide the
//  bands and bring in the third mesh, treble shimmers the bands. The
//  second-pass ideas are all zero in silence with the pointer at rest.
//  No picture bound: a stand-in yard seen from the porch.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"
#include "_gen_pointer.wgsl"

const DOOR_CYAN = vec3<f32>(0.06, 0.88, 1.0);
const DOOR_MAGENTA = vec3<f32>(1.0, 0.1, 0.72);
const DOOR_PORCH = vec3<f32>(1.0, 0.6, 0.24);
// Relative wavelength of the red, green and blue channels.
const DOOR_LAMBDA = vec3<f32>(1.2, 1.0, 0.82);
const HIST_CAP = 4.0;
const MESH_ROLL = 0.05;

const TAU = 6.2831853;

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn acesFilm(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Integer hash of a lattice cell; safe for negative cells.
fn hash21(p: vec2<f32>) -> f32 {
  let q = bitcast<vec2<u32>>(vec2<i32>(floor(p)));
  var h = (q.x * 1597334677u) ^ (q.y * 3812015801u);
  h = (h ^ (h >> 15u)) * 2246822519u;
  h = (h ^ (h >> 13u)) * 3266489917u;
  return f32((h ^ (h >> 16u)) >> 8u) / 16777216.0;
}

fn vnoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = p - i;
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn sdCapsule(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>, r: f32) -> f32 {
  let pa = p - a;
  let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

fn sdBox(p: vec2<f32>, h: vec2<f32>) -> f32 {
  let q = abs(p) - h;
  return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0);
}

fn sampleSrc(scr: vec2<f32>) -> vec3<f32> {
  return textureSampleLevel(readTexture, u_sampler, clamp(scr, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
}

// Is a picture bound? Mean luma of a 4 x 4 grid of taps (0 with no source).
fn sourceProbe() -> f32 {
  var s = 0.0;
  for (var i = 0; i < 16; i++) {
    s += luma(sampleSrc(vec2<f32>(0.14 + 0.24 * f32(i % 4), 0.14 + 0.24 * f32(i / 4))));
  }
  return s / 16.0;
}

// Exact feedback load. The state texel holds no light.
fn histAt(c: vec2<i32>, dims: vec2<i32>) -> vec3<f32> {
  let q = clamp(c, vec2<i32>(0), dims - vec2<i32>(1));
  if (q.y == 0 && q.x < 2) {
    return vec3<f32>(0.0);
  }
  return clamp(textureLoad(dataTextureC, q, 0).rgb, vec3<f32>(0.0), vec3<f32>(HIST_CAP));
}

// Bilinear feedback at a fractional storage pixel, from four exact loads.
fn histLerp(px: vec2<f32>, dims: vec2<i32>) -> vec3<f32> {
  let b = px - 0.5;
  let i = vec2<i32>(floor(b));
  let f = b - floor(b);
  return mix(mix(histAt(i, dims), histAt(i + vec2<i32>(1, 0), dims), f.x),
             mix(histAt(i + vec2<i32>(0, 1), dims), histAt(i + vec2<i32>(1, 1), dims), f.x), f.y);
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * p.x + s * p.y, c * p.y - s * p.x);
}

fn yardView(scr: vec2<f32>, aspect: f32, t: f32, pxH: f32) -> vec3<f32> {
  let p = scr * vec2<f32>(aspect, 1.0);
  let cx = 0.5 * aspect;
  var col = mix(vec3<f32>(0.01, 0.014, 0.05), vec3<f32>(0.06, 0.035, 0.09), smoothstep(0.0, 0.6, scr.y));
  let sc = p * 90.0;
  let star = hash21(sc);
  let sd = fract(sc) - 0.5;
  col += vec3<f32>(0.6, 0.7, 0.9) * step(0.985, star) * exp(-dot(sd, sd) * 30.0) * (1.0 - smoothstep(0.2, 0.42, scr.y));
  // The neighbours' house across the yard.
  let q = p - vec2<f32>(cx - 0.22, 0.5);
  let roof = -0.14 + max(abs(q.x) - 0.03, 0.0) * 0.55;
  let house = smoothstep(roof - pxH, roof + pxH, q.y) * (1.0 - smoothstep(0.23, 0.23 + pxH, abs(q.x)));
  col = mix(col, vec3<f32>(0.02, 0.018, 0.032), house);
  for (var k = 0; k < 2; k++) {
    let w = 1.0 - smoothstep(0.0, 0.003, sdBox(q - vec2<f32>(-0.09 + 0.17 * f32(k), 0.03), vec2<f32>(0.03, 0.035)));
    col = mix(col, vec3<f32>(0.6, 0.34, 0.1) * (1.0 - 0.6 * f32(k)), w);
  }
  // Hedge, lawn, path to the porch.
  let hedge = 0.57 + 0.03 * vnoise(vec2<f32>(p.x * 14.0, 2.0)) + 0.01 * vnoise(vec2<f32>(p.x * 60.0, 5.0));
  col = mix(col, vec3<f32>(0.01, 0.022, 0.016), smoothstep(hedge - pxH, hedge + pxH, scr.y));
  let lawn = smoothstep(0.7 - pxH, 0.7 + pxH, scr.y);
  col = mix(col, vec3<f32>(0.015, 0.045, 0.028) * (0.55 + 0.9 * vnoise(vec2<f32>(p.x * 150.0, scr.y * 34.0))), lawn);
  let path = smoothstep(0.0, 0.01, (scr.y - 0.7) * 0.5 + 0.03 - abs(p.x - cx - 0.1)) * lawn;
  col = mix(col, vec3<f32>(0.07, 0.055, 0.05), path);
  // Someone standing in the yard, looking at the door.
  let b = p - vec2<f32>(cx + 0.14 + 0.004 * sin(t * 0.8), 0.86);
  var d = length(b - vec2<f32>(0.0, -0.43)) - 0.045;
  d = min(d, sdCapsule(b, vec2<f32>(0.0, -0.33), vec2<f32>(0.0, -0.19), 0.056));
  d = min(d, sdCapsule(b, vec2<f32>(-0.024, -0.15), vec2<f32>(-0.03, 0.0), 0.024));
  d = min(d, sdCapsule(b, vec2<f32>(0.024, -0.15), vec2<f32>(0.03, 0.0), 0.024));
  return mix(col, vec3<f32>(0.008, 0.008, 0.015), 1.0 - smoothstep(0.0, 0.003, d));
}

// Wire coverage of a square mesh at phase ph (1 unit = one opening).
fn wires(ph: vec2<f32>, halfW: f32, aa: f32) -> f32 {
  let d = 0.5 - abs(fract(ph) - 0.5);
  let w = vec2<f32>(1.0) - smoothstep(vec2<f32>(halfW - aa), vec2<f32>(halfW + aa), d);
  return max(w.x, w.y);
}

// Four-point diffraction star around a point source. rel is in mesh axes.
fn meshStar(rel: vec2<f32>, len: f32, thin: f32) -> vec3<f32> {
  let a = abs(rel);
  let reach = DOOR_LAMBDA * len;
  let alongX = exp(-a.x / reach) * exp(-a.y * a.y / (thin * thin));
  let alongY = exp(-a.y / reach) * exp(-a.x * a.x / (thin * thin));
  // Diffraction orders bead the arms, wider apart in red than in blue.
  let step3 = DOOR_LAMBDA * 0.021;
  let beadX = 0.4 + 0.6 * pow(0.5 + 0.5 * cos(TAU * a.x / step3), vec3<f32>(2.0));
  let beadY = 0.4 + 0.6 * pow(0.5 + 0.5 * cos(TAU * a.y / step3), vec3<f32>(2.0));
  let core = exp(-dot(rel, rel) / 0.00005);
  return alongX * beadX + alongY * beadY + vec3<f32>(core * 1.5);
}

// A beam from o along angle a, with the ghost orders the mesh adds.
fn meshBeam(p: vec2<f32>, o: vec2<f32>, a: f32, width: f32) -> f32 {
  let rel = p - o;
  let dir = vec2<f32>(cos(a), sin(a));
  let along = dot(rel, dir);
  let side = abs(rel.x * dir.y - rel.y * dir.x);
  var v = exp(-side * side / (width * width)) + 0.1 * exp(-side / (width * 8.0));
  let g1 = side - 0.017;
  let g2 = side - 0.034;
  v += 0.2 * exp(-g1 * g1 / (width * width)) + 0.08 * exp(-g2 * g2 / (width * width));
  return v * smoothstep(0.0, 0.02, along) * exp(-0.45 * max(along, 0.0));
}

fn highlight(scr: vec2<f32>) -> vec3<f32> {
  if (any(scr < vec2<f32>(0.0)) || any(scr > vec2<f32>(1.0))) {
    return vec3<f32>(0.0);
  }
  let c = sampleSrc(scr);
  return c * smoothstep(0.62, 0.95, max(c.r, max(c.g, c.b)));
}

// One tear along the wires, centred on c. x = hole, y = frayed strands in
// it, z = distance outside its edge, in heights.
fn tear(p: vec2<f32>, c: vec2<f32>, ang: f32, gape: f32, pitch: f32, seed: f32) -> vec3<f32> {
  let q = rot2(p - c, MESH_ROLL + ang);
  let halfL = 0.06 + 0.05 * gape;
  let lens = max(1.0 - q.x * q.x / (halfL * halfL), 0.0);
  // The edge steps from wire to wire.
  let wireId = floor(q.x / pitch);
  let bite = pitch * 1.6 * (hash21(vec2<f32>(wireId, seed)) - 0.5) * gape;
  let halfH = 0.05 * gape * lens;
  let d = abs(q.y) - halfH - bite * lens;
  let hole = (1.0 - smoothstep(-0.35 * pitch, 0.35 * pitch, d)) * step(1e-4, halfH);
  // Cut wires reach into the hole and curl over.
  let r = hash21(vec2<f32>(wireId, seed + 7.0 + sign(q.y)));
  let depth = max(-d, 0.0) / pitch;
  let reach = (0.3 + 4.2 * r * r) * gape;
  let bent = fract(q.x / pitch) - 0.5 - (r - 0.5) * 0.22 * depth * depth;
  let strand = (1.0 - smoothstep(0.12, 0.26, abs(bent))) * (1.0 - smoothstep(reach - 0.4, reach, depth)) * hole;
  return vec3<f32>(hole, strand, max(length(vec2<f32>(max(abs(q.x) - halfL, 0.0), max(abs(q.y) - halfH, 0.0))), 0.0));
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
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.5);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.5);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.5);

  // ── State texel (0,0): eased pointer, hold ease, 1 + picture latch. The
  // latch rides out black frames in a clip so the stand-in never flashes in.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let inited = st.w > 0.99 && st.w < 2.01;
  let mean = sourceProbe();
  let latch = select(0.0, st.w - 1.0, inited);
  let seen = select(max(latch - 0.011, 0.0), 1.0, mean > 0.006);
  let hasSource = seen > 0.005;

  // scr is screen uv, y = 0 at the top. Storage row 0 is the top with a
  // picture bound and the bottom in the generator stage. The helpers return
  // the generator's storage uv, so one genFlipY brings them to scr.
  let sgn = select(-1.0, 1.0, hasSource);
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));
  let p = scr * asp;
  let down = u.zoom_config.w > 0.5;
  let ptrRaw = clamp(genFlipY(genPointerUv()), vec2<f32>(0.0), vec2<f32>(1.0));
  let ptrUv = mix(select(ptrRaw, st.xy, inited), ptrRaw, 0.16);
  let ptr = ptrUv * asp;
  let hold = mix(select(0.0, clamp(st.z, 0.0, 1.0), inited), select(0.0, 1.0, down), 0.1);
  let clicks = min(u32(u.config.y), 50u);

  // Texel (1,0): the door's swing on its spring, eased mids and bass. All
  // four settle to exactly zero, so a still, silent preset never moves.
  let st1 = select(vec4<f32>(0.0), textureLoad(dataTextureC, vec2<i32>(1, 0), 0), inited);
  let lag = select(0.0, ptrRaw.x - st.x, inited);
  let shove = lag * smoothstep(0.004, 0.03, abs(lag));
  let speed = clamp(st1.y * 0.955 - 0.013 * st1.x + 0.022 * shove, -0.2, 0.2);
  let swung = clamp(st1.x + speed, -1.2, 1.2);
  let moving = abs(swung) + 8.0 * abs(speed) > 0.006;
  let swing = select(0.0, swung, moving);
  let easedM = mix(clamp(st1.z, 0.0, 1.5), mids, select(0.05, 0.25, mids > st1.z));
  let midsE = select(0.0, easedM, easedM > 0.004);
  let easedB = mix(clamp(st1.w, 0.0, 1.5), bass, select(0.06, 0.35, bass > st1.w));
  let bassE = select(0.0, easedB, easedB > 0.004);

  let meshAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let spikeAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let moireAmt = clamp(u.zoom_params.z, 0.0, 1.0);

  // ── Drop: a click flashes the diffraction pattern; the segment swells.
  let hit = dropFromClicks(t, 0.03, 1.0);
  let swell = segmentDrop(segmentPhase(t, SEGMENT_10S, 0.0), 0.7, SEGMENT_10S, 0.3, 1.6);
  let drop = clamp(max(hit, 0.6 * swell), 0.0, 1.0);

  // ── The screen: it breathes on its frame and dents under a held pointer.
  let ctr = vec2<f32>(0.5 * aspect, 0.5);
  let toPtr = p - ptr;
  let press = hold * exp(-dot(toPtr, toPtr) / 0.022);
  let breath = 0.0035 * sin(t * 0.55) * sin(scr.x * TAU * 0.5) * sin(scr.y * TAU * 0.5);
  let m = rot2(p - ctr, MESH_ROLL);
  let sag = m * breath + rot2(toPtr, MESH_ROLL) * press * 0.1;
  let pitch = max(1.0 / 118.0, 5.5 * pxH);
  let ph1 = (m - sag) / pitch;
  // The reflected mesh sits a finger behind: a hair coarser, a hair turned.
  let parallax = (ptrUv - 0.5) * vec2<f32>(3.2, 2.4);
  let drift = vec2<f32>(0.11 * t, 0.07 * t) + vec2<f32>(0.45, -0.3) * mids;
  // Hinge swing: the hinges are on the left, so the far edge travels most.
  let hinge = vec2<f32>(swing * scr.x * 8.0, swing * (scr.y - 0.5) * scr.x * 3.5);
  let ph2 = rot2(m, 0.04) * 0.955 / pitch + parallax + drift + hinge;
  let aa = clamp(0.6 * pxH / pitch, 0.02, 0.25);
  var wire = wires(ph1, 0.13, aa);
  var back = wires(ph2, 0.1, aa);

  // ── Moiré: the phase difference of the two meshes, one set per axis.
  let diff = ph1 - ph2;
  let shim = 0.12 * treble * sin(t * 5.0 + 9.0 * (diff.x - diff.y));
  let tint = (DOOR_LAMBDA - 1.0) * 0.3;
  let bx = 0.5 + 0.5 * cos(TAU * (diff.x + tint + shim));
  let by = 0.5 + 0.5 * cos(TAU * (diff.y + tint - shim));
  var bands = pow(bx, vec3<f32>(9.0)) * 0.8 + pow(by, vec3<f32>(9.0)) * 0.8 + pow(bx * by, vec3<f32>(3.0)) * 0.7;

  // ── Third mesh: the storm door's screen, turned the other way. Its beat
  // with the first mesh is finer; where both beats agree a slow swell shows.
  let third = smoothstep(0.05, 0.6, midsE);
  var amber = vec3<f32>(0.0);
  if (third > 0.0) {
    let ph3 = rot2(m, -0.052) * 1.034 / pitch - parallax * 0.7 - vec2<f32>(0.05, -0.04) * t + hinge * 1.7;
    let d3 = ph1 - ph3;
    let b3 = pow(vec2<f32>(0.5) + 0.5 * cos(TAU * d3), vec2<f32>(7.0));
    let fine = b3.x + b3.y;
    let agree = min(luma(bands), 1.2) * fine;
    amber = (DOOR_PORCH * fine * 0.55 + vec3<f32>(1.0, 0.86, 0.62) * agree * 0.9) * third;
    back = max(back, wires(ph3, 0.09, aa) * third * 0.8);
  }

  // ── Torn gaps: three tears, clear of the middle, gape with the bass.
  let gape = smoothstep(0.08, 0.9, bassE) * smoothstep(0.0, 0.15, meshAmt);
  var leak = vec3<f32>(0.0);
  var fray = 0.0;
  if (gape > 0.0) {
    for (var i = 0; i < 3; i++) {
      var c = vec2<f32>(0.17, 0.7);
      var ang = 0.0;
      if (i == 1) {
        c = vec2<f32>(0.86, 0.79);
        ang = 0.25 * TAU;
      } else if (i == 2) {
        c = vec2<f32>(0.71, 0.13);
      }
      let tc = c * asp;
      let g = gape * (1.0 - 0.18 * f32(i));
      let h = tear(p, tc, ang, g, pitch, f32(i) * 19.0 + 3.0);
      let open = 1.0 - h.x;
      wire *= open;
      back *= open;
      bands *= open;
      amber *= open;
      fray = max(fray, h.y);
      // Porch light pours through and fans out away from the lamp.
      let away = normalize(tc - vec2<f32>(0.11, 0.17) * asp + vec2<f32>(1e-4, 1e-4));
      let rel = p - tc;
      let along = dot(rel, away);
      let side = rel.x * away.y - rel.y * away.x;
      let fan = side / (0.03 + 0.42 * max(along, 0.0));
      let streak = 0.45 + 0.9 * vnoise(vec2<f32>(fan * 9.0 + 20.0, f32(i) * 7.0 + t * 0.25));
      let shaft = exp(-fan * fan * 1.6) * smoothstep(-0.03, 0.05, along) * exp(-4.6 * max(along, 0.0)) * streak;
      leak += DOOR_PORCH * g * (0.26 * shaft + 0.3 * exp(-h.z / 0.022) + 0.16 * h.x + 0.6 * h.y);
    }
  }

  // ── What is outside.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
  } else {
    src = vec4<f32>(yardView(scr, aspect, t, pxH), 1.0);
  }

  // ── Porch lamp and two backyard lasers, each with its star.
  let spikeLen = mix(0.015, 0.16, spikeAmt) * (1.0 + 0.55 * bass + 0.9 * drop);
  let spikeGain = mix(0.25, 1.25, spikeAmt);
  let thin = 0.0016 + 0.4 * pxH;
  let lamp = vec2<f32>(0.11, 0.17) * asp;
  let e1 = vec2<f32>(0.9, 0.31) * asp;
  let e2 = vec2<f32>(0.77, 0.66) * asp;
  let sweep = t * 0.31;
  let beamW = 0.0021 + 0.0008 * drop;
  var beams = vec3<f32>(0.0);
  for (var i = 0; i < 3; i++) {
    let k = f32(i);
    beams += DOOR_CYAN * meshBeam(p, e1, TAU * 0.5 - 0.12 + 0.2 * (k - 1.0) + 0.1 * sin(sweep + k), beamW);
    beams += DOOR_MAGENTA * meshBeam(p, e2, TAU * 0.5 + 0.42 + 0.19 * (k - 1.0) + 0.1 * sin(sweep * 0.8 + k * 1.7), beamW);
  }
  beams *= 0.62 * (0.85 + 0.4 * bass) * (1.0 + 0.8 * drop);
  var stars = DOOR_PORCH * meshStar(rot2(p - lamp, MESH_ROLL), spikeLen * 1.25, thin) * 1.6;
  stars += DOOR_CYAN * meshStar(rot2(p - e1, MESH_ROLL), spikeLen, thin) * 1.5;
  stars += DOOR_MAGENTA * meshStar(rot2(p - e2, MESH_ROLL), spikeLen, thin) * 1.5;
  let lampGlow = DOOR_PORCH * 0.3 * exp(-length(p - lamp) * 6.5);

  // ── Stars from the footage: gather its highlights along both wire
  // directions. The taps are jittered and settle in A over a few frames.
  var gathered = vec3<f32>(0.0);
  if (hasSource && spikeAmt > 0.0) {
    let ax = vec2<f32>(cos(MESH_ROLL), sin(MESH_ROLL));
    let ay = vec2<f32>(-ax.y, ax.x);
    let jit = hash21(vec2<f32>(coord) + vec2<f32>(floor(fract(t * 0.37) * 4096.0), floor(fract(t * 0.73) * 4096.0)));
    for (var i = 0; i < 11; i++) {
      let f = (f32(i) + jit) / 11.0;
      let d = f * f * spikeLen * 2.6;
      let w = exp(-d / (DOOR_LAMBDA * spikeLen)) * (0.35 + 0.65 * pow(0.5 + 0.5 * cos(TAU * d / (DOOR_LAMBDA * 0.021)), vec3<f32>(2.0))) * (0.25 + f);
      gathered += w * (highlight(scr + ax * d / asp) + highlight(scr - ax * d / asp)
                     + highlight(scr + ay * d / asp) + highlight(scr - ay * d / asp));
    }
    // Large bright areas would add up to a white sheet; roll them off.
    gathered *= 0.42 / (1.0 + 0.9 * luma(gathered));
  }
  var kept = min(gathered, vec3<f32>(HIST_CAP));
  if (inited) {
    kept = mix(histAt(coord, dimsI), kept, 0.16);
  }
  var stored = vec4<f32>(kept, 1.0);

  // ── Click: the whole diffraction pattern of a square mesh opens from the
  // click, each colour at its own spacing.
  var flash = vec3<f32>(0.0);
  for (var k = 0u; k < 3u; k++) {
    if (k >= clicks) {
      break;
    }
    let idx = clicks - 1u - k;
    let age = t - u.ripples[idx].z;
    if (u.ripples[idx].z <= 0.0 || age < 0.0 || age > 2.6) {
      continue;
    }
    let env = dropEnvelope(age, 0.03, 1.0) * smoothstep(2.6, 2.0, age);
    let q = rot2(p - genFlipY(genRippleUv(idx)) * asp, MESH_ROLL);
    let space = 0.03 + 0.045 * (1.0 - exp(-3.0 * age));
    for (var c = 0; c < 3; c++) {
      let s = space * DOOR_LAMBDA[c];
      let cell = round(q / s);
      let e = q - cell * s;
      let order = dot(cell, cell);
      let axis = select(0.35, 1.0, abs(cell.x) < 0.5 || abs(cell.y) < 0.5);
      let rad = 0.0042 + 0.0012 * sqrt(order);
      flash[c] += exp(-dot(e, e) / (rad * rad)) * exp(-0.075 * order) * axis * env * 3.4;
    }
    flash += meshStar(q, 0.06 + 0.16 * env, thin * 1.3) * env * 1.6;
  }

  // ── Knot flash: a front runs out from the click and each crossing of two
  // wires flashes as it passes, red on the bass, green on the mids, blue on
  // the treble, each at its own speed.
  var knots = vec3<f32>(0.0);
  if (hit > 0.0) {
    let kd = 0.5 - abs(fract(ph1) - 0.5);
    let glint = exp(-dot(kd, kd) / 0.045) + 0.35 * wire * exp(-min(kd.x, kd.y) * 3.0 - max(kd.x, kd.y) * 2.2);
    let level = 0.35 + 0.9 * vec3<f32>(bass, mids, treble);
    let face = 0.55 + 0.9 * hash21(floor(ph1 + 0.5) + vec2<f32>(300.0));
    for (var k = 0u; k < min(clicks, 3u); k++) {
      let idx = clicks - 1u - k;
      let age = t - u.ripples[idx].z;
      if (u.ripples[idx].z <= 0.0 || age < 0.0 || age > 2.4) {
        continue;
      }
      let far = length(p - genFlipY(genRippleUv(idx)) * asp);
      // Behind the front the knots cool; ahead of it nothing has happened.
      let past = age * vec3<f32>(0.95, 0.78, 0.62) - vec3<f32>(far);
      let ring = smoothstep(vec3<f32>(-0.015), vec3<f32>(0.01), past) * exp(-max(past, vec3<f32>(0.0)) / 0.075);
      knots += ring * level * glint * face * exp(-1.0 * age) * smoothstep(2.4, 1.7, age) * 1.7;
    }
  }

  // ── Compose: light crosses the openings, and wires catch it.
  let outside = clamp(src.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  let sceneL = luma(outside);
  let lampLit = exp(-length(p - lamp) * 1.7);
  let gleam = (DOOR_PORCH * 0.16 * lampLit + vec3<f32>(0.035, 0.045, 0.06) + beams * 0.25 + outside * 0.12) * (1.0 + 0.8 * press);
  let shade = 1.0 - meshAmt * (0.78 * wire + 0.3 * back * (1.0 - wire));
  let bandCol = mix(DOOR_CYAN, DOOR_MAGENTA, smoothstep(0.1, 0.9, scr.x + 0.25 * (scr.y - 0.5)));
  let bandLit = bands * mix(vec3<f32>(1.0), bandCol, 0.55) * moireAmt * (0.1 + 0.32 * sceneL + 0.2 * lampLit + 0.35 * drop + 0.18 * treble + 0.4 * press) * (0.45 + 0.55 * wire);
  let amberLit = amber * moireAmt * (0.12 + 0.3 * sceneL + 0.3 * lampLit + 0.3 * drop) * (0.45 + 0.55 * wire);
  let through = 1.0 - 0.5 * meshAmt * wire;

  // Aluminium door frame at the very edge.
  let inset = 0.5 * asp - abs(p - ctr);
  let border = min(inset.x, inset.y);
  let frame = (1.0 - smoothstep(0.016 - pxH, 0.016 + pxH, border)) * smoothstep(0.0, 0.05, meshAmt);
  let bevel = exp(-pow((border - 0.0125) / 0.0018, 2.0));

  let emissive = clamp((beams + bandLit + amberLit) * through + (stars * spikeGain + kept * spikeGain + lampGlow) * (0.7 + 0.3 * through) + flash + leak + knots,
                       vec3<f32>(0.0), vec3<f32>(8.0));
  let light = acesFilm(emissive) * (1.0 - 0.85 * frame);
  var base = outside * shade + gleam * wire * meshAmt;
  base = mix(base, vec3<f32>(0.05, 0.052, 0.058) + vec3<f32>(0.22, 0.19, 0.16) * bevel * (0.4 + lampLit), frame);
  base = clamp(base, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);
  let cover = max(frame, max(wire * meshAmt * 0.8, fray));

  // ── Face guard, default off: inside the ellipse the source is untouched.
  let faceR = clamp(u.zoom_params.w, 0.0, 1.0) * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let shown = luma(light) * guard;
  let outCol = faceGuardApply(src, vec4<f32>(lit, clamp(max(src.a, max(luma(light), cover)), 0.0, 1.0)), guard);
  textureStore(writeTexture, coord, outCol);

  let depthIn = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(depthIn, 0.85, shown), 0.0, 1.0), 0.0, 0.0, 0.0));

  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(ptrUv, hold, 1.0 + seen);
  } else if (coord.x == 1 && coord.y == 0) {
    stored = vec4<f32>(swing, select(0.0, speed, moving), midsE, bassE);
  }
  textureStore(dataTextureA, coord, stored);
}
