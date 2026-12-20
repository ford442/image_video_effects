// ═══════════════════════════════════════════════════════════════════════════════
//  gen-snowglobe-refraction
//
//  Category: generative
//  Features: generative, hybrid, mouse-driven, audio-reactive, temporal
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//  Ideas: chromatic Fresnel rim dispersion (IOR spread grows at grazing
//         incidence, spectral band inside the rim); lens caustic thrown on the
//         table by the water ball, defocused and broken up by sloshing;
//         audio spindrift skimming the drift crest; drag-handed shake vortex.
//
//  The picture sits inside a glass snow globe on a wooden plinth.
//    - Sphere-lens refraction (water, IOR up to 1.45) with slight dispersion,
//      Schlick Fresnel rim reflecting a warm room with a window, and a glint.
//    - Snowflakes in seven depth layers, advected by a curl field and a
//      shake vortex, with depth-of-field softening.
//    - A settling drift: a persistent height field (dataTextureA.g, one value
//      per column) that grows while snow falls, slumps to its angle of repose,
//      and is lifted back into the water when the globe is shaken.
//    - Drag the mouse (or click, or a bass hit) to shake the globe. The vortex
//      turns the way you drag around the globe; clicks and bass keep the last
//      handedness.
//    - The rim splits the picture into rainbow fringes (dispersion grows toward
//      grazing incidence), and the ball focuses the room lamp into a warm
//      caustic on the table that blurs and wobbles while the water sloshes.
//    - Treble and mids blow a fine spindrift off the top of the drift.
//  Hybrid: with an image or video bound the source is what's in the globe;
//  with no source (Generative input mode) a procedural winter village is.
//
//  State (dataTextureA, read back as dataTextureC next frame):
//    A(0,0) = (shake energy E, airborne snow S, init marker 1, swirl phase)
//    A(1,0) = (previous mouse.x, previous mouse.y, previous time, was down)
//    A(2,0).r = vortex handedness + 2 (1 = clockwise drag, 3 = HEAD's default
//               direction; 0 = unset), smoothed toward the latest drag
//    A(x,y≥1).g = drift height of column x, as a fraction of the globe radius
//
//  Orientation: the generator stage presents storage row 0 at the screen
//  bottom; an effect slot presents it at the top. `up` below is screen-up in
//  both cases (no source ⇒ generator stage).
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash32(p: vec2<f32>) -> vec3<f32> {
  var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
  p3 += dot(p3, p3.yxz + 33.33);
  return fract((p3.xxy + p3.yzz) * p3.zyx);
}

fn rot2(p: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}

// Violet (x = 0) to red (x = 1): three Gaussians, for the rim dispersion band.
fn spectral(x: f32) -> vec3<f32> {
  return vec3<f32>(exp(-pow((x - 0.8) / 0.18, 2.0)),
                   exp(-pow((x - 0.55) / 0.16, 2.0)),
                   exp(-pow((x - 0.28) / 0.16, 2.0)));
}

// Curl of psi = sin(2.1x + 1.3 sin 1.7y) + sin(2.6y + k): divergence-free drift.
fn curl2(p: vec2<f32>, k: f32) -> vec2<f32> {
  let a1 = p.x * 2.1 + 1.3 * sin(p.y * 1.7);
  let dx = cos(a1) * 2.1;
  let dy = cos(a1) * 2.21 * cos(p.y * 1.7) + 2.6 * cos(p.y * 2.6 + k);
  return vec2<f32>(dy, -dx);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn loadC(p: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), dims - vec2<i32>(1)), 0);
}

// Pine tree: stacked triangles centred on x0, base at y0 (local coords, y up).
fn pine(m: vec2<f32>, x0: f32, y0: f32, hgt: f32) -> f32 {
  let y = (m.y - y0) / hgt;
  if (y < 0.0 || y > 1.0) { return 0.0; }
  let tier = fract(y * 3.0);
  let w = (1.0 - y) * 0.32 * hgt * (1.0 - 0.45 * tier) + 0.01;
  return smoothstep(w, w - 0.008, abs(m.x - x0));
}

