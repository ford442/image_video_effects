// ═══════════════════════════════════════════════════════════════════
//  Prismatic Crystal Growth
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Very High
//  Upgraded: 2026-10-18, 2026-12-14, 2026-12-27
//  Ideas: Cauchy facet fire; growth-zone banding; hopper-face recess; re-entrant twin notch; tetrahedral curvature cleavage-edge bevel glints (§12.2E Tetrahedral curvature); Beer-Lambert crystal interior absorption & ground-plane projected prismatic caustic carpet (§12.2F Beer–Lambert absorption); Ostwald breathing (each fully grown crystal slowly dissolves and regrows out of phase with its neighbours, so the lattice stays alive after growth ends); pleochroism (the hue of a crystal turns by up to 0.22 round the wheel with the angle between the view and its own optic axis, which turns with it); inclusion flecks (small bright mineral inclusions frozen in the crystal's own frame twinkle inside the facets)
//  Second pass (2026-12-27; zero in silence with no click): cleavage flash (treble: one octahedral plane family per crystal mirrors the light as a whole, in stepped terraces); settled
//       dust (mids: soft drifts with single bright grains on the carpet, thinner beside crystals); growth rim (bass: a crust with older rings where a crystal comes through the ground);
//       stress fringes (click: a strain front leaves photoelastic colour fringes in the crystals it passes)
//  A packing: ACES display RGBA in A
//  Rescue (2026-12-14): (1) a crystal whose random value was under 0.1 was shaded as ground (the ground returned the material 0.0 and the test was mat < 0.1: about one crystal in ten
//       rendered as a dark matte facet carrying the ground's caustic carpet); the ground is -1 now. (2) the click seed sat at the mirror image of the click (ripple y is top-down,
//       uv.y is up) and was an ellipse (uv spans 0..1 on both axes); it is read at 1 - y and aspect-corrected. (3) a pointer that has left the canvas parks at (-1,-1) and swung
//       the light to a grazing angle from the left; it is read as the centre. (4) growth = t * rate * (1 + 0.5 bass) multiplied time by audio, so the bass swell jumped by t * rate
//       * 0.05 per unit of bass (the size jumped on every beat, harder the later it was) and from about 45 s growth sits clamped at 1 so the audio did nothing for the rest of the run;
//       it is the monotone t * rate with a bounded 6 % bass swell on top (0.94 + 0.06), so the audio keeps working at any time. (5) the click seed's falloff was smoothstep(0.1, 0.0, d), a
//       reversed-edge call WGSL leaves undefined; it is 1 - smoothstep(0.0, 0.1, d) now, the same curve.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: .x = Growth Rate, .y = Crystal Density, .z = Prism Intensity, .w = Caustic Strength

