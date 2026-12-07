// ═══════════════════════════════════════════════════════════════════
//  Gen Biomechanical Hive Julia
//  Category: advanced-hybrid
//  Features: raymarched, quaternion-julia, biomechanical, mouse-driven, audio-reactive
//  Complexity: Very High
//  Chunks From: gen-biomechanical-hive.wgsl, spec-quaternion-julia.wgsl
//  Created: 2026-04-18
//  By: Agent CB-5 — Generative & Hybrid Enhancer
//  Upgraded: 2026-10-19, 2026-11-30, 2026-12-07
//  Ideas: orbit-trap veins on the Julia core (§12.2E); step-count AO in
//         the hive chambers (§12.2E); core bioluminescence on the chitin
//         via soft inverse-square (§12.2F); peristaltic contraction rings
//         travelling down the tunnel (bass-deepened); membrane translucency
//         (core light through thin chitin, mids-lifted); luciferin
//         afterglow (C read at the camera-reprojected texel, re-tinted in
//         the core hue); haemolymph feed lines (sap pulses running inward
//         along the rib grooves)
//  A packing: ACES display RGBA (read back as C in display space); depth = t / 100
// ═══════════════════════════════════════════════════════════════════
//  A biomechanical hive where each cell contains a living quaternion
//  Julia fractal core. The chitinous exoskeleton surrounds morphing
//  4D fractal organisms that pulse with bioluminescence.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ CHUNK: hash (from gen-biomechanical-hive.wgsl) ═══
fn hash(p: vec3<f32>) -> f32 {
  let p3 = fract(p * 0.1031);
  let d = dot(p3, vec3<f32>(p3.y + 19.19, p3.z + 19.19, p3.x + 19.19));
  return fract((p3.x + p3.y) * p3.z + d);
}

fn noise(p: vec3<f32>) -> f32 {
  var i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(mix(hash(i + vec3<f32>(0.0, 0.0, 0.0)), hash(i + vec3<f32>(1.0, 0.0, 0.0)), u.x),
                 mix(hash(i + vec3<f32>(0.0, 1.0, 0.0)), hash(i + vec3<f32>(1.0, 1.0, 0.0)), u.x), u.y),
             mix(mix(hash(i + vec3<f32>(0.0, 0.0, 1.0)), hash(i + vec3<f32>(1.0, 0.0, 1.0)), u.x),
                 mix(hash(i + vec3<f32>(0.0, 1.0, 1.0)), hash(i + vec3<f32>(1.0, 1.0, 1.0)), u.x), u.y), u.z);
}

fn fbm(p: vec3<f32>) -> f32 {
  var val = 0.0;
  var amp = 0.5;
  var pos = p;
  for (var i = 0; i < 4; i++) {
    val += amp * noise(pos);
    pos = pos * 2.0;
    amp *= 0.5;
  }
  return val;
}

