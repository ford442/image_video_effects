// ═══════════════════════════════════════════════════════════════
//  Fluid Vortex – Pass 1: Velocity Field & Vorticity
//  Category: distortion
//  Features: multi-pass-1, vortex dynamics, Biot-Savart, vorticity confinement, audio-reactive, mouse-driven, upgraded-rgba
//  Upgraded: 2026-10-17, 2026-11-30, 2026-12-06
//  Ideas: pairing jet between the counter-rotating cores; viscous memory of last frame's velocity;
//         pointer-held fifth core counter-rotating to the background at the cursor; cursor-core pairing jet
//         with its nearest opposite core; self-advected (semi-Lagrangian) viscous memory;
//         Crow kink along the pairing jet; wall-image cores on the nearest frame edge
//  A packing: raw (vx, vy, vorticity, velMag+2) — the +2 marks the field, not a color alpha
//  Rescues: orbit clock, pulse, and turbulence scroll no longer scale with Rotation Speed or bass (default rates kept); ACES on the passthrough photo only
//  Outputs: dataTextureA (velocity.x, velocity.y, vorticity, velMag)
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash2(p: vec2<f32>) -> vec2<f32> {
  let n = sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453;
  return fract(vec2<f32>(n, n * 1.618));
}

fn hash3(p: vec3<f32>) -> f32 {
  return fract(sin(dot(p, vec3<f32>(12.9898, 78.233, 45.164))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  var f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  let a = hash2(i);
  let b = hash2(i + vec2<f32>(1.0, 0.0));
  let c = hash2(i + vec2<f32>(0.0, 1.0));
  let d = hash2(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a.x, b.x, f.x), mix(c.x, d.x, f.x), f.y);
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
  var value = 0.0;
  var amplitude = 0.5;
  var frequency = 1.0;
  for (var i: i32 = 0; i < octaves; i = i + 1) {
    value = value + amplitude * noise(p * frequency);
    amplitude = amplitude * 0.5;
    frequency = frequency * 2.0;
  }
  return value;
}

struct Vortex {
  center: vec2<f32>,
  strength: f32,
  coreRadius: f32,
  rotationDir: f32,
};

fn calculateVorticity(uv: vec2<f32>, vortices: array<Vortex, 4>, time: f32, audioReactivity: f32) -> f32 {
  var vorticity = 0.0;
  for (var i: i32 = 0; i < 4; i = i + 1) {
    let v = vortices[i];
    let toCenter = uv - v.center;
    let dist = length(toCenter);
    let core = exp(-dist * dist / (v.coreRadius * v.coreRadius));
    let tail = 1.0 / (1.0 + pow(dist / v.coreRadius, 2.0));
    // Rescue: bass used to speed the pulse clock. It now only deepens the pulse.
    let pulse = 1.0 + 0.1 * sin(time * 2.0 + f32(i)) * audioReactivity;
    vorticity = vorticity + v.strength * v.rotationDir * (core + 0.3 * tail) * pulse;
  }
  return vorticity;
}

fn calculateVelocity(uv: vec2<f32>, vortices: array<Vortex, 4>, time: f32) -> vec2<f32> {
  var velocity = vec2<f32>(0.0, 0.0);
  for (var i: i32 = 0; i < 4; i = i + 1) {
    let v = vortices[i];
    let toCenter = uv - v.center;
    let dist = length(toCenter);
    let softDist = max(dist, v.coreRadius * 0.1);
    let tangent = vec2<f32>(-toCenter.y, toCenter.x) / softDist;
    let speed = v.strength * softDist / sqrt(v.coreRadius * v.coreRadius + softDist * softDist);
    velocity = velocity + v.rotationDir * speed * tangent;
    let radialDir = -toCenter / softDist;
    let inflowStrength = 0.1 * v.strength * exp(-softDist / v.coreRadius);
    velocity = velocity + radialDir * inflowStrength;
  }
  return velocity;
}

// Single-core Lamb-Oseen / Biot-Savart terms, the same formulae as the loops above.
fn coreVelocity(uv: vec2<f32>, v: Vortex) -> vec2<f32> {
  let toCenter = uv - v.center;
  let softDist = max(length(toCenter), v.coreRadius * 0.1);
  let tangent = vec2<f32>(-toCenter.y, toCenter.x) / softDist;
  let speed = v.strength * softDist / sqrt(v.coreRadius * v.coreRadius + softDist * softDist);
  let inflow = -toCenter / softDist * 0.1 * v.strength * exp(-softDist / v.coreRadius);
  return v.rotationDir * speed * tangent + inflow;
}

// Narkowicz ACES. Display photo only — never the stored field.
fn aces(x_in: vec3<f32>) -> vec3<f32> {
  let x = max(x_in, vec3<f32>(0.0));
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn coreVorticity(uv: vec2<f32>, v: Vortex) -> f32 {
  let dist = length(uv - v.center);
  let core = exp(-dist * dist / (v.coreRadius * v.coreRadius));
  let tail = 1.0 / (1.0 + (dist / v.coreRadius) * (dist / v.coreRadius));
  return v.strength * v.rotationDir * (core + 0.3 * tail);
}

fn vorticityConfinement(
  uv: vec2<f32>,
  vortices: array<Vortex, 4>,
  time: f32,
  epsilon: f32,
  audioReactivity: f32
) -> vec2<f32> {
  let eps = 0.01;
  let w_center = abs(calculateVorticity(uv, vortices, time, audioReactivity));
  let w_xp = abs(calculateVorticity(uv + vec2<f32>(eps, 0.0), vortices, time, audioReactivity));
  let w_xn = abs(calculateVorticity(uv - vec2<f32>(eps, 0.0), vortices, time, audioReactivity));
  let w_yp = abs(calculateVorticity(uv + vec2<f32>(0.0, eps), vortices, time, audioReactivity));
  let w_yn = abs(calculateVorticity(uv - vec2<f32>(0.0, eps), vortices, time, audioReactivity));
  let gradW = vec2<f32>(w_xp - w_xn, w_yp - w_yn) / (2.0 * eps);
  let gradWMag = length(gradW) + 0.0001;
  let N = gradW / gradWMag;
  let w = calculateVorticity(uv, vortices, time, audioReactivity);
  return epsilon * vec2<f32>(N.y * w, -N.x * w);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
  let uv = vec2<f32>(global_id.xy) / resolution;
  let time = u.config.x;
  let bass = plasmaBuffer[0].x;
  let audioReactivity = 1.0 + bass * 0.35;

  let vortexStrength = u.zoom_params.x;
  let coreSizeParam = u.zoom_params.y;
  let rotationSpeed = u.zoom_params.z;
  let turbulence = u.zoom_params.w;

  var vortices: array<Vortex, 4>;
  let strengthScale = mix(0.05, 0.3, vortexStrength);
  let coreScale = mix(0.03, 0.15, coreSizeParam);
  let speedScale = mix(0.2, 1.5, rotationSpeed);
  let turbAmount = turbulence * 0.02;

  // Rescue: HEAD was time * speedScale * audioReactivity, so a slider or a bass
  // hit at long uptime jumped every core. Default rotation 0.5 and silence
  // still give time * 0.85. The slider and bass only offset phase.
  let t1 = time * 0.85 + (speedScale * audioReactivity - 0.85) * 3.5;
  vortices[0] = Vortex(
    vec2<f32>(0.5 + 0.1 * sin(t1 * 0.3), 0.5 + 0.1 * cos(t1 * 0.4)),
    strengthScale, coreScale, 1.0
  );
  let orbitAngle = t1 * 0.5;
  vortices[1] = Vortex(
    vec2<f32>(0.5 + 0.25 * cos(orbitAngle), 0.5 + 0.25 * sin(orbitAngle)),
    strengthScale * 0.7, coreScale * 0.8, -1.0
  );
  vortices[2] = Vortex(
    vec2<f32>(0.3 + 0.15 * sin(t1 * 0.2 + 1.0), 0.7 + 0.1 * cos(t1 * 0.25)),
    strengthScale * 0.5, coreScale * 0.6, 1.0
  );
  vortices[3] = Vortex(
    vec2<f32>(0.7 + 0.08 * sin(t1 * 0.8), 0.3 + 0.08 * cos(t1 * 0.7)),
    strengthScale * 0.4, coreScale * 0.5, -1.0
  );

  var velocity = calculateVelocity(uv, vortices, time);
  let confinementForce = vorticityConfinement(uv, vortices, time, 0.02 * vortexStrength, audioReactivity);
  velocity = velocity + confinementForce;

  // Idea 1 — pairing jet: cores 0 (+) and 1 (−) swim perpendicular to their join.
  let pairSep = vortices[1].center - vortices[0].center;
  let pairLen = max(length(pairSep), 0.001);
  let pairMid = (vortices[0].center + vortices[1].center) * 0.5;
  let pairN = vec2<f32>(-pairSep.y, pairSep.x) / pairLen;
  let pairFall = exp(-length(uv - pairMid) / (pairLen * 0.65 + 0.02));
  velocity = velocity + pairN * strengthScale * 0.55 * pairFall;

  // ── Idea 6: Crow kink on the pairing jet ───────────────────────────
  // Crow (1970): the mutual-induction jet of a counter-rotating pair is
  // unstable to a long wave along the join. One half swims with pairN,
  // the other half against it, and a strain breathes along the join.
  // The clock is the default orbit rate, not the slider.
  let along = dot(uv - pairMid, pairSep / pairLen);
  let crowPh = time * 0.34;
  let crowWave = sin(along * 5.5 + crowPh);
  velocity = velocity + pairN * crowWave * strengthScale * 0.48 * pairFall * audioReactivity;
  velocity = velocity + (pairSep / pairLen) * cos(along * 5.5 + crowPh) * strengthScale * 0.22 * pairFall;

  // Rescue: turbulence scroll used to be time * rate * audioReactivity.
  let turbScroll = time * 0.1 + (audioReactivity - 1.0) * 0.45;
  let turbFine = time * 0.05 + (audioReactivity - 1.0) * 0.2;
  let turbUV = uv * 3.0 + turbScroll;
  let turbulenceNoise = vec2<f32>(
    fbm(turbUV + vec2<f32>(0.0, turbFine), 3),
    fbm(turbUV + vec2<f32>(100.0, turbFine), 3)
  ) - 0.5;
  velocity = velocity + turbulenceNoise * turbAmount;

  var vorticity = calculateVorticity(uv, vortices, time, audioReactivity);

  // ── Idea 3 (2026-11-30): pointer-held fifth core ─────────────────────
  // While the pointer is held a Lamb-Oseen core sits at the cursor. Its spin is set
  // OPPOSITE to the background vorticity measured there, so it always forms a
  // counter-rotating dipole with the field around it. Bass thickens its circulation.
  // Released: no core (idle picture = HEAD); the memory below lets it spin down.
  if (u.zoom_config.w > 0.5) {
    let tip = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let wBg = calculateVorticity(tip, vortices, time, audioReactivity);
    let spin = select(1.0, -1.0, wBg > 0.0);
    let cursorCore = Vortex(tip, strengthScale * (0.8 + bass * 0.4), coreScale * 0.7, spin);
    velocity = velocity + coreVelocity(uv, cursorCore);
    vorticity = vorticity + coreVorticity(uv, cursorCore);

    // ── Idea 4: cursor-core pairing jet ─────────────────────────────
    // The 0/1 pair's mutual-induction jet (Idea 1), applied to the cursor core and its
    // nearest opposite-spin core. Ordered (+ core, − core) exactly as Idea 1 orders 0/1;
    // amplitude falls off like Γ/d once the partner is far away.
    var partner = vortices[0];
    var bestD = 1e9;
    for (var i: i32 = 0; i < 4; i = i + 1) {
      let d = length(vortices[i].center - tip);
      if (vortices[i].rotationDir != spin && d < bestD) { bestD = d; partner = vortices[i]; }
    }
    let posC = select(partner.center, tip, spin > 0.0);
    let negC = select(tip, partner.center, spin > 0.0);
    let sep = negC - posC;
    let sepLen = max(length(sep), 0.001);
    let jetN = vec2<f32>(-sep.y, sep.x) / sepLen;
    let jetFall = exp(-length(uv - 0.5 * (posC + negC)) / (sepLen * 0.65 + 0.02));
    velocity = velocity + jetN * partner.strength * 0.55 * min(1.0, 0.25 / sepLen) * jetFall;
  }

  // ── Idea 7: wall-image cores ────────────────────────────────────────
  // Impermeable frame. Each of the four cores is mirrored across its nearest
  // edge with opposite spin, so the wall-normal flow cancels and a jet runs
  // along the boundary. The pointer core is not mirrored.
  for (var w: i32 = 0; w < 4; w = w + 1) {
    let src = vortices[w];
    let dl = src.center.x;
    let dr = 1.0 - src.center.x;
    let db = src.center.y;
    let dt = 1.0 - src.center.y;
    let nearest = min(min(dl, dr), min(db, dt));
    var imgC = src.center;
    if (dl <= nearest) { imgC.x = -dl; }
    else if (dr <= nearest) { imgC.x = 1.0 + dr; }
    else if (db <= nearest) { imgC.y = -db; }
    else { imgC.y = 1.0 + dt; }
    let imageCore = Vortex(imgC, src.strength, src.coreRadius, -src.rotationDir);
    // This kernel's tangential speed tends to a constant, so an exterior image
    // would counter-rotate the whole frame. Keep the image in the wall band.
    let wall = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
    let band = exp(-wall * 16.0);
    velocity = velocity + coreVelocity(uv, imageCore) * band;
    vorticity = vorticity + coreVorticity(uv, imageCore) * band;
  }

  // Idea 2 — viscous memory. C.a = velMag+2 when the buffer is this field.
  // ── Idea 5 (2026-11-30): self-advected memory ─────────────────────────
  // HEAD read last frame's velocity at the SAME pixel, an Eulerian smear. The memory is
  // now fetched one step upstream (semi-Lagrangian back-trace, exact load), so remembered
  // flow — and the cursor core after release — drifts downstream with the field.
  let backUV = clamp(uv - velocity * 0.04, vec2<f32>(0.0), vec2<f32>(1.0));
  let backCoord = min(vec2<i32>(backUV * resolution), vec2<i32>(resolution) - vec2<i32>(1));
  let prevField = textureLoad(dataTextureC, backCoord, 0);
  let memory = select(0.0, 0.42, prevField.a > 1.5);
  velocity = mix(velocity, prevField.xy, memory);
  let velMag = length(velocity);

  let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(aces(inputColor.rgb), inputColor.a));
  textureStore(dataTextureA, vec2<i32>(global_id.xy),
    vec4<f32>(velocity.x, velocity.y, vorticity, velMag + 2.0));

  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