// ═══ CHUNK: hash functions ═══
fn hash12(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn hash13(p: vec3<f32>) -> f32 {
  var p3 = fract(p * 0.1031);
  p3 = p3 + dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

// ═══ CHUNK: rotation matrices ═══
fn rotX(a: f32) -> mat3x3<f32> {
  let s = sin(a);
  let c = cos(a);
  return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn rotY(a: f32) -> mat3x3<f32> {
  let s = sin(a);
  let c = cos(a);
  return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

fn rotZ(a: f32) -> mat3x3<f32> {
  let s = sin(a);
  let c = cos(a);
  return mat3x3<f32>(c, -s, 0.0, s, c, 0.0, 0.0, 0.0, 1.0);
}

// ═══ CHUNK: SDF primitives ═══
fn sdOctahedron(p: vec3<f32>, s: f32) -> f32 {
  let q = abs(p);
  return (q.x + q.y + q.z - s) * 0.57735027;
}

fn sdDodecahedron(p: vec3<f32>, s: f32) -> f32 {
  // Approximate dodecahedron using combination of planes
  let q = abs(p);
  let d1 = dot(q, vec3<f32>(0.577, 0.577, 0.577)) - s;
  let d2 = dot(q, vec3<f32>(0.357, 0.862, 0.357)) - s;
  let d3 = dot(q, vec3<f32>(0.0, 0.526, 0.851)) - s;
  return max(max(d1, d2), d3);
}

fn sdBox(p: vec3<f32>, b: vec3<f32>) -> f32 {
  let q = abs(p) - b;
  return length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
  return mix(b, a, h) - k * h * (1.0 - h);
}

// Idea 7 — Ostwald breathing: a fully grown crystal dissolves and regrows by up to 16 % of its size on its own phase (period about 17 s); growth ramps it in from 0.3 to 0.9.
fn crystalSize(growth: f32, rand: f32, rand2: f32, t: f32) -> f32 {
  let breathe = 0.5 + 0.5 * sin(t * 0.37 + rand2 * 6.2831853);
  return mix(0.1, 0.8, growth) * (0.6 + rand * 0.4) * (1.0 - 0.16 * breathe * smoothstep(0.3, 0.9, growth));
}

// ═══ CHUNK: crystal lattice SDF ═══
fn crystalLattice(p: vec3<f32>, t: f32, growth: f32, spacing: f32) -> vec2<f32> {
  let id = floor(p / spacing + 0.5);
  let q = p - id * spacing;

  let rand = hash13(id + vec3<f32>(37.0, 17.0, 53.0));
  let rand2 = hash13(id + vec3<f32>(73.0, 31.0, 11.0));

  // Rotation per crystal
  let rotSpeed = 0.2 + rand * 0.3;
  let rotAngle = t * rotSpeed + rand2 * 6.28;
  var rp = rotX(rand * 2.0) * rotY(rotAngle) * rotZ(rand2 * 3.0) * q;

  // Growth factor determines crystal size (breathing included)
  let size = crystalSize(growth, rand, rand2, t);

  // Mix between octahedron and dodecahedron based on rand
  let crystalType = step(0.5, rand);
  var d: f32;
  if (crystalType < 0.5) {
    d = sdOctahedron(rp, size);
  } else {
    d = sdDodecahedron(rp, size * 0.9);
  }

  // Add subtle surface detail
  let detail = hash13(id * 10.0 + floor(rp * 8.0)) * 0.02 * growth;
  d = d - detail;

  return vec2<f32>(d, rand);
}

// ═══ CHUNK: scene map ═══
fn map(p: vec3<f32>, t: f32, growth: f32, spacing: f32) -> vec2<f32> {
  let lattice = crystalLattice(p, t, growth, spacing);
  // Ground plane
  let ground = p.y + 2.0;
  if (ground < lattice.x) {
    return vec2<f32>(ground, -1.0);
  }
  return lattice;
}

// ═══ CHUNK: normal calculation ═══
fn calcNormal(p: vec3<f32>, t: f32, growth: f32, spacing: f32) -> vec3<f32> {
  let e = vec2<f32>(0.001, 0.0);
  return normalize(vec3<f32>(
    map(p + e.xyy, t, growth, spacing).x - map(p - e.xyy, t, growth, spacing).x,
    map(p + e.yxy, t, growth, spacing).x - map(p - e.yxy, t, growth, spacing).x,
    map(p + e.yyx, t, growth, spacing).x - map(p - e.yyx, t, growth, spacing).x
  ));
}

// ── Idea 5: Tetrahedral Curvature Cleavage-Edge Bevel Glints (§12.2E Tetrahedral curvature) ──
fn calcCrystalCurvature(p: vec3<f32>, t: f32, growth: f32, spacing: f32) -> f32 {
  let eps = 0.012;
  let k1 = vec3<f32>( 1.0, -1.0, -1.0);
  let k2 = vec3<f32>(-1.0, -1.0,  1.0);
  let k3 = vec3<f32>(-1.0,  1.0, -1.0);
  let k4 = vec3<f32>( 1.0,  1.0,  1.0);
  let d0 = map(p, t, growth, spacing).x;
  let sum = map(p + k1 * eps, t, growth, spacing).x +
            map(p + k2 * eps, t, growth, spacing).x +
            map(p + k3 * eps, t, growth, spacing).x +
            map(p + k4 * eps, t, growth, spacing).x;
  return clamp((sum - 4.0 * d0) / (4.0 * eps), -1.0, 1.0);
}

// ═══ Native idea 1: Cauchy dispersion facet fire ═══
// Each colour channel refracts through the facet with its own index
// n(lambda) = A + B / lambda^2 (lambda in micrometres). The transmitted
// rays fan apart, so the light lobe lands at slightly different angles
// per channel — red/green/blue "fire" separates along facet edges.
fn cauchyFire(rd: vec3<f32>, n: vec3<f32>, lightDir: vec3<f32>, cauchyB: f32) -> vec3<f32> {
  let lambdas = vec3<f32>(0.65, 0.55, 0.45);
  var fire = vec3<f32>(0.0);
  for (var c = 0; c < 3; c = c + 1) {
    let ior = 1.5 + cauchyB / (lambdas[c] * lambdas[c]);
    let inside = refract(rd, n, 1.0 / ior);
    // exit through the opposite facet (mirrored normal) back into air
    let outside = refract(inside, -reflect(n, inside), ior);
    let dirOut = select(inside, outside, dot(outside, outside) > 0.5);
    fire[c] = pow(max(dot(normalize(dirOut), lightDir), 0.0), 36.0);
  }
  return fire;
}

// ═══ Native idea 2: oscillatory growth-zone banding ═══
// Real crystals deposit concentric shells as they grow (oscillatory zoning).
// Recover the crystal's local frame, look a little way into the facet along
// the refracted ray, and draw the octahedral shells laid down so far —
// more shells appear as growth advances.
fn growthZoning(p: vec3<f32>, rd: vec3<f32>, n: vec3<f32>, t: f32, growth: f32, spacing: f32, crystalRand: f32) -> vec3<f32> {
  let inner = p + refract(rd, n, 1.0 / 1.55) * 0.12;
  let id = floor(inner / spacing + 0.5);
  let q = inner - id * spacing;
  let rand = hash13(id + vec3<f32>(37.0, 17.0, 53.0));
  let rand2 = hash13(id + vec3<f32>(73.0, 31.0, 11.0));
  let rotAngle = t * (0.2 + rand * 0.3) + rand2 * 6.28;
  let rp = rotX(rand * 2.0) * rotY(rotAngle) * rotZ(rand2 * 3.0) * q;
  let size = crystalSize(growth, rand, rand2, t);
  let octaNorm = (abs(rp.x) + abs(rp.y) + abs(rp.z)) / max(size, 1e-3);
  let zones = 2.0 + growth * 8.0;
  let zc = clamp(octaNorm, 0.0, 1.0) * zones;
  let f = fract(zc);
  let line = (1.0 - smoothstep(0.0, 0.1, min(f, 1.0 - f))) * step(octaNorm, 1.05);
  // alternating impurity tint per shell
  let tint = max(hueToRGB(fract(crystalRand + floor(zc) * 0.137)), vec3<f32>(0.25));
  return tint * line;
}

// Idea 8 helper: the crystal's own y axis in world space (the rows of its rotation matrix), so the optic axis turns with the crystal.
fn crystalAxis(p: vec3<f32>, t: f32, spacing: f32) -> vec3<f32> {
  let id = floor(p / spacing + 0.5);
  let rand = hash13(id + vec3<f32>(37.0, 17.0, 53.0));
  let rand2 = hash13(id + vec3<f32>(73.0, 31.0, 11.0));
  let m = rotX(rand * 2.0) * rotY(t * (0.2 + rand * 0.3) + rand2 * 6.28) * rotZ(rand2 * 3.0);
  return vec3<f32>(m[0][1], m[1][1], m[2][1]);
}

// Idea 9 helper: inclusion flecks. Round dots on a 6-per-unit grid in the crystal's own frame (so they ride with it), about three cells in ten, each twinkling at its own rate; only inside the crystal (the same octahedral norm the zoning uses).
fn crystalFlecks(p: vec3<f32>, rd: vec3<f32>, n: vec3<f32>, t: f32, growth: f32, spacing: f32) -> f32 {
  let inner = p + refract(rd, n, 1.0 / 1.55) * 0.12;
  let id = floor(inner / spacing + 0.5);
  let q = inner - id * spacing;
  let rand = hash13(id + vec3<f32>(37.0, 17.0, 53.0));
  let rand2 = hash13(id + vec3<f32>(73.0, 31.0, 11.0));
  let rp = rotX(rand * 2.0) * rotY(t * (0.2 + rand * 0.3) + rand2 * 6.28) * rotZ(rand2 * 3.0) * q;
  let g = rp * 6.0;
  let fh = hash13(floor(g) + id * 7.0);
  let fleck = 1.0 - smoothstep(0.16, 0.42, length(fract(g) - vec3<f32>(0.5)));
  let twinkle = 0.5 + 0.5 * sin(t * (2.0 + fh * 4.0) + fh * 40.0);
  let inside = step((abs(rp.x) + abs(rp.y) + abs(rp.z)) / max(crystalSize(growth, rand, rand2, t), 1e-3), 0.95);
  return step(0.7, fh) * fleck * twinkle * inside;
}

// ── Second pass helpers (2026-12-27) ──
// The crystal at p: its lattice cell, its rotation (the one crystalLattice uses) and its size.
struct CrystalFrame { id: vec3<f32>, m: mat3x3<f32>, size: f32 };
fn crystalFrame(p: vec3<f32>, t: f32, growth: f32, spacing: f32) -> CrystalFrame {
  let id = floor(p / spacing + 0.5);
  let rand = hash13(id + vec3<f32>(37.0, 17.0, 53.0));
  let rand2 = hash13(id + vec3<f32>(73.0, 31.0, 11.0));
  let m = rotX(rand * 2.0) * rotY(t * (0.2 + rand * 0.3) + rand2 * 6.28) * rotZ(rand2 * 3.0);
  return CrystalFrame(id, m, max(crystalSize(growth, rand, rand2, t), 1e-3));
}

// Idea 11 helper: smooth value noise for the dust drifts.
fn driftNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let s = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash12(i), hash12(i + vec2<f32>(1.0, 0.0)), s.x), mix(hash12(i + vec2<f32>(0.0, 1.0)), hash12(i + vec2<f32>(1.0, 1.0)), s.x), s.y);
}

// ═══ CHUNK: Fresnel Schlick ═══
fn fresnelSchlick(cosTheta: f32, f0: vec3<f32>) -> vec3<f32> {
  return f0 + (vec3<f32>(1.0) - f0) * pow(1.0 - cosTheta, 5.0);
}

// ═══ CHUNK: crystal caustics approximation ═══
fn crystalCaustics(p: vec3<f32>, n: vec3<f32>, lightDir: vec3<f32>, t: f32) -> f32 {
  let refractDir = refract(lightDir, n, 0.75);
  let caustPos = p + refractDir * 0.5;
  let pattern = sin(caustPos.x * 15.0) * sin(caustPos.y * 15.0) * sin(caustPos.z * 15.0);
  let caustic = pow(abs(pattern), 0.5);
  return caustic * 0.4;
}

// ═══ CHUNK: bass envelope smoothing ═══
// ═══ CHUNK: branchless hue-to-RGB (replaces if/else cascade) ═══
fn hueToRGB(hue: f32) -> vec3<f32> {
  let h6 = hue * 6.0;
  let r = clamp(abs(h6 - 3.0) - 1.0, 0.0, 1.0);
  let g = clamp(2.0 - abs(h6 - 2.0), 0.0, 1.0);
  let b = clamp(2.0 - abs(h6 - 4.0), 0.0, 1.0);
  return vec3<f32>(r, g, b);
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
  let res = u.config.zw;
  if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }

  let uv = vec2<f32>(gid.xy) / res;
  let coord = vec2<i32>(i32(gid.x), i32(gid.y));
  let time = u.config.x;

  // Audio input (plasmaBuffer[0].xyz only)
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  // Parameters
  let growthRate = mix(0.05, 0.3, u.zoom_params.x);
  let crystalDensity = clamp(u.zoom_params.y, 0.0, 1.0);
  let prismIntensity = mix(0.2, 1.0, u.zoom_params.z);
  let causticStrength = mix(0.1, 0.8, u.zoom_params.w);
  // Density: lattice spacing 2.5 at default 0.5 (previous look), 3.125 sparse .. 2.0 dense
  let spacing = 2.5 * pow(1.25, 1.0 - 2.0 * crystalDensity);

  // Mouse: position controls light source direction; held = supersaturation
  let mouseRaw = u.zoom_config.yz;
  let pointerOn = mouseRaw.x >= 0.0 && mouseRaw.y >= 0.0;           // off-canvas parks at (-1,-1)
  let mousePos = select(vec2<f32>(0.5), mouseRaw, pointerOn);
  let held = select(0.0, 1.0, u.zoom_config.w > 0.5);
  let lightDir = normalize(vec3<f32>(
    (mousePos.x - 0.5) * 3.0,
    0.8 + (0.5 - mousePos.y) * 0.5,
    -1.0
  ));

  // Audio-reactive: bass drives growth rate, mids drive crystal rotation.
  // Stateless: the renderer re-uploads all of extraBuffer every frame, so
  // no envelope/growth scalar can persist there.
  let smoothBass = bass;
  // Second pass gates: exactly 0 in silence.
  let bassOn = bass / (bass + 0.3);
  let midsOn = mids / (mids + 0.25);
  let trebleOn = treble / (treble + 0.2);

  // Time-based growth, monotonic in time at a fixed rate; bass is a bounded 6 % swell on top, not a multiplier of time (0.94 + 0.06 keeps headroom after full growth).
  let growth = clamp(time * growthRate / 10.0, 0.0, 1.0) * 0.94 + smoothBass * 0.06;

  // Held mouse: supersaturated solution — crystals jump ahead in growth
  let storedGrowth = clamp(growth + held * 0.15 * (1.0 + bass * 0.5), 0.0, 1.0);

  // Temporal feedback (ACES display RGBA from previous frame)
  let prevState = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1)), 0);

  // Camera setup
  let aspect = res.x / res.y;
  var screenUV = (uv - 0.5) * vec2<f32>(aspect, 1.0) * 2.0;

  // Slow orbit
  let camAngle = time * 0.1 + mids * 0.3;
  let camDist = 6.0;
  var ro = vec3<f32>(sin(camAngle) * camDist, 2.0 + sin(time * 0.05) * 0.5, cos(camAngle) * camDist);
  var rd = normalize(vec3<f32>(screenUV.x, screenUV.y, 1.5));

  // Raymarch
  var t = 0.0;
  var mat = 0.0;
  var p = ro;
  var hit = false;
  var crystalRand = 0.0;

  for (var i = 0; i < 120; i = i + 1) {
    p = ro + rd * t;
    let res2 = map(p, time, storedGrowth, spacing);
    let d = res2.x;
    mat = res2.y;
    crystalRand = res2.y;

    if (d < 0.001) {
      hit = true;
      break;
    }
    if (t > 30.0) { break; }
    // ═══ CHUNK: distance-based ray-step LOD (perf) ═══
    // Relax stride from 0.7x near the camera (lattice detail matters)
    // toward 1.0x past t=20 — empty space toward the horizon resolves
    // with fewer iterations, and any residual under-stepping is masked
    // by the temporal blend + background gradient.
    let stepLOD = mix(0.7, 1.0, smoothstep(0.0, 20.0, t));
    t = t + d * stepLOD;
  }

  var color = vec3<f32>(0.0);
  var alpha = 0.0;
  var thickness = 0.0;

  if (hit) {
    let n = calcNormal(p, time, storedGrowth, spacing);
    let v = -rd;

    // Thickness estimation: sample slightly inside
    let innerP = p - n * 0.05;
    let innerD = map(innerP, time, storedGrowth, spacing).x;
    thickness = clamp(abs(innerD) * 8.0, 0.05, 1.0);

    if (mat < 0.0) {
      // Ground plane with Idea 6: Projected Prismatic Caustic Carpet from overhead crystal lattice
      let diff = max(dot(n, lightDir), 0.0);
      let cPos = p.xz + lightDir.xz * 1.4;
      let cDisp = prismIntensity * 0.18;
      let cR = pow(abs(sin((cPos.x + cDisp) * 6.5 / spacing + time * 0.4) * cos((cPos.y - cDisp) * 6.5 / spacing - time * 0.3)), 6.0);
      let cG = pow(abs(sin(cPos.x * 6.5 / spacing + time * 0.4) * cos(cPos.y * 6.5 / spacing - time * 0.3)), 6.0);
      let cB = pow(abs(sin((cPos.x - cDisp) * 6.5 / spacing + time * 0.4) * cos((cPos.y + cDisp) * 6.5 / spacing - time * 0.3)), 6.0);
      let groundCaustic = vec3<f32>(cR, cG, cB) * causticStrength * storedGrowth * (0.45 + bass * 0.4);
      color = vec3<f32>(0.08, 0.1, 0.15) * (diff * 0.5 + 0.2) + groundCaustic;
      alpha = clamp(0.85 + diff * 0.12, 0.85, 0.98);

      if (bassOn + midsOn > 0.0) {
        let near = crystalLattice(p, time, storedGrowth, spacing);   // x = distance from this ground point to the crystal over it
        let pxW = t / (0.75 * res.y);                               // one pixel at this distance, world units
        // IDEA 11 — settled dust: soft drifts that dull the carpet where they are deep, thinner in the shelter of a crystal, with single grains that catch the light.
        let drift = smoothstep(0.35, 0.8, driftNoise(p.xz * 1.3 + vec2<f32>(4.0, 9.0)) * 0.65 + driftNoise(p.xz * 3.7) * 0.35);
        let open = 1.0 - exp(-max(near.x, 0.0) * 2.5);
        let depthD = drift * open * midsOn;
        color = mix(color, vec3<f32>(0.23, 0.21, 0.24) * (0.45 + diff * 0.75), depthD * 0.75);
        let gc = p.xz * 13.0;
        let gh = hash12(floor(gc) + vec2<f32>(17.0, 41.0));
        let gd = length(fract(gc) - (0.3 + 0.4 * vec2<f32>(gh, fract(gh * 57.0)))) / 13.0;
        let gr = max(0.010, pxW * 0.8);
        let glint = pow(0.5 + 0.5 * sin(time * (0.8 + gh) + gh * 90.0 + rd.x * 20.0), 6.0);
        let grain = exp(-gd * gd / (gr * gr)) * step(0.6, gh) * (1.0 - smoothstep(0.012, 0.04, pxW));
        color = color + vec3<f32>(1.0, 0.92, 0.8) * grain * (0.12 + glint * 0.9) * (0.3 + 0.7 * drift) * open * midsOn;
        // IDEA 12 — growth rim: a thin mineral crust in the crystal's own colour along the contact line, with two fainter rings from earlier growth outside it.
        // Only a crystal that comes through the ground has a contact line: test the ground point on the crystal's own axis.
        let cellMid = floor(p / spacing + 0.5) * spacing;
        let breaksOut = 1.0 - smoothstep(-0.12, -0.02, crystalLattice(vec3<f32>(cellMid.x, p.y, cellMid.z), time, storedGrowth, spacing).x);
        let crust = max(hueToRGB(fract(near.y + prismIntensity * 0.2)), vec3<f32>(0.3));
        let ringA = exp(-pow(max(near.x, 0.0) / max(0.030, pxW * 1.2), 2.0));
        let ringB = exp(-pow((near.x - 0.11) / max(0.012, pxW), 2.0));
        let ringC = exp(-pow((near.x - 0.19) / max(0.010, pxW), 2.0));
        color = color + mix(crust, vec3<f32>(1.0), 0.1) * (ringA * 1.1 + ringB * 0.35 + ringC * 0.18) * bassOn * breaksOut * smoothstep(0.1, 0.6, storedGrowth);
      }
    } else {
      // Crystal material
      // Diffuse
      let diff = max(dot(n, lightDir), 0.0);

      // Specular
      let halfVec = normalize(lightDir + v);
      let spec = pow(max(dot(n, halfVec), 0.0), 64.0);

      // Fresnel for glass-like translucency
      let fresnel = fresnelSchlick(max(dot(n, v), 0.0), vec3<f32>(0.04, 0.06, 0.08));
      let fresnelScalar = (fresnel.x + fresnel.y + fresnel.z) / 3.0;

      // Crystal color based on orientation (prismatic dispersion)
      let hue = fract(crystalRand + dot(n, vec3<f32>(1.0, 0.5, 0.3)) * 0.3 + prismIntensity * 0.2);
      // Idea 8 — pleochroism: looking along the crystal's optic axis it shows its own colour, across it the hue has turned 0.22 round the wheel (a rotation, so the saturation holds).
      let pleo = smoothstep(0.1, 0.9, abs(dot(rd, crystalAxis(p, time, spacing))));
      let crystalCol = max(hueToRGB(fract(hue + 0.22 * pleo)), vec3<f32>(0.2));

      // ── Idea 6: Beer-Lambert Crystal Interior Absorption (§12.2F Beer–Lambert absorption) ──
      let beerAbsorb = exp(-thickness * (vec3<f32>(1.0) - crystalCol) * 2.2);

      // Base crystal color attenuated by Beer-Lambert optical path
      color = crystalCol * beerAbsorb * (diff * 0.6 + 0.18);

      // ── Idea 5: Tetrahedral Curvature Cleavage-Edge Bevel Glints (§12.2E Tetrahedral curvature) ──
      let curv = calcCrystalCurvature(p, time, storedGrowth, spacing);
      let ridgeBevel = max(0.0, curv);
      color = color + mix(crystalCol, vec3<f32>(1.0, 0.98, 0.95), 0.65) * ridgeBevel * (0.35 + treble * 0.45) * prismIntensity;

      // Specular highlight
      color = color + vec3<f32>(1.0, 0.95, 0.9) * spec * 0.8;

      // Internal glow / subsurface scattering approximation
      let sss = pow(max(dot(n, -lightDir), 0.0), 2.0) * 0.3;
      color = color + crystalCol * beerAbsorb * sss * prismIntensity;

      // Caustics — early exit: skip the refract/sin chain on thin edges
      // where causticStrength * thickness is below visibility threshold
      if (causticStrength * thickness > 0.04) {
        let caustic = crystalCaustics(p, n, lightDir, time);
        color = color + vec3<f32>(0.8, 0.9, 1.0) * caustic * causticStrength * (1.0 + bass * 0.4);
      }

      // Idea 1: Cauchy dispersion fire — B grows with Prism Intensity, treble sparkles
      let cauchyB = 0.012 + prismIntensity * 0.05;
      let fire = cauchyFire(rd, n, lightDir, cauchyB);
      color = color + fire * prismIntensity * (0.7 + treble * 0.5) * (1.0 + held * 0.5);

      // Idea 2: oscillatory growth zoning visible through the facet
      let zoning = growthZoning(p, rd, n, time, storedGrowth, spacing, crystalRand);
      color = color + zoning * 0.22 * (1.0 - fresnelScalar) * (1.0 + mids * 0.4);
      // Idea 9: inclusion flecks twinkling inside the facet
      color = color + vec3<f32>(1.0, 0.95, 0.85) * crystalFlecks(p, rd, n, time, storedGrowth, spacing) * 4.5 * (0.6 + treble * 0.8) * (1.0 - 0.5 * fresnelScalar);

      // Idea: hopper faces — centers lag the edges, so the facet middle recesses as growth advances.
      let hopper = (1.0 - fresnelScalar) * (1.0 - spec) * storedGrowth;
      color = color * (1.0 - hopper * 0.32);
      // Idea: re-entrant twin notch — a bright groove where a twin plane meets the facet.
      let twinAxis = normalize(vec3<f32>(fract(crystalRand * 3.1) - 0.5, 0.15, fract(crystalRand * 7.7) - 0.5) + vec3<f32>(0.05, 0.2, 0.05));
      let notch = exp(-abs(dot(n, twinAxis)) * 22.0) * fresnelScalar;
      color = color + vec3<f32>(0.9, 0.96, 1.0) * notch * prismIntensity * (0.35 + treble * 0.2);

      // ── Second pass (2026-12-27) ──
      let fr = crystalFrame(p, time, storedGrowth, spacing);
      let local = fr.m * (p + refract(rd, n, 1.0 / 1.55) * 0.16 - fr.id * spacing) / fr.size;   // a point a little inside the facet, crystal frame, unit size
      // IDEA 10 — cleavage flash: the plane family mirrors the light as a whole when the crystal turns to it, broken by straight steps where the cleavage jumps a layer.
      if (trebleOn > 0.0) {
        let mirror = pow(abs(dot(vec3<f32>(0.57735027) * fr.m, halfVec)), 18.0);
        let ledgeC = local.x - local.y;
        let ledge = floor(ledgeC * 3.0 + 0.6 * sin(floor((local.x + local.y - 2.0 * local.z) * 2.0) * 2.4));
        let terrace = hash12(vec2<f32>(ledge, fr.id.x + fr.id.y * 7.0 + fr.id.z * 13.0));
        color = color + mix(crystalCol, vec3<f32>(1.0), 0.7) * mirror * (0.25 + 0.95 * step(0.4, terrace)) * trebleOn * prismIntensity * 1.3;
      }
      // IDEA 12 — growth rim, crystal side: the crust climbs a little way up the facet from the ground.
      let foot = max(p.y + 2.0, 0.0) / 0.045;
      color = color + mix(crystalCol, vec3<f32>(1.0), 0.4) * exp(-foot * foot) * bassOn * smoothstep(0.1, 0.6, storedGrowth) * 0.8;
      // IDEA 13 — stress fringes: a click sends a strain front through the lattice; between crossed polarisers strained crystal shows I = sin^2(pi G / lambda) and relaxes back to clear.
      var stress = 0.0;
      let rc = min(u32(u.config.y), 50u);
      for (var r = 0u; r < rc; r = r + 1u) {
        let age = time - u.ripples[r].z;
        if (age < 0.0 || age > 3.5) { continue; }
        let since = age - length((uv - genRippleUv(r)) * vec2<f32>(aspect, 1.0)) / 0.8;   // seconds since the front passed this pixel
        stress = max(stress, smoothstep(0.0, 0.12, since) * exp(-max(since, 0.0) * 1.3) * (1.0 - smoothstep(2.8, 3.5, age)));
      }
      if (stress > 0.0) {
        let retard = stress * (420.0 + 1700.0 * abs(local.x * local.y + 0.35 * local.z * local.z));   // nm: hyperbolic isochromes about the crystal's own axes
        let s3 = sin(3.14159265 * retard / vec3<f32>(650.0, 540.0, 450.0));
        color = mix(color, color * (0.35 + 0.75 * s3 * s3) + s3 * s3 * 0.22, min(stress * 1.4, 0.9));
      }

      // Rim light
      let rim = pow(1.0 - max(dot(n, v), 0.0), 4.0);
      color = color + crystalCol * rim * 0.5;

      // Alpha = crystal thickness: thin edges transparent, thick centers opaque
      alpha = mix(0.25, 0.95, thickness);
      // Boost alpha where Fresnel is high (edges glow more)
      alpha = mix(alpha, 0.6, fresnelScalar * 0.5);
      // Dispersion fire adds emissive coverage
      alpha = alpha + dot(fire, vec3<f32>(0.333)) * 0.15 + ridgeBevel * 0.1;
    }
  } else {
    // Background
    color = vec3<f32>(0.02, 0.03, 0.06);
    // Subtle gradient
    color = color + vec3<f32>(0.01, 0.01, 0.03) * (1.0 - uv.y);
    alpha = 0.0;
    thickness = 0.0;
  }

  // Ripple interaction: add crystal seeds
  let rippleCount = min(u32(u.config.y), 50u);
  for (var r = 0u; r < rippleCount; r = r + 1u) {
    let ripple = u.ripples[r];
    let rAge = time - ripple.z;
    if (rAge < 0.0 || rAge > 2.0) { continue; }
    let rDist = length((uv - genRippleUv(r)) * vec2<f32>(aspect, 1.0));   // a circle, not an ellipse
    let rInfluence = (1.0 - smoothstep(0.0, 0.1, rDist)) * exp(-rAge * 2.0);   // forward edges (the reversed smoothstep is undefined in WGSL)
    color = color + vec3<f32>(0.9, 0.8, 1.0) * rInfluence * 0.5;
    alpha = alpha + rInfluence * 0.3;
  }

  color = clamp(color, vec3<f32>(0.0), vec3<f32>(1.5));
  color = color / (1.0 + color * 0.3);
  color = clamp(color, vec3<f32>(0.0), vec3<f32>(1.0));
  alpha = clamp(alpha, 0.0, 1.0);

  // Depth from raymarch for chromatic + pass-through
  let depthVal = clamp(t / 30.0, 0.0, 1.0);

  color = acesToneMap(color * 1.1 * (1.0 + bass * 0.15));

  // Chromatic aberration
  let caStr = 0.003 * (1.0 + smoothBass) + depthVal * 0.001;
  color = vec3<f32>(color.r + caStr, color.g, color.b - caStr * 0.5);
  color = clamp(color, vec3<f32>(0.0), vec3<f32>(1.0));

  // Temporal blend in display space for smooth growth transitions
  color = mix(color, prevState.rgb, 0.08);
  alpha = clamp(mix(alpha, prevState.a, 0.05), 0.0, 1.0);

  let finalColor = vec4<f32>(color, alpha);
  textureStore(writeTexture, coord, finalColor);
  textureStore(dataTextureA, coord, finalColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depthVal, 0.0, 0.0, 0.0));
}