fn sdHexPrism(p: vec3<f32>, h: vec2<f32>) -> f32 {
  let k = vec3<f32>(-0.8660254, 0.5, 0.57735027);
  let p_abs = abs(p);
  let dot_k_p = dot(k.xy, p_abs.xy);
  let offset = 2.0 * min(dot_k_p, 0.0);
  var p_xy = p_abs.xy - vec2<f32>(offset * k.x, offset * k.y);
  let d = vec2<f32>(
     length(p_xy - vec2<f32>(clamp(p_xy.x, -k.z*h.x, k.z*h.x), h.x)) * sign(p_xy.y - h.x),
     p_abs.z - h.y
  );
  return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

// ═══ CHUNK: quaternionMul (from spec-quaternion-julia.wgsl) ═══
fn quaternionMul(a: vec4<f32>, b: vec4<f32>) -> vec4<f32> {
  return vec4<f32>(
    a.x*b.x - a.y*b.y - a.z*b.z - a.w*b.w,
    a.x*b.y + a.y*b.x + a.z*b.w - a.w*b.z,
    a.x*b.z - a.y*b.w + a.z*b.x + a.w*b.y,
    a.x*b.w + a.y*b.z - a.z*b.y + a.w*b.x
  );
}

// ═══ CHUNK: quaternionJuliaDE (from spec-quaternion-julia.wgsl) ═══
fn quaternionJuliaDE(p: vec3<f32>, c: vec4<f32>) -> f32 {
  var q = vec4<f32>(p, 0.0);
  var dq = vec4<f32>(1.0, 0.0, 0.0, 0.0);
  for (var i: i32 = 0; i < 8; i = i + 1) {
    dq = 2.0 * quaternionMul(q, dq);
    q = quaternionMul(q, q) + c;
    if (dot(q, q) > 256.0) { break; }
  }
  let r = length(q);
  let dr = length(dq);
  return 0.5 * r * log(r) / max(dr, 0.001);
}

// ── Idea 1: orbit-trap veins (§12.2E) ───────────────────────────────
// Re-runs the core's own quaternion iteration once at the hit point and
// keeps the closest approach of the orbit to the origin and to the w=0
// plane: thin minima trace veins through the organism's body.
fn quaternionJuliaTrap(p: vec3<f32>, c: vec4<f32>) -> vec2<f32> {
  var q = vec4<f32>(p, 0.0);
  var trapPt = 1e9;
  var trapPlane = 1e9;
  for (var i: i32 = 0; i < 8; i = i + 1) {
    q = quaternionMul(q, q) + c;
    trapPt = min(trapPt, length(q.xyz));
    trapPlane = min(trapPlane, abs(q.w));
    if (dot(q, q) > 256.0) { break; }
  }
  return vec2<f32>(trapPt, trapPlane);
}

fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3(0.0), vec3(1.0));
}

// Idea 4 squeeze depth (0.16 + 0.12 * bass), set once per invocation in main()
// so map() does not reload plasmaBuffer on every march step.
var<private> g_squeezeAmp: f32 = 0.16;

// Scene map: hex hive with Julia core
fn map(p: vec3<f32>, time: f32, c: vec4<f32>, density: f32, biomass: f32, pulseSpeed: f32) -> vec2<f32> {
  let cell_size = 12.0 / density;
  let spacing = vec3<f32>(cell_size * 2.0, cell_size * 2.0, cell_size * 4.0);
  let id = floor((p + spacing * 0.5) / spacing);
  let local_p = (fract((p + spacing * 0.5) / spacing) - 0.5) * spacing;

  let hex_h = vec2<f32>(cell_size * 0.8, cell_size * 1.8);
  let d_hex = sdHexPrism(local_p, hex_h * 0.9);
  let d_base = -d_hex;

  // Ribs/Pipes
  let rib_freq = 10.0;
  let rib_amp = 0.05;
  let ribs = sin(local_p.z * rib_freq) * rib_amp;

  // Organic displacement
  var pulse = sin(time * pulseSpeed * 2.0) * 0.5 + 0.5;
  let noise_val = fbm(p * 2.0 + vec3<f32>(0.0, 0.0, time * 0.2));
  let displacement = noise_val * biomass * 0.5;
  let breathing = sin(time + p.z) * 0.05;

  // ── Idea 4: peristaltic contraction rings ───────────────────────────
  // The standing "breathing" term gets a travelling muscular counterpart: a
  // narrow constriction band runs down the tunnel (+z) and squeezes the walls
  // inward. Bass deepens the squeeze (amplitude only, clamped; phase is time).
  let periW = 0.5 + 0.5 * sin(p.z * 0.9 - time * (0.8 + 1.6 * pulseSpeed));
  let peri2 = periW * periW;
  let peri4 = peri2 * peri2;
  let squeeze = peri4 * peri4 * cell_size * g_squeezeAmp;

  let d_organic = d_base + ribs + displacement + breathing - squeeze;

  // Quaternion Julia core instead of sphere
  let juliaScale = cell_size * 0.15;
  let juliaLocal = local_p / juliaScale;
  let d_julia = quaternionJuliaDE(juliaLocal, c) * juliaScale;

  // Combine walls and Julia core
  let d_final = min(d_organic, d_julia);

  var mat = 1.0;
  if (d_julia < d_organic) {
    mat = 2.0;
  }

  return vec2<f32>(d_final, mat);
}

