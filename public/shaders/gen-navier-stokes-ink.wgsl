// ═══════════════════════════════════════════════════════════════════
//  Navier-Stokes Ink
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-17, 2026-12-14, 2026-12-27
//  Ideas (2026-12-27): density sheets where strong ink rests under weak ink
//         (mids); surface ripples that reflect off the tank walls (click);
//         floor streaks combed along the solved flow (bass). All three are
//         zero in silence with no click.
//  Ideas (2026-12-14, multipass): converged projection in a solid tank
//         (12 Jacobi iterations a frame; sinking beads roll into mushroom
//         plumes and pool along the floor); bass drip feeder; pressure caustics
//  Ideas (earlier): vorticity confinement (Fedkiw); negative-buoyancy Boussinesq ink; Marangoni skim from dense ink toward clear water; coffee-ring pigment rim
//  Graph: advect (…-advect) -> pressure (…-pressure, repeat 12) -> this pass
//  A packing: raw sim state (vel.x px/frame, vel.y px/frame, ink density, pressure); ACES display RGBA on writeTexture only
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: .x = Injection Rate, .y = Viscosity, .z = Dispersion, .w = Vorticity Scale

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn acesToneMapping(color: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((color * (a * color + b)) / (color * (c * color + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ═══ CHUNK: hue-preserve-clamp (from AGENTS.md) ═══
fn huePreserveClamp(c: vec3<f32>, maxLum: f32) -> vec3<f32> {
  let l = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
  return c * min(1.0, maxLum / max(l, 1e-4));
}

// ═══ CHUNK: ign-dither (from AGENTS.md) ═══
fn ign(p: vec2<f32>) -> f32 {
  return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715))));
}

// ═══ Exact loads from the previous sim state (no sampler on C) ═══
fn loadC(p: vec2<i32>, maxC: vec2<i32>) -> vec4<f32> {
  return textureLoad(dataTextureC, clamp(p, vec2<i32>(0), maxC), 0);
}

// Manual bilinear from 4 clamped exact loads — semi-Lagrangian back-trace
// needs sub-texel interpolation. pos is in pixel units (texel centres at +0.5).
fn bilinearC(pos: vec2<f32>, maxC: vec2<i32>) -> vec4<f32> {
  let q = pos - vec2<f32>(0.5);
  let i0 = vec2<i32>(floor(q));
  let f = fract(q);
  let c00 = loadC(i0, maxC);
  let c10 = loadC(i0 + vec2<i32>(1, 0), maxC);
  let c01 = loadC(i0 + vec2<i32>(0, 1), maxC);
  let c11 = loadC(i0 + vec2<i32>(1, 1), maxC);
  return mix(mix(c00, c10, f.x), mix(c01, c11, f.x), f.y);
}

fn rotY(a: f32) -> mat3x3<f32> {
  let s = sin(a); let c = cos(a);
  return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rotX(a: f32) -> mat3x3<f32> {
  let s = sin(a); let c = cos(a);
  return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn sdCapsule(p: vec3<f32>, a: vec3<f32>, b: vec3<f32>, r: f32) -> f32 {
  let pa = p - a; let ba = b - a;
  let h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-5), 0.0, 1.0);
  return length(pa - ba * h) - r;
}

// ═══ Click-born surface ripples (same code in advect and display) ═══
// Two packets leave the click and run along the water line. On the unfolded
// line of period 2 the mirror image at -x carries each reflection, so slope
// and flow vanish at both walls and the wave stays in the tank.
//   .x = surface height, .y = flow along x, .z = matching flow along y
const WATER_Y: f32 = 0.977;

fn wrap2(d: f32) -> f32 {
  return d - 2.0 * round(d * 0.5);
}

fn surfaceWave(x: f32, time: f32) -> vec3<f32> {
  var sum = vec3<f32>(0.0);
  let count = min(u32(u.config.y), 50u);
  for (var r: u32 = 0u; r < count; r = r + 1u) {
    let src = genRippleUv(r);
    let deep = clamp(WATER_Y - src.y, 0.0, 1.0);
    // A deeper click reaches the surface later, wider and weaker.
    let age = time - u.ripples[r].z - deep * 0.3;
    if (age <= 0.0 || age >= 7.0) { continue; }
    let amp = mix(1.0, 0.45, deep) * exp(-age * 0.42) * smoothstep(0.0, 0.18, age) * smoothstep(7.0, 5.0, age);
    let w = 0.055 + 0.04 * deep + age * 0.012;
    let k = TAU / (0.1 + 0.05 * deep);
    for (var s: i32 = 0; s < 4; s = s + 1) {
      let dir = select(-1.0, 1.0, (s & 1) == 1);
      let side = select(-1.0, 1.0, s >= 2);
      let d = wrap2(side * x - (src.x + dir * age * 0.32));
      let env = amp * exp(-(d * d) / (w * w));
      sum += env * vec3<f32>(cos(k * d), dir * side * cos(k * d), dir * sin(k * d));
    }
  }
  return clamp(sum, vec3<f32>(-1.5), vec3<f32>(1.5));
}