// Procedural village for the globe when no source is bound. m: y up, |m| ≲ 1.
fn villageScene(m: vec2<f32>, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.10, 0.08, 0.26), vec3<f32>(0.01, 0.02, 0.08), smoothstep(-0.3, 0.9, m.y));
  // Stars
  let sc = floor(m * 48.0);
  let sh = hash32(sc);
  let sd = length(fract(m * 48.0) - 0.25 - 0.5 * sh.xy);
  col += vec3<f32>(0.9, 0.9, 1.0) * step(0.93, sh.z) * smoothstep(0.12, 0.0, sd) * (0.6 + 0.4 * sin(t * 2.0 + sh.x * 30.0));
  // Moon
  col += vec3<f32>(1.0, 0.95, 0.8) * smoothstep(0.13, 0.12, length(m - vec2<f32>(0.42, 0.55)));
  // Hills
  let ground = -0.32 + 0.06 * sin(m.x * 2.7 + 0.6);
  if (m.y < ground) {
    col = mix(vec3<f32>(0.32, 0.38, 0.56), vec3<f32>(0.55, 0.62, 0.82), smoothstep(ground - 0.4, ground, m.y));
  }
  // House: walls, roof, door, glowing windows
  let hx = m.x - 0.02;
  let wallTop = ground + 0.22;
  if (abs(hx) < 0.17 && m.y > ground - 0.05 && m.y < wallTop) {
    col = vec3<f32>(0.24, 0.11, 0.08);
    let win = step(abs(abs(hx) - 0.09), 0.035) * step(abs(m.y - (wallTop - 0.08)), 0.035);
    col = mix(col, vec3<f32>(2.2, 1.25, 0.45), win);
    if (abs(hx) < 0.03 && m.y < ground + 0.09) { col = vec3<f32>(0.08, 0.04, 0.03); }
  }
  let roofH = m.y - wallTop;
  if (roofH > -0.005 && roofH < 0.17 - abs(hx) * 0.85 && abs(hx) < 0.21) {
    col = select(vec3<f32>(0.85, 0.9, 1.0), vec3<f32>(0.3, 0.08, 0.07), roofH < 0.02);
  }
  // Pines with fairy lights
  var trees = array<vec3<f32>, 3>(vec3<f32>(-0.48, -0.34, 0.5), vec3<f32>(0.48, -0.32, 0.38), vec3<f32>(-0.26, -0.38, 0.3));
  for (var i = 0; i < 3; i++) {
    let tr = trees[i];
    let pm = pine(m, tr.x, tr.y, tr.z);
    if (pm > 0.0) {
      let lc = floor(m * 22.0);
      let lh = hash32(lc + f32(i) * 7.0);
      let ld = length(fract(m * 22.0) - 0.5);
      var bulb = vec3<f32>(1.8, 0.25, 0.15);
      if (lh.y > 0.66) { bulb = vec3<f32>(0.2, 1.6, 0.4); } else if (lh.y > 0.33) { bulb = vec3<f32>(2.0, 1.5, 0.4); }
      let on = step(0.6, lh.x) * smoothstep(0.3, 0.1, ld) * (0.55 + 0.45 * sin(t * 3.0 + lh.z * 20.0));
      col = mix(col, vec3<f32>(0.04, 0.16, 0.1) + bulb * on, pm);
    }
  }
  return col;
}