fn calcNormal(p: vec3<f32>, time: f32, c: vec4<f32>, density: f32, biomass: f32, pulseSpeed: f32) -> vec3<f32> {
  let e = 0.001;
  var d = map(p, time, c, density, biomass, pulseSpeed).x;
  return normalize(vec3<f32>(
    map(p + vec3<f32>(e, 0.0, 0.0), time, c, density, biomass, pulseSpeed).x - d,
    map(p + vec3<f32>(0.0, e, 0.0), time, c, density, biomass, pulseSpeed).x - d,
    map(p + vec3<f32>(0.0, 0.0, e), time, c, density, biomass, pulseSpeed).x - d
  ));
}

// ── Idea 2: step-count AO (§12.2E) ──────────────────────────────────
// Five probes along the normal with the hive's own map(): rib grooves,
// wall/core junctions and the cell corners fill with shadow.
fn hiveAO(p: vec3<f32>, n: vec3<f32>, time: f32, c: vec4<f32>, density: f32, biomass: f32, pulseSpeed: f32) -> f32 {
  let cell_size = 12.0 / density;
  var occ = 0.0;
  var sca = 1.0;
  for (var i = 1; i <= 5; i = i + 1) {
    let h = cell_size * (0.01 + 0.10 * f32(i) / 5.0);
    occ += (h - map(p + n * h, time, c, density, biomass, pulseSpeed).x) * sca;
    sca *= 0.5;
  }
  return clamp(1.0 - 3.0 * occ / cell_size, 0.0, 1.0);
}