fn grain(p: vec2<f32>) -> f32 {
  var q = fract(vec3<f32>(p.xyx) * 0.1031);
  q = q + dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

fn grainSoft(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = smoothstep(vec2<f32>(0.0), vec2<f32>(1.0), p - i);
  return mix(mix(grain(i), grain(i + vec2<f32>(1.0, 0.0)), f.x),
             mix(grain(i + vec2<f32>(0.0, 1.0)), grain(i + vec2<f32>(1.0, 1.0)), f.x), f.y);
}

// ═══ Floor streaks: line integral convolution of fixed grain ═══
// Grain averaged along the solved flow becomes streaks that lie along it; a
// travelling window (constant rate) makes them creep downstream. ~ -1..1.
fn floorStreak(pos: vec2<f32>, unit: f32, time: f32, maxC: vec2<i32>) -> f32 {
  var acc = 0.0;
  var wSum = 0.0;
  for (var side: i32 = 0; side < 2; side = side + 1) {
    let sgn = select(-1.0, 1.0, side == 1);
    var q = pos;
    for (var i: i32 = 0; i < 8; i = i + 1) {
      let w = 0.55 + 0.45 * cos(TAU * (sgn * f32(i) / 9.0 - time * 0.8));
      acc += grainSoft(q / (unit * vec2<f32>(7.0, 1.7))) * w;
      wSum += w;
      // Mean of a 2x2 block: the solver's odd-even velocity noise cancels.
      let b = vec2<i32>(floor(q));
      let v = (loadC(b, maxC).rg + loadC(b + vec2<i32>(1, 0), maxC).rg
             + loadC(b + vec2<i32>(0, 1), maxC).rg + loadC(b + vec2<i32>(1, 1), maxC).rg) * 0.25;
      q = q + sgn * v / max(length(v), 0.35) * unit * 2.4;
    }
  }
  return clamp((acc / max(wSum, 1e-3) - 0.5) * 4.5, -1.0, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let time = u.config.x;
  let uv = (vec2<f32>(global_id.xy) + 0.5) / resolution;
  let coord = vec2<i32>(global_id.xy);
  let maxC = vec2<i32>(i32(resolution.x) - 1, i32(resolution.y) - 1);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  // Rescue: generative rows are y-up while the pointer is y-down, and the
  // app parks an off-canvas pointer at (-1,-1), which swung the camera.
  let onCanvas = all(u.zoom_config.yz >= vec2<f32>(0.0));
  let mouseRaw = select(vec2<f32>(0.5), u.zoom_config.yz, onCanvas);
  let mouseUV = vec2<f32>(mouseRaw.x, 1.0 - mouseRaw.y);
  let mouseDown = step(0.5, u.zoom_config.w);
  let aspect = resolution.x / resolution.y;

  let injectionRate = mix(0.3, 1.2, u.zoom_params.x) * (1.0 + bass * 0.5);
  let viscosity = mix(0.92, 0.65, u.zoom_params.y);
  let dispersion = u.zoom_params.z;
  let vorticityScale = u.zoom_params.w;

  // Smoothed-bass persistent state (slot 133, guarded). Fake extraBuffer
  // "FFT bins" [8]/[64] removed — real audio comes from plasmaBuffer only.
  // Rescue: the "smoothed bass" lived in extraBuffer[133], which the engine
  // rewrites every frame, so it never smoothed. Use the bass directly.
  let bassS = bass;

  // ── Projection: subtract the converged pressure gradient ──────────
  let c = loadC(coord, maxC);
  let vn = loadC(coord + vec2<i32>(0, 1), maxC);
  let vs = loadC(coord - vec2<i32>(0, 1), maxC);
  let ve = loadC(coord + vec2<i32>(1, 0), maxC);
  let vw = loadC(coord - vec2<i32>(1, 0), maxC);
  let gradP = vec2<f32>(ve.a - vw.a, vn.a - vs.a) * 0.5;
  let newVel = c.rg - gradP;
  let newInk = c.b;
  textureStore(dataTextureA, coord, vec4<f32>(newVel, newInk, c.a * 0.99));

  let curl = (ve.g - vw.g) - (vn.r - vs.r);
  let vorticity = abs(curl) * vorticityScale;
  let inkGrad = vec2<f32>(ve.b - vw.b, vn.b - vs.b);
  var rippleWave = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var r: u32 = 0u; r < rippleCount; r = r + 1u) {
    let rp = u.ripples[r];
    let age = time - rp.z;
    if (age > 0.0 && age < 4.0) {
      let rd2 = length(uv - vec2<f32>(rp.x, 1.0 - rp.y));
      rippleWave += exp(-rd2 * 9.0) * sin(rd2 * 40.0 - age * 8.0) * exp(-age * 1.5);
    }
  }
  rippleWave = clamp(rippleWave, -0.8, 1.5);

  // ═══ 3D extrusion — SDF vortex tubes + tessellated ink-drop corona ═══
  // Mouse orbit camera (an off-canvas pointer now rests at the centre)
  let camRot = rotY((mouseRaw.x - 0.5) * PI * 1.5) * rotX((mouseRaw.y - 0.5) * PI * 0.7);
  let ndc = (uv - 0.5) * vec2<f32>(aspect, 1.0);
  let ro = camRot * vec3<f32>(0.0, 0.0, 2.4);
  let rd = camRot * normalize(vec3<f32>(ndc, -1.6));

  // 4 vortex tubes whose anchors ride the simulated velocity field
  var tubeA: array<vec3<f32>, 4>;
  var tubeB: array<vec3<f32>, 4>;
  var tubeR: array<f32, 4>;
  let twist = mids * 2.0 + time * 0.3;
  for (var i: u32 = 0u; i < 4u; i = i + 1u) {
    let fi = f32(i);
    let anchorUV = vec2<f32>(
      fract(0.23 + fi * 0.31 + time * 0.013 * (1.0 + fi * 0.2)),
      fract(0.61 + fi * 0.17 + time * 0.009)
    );
    let adv = loadC(vec2<i32>(anchorUV * resolution), maxC);
    let anchor = vec3<f32>((anchorUV - 0.5) * vec2<f32>(aspect, 1.0) * 1.6, (fi - 1.5) * 0.35);
    let va = atan2(adv.g, adv.r) + twist + fi * 1.7;
    let tubeDir = normalize(vec3<f32>(cos(va), sin(va), 0.3 + 0.3 * sin(time * 0.5 + fi)));
    let halfLen = (0.35 + vorticityScale * 0.3 + bassS * 0.15) * (1.0 + adv.b * 0.5);
    tubeA[i] = anchor - tubeDir * halfLen;
    tubeB[i] = anchor + tubeDir * halfLen;
    tubeR[i] = max((0.03 + bassS * 0.04 + bass * 0.02) * (1.0 + rippleWave * 0.8), 0.006);
  }

  // Tessellated ink-drop corona at the emitter (mouse-driven)
  let emitPos = vec3<f32>((mouseUV - 0.5) * vec2<f32>(aspect, 1.0) * 1.6, 0.15 * sin(time * 0.8));
  let coronaBase = (0.14 + injectionRate * 0.06 + bassS * 0.05 + treble * 0.03) * (1.0 + mouseDown * 0.15);
  let facets = 6.0 + floor(treble * 6.0);

  var tRay = 0.0;
  var hitTube = false;
  var glowAcc = 0.0;
  let glowK = mix(24.0, 10.0, dispersion);
  for (var s: i32 = 0; s < 26; s = s + 1) {
    let pos = ro + rd * tRay;
    var dScene = 1e5;
    for (var i: u32 = 0u; i < 4u; i = i + 1u) {
      dScene = min(dScene, sdCapsule(pos, tubeA[i], tubeB[i], tubeR[i]));
    }
    // corona: sphere with quantized angular facets (tessellated look)
    let q = pos - emitPos;
    let qa = atan2(q.y, q.x);
    let qb = atan2(q.z, length(q.xy));
    let facet = abs(fract(qa * facets / TAU) - 0.5) + abs(fract(qb * facets / TAU) - 0.5);
    let coronaR = coronaBase * (1.0 + (0.3 + (1.0 - viscosity) * 0.5) * facet * 0.4 + rippleWave * 0.5);
    dScene = min(dScene, length(q) - coronaR);
    glowAcc += exp(-max(dScene, 0.0) * glowK) * 0.03;
    if (dScene < 0.004) { hitTube = true; break; }
    tRay += max(dScene * 0.8, 0.01);
    if (tRay > 5.0) { break; }
  }

  let inkColor = vec3<f32>(0.05, 0.08, 0.2);
  let deepInk = vec3<f32>(0.02, 0.03, 0.12);
  let eddyColor = vec3<f32>(0.3, 0.5, 1.0);

  var col = mix(deepInk, inkColor, newInk * 3.0);
  // ── Idea: pressure caustics ──
  // Light through the tank bends where the pressure field (a proxy for
  // the free surface) curves; its Laplacian focuses and spreads it into
  // bright and dark caustic veins in the clear water.
  let lapP = vn.a + vs.a + ve.a + vw.a - 4.0 * c.a;
  let inner = vec2<f32>(coord) - vec2<f32>(1.5);
  let wallMask = select(0.0, 1.0, all(inner >= vec2<f32>(0.0)) && all(vec2<f32>(coord) < resolution - vec2<f32>(2.0)));
  let caustic = clamp(-lapP * 1.5, -0.6, 1.0) * (1.0 - clamp(newInk * 2.0, 0.0, 1.0)) * wallMask;
  col = col + vec3<f32>(0.25, 0.45, 0.6) * caustic * (0.35 + treble * 0.3);
  col = col + eddyColor * vorticity * newInk * 2.0;
  col = col + vec3<f32>(0.6, 0.7, 1.0) * vorticity * vorticity * 0.3;

  let shear = length(newVel) * 2.0;
  let chromaR = newInk * (1.0 + shear * 0.5);
  let chromaB = newInk * (1.0 - shear * 0.3);
  col = col + vec3<f32>(chromaR * 0.15, 0.0, chromaB * 0.2) * shear;

  // Idea: coffee-ring rim. Pigment gathers where the ink gradient is steep
  // and the drop is not yet a solid fill.
  let inkEdge = length(inkGrad);
  let ring = smoothstep(0.015, 0.12, inkEdge) * smoothstep(0.7, 0.12, newInk);
  col = col + vec3<f32>(0.22, 0.16, 0.1) * ring * (0.6 + mids * 0.3);

  // ═══ b32: 3D geometry shading — filament glow + solid tube/corona hits ═══
  var depth3d = 0.0;
  var alpha3d = glowAcc * (0.4 + treble * 0.3);
  col = col + eddyColor * glowAcc * (0.6 + vorticity * 2.0 + mids * 0.4);
  if (hitTube) {
    let shade = 0.4 + 0.6 * exp(-tRay * 0.6);
    let tubeCol = mix(eddyColor, vec3<f32>(0.85, 0.92, 1.0), clamp(glowAcc, 0.0, 1.0));
    col = col + tubeCol * shade * (0.35 + vorticity * 2.0 + newInk);
    depth3d = 1.0 - tRay / 5.0;
    alpha3d = alpha3d + 0.55;
  }

  var outCol = acesToneMapping(huePreserveClamp(col * 1.5, 2.0));
  outCol += (ign(vec2<f32>(coord)) - 0.5) / 255.0;

  // ── Idea: backlit tank ──
  // With no source bound the tank used to be black, and dark ink on black
  // is invisible. A cool lightbox behind the glass shows the ink as ink;
  // the pressure caustics and a meniscus band ride on the light.
  var hasSrc = 0.0;
  for (var k: i32 = 0; k < 5; k = k + 1) {
    let pu = vec2<f32>(0.15 + 0.175 * f32(k), 0.3 + 0.1 * f32(k % 3));
    hasSrc += dot(textureSampleLevel(readTexture, u_sampler, pu, 0.0).rgb, vec3<f32>(1.0));
  }
  // Surface ripples lift and drop the bright water line (0 with no click).
  var surf = 0.0;
  if (u.config.y > 0.5) { surf = surfaceWave(uv.x, time).x; }
  let lineY = uv.y - surf * 0.02;
  let lightbox = mix(vec3<f32>(0.42, 0.55, 0.62), vec3<f32>(0.78, 0.86, 0.9), uv.y)
    * (1.0 - 0.35 * dot(uv - 0.5, uv - 0.5))
    + vec3<f32>(0.35, 0.45, 0.5) * caustic * 0.35
    + vec3<f32>(0.5, 0.55, 0.6) * smoothstep(0.965, 0.99, lineY) * smoothstep(1.0, 0.99, lineY);
  let srcColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let inputColor = select(vec4<f32>(lightbox, 1.0), srcColor, hasSrc > 0.02);
  let inputDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depth = mix(0.3, 1.0, inputDepth);

  let alpha = clamp(newInk * depth * 1.5 + vorticity * depth * 0.3 + alpha3d, 0.0, 0.95);

  var finalColor = mix(inputColor.rgb, outCol, alpha);
  // Porter-Duff "over": ink/tube coverage over whatever lies beneath
  var finalAlpha = clamp(alpha + inputColor.a * (1.0 - alpha), 0.0, 1.0);
  let px = max(1.0, resolution.y / 420.0);

  // ── Idea: surface ripples, light under the crests ──
  // A crest is a lens: it gathers light into a short ray below itself, and
  // the trough beside it leaves a shade. Both die out with depth.
  if (surf != 0.0) {
    let sink = max(WATER_Y - uv.y, 0.0);
    let ray = surf * exp(-sink * 11.0) * smoothstep(1.0, 0.97, uv.y);
    finalColor = min(finalColor * (1.0 + clamp(ray, -0.8, 1.2) * 0.3), vec3<f32>(1.0));
  }

  // ── Idea: density sheets ──
  // Where stronger ink rests under weaker ink the step is stable and draws
  // out into thin sheets. Hairlines on levels of equal density: light bends
  // through each step into a dark line with a pale one just above it.
  if (mids > 0.0) {
    // Smoothed ink and its slope (3x3 at a small stride), so the lines
    // follow layers and not single-pixel eddies.
    let st = i32(round(px * 2.0));
    let n1 = loadC(coord + vec2<i32>(0, st), maxC).b;
    let s1 = loadC(coord - vec2<i32>(0, st), maxC).b;
    let e1 = loadC(coord + vec2<i32>(st, 0), maxC).b;
    let w1 = loadC(coord - vec2<i32>(st, 0), maxC).b;
    let ne = loadC(coord + vec2<i32>(st, st), maxC).b;
    let nw = loadC(coord + vec2<i32>(-st, st), maxC).b;
    let se = loadC(coord + vec2<i32>(st, -st), maxC).b;
    let sw = loadC(coord + vec2<i32>(-st, -st), maxC).b;
    let mean = (4.0 * newInk + 2.0 * (n1 + s1 + e1 + w1) + ne + nw + se + sw) / 16.0;
    let slope = vec2<f32>(2.0 * (e1 - w1) + ne + se - nw - sw, 2.0 * (n1 - s1) + ne + nw - se - sw)
              / (8.0 * f32(st));
    if (mean > 0.02) {
      let g = length(slope);
      let level = log2(1.0 + mean * 5.0) * 2.2;
      let perPx = g * 11.0 / ((1.0 + mean * 5.0) * 0.6931) * px;
      let stable = smoothstep(0.45, 0.85, -slope.y / max(g, 1e-5));
      let resolved = smoothstep(0.012, 0.045, perPx) * smoothstep(0.4, 0.18, perPx);
      let off = (fract(level) - 0.5) / max(perPx, 1e-4);
      let dark = exp(-off * off * 1.1);
      let pale = exp(-(off + 2.0) * (off + 2.0) * 1.1);
      let sheet = stable * resolved * clamp(mids * 1.5, 0.0, 1.0);
      finalColor = mix(finalColor, vec3<f32>(0.07, 0.1, 0.32), dark * sheet * 0.75);
      finalColor = min(finalColor + vec3<f32>(0.32, 0.36, 0.4) * pale * sheet, vec3<f32>(1.0));
      finalAlpha = max(finalAlpha, dark * sheet * 0.75);
    }
  }

  // ── Idea: floor streaks ──
  // The wall layer: water on the floor lags the flow above it, and sediment
  // is combed into streaks along the solved velocity. Still water has none.
  if (bass > 0.0 && uv.y < 0.1) {
    let layer = smoothstep(0.1, 0.02, uv.y);
    let run = smoothstep(0.2, 1.6, length(newVel));
    let amt = layer * run * clamp(bass * 1.4, 0.0, 1.0);
    if (amt > 0.002) {
      let s = floorStreak(vec2<f32>(coord) + 0.5, px, time, maxC);
      finalColor = mix(finalColor, vec3<f32>(0.1, 0.13, 0.3), max(s, 0.0) * amt * 0.7);
      finalColor = min(finalColor * (1.0 + max(-s, 0.0) * amt * 0.45), vec3<f32>(1.0));
      finalAlpha = max(finalAlpha, max(s, 0.0) * amt * 0.7);
    }
  }

  // Real depth: 2D ink column vs 3D tube/corona surface, whichever is nearer
  let outDepth = clamp(max(newInk * depth, depth3d * 0.9), 0.0, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(finalColor, finalAlpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