// Warm room reflected in the glass: lamp-lit wall plus a window box.
fn roomEnv(r: vec3<f32>) -> vec3<f32> {
  var e = mix(vec3<f32>(0.04, 0.025, 0.02), vec3<f32>(0.32, 0.2, 0.11), smoothstep(-0.4, 0.9, r.y));
  let wx = abs(r.x + 0.42);
  let wy = abs(r.y - 0.5);
  let box = smoothstep(0.2, 0.15, wx) * smoothstep(0.24, 0.18, wy);
  let mull = smoothstep(0.006, 0.014, wx) * smoothstep(0.006, 0.014, wy);
  e += vec3<f32>(0.75, 0.85, 1.1) * box * mull * step(0.0, r.z);
  return e;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / dimsF.y;
  let t = u.config.x;
  let pxl = 1.0 / dimsF.y;

  let pSize = u.zoom_params.x;
  let pSnow = u.zoom_params.y;
  let pShake = u.zoom_params.z;
  let pRefract = u.zoom_params.w;

  // ── Source present? (black in Generative input mode) ──
  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  let up = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, hasSource));   // y = 1 at screen top
  let p = (up - 0.5) * vec2<f32>(aspect, 1.0);

  // ── Global state (every invocation computes the same update) ──
  let st0 = loadC(vec2<i32>(0, 0), dimsI);
  let st1 = loadC(vec2<i32>(1, 0), dimsI);
  let st2 = loadC(vec2<i32>(2, 0), dimsI);
  let isInit = st0.z < 0.5;
  let dt = select(clamp(t - st1.z, 0.0, 0.1), 1.0 / 60.0, isInit);
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;
  var E = select(st0.x, 0.0, isInit);
  var S = select(st0.y, 0.55, isInit);
  var swirl = select(st0.w, 0.0, isInit);
  let moved = select(0.0, length(mouse - st1.xy), down && st1.w > 0.5 && !isInit);
  let sens = 0.3 + 1.7 * pShake;
  E = E * exp(-dt * 1.1) + moved * 9.0 * sens + plasmaBuffer[0].x * dt * 0.8 * pShake;
  let nRip = min(u32(u.config.y), 50u);
  for (var i = 0u; i < nRip; i++) {
    let age = t - u.ripples[i].z;
    if (age >= 0.0 && age < dt) { E += 0.45 * sens; }
  }
  E = min(E, 1.5);
  let Ec = min(E, 1.0);
  let ambient = 0.12 * pSnow;
  S = clamp(S + (E * 1.4 * (1.0 - S) - 0.07 * (S - ambient) * (1.0 - Ec)) * dt, 0.0, 1.0);

  // Idea 4: drag-handed vortex. The sign of (offset from globe centre) x (drag
  // velocity) sets which way the snow turns; it is smoothed and kept in A(2,0).r.
  var spin = select(st2.x - 2.0, 1.0, isInit || st2.x < 0.5);
  if (down && st1.w > 0.5 && !isInit) {
    let mUp = vec2<f32>(mouse.x, 1.0 - mouse.y);                       // y up, like p
    let off = (mUp - 0.5) * vec2<f32>(aspect, 1.0) - vec2<f32>(0.0, 0.07);
    let dUp = (mouse - st1.xy) * vec2<f32>(aspect, -1.0);
    let crossZ = off.x * dUp.y - off.y * dUp.x;
    // rot2(m, +swirl) turns the flakes clockwise, so a counter-clockwise drag wants -1.
    let w = clamp(abs(crossZ) * 250.0, 0.0, 1.0) * (1.0 - exp(-dt * 10.0));
    spin = mix(spin, -sign(crossZ), w);
  }
  spin = clamp(spin, -1.0, 1.0);
  swirl += E * dt * 2.6 * spin;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // ── Drift column update (rows ≥ 1 hold it; row 0 mirrors row 1) ──
  let rowY = max(coord.y, 1);
  let h0 = select(loadC(vec2<i32>(coord.x, rowY), dimsI).g, 0.1 * pSnow, isInit);
  let hl = select(loadC(vec2<i32>(coord.x - 2, rowY), dimsI).g, h0, isInit);
  let hr = select(loadC(vec2<i32>(coord.x + 2, rowY), dimsI).g, h0, isInit);
  let colN = 0.6 + 0.8 * hash12(vec2<f32>(floor(suv.x * 40.0), 3.0));
  var hNew = h0 + S * (1.0 - Ec) * 0.022 * pSnow * colN * dt - E * 0.5 * dt * h0;
  hNew -= mids * 0.05 * pSnow * dt * h0;                // Idea 3: spindrift erodes the crest
  // Angle of repose: only slopes steeper than the threshold slump.
  let slopeL = hNew - hl;
  let slopeR = hNew - hr;
  let rep = 0.004;
  hNew -= 0.2 * (max(slopeL - rep, 0.0) + max(slopeR - rep, 0.0));
  hNew += 0.1 * (max(-slopeL - rep, 0.0) + max(-slopeR - rep, 0.0));
  hNew = clamp(hNew, 0.0, 0.38);

  // ── Globe geometry ──
  let R = mix(0.24, 0.44, pSize);
  let wobble = vec2<f32>(sin(t * 23.0), cos(t * 19.0)) * 0.012 * Ec;
  let c = vec2<f32>(0.0, 0.07) + wobble;
  let l = (p - c) / R;
  let r2 = dot(l, l);

  // ── Background: blurred source or a lamp-lit room with bokeh lights ──
  var col: vec3<f32>;
  if (hasSource) {
    var b = vec3<f32>(0.0);
    for (var i = 0; i < 8; i++) {
      let a = f32(i) * 0.785398;
      b += textureSampleLevel(readTexture, u_sampler, suv + vec2<f32>(cos(a), sin(a)) * 0.025, 0.0).rgb;
    }
    col = b / 8.0 * vec3<f32>(0.38, 0.3, 0.24);
  } else {
    col = mix(vec3<f32>(0.03, 0.015, 0.01), vec3<f32>(0.14, 0.07, 0.035), smoothstep(-0.5, 0.5, p.y));
    let g = p * 7.0;
    let id = floor(g);
    let bh = hash32(id + 11.0);
    let bd = length(fract(g) - 0.3 - 0.4 * bh.xy);
    var bc = vec3<f32>(1.0, 0.65, 0.25);
    if (bh.z > 0.75) { bc = vec3<f32>(1.0, 0.2, 0.15); } else if (bh.z < 0.2) { bc = vec3<f32>(0.25, 0.9, 0.35); }
    col += bc * 0.35 * step(0.45, bh.x) * smoothstep(0.3, 0.22, bd) * (0.7 + 0.3 * sin(t * 1.3 + bh.y * 9.0));
  }
  // Table top and contact shadow
  let tableY = c.y - R * 1.28;
  if (p.y < tableY) {
    col = mix(vec3<f32>(0.1, 0.05, 0.025), vec3<f32>(0.05, 0.025, 0.012), smoothstep(tableY, tableY - 0.4, p.y));
    col *= 1.0 - 0.7 * exp(-pow((p.x - c.x) / (R * 1.1), 2.0) - pow((p.y - tableY) / 0.03, 2.0));
  }
  // Idea 2: lens caustic. The water ball focuses the lamp (direction L, upper
  // left front) to a spot on the table to the right of the plinth. Ball-lens
  // focal length f = n R / (2 (n - 1)); the spot is tightest when f is near the
  // table distance, wide and dim when the IOR is low, and sloshing (E) blurs it,
  // shifts it and breaks it into lobes. Red focuses farther: a red outer ring.
  if (p.y < tableY) {
    let iorC = mix(1.0, 1.45, pRefract);
    let fR = iorC / max(2.0 * (iorC - 1.0), 0.02);
    let defocus = min(abs(fR - 1.9), 3.0) + 1.3 * Ec;
    let rs = R * (0.1 + 0.16 * defocus);
    let slosh = vec2<f32>(sin(t * 7.3), cos(t * 5.9)) * 0.06 * R * Ec;
    let cq = (p - vec2<f32>(c.x + 1.14 * R, tableY - 0.04) - slosh) / vec2<f32>(rs, rs * 0.3);
    let cr = length(cq);
    let lobes = 1.0 - 0.6 * Ec * (0.5 + 0.5 * sin(atan2(cq.y, cq.x) * 5.0 + t * 9.0));
    let gain = smoothstep(0.0, 0.2, iorC - 1.0) * min(0.022 / (rs * rs), 2.2) * lobes;
    let cRgb = vec3<f32>(smoothstep(1.08, 0.55, cr), smoothstep(1.0, 0.45, cr), smoothstep(0.93, 0.38, cr));
    col += vec3<f32>(1.0, 0.78, 0.45) * cRgb * gain * (0.35 + col * 4.0);
  }

  // Plinth
  let py = (p.y - tableY) / (R * 0.5);           // 0 at table, 1 at plinth top
  if (py >= 0.0 && py <= 1.0) {
    let halfW = R * mix(0.98, 0.74, py);
    let px = (p.x - c.x) / halfW;
    if (abs(px) <= 1.0) {
      let shade = 0.35 + 0.65 * cos(px * 1.35);
      let grain = 0.85 + 0.15 * sin(p.x * 220.0 + sin(p.y * 40.0) * 3.0);
      var wood = vec3<f32>(0.32, 0.14, 0.06) * shade * grain;
      let band = smoothstep(0.02, 0.0, abs(py - 0.82) - 0.06);
      wood = mix(wood, vec3<f32>(1.1, 0.75, 0.3) * (0.4 + 0.8 * pow(max(cos(px * 1.6 - 0.5), 0.0), 6.0) + 0.2 * shade), band);
      col = mix(col, wood, smoothstep(1.0, 1.0 - 3.0 * pxl / halfW, abs(px)));
    }
  }

  // ── Inside the globe ──
  let rr = sqrt(r2);
  let inside = rr < 1.0;
  if (inside) {
    let nz = sqrt(max(1.0 - r2, 0.0));
    let n = vec3<f32>(l, nz);
    let d = vec3<f32>(0.0, 0.0, -1.0);
    let ior = mix(1.0, 1.45, pRefract);
    // Idea 1: dispersion grows toward grazing incidence, so the rim splits colour.
    let disp = 0.03 * pRefract + 0.12 * pRefract * (1.0 - nz) * (1.0 - nz);
    // Refracted ray → where it meets the globe's mid plane (z = 0).
    var mCh: array<vec2<f32>, 3>;
    for (var ch = 0; ch < 3; ch++) {
      let eta = 1.0 / (ior + disp * f32(ch - 1));
      let dr = refract(d, n, eta);
      mCh[ch] = l + dr.xy * (nz / max(-dr.z, 0.05));
    }
    let m = mCh[1];

    // Scene behind the snow
    var scene: vec3<f32>;
    if (hasSource) {
      let k = vec2<f32>(0.5 * min(1.0, 1.0 / aspect), -0.5 * min(1.0, aspect)) * 0.95;
      scene = vec3<f32>(
        textureSampleLevel(readTexture, u_sampler, clamp(0.5 + mCh[0] * k, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r,
        textureSampleLevel(readTexture, u_sampler, clamp(0.5 + mCh[1] * k, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).g,
        textureSampleLevel(readTexture, u_sampler, clamp(0.5 + mCh[2] * k, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b);
    } else {
      scene = villageScene(m, t);
    }

    // Settled drift: floor height read from the column under m.
    let colX = i32(((c.x + m.x * R) / aspect + 0.5) * dimsF.x);
    let hm = loadC(vec2<i32>(colX, rowY), dimsI).g;
    let hmS = select(hm, 0.1 * pSnow, isInit);
    let fy = -0.6 + 0.03 * sin(m.x * 4.0 + 1.0) + hmS * 1.6;
    let snowA = smoothstep(fy + 0.012, fy - 0.012, m.y);
    let sparkleH = hash32(floor(m * 150.0));
    let sparkle = step(0.985, sparkleH.x) * (0.5 + 0.5 * sin(t * 4.0 + sparkleH.y * 40.0));
    let snowCol = vec3<f32>(0.78, 0.84, 0.98) * (0.65 + 0.35 * smoothstep(fy - 0.2, fy, m.y)) + sparkle * 0.9;
    scene = mix(scene, snowCol, snowA);

    // Idea 3: spindrift. Treble and mids (and shaking) blow fine powder along the
    // drift's surface; it streams the way the vortex turns and lifts off the crest.
    let drive = clamp(0.9 * treble + 0.6 * mids + 0.8 * Ec, 0.0, 1.0) * (0.25 + 0.75 * pSnow);
    if (drive > 0.002) {
      let above = m.y - fy;
      let layer = smoothstep(-0.01, 0.01, above) * exp(-max(above, 0.0) / (0.05 + 0.16 * drive));
      let phase = t * 0.12 + 0.25 * swirl;
      // Grains streak along the wind (x) and climb slowly off the crest.
      let g2 = vec2<f32>((m.x - phase) * 16.0, above * 34.0 - t * 0.5);
      let h2 = hash32(floor(g2) + 91.0);
      let dg = (fract(g2) - 0.25 - 0.5 * h2.xy) * vec2<f32>(0.45, 1.0);
      let grain = step(h2.z, 0.55 * drive) * smoothstep(0.16, 0.03, length(dg));
      let veil = 0.5 + 0.5 * sin((m.x - phase) * 23.0 + above * 40.0);
      scene = mix(scene, scene * vec3<f32>(0.7, 0.76, 0.95), 0.5 * drive * layer);   // powder shadow
      scene += vec3<f32>(1.1, 1.15, 1.25) * (grain * layer * 2.0 + 0.18 * drive * veil * layer);
    }

    // Flakes: seven depth layers, vortex swirl from shaking, curl drift.
    let density = clamp(S * 1.25, 0.0, 1.0) * (0.08 + 0.32 * pSnow);
    var flake = 0.0;
    for (var i = 0; i < 7; i++) {
      let fi = f32(i);
      let f = fract(fi * 0.618 + 0.13);           // depth 0 far … 1 near
      let cells = mix(26.0, 9.0, f);
      let vort = swirl * (0.7 + 0.6 * f);            // rigid per layer: no shear streaks
      var q = rot2(m, vort) * (1.0 + 0.12 * f);
      q += curl2(q * 1.7 + vec2<f32>(t * 0.05, fi), fi) * 0.05 * (0.35 + E);
      q.y += t * mix(0.035, 0.09, f) * (1.0 - 0.6 * Ec);
      let g = q * cells;
      let id = floor(g);
      let h = hash32(id + fi * 17.3);
      let pos = 0.2 + 0.6 * h.xy + 0.08 * vec2<f32>(sin(t * 1.3 + h.z * 20.0), cos(t * 1.1 + h.x * 20.0));
      let dist = length(fract(g) - pos) / cells;
      let blur = 1.0 + 2.2 * abs(f - 0.55);         // depth of field
      let rad = mix(0.012, 0.03, f) * blur;
      let alpha = step(h.z, density) * smoothstep(rad, rad * 0.25, dist) / blur;
      flake = max(flake, alpha * (1.0 - snowA * (1.0 - f)));
    }
    scene = mix(scene, vec3<f32>(1.0, 0.98, 0.95) * (0.9 + 0.2 * Ec), clamp(flake, 0.0, 1.0));

    // Water: slight blue absorption toward the rim
    scene *= mix(vec3<f32>(1.0), vec3<f32>(0.8, 0.9, 1.0), 1.0 - nz);

    // Glass: Fresnel reflection of the room, window glint
    let rv = reflect(d, n);
    let F = 0.04 + 0.96 * pow(1.0 - nz, 5.0);
    var glass = mix(scene, roomEnv(rv), F);
    let L = normalize(vec3<f32>(-0.5, 0.6, 0.62));
    glass += vec3<f32>(1.6, 1.5, 1.3) * pow(max(dot(rv, L), 0.0), 180.0);
    glass += vec3<f32>(0.25, 0.22, 0.2) * smoothstep(0.96, 1.0, rr);   // rim highlight
    // Idea 1: spectral band just inside the rim (red outermost), brightest on
    // the side facing the lamp and when the water sloshes.
    let band = smoothstep(0.84, 0.91, rr) * (1.0 - smoothstep(0.95, 0.99, rr));
    let facing = 0.45 + 0.55 * max(dot(l / max(rr, 1e-3), normalize(L.xy)), 0.0);
    let envL = dot(roomEnv(rv), vec3<f32>(0.2126, 0.7152, 0.0722));
    glass += spectral(clamp((rr - 0.84) / 0.15, 0.0, 1.0)) * band * facing * pRefract
           * (0.16 + 0.6 * envL) * (1.0 + 0.7 * Ec);
    col = mix(col, glass, smoothstep(1.0, 1.0 - 2.0 * pxl / R, rr));
  }

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(16.0));
  let lumaOut = dot(col, vec3<f32>(0.2126, 0.7152, 0.0722));
  let glassCover = select(0.0, smoothstep(1.0, 1.0 - 2.0 * pxl / R, rr), inside);
  let alpha = clamp(mix(0.06 + 0.35 * lumaOut, 0.62 + 0.38 * lumaOut, glassCover), 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(select(0.85, 0.4, inside), 0.0, 0.0, 0.0));

  // ── State out ──
  var state = vec4<f32>(0.0, hNew, 0.0, 0.0);
  if (coord.x == 0 && coord.y == 0) {
    state = vec4<f32>(E, S, 1.0, swirl);
  } else if (coord.x == 1 && coord.y == 0) {
    state = vec4<f32>(mouse, t, select(0.0, 1.0, down));
  } else if (coord.x == 2 && coord.y == 0) {
    state.x = spin + 2.0;
  }
  textureStore(dataTextureA, coord, state);
}