fn raymarch(ro: vec3<f32>, rd: vec3<f32>, time: f32, c: vec4<f32>, density: f32, biomass: f32, pulseSpeed: f32) -> vec2<f32> {
  var t = 0.0;
  var mat = 0.0;
  // Rescue (2026-11-30): the camera flies down the cell axis (x = y = 0), so every
  // cell it passes through puts it inside the end-cap chitin and then inside the
  // Julia core; the march hit at t = 0 and the frame went flat (black or one core
  // colour) for long stretches. Near clip: step out of whatever solid holds the
  // camera before marching, so the membrane is passed through instead.
  for (var k = 0; k < 32; k = k + 1) {
    let d0 = map(ro + rd * t, time, c, density, biomass, pulseSpeed).x;
    if (d0 >= 0.002) { break; }
    t += max(-d0, 0.03) + 0.002;
  }
  for(var i=0; i<100; i++) {
    var p = ro + rd * t;
    var res = map(p, time, c, density, biomass, pulseSpeed);
    var d = res.x;
    mat = res.y;
    if(d < 0.001 || t > 100.0) { break; }
    t += d;
  }
  return vec2<f32>(t, mat);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
    return;
  }

  var uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;

  let mouse = u.zoom_config.yz;
  let time = u.config.x;

  let density = mix(4.0, 10.0, u.zoom_params.x);
  let pulseSpeed = u.zoom_params.y;
  let biomass = u.zoom_params.z;
  let morphSpeed = mix(0.1, 1.0, u.zoom_params.w);
  g_squeezeAmp = 0.16 + 0.12 * clamp(plasmaBuffer[0].x, 0.0, 1.0);

  let yaw = (mouse.x - 0.5) * 6.28;
  let pitch = ((mouse.y - 0.5)) * 3.14;

  let cam_pos = vec3<f32>(0.0, 0.0, time * 2.0);
  let ro = cam_pos;

  let forward = normalize(vec3<f32>(sin(yaw), sin(pitch), cos(yaw)));
  let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), forward));
  let up = cross(forward, right);
  let rd = normalize(forward + right * uv.x + up * uv.y);

  // Animate 4D Julia constant
  let t = time * morphSpeed;
  let c = vec4<f32>(
    -0.2 + 0.1 * sin(t * 0.7),
    0.6 + 0.15 * cos(t * 0.5),
    0.1 * sin(t * 0.3),
    0.2 * cos(t * 0.4)
  );

  var res = raymarch(ro, rd, time, c, density, biomass, pulseSpeed);
  var t_dist = res.x;
  var mat = res.y;

  let hue = f32(t_dist) * 0.05 + time * 0.05;
  let coreHue = vec3<f32>(
    0.5 + 0.5 * cos(6.28318 * (hue + 0.0)),
    0.5 + 0.5 * cos(6.28318 * (hue + 0.33)),
    0.5 + 0.5 * cos(6.28318 * (hue + 0.67))
  );

  var color = vec3<f32>(0.0);
  var alpha = 1.0;
  let fogColor = vec3<f32>(0.01, 0.01, 0.02);

  if (t_dist < 100.0) {
    var p = ro + rd * t_dist;
    let n = calcNormal(p, time, c, density, biomass, pulseSpeed);
    let lightDir = normalize(vec3<f32>(0.5, 0.8, -0.5));

    var pulse = sin(time * pulseSpeed * 5.0) * 0.5 + 0.5;
    var baseColor = vec3<f32>(0.1, 0.1, 0.15);

    let cell_size = 12.0 / density;
    let spacing = vec3<f32>(cell_size * 2.0, cell_size * 2.0, cell_size * 4.0);
    let local_p = (fract((p + spacing * 0.5) / spacing) - 0.5) * spacing;

    var emission = vec3<f32>(0.0);
    var veinGlow = 0.0;

    if (mat == 2.0) {
      // Julia core coloring
      baseColor = coreHue;
      baseColor = baseColor * (1.0 + pulse * 0.5);
      baseColor += fbm(p * 5.0) * 0.2;

      // Idea 1: veins where the orbit grazes its traps, pulsing with the core
      let juliaScale = cell_size * 0.15;
      let trap = quaternionJuliaTrap(local_p / juliaScale, c);
      veinGlow = exp(-trap.x * 6.0) * 0.6 + exp(-trap.y * 30.0) * 0.8;
      baseColor = mix(baseColor * 0.7, baseColor, smoothstep(0.0, 0.5, veinGlow));
      emission += mix(coreHue, vec3<f32>(1.0), 0.35) * veinGlow * (0.4 + 0.8 * pulse);
    } else {
      // Chitinous wall
      let rib_freq_wall = 10.0; // the rib frequency map() uses
      let refl = reflect(-rd, n);
      let spec = pow(max(dot(refl, lightDir), 0.0), 16.0);
      baseColor += vec3<f32>(1.0) * spec * 0.5;
      let rim = pow(1.0 - max(dot(n, -rd), 0.0), 4.0);
      baseColor += vec3<f32>(0.2, 0.3, 0.4) * rim;

      // ── Idea 3: core bioluminescence on the chitin (§12.2F) ──────────
      // The cell's own core sits at its centre: walls catch its light with
      // a soft inverse-square falloff, facing-weighted, riding the pulse.
      let toCore = -local_p;
      let r0 = cell_size * 0.35;
      let fall = (r0 * r0) / (dot(toCore, toCore) + r0 * r0);
      let facing = max(dot(n, normalize(toCore + vec3<f32>(1e-4))), 0.0) * 0.7 + 0.3;
      emission += coreHue * fall * facing * (0.25 + 0.5 * pulse);

      // ── Idea 5: membrane translucency ───────────────────────────────
      // One inward probe of the hive's own map(): where the chitin under the
      // hit is thinner than the probe depth (rib crests, fbm blisters, the
      // squeezed band) the core's light shines through, Beer-Lambert style.
      // Mids raise the transmitted light (clamped).
      let hIn = cell_size * 0.15;
      let dIn = map(p - n * hIn, time, c, density, biomass, pulseSpeed).x;
      let thick = clamp(-dIn / hIn, 0.0, 1.0);
      let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
      let transmit = exp(-3.0 * thick) - exp(-3.0);
      emission += mix(coreHue, vec3<f32>(1.0, 0.55, 0.3), 0.35) * transmit * (4.0 + 3.0 * mids) * (0.5 + 0.5 * fall);

      // ── Idea 7: haemolymph feed lines ───────────────────────────────
      // The hive feeds its organisms: sap pulses glow in the recessed rib
      // grooves (where the rib term pushes the wall back) and travel inward
      // along |z| toward the cell's core at a constant rate.
      let groove = smoothstep(0.55, 0.95, sin(local_p.z * rib_freq_wall));
      let sz = abs(local_p.z) / cell_size;
      let feedW = 0.5 + 0.5 * sin(sz * 9.0 + time * 3.0);
      let feed2 = feedW * feedW;
      let feed = feed2 * feed2 * feedW * feedW;
      emission += mix(vec3<f32>(1.0, 0.55, 0.12), coreHue, 0.3) * groove * feed * 0.9;
    }

    let diff = max(dot(n, lightDir), 0.0);
    let ao = hiveAO(p, n, time, c, density, biomass, pulseSpeed);
    color = baseColor * (diff * 0.8 + 0.2) * ao + emission * mix(0.6, 1.0, ao);

    let fogAmount = 1.0 - exp(-t_dist * 0.05);
    color = mix(color, fogColor, fogAmount);

    alpha = select(0.75, 0.55 + pulse * 0.2, mat == 2.0);
    alpha = clamp(alpha + veinGlow * 0.1, 0.35, 0.95);
  } else {
    color = fogColor;
  }

  var outRGB = toneMapACES(max(color, vec3<f32>(0.0)));

  // ── Idea 6: luciferin afterglow (the C read) ───────────────────────
  // Bioluminescent flashes rise fast and fade slowly. Last frame's picture
  // is fetched where this hit point sat in last frame's camera (the camera
  // flew 2 u/s * 1/60 s less far down +z, same yaw/pitch), so the tunnel
  // walls stay registered and only what changed (the core's pulse dimming,
  // morphing veins) leaves a glow. Only hot history counts, and only its
  // brightness: it is re-tinted in this cell's core hue, so a foreign picture
  // in C (slot switch) never latches. held luma = 0.95 * C luma -> gain < 1.
  // The glow lives on the organism only (the core surface hit this frame), so
  // a reprojection miss (other frame rates, fast pointer turns) can never drag
  // glow across walls or fog. Display space (A is ACES display). Decay is per
  // frame (frame-rate bound).
  if (t_dist < 100.0 && mat == 2.0) {
    let lw = vec3<f32>(0.2126, 0.7152, 0.0722);
    let v = rd * min(t_dist, 100.0) + vec3<f32>(0.0, 0.0, 2.0 / 60.0);
    let fz = dot(v, forward);
    if (fz > 1e-3) {
      let uvPrev = vec2<f32>(dot(v, right), dot(v, up)) / fz;
      let pix = vec2<i32>(floor(uvPrev * resolution.y + 0.5 * resolution + 0.5));
      let pc = clamp(pix, vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1));
      let prev = textureLoad(dataTextureC, pc, 0);
      let prevL = dot(clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.0)), lw);
      // History is ours only if it was a hive hit: this shader writes alpha
      // 0.35..0.95 on hits and 1.0 on fog, so a zero C (a = 0) or another
      // effect's opaque picture (a = 1) is rejected outright.
      let ours = step(0.3, prev.a) * step(prev.a, 0.96);
      let hot = smoothstep(0.18, 0.5, prevL) * ours;
      let tint = mix(coreHue, vec3<f32>(1.0), 0.35);
      let tintN = tint / max(dot(tint, lw), 0.2);
      let deficit = max(prevL * 0.95 * hot - dot(outRGB, lw), 0.0);
      outRGB = min(outRGB + tintN * deficit, vec3<f32>(1.0));
    }
  }

  let display = vec4<f32>(outRGB, alpha);
  textureStore(writeTexture, vec2<u32>(global_id.xy), display);
  textureStore(dataTextureA, vec2<i32>(global_id.xy), display);
  textureStore(writeDepthTexture, vec2<u32>(global_id.xy), vec4<f32>(t_dist / 100.0, 0.0, 0.0, 0.0));
}
