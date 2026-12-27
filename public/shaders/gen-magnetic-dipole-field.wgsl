// ═══════════════════════════════════════════════════════════════════
//  Magnetic Dipole Field Lines
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-18, 2026-12-14, 2026-12-27
//  Fixed: 2026-12-14 (display-space trails; pointer and clicks in storage orientation)
//  Ideas: Lorentz gyro-helix + magnetic-mirror bounce with loss-cone precipitation; auroral oval curtains at field-line footpoints with click substorms; Van Allen belts (inner proton + bass-injected outer electron shells with slot); magnetopause standoff curve + bow shock; iron-filing clumps; magnetic null; plasmasphere; equatorial ring current; compression pulse down the magnetopause; polar rain on open lines; twist packet on a closed line
//  A packing: ACES display RGBA of the trail layer (field + particles), before the planet,
//             belt, magnetopause and null overlays; writeTexture holds the full composite
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: .x = Field Strength, .y = Particle Speed, .z = Line Density, .w = Color Shift

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const HDR_CAP: f32 = 6.0;        // hard bound for feedback history energy
const MAX_PARTICLES: i32 = 14;   // bounded primary particle iterations
const MAX_IONS: i32 = 10;        // bounded fast-ion iterations
const HALF_PI: f32 = 1.57079632679;
const PLANET_R: f32 = 0.045;     // conducting "planet" at the dipole centre (aurora footpoints)

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Branchless hue-to-RGB via array lookup
fn field_palette(t: f32, p4: f32) -> vec3<f32> {
  let hue = fract(t * 0.7 + p4);
  let h = hue * 6.0;
  let c = 0.8;
  let x = c * (1.0 - abs(fract(h / 2.0) * 2.0 - 1.0));
  let m = 0.1;
  let rgb_table = array<vec3<f32>, 6>(
    vec3<f32>(c, x, 0.0), vec3<f32>(x, c, 0.0), vec3<f32>(0.0, c, x),
    vec3<f32>(0.0, x, c), vec3<f32>(x, 0.0, c), vec3<f32>(c, 0.0, x)
  );
  return rgb_table[clamp(i32(h), 0, 5)] + vec3<f32>(m);
}

fn hashf(n: f32) -> f32 {
  return fract(sin(n * 127.1) * 43758.5453);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

// Smooth value noise — temporal-coherent (no hash-jitter strobing)
fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x),
    w.y
  );
}

// Analytic dipole B-field: B = (3(m·r)r − m r²) / r⁵  (m along +y)
fn dipoleB(r: vec2<f32>, moment: f32) -> vec2<f32> {
  let r_sq = dot(r, r);
  let safe_r = max(sqrt(r_sq), 0.01);
  let inv_r2 = 1.0 / (safe_r * safe_r);
  let inv_r5 = inv_r2 * inv_r2 / safe_r;
  return (3.0 * moment * r.y * r - vec2<f32>(0.0, moment) * r_sq) * inv_r5;
}

// ── IDEA 1: Lorentz gyro-helix + magnetic-mirror bounce ──
// A charged particle on dipole shell L (r = L·sin²ψ, ψ from the moment axis)
// bounces harmonically between conjugate mirror points ψm and π−ψm. Its
// equatorial pitch angle sets ψm: small pitch → mirror point below the planet
// surface → the particle is in the LOSS CONE and precipitates to the footpoint
// (feeding the aurora). Superposed is the gyration: the projected helix wiggles
// perpendicular to B with gyroradius ∝ v⊥/|B| (tight near the poles) and
// cyclotron frequency ∝ |B|. Returns xy = position, z = brightness gate.
fn gyroMirrorParticle(dipole: vec2<f32>, moment: f32, time: f32, rate: f32, lineL: f32,
                      h1: f32, pitch: f32, charge: f32, side: f32, lossFrac: f32, phaseOff: f32) -> vec3<f32> {
  let psiFoot = asin(sqrt(clamp(PLANET_R / lineL, 0.0, 0.999)));
  let inLossCone = pitch < lossFrac;
  let phase = h1 + time * rate + phaseOff;

  // Trapped: harmonic bounce between conjugate mirror points
  let psiMirror = mix(psiFoot + 0.12, HALF_PI - 0.1, clamp((pitch - lossFrac) / max(1.0 - lossFrac, 0.001), 0.0, 1.0));
  let psiTrapped = HALF_PI + (HALF_PI - psiMirror) * sin(TAU * phase);

  // Precipitating: slide from the equator down to a footpoint, then respawn
  let fr = fract(phase * 0.7);
  let hemi = select(-1.0, 1.0, fract(h1 * 7.31) > 0.5);
  let psiPrecip = HALF_PI - hemi * (HALF_PI - psiFoot) * fr * fr;
  let gatePrecip = smoothstep(0.0, 0.1, fr) * (1.0 - smoothstep(0.88, 1.0, fr));

  let psi = select(psiTrapped, psiPrecip, inLossCone);
  let gate = select(1.0, gatePrecip, inLossCone);
  let sp = sin(psi);
  let rr = lineL * sp * sp;
  let guide = dipole + vec2<f32>(side * sp, cos(psi)) * rr;

  let Bp = dipoleB(guide - dipole, moment);
  let Bl = length(Bp);
  let perpB = vec2<f32>(-Bp.y, Bp.x) / max(Bl, 0.0001);
  let gyroR = clamp(0.018 / sqrt(1.0 + Bl * 0.04), 0.0015, 0.018) * (0.4 + pitch);
  let omega = clamp(4.0 + log(1.0 + Bl) * 4.0, 4.0, 36.0) * charge;
  let pos = guide + perpB * gyroR * sin(omega * time + h1 * TAU);
  return vec3<f32>(pos, gate);
}

// ── IDEA 2: auroral oval at the field-line footpoints ──
// Pixel's own shell parameter L = r / sin²ψ. The oval is the ring of pixels just
// above the planet whose shell matches the auroral shell L_aur (footpoint
// latitude sin²ψ = R/L_aur). Curtains: 557.7 nm green base, 630 nm red tops,
// ray structure along the oval from coherent noise.
fn auroralOval(r: vec2<f32>, time: f32, lAur: f32, flux: f32) -> vec4<f32> {
  let rp = length(r);
  let sp = clamp(abs(r.x) / max(rp, 0.0001), 0.0, 1.0);
  let lPix = rp / max(sp * sp, 0.0005);
  let dl = (lPix - lAur) / (0.28 * lAur);
  let shell = exp(-dl * dl);
  let h = rp - PLANET_R;
  let height = smoothstep(-0.002, 0.004, h) * exp(-max(h, 0.0) / 0.014);
  let psi = atan2(abs(r.x), r.y);
  let rays = 0.45 + 0.55 * valueNoise(vec2<f32>(psi * 38.0 + time * 1.3, time * 0.6 + h * 60.0));
  let redTop = smoothstep(0.004, 0.02, h);
  let curtainCol = mix(vec3<f32>(0.25, 1.0, 0.45), vec3<f32>(1.0, 0.18, 0.28), redTop);
  let e = shell * height * rays * flux;
  return vec4<f32>(curtainCol * e, e);
}

// ── IDEA 3: Van Allen belts ──
// Trapped-radiation shells on the pixel's own L parameter (same lPix as the
// auroral oval) restricted to the equatorial latitude band: a compact inner
// proton belt and a broad outer electron belt, with the empty slot between
// them. Bass injects electrons: the outer belt swells, widens and brightens.
fn vanAllenBelts(r: vec2<f32>, time: f32, moment: f32, bass: f32, substorm: f32) -> vec4<f32> {
  let rp = length(r);
  let sp = clamp(abs(r.x) / max(rp, 0.0001), 0.0, 1.0);
  let lPix = rp / max(sp * sp, 0.0005);
  let equatorial = smoothstep(0.72, 0.94, sp);
  let lIn = 0.095 + 0.02 * moment;
  let lOut = 0.26 + 0.05 * moment;
  let dIn = (lPix - lIn) / (0.16 * lIn);
  let dOut = (lPix - lOut) / (0.2 * lOut * (1.0 + bass * 0.5 + substorm * 0.3));
  let inner = exp(-dIn * dIn);
  let outer = exp(-dOut * dOut) * (0.55 + bass * 0.9 + substorm * 0.5);
  let psi = atan2(abs(r.x), r.y);
  let grain = 0.7 + 0.3 * valueNoise(vec2<f32>(psi * 16.0 - time * 0.4, lPix * 40.0 + time * 0.3));
  let planetClear = smoothstep(PLANET_R, PLANET_R * 1.6, rp);
  let k = equatorial * grain * planetClear;
  let col = vec3<f32>(1.0, 0.5, 0.22) * inner * 0.55 + vec3<f32>(0.3, 0.55, 1.0) * outer * 0.45;
  return vec4<f32>(col * k, (inner * 0.55 + outer * 0.45) * k);
}

// ── IDEA 4: magnetopause + bow shock ──
// Solar wind from +x squeezes the dayside: the Chapman-Ferraro standoff curve
// r = 2R / (1 + cos(theta)) (theta from the sun line) with a looser, fainter
// bow shock outside it. Field Strength pushes the standoff out; bass pressure
// and click substorms push it in and brighten it.
fn magnetopause(r: vec2<f32>, time: f32, moment: f32, bass: f32, substorm: f32, dentMP: f32, dentBS: f32) -> vec2<f32> {
  let rp = max(length(r), 0.0001);
  let cosT = r.x / rp;
  let standoff = (0.42 + 0.08 * moment) * (1.0 - bass * 0.14 - substorm * 0.1);
  let tailFade = smoothstep(-0.7, -0.15, cosT);
  let denom = max(1.0 + cosT, 0.12);
  let rMP = 2.0 * standoff / denom * (1.0 - dentMP * 0.17);
  let rBS = 2.0 * standoff * 1.28 / denom * (1.0 - dentBS * 0.1);
  let ang = atan2(r.y, r.x);
  let ripple = 0.8 + 0.2 * valueNoise(vec2<f32>(ang * 9.0 + time * 0.9, rp * 14.0));
  let mp = exp(-abs(rp - rMP) * 170.0) * tailFade * ripple;
  let bs = exp(-abs(rp - rBS) * 70.0) * tailFade * ripple * (0.3 + 0.5 * smoothstep(-0.2, 0.9, cosT));
  let pressure = 0.3 + bass * 0.6 + substorm * 0.3;
  let lit = vec2<f32>(1.0 + max(dentMP, 0.0) * 2.4, 1.0 + max(dentBS, 0.0) * 1.4);
  return vec2<f32>(mp * pressure, bs * (0.3 + bass * 0.4)) * lit;
}

// ── Idea: compression pulse ──
// A gust of solar wind dents the magnetopause at the nose, and the dent runs
// down both flanks with a small rebound behind it. A click sends one; bass
// feeds one that leaves the nose every 4.5 s. lag delays the bow shock's copy.
// 0 means no dent, positive is pushed in.
fn dentShape(theta: f32, head: f32) -> f32 {
  let a = (theta - head) / 0.17;
  let b = (theta - head + 0.4) / 0.2;
  // The same pulse on the other flank, so the curve stays smooth at the nose.
  let c = (theta + head) / 0.17;
  let d = (theta + head - 0.4) / 0.2;
  return exp(-a * a) + exp(-c * c) - 0.35 * (exp(-b * b) + exp(-d * d)) * smoothstep(0.1, 0.5, head);
}

fn compressionPulse(theta: f32, time: f32, bass: f32, lag: f32) -> f32 {
  let ph = fract((time - lag) * 0.22);
  var dent = dentShape(theta, ph * 1.7 - 0.1) * bass * smoothstep(0.0, 0.1, ph) * (1.0 - smoothstep(0.75, 1.0, ph));
  let n = min(u32(u.config.y), 50u);
  for (var i = 0u; i < n; i = i + 1u) {
    let age = time - u.ripples[i].z - lag;
    if (age > 0.0 && age < 3.0) {
      dent += dentShape(theta, age * 0.55) * smoothstep(0.0, 0.18, age) * (1.0 - smoothstep(1.6, 3.0, age));
    }
  }
  return clamp(dent, -0.6, 1.3);
}

// ── Idea: polar rain ──
// Lines whose shell lies outside the magnetopause are open. Electrons fall down
// them on to the caps: each flux tube (one step of footpoint coordinate) carries
// its own streaks, and the tubes narrow towards the pole by themselves.
fn polarRain(r: vec2<f32>, time: f32) -> f32 {
  let rp = max(length(r), 0.0001);
  let lPix = rp * rp * rp / max(r.x * r.x, 1e-6);
  let open = smoothstep(0.62, 1.5, lPix);
  let foot = r.x * sqrt(PLANET_R / (rp * rp * rp));
  let tube = foot * 58.0;
  let id = floor(tube) + select(0.0, 137.0, r.y < 0.0);
  let h = hashf(id + 3.1);
  let h2 = hashf(id + 61.7);
  let across = (fract(tube) - 0.5) * rp * sqrt(rp / PLANET_R) / 58.0;   // in uv, so far streaks stay thin
  let fall = fract(log2(rp / PLANET_R) * 0.8 + time * (0.32 + 0.22 * h) + h2);
  let streak = exp(-across * across * 260000.0) * smoothstep(0.0, 0.05, fall) * exp(-fall * 4.0) * step(0.35, h2);
  let cap = exp(-max(rp - PLANET_R, 0.0) / 0.012) * smoothstep(0.8, 0.98, abs(r.y) / rp) * 0.5;
  return open * streak * (1.0 - smoothstep(0.2, 0.46, rp)) * smoothstep(PLANET_R, PLANET_R * 1.9, rp) + cap;
}

// ── Idea: twisting line ──
// An Alfven wave carries twist from one foot of a closed line to the other. In
// the packet the line opens into two strands wound round each other (x = sin,
// depth = cos of the winding), so the near one is bright and passes over.
// Returns x = strand light, y = light where the packet lands.
fn twistLine(r: vec2<f32>, time: f32) -> vec2<f32> {
  let L0 = 0.42;
  let rp2 = max(dot(r, r), 1e-6);
  let rp = sqrt(rp2);
  let ax = max(abs(r.x), 0.0005);
  // Distance to the shell through 1/sqrt(L) = x / r^1.5, which stays well behaved
  // on the axis; L itself runs away there and its gradient with it.
  let q = ax / (rp * sqrt(rp));
  let grad = length(vec2<f32>(1.0 - 1.5 * ax * ax / rp2, -1.5 * ax * r.y / rp2)) / (rp * sqrt(rp));
  let d = (1.0 / sqrt(L0) - q) / max(grad, 1e-3);
  let psi = atan2(ax, r.y);
  let psiFoot = asin(sqrt(PLANET_R / L0));
  // The right-hand line runs north to south, the left-hand one south to north.
  let right = r.x > 0.0;
  let run = fract(time * 0.17 + select(0.5, 0.0, right));
  let psiRun = select(PI - psi, psi, right);
  let head = mix(psiFoot - 0.3, PI - psiFoot + 0.2, run);
  let e = (psiRun - head) / 0.36;
  let env = exp(-e * e);
  let wind = psiRun * 24.0 - time * 5.0;
  let off = 0.017 * env * sin(wind) * smoothstep(PLANET_R, PLANET_R * 3.0, rp);
  let nearA = 0.5 + 0.5 * cos(wind);
  let sA = (d - off) / 0.0032;
  let sB = (d + off) / 0.0032;
  let strands = exp(-sA * sA) * mix(0.25, 1.0, nearA) + exp(-sB * sB) * mix(1.0, 0.25, nearA);
  let footY = select(1.0, -1.0, right) * cos(psiFoot) * PLANET_R;
  let fd = length(vec2<f32>(ax - sin(psiFoot) * PLANET_R, r.y - footY));
  let land = exp(-fd * 75.0) * smoothstep(0.78, 0.92, run) * (1.0 - smoothstep(0.94, 1.0, run));
  return vec2<f32>(strands * (0.12 + env * 1.1), land * 1.6);
}

// Evaluate field and particles at a given UV, returning color + particle density in alpha.
// withParticles=false skips the particle loops (cheap variant for the ghost dipole).
fn sampleField(uv: vec2<f32>, time: f32, p1: f32, p2: f32, p3: f32, p4: f32, dipole: vec2<f32>, bass: f32, ionDrive: f32, lossFrac: f32, withParticles: bool) -> vec4<f32> {
  let r = uv - dipole;
  let r_sq = dot(r, r);
  let dipole_moment = 1.0 + p1 * 2.0;
  let B = dipoleB(r, dipole_moment);
  let B_len = length(B);
  let B_dir = B / max(B_len, 0.0001);
  let line_density = 4.0 + p3 * 20.0;
  let perp_B = vec2<f32>(-B_dir.y, B_dir.x);
  let stream_val = dot(uv, perp_B) * line_density;
  let field_line = exp(-abs(stream_val - round(stream_val)) * 40.0);
  // ── Idea: iron-filing clumps ────────────────────────────────────────
  // Filings bunch along a line instead of painting a uniform stroke.
  let bunch = 0.55 + 0.45 * valueNoise(vec2<f32>(stream_val * 2.4, time * 0.35 + p2));
  let filed = field_line * bunch;
  let intensity = dipole_moment / (r_sq + 0.02);

  var particle_glow = 0.0;
  if (withParticles) {
    // ── FAST MOTION: analytic closed-form guiding-centre motion along dipole
    // shells (r = L·sin²ψ) — pure function of time, frame-rate independent —
    // now with gyro-helix + mirror bounce (IDEA 1).
      // Default Particle Speed 0.35 is 0.4 + 0.35 * 3.5 = 1.625. Slider and bass offset phase.
      let speed_scale = 1.625;
      let speedPhase = (p2 - 0.35) * 1.6 + bass * 0.8;
    let num_particles = min(i32(4.0 + p1 * 10.0), MAX_PARTICLES);
    for (var i = 0; i < num_particles; i++) {
      let seed = f32(i) * 157.0;
      let h1 = hashf(seed);
      let h2 = hashf(seed + 1.0);
      let h3 = hashf(seed + 2.0);
      let h4 = hashf(seed + 3.0);
      let line_L = 0.06 + h2 * 0.42;                       // shell parameter
      let side = select(-1.0, 1.0, h3 > 0.5);
      let charge = select(-1.0, 1.0, h4 > 0.35);           // ions vs electrons gyrate oppositely
      let q = gyroMirrorParticle(dipole, dipole_moment, time, (0.08 + h3 * 0.22) * speed_scale * 0.5,
                                 line_L, h1, fract(h4 * 3.7 + h2), charge, side, lossFrac, speedPhase);
      let d = uv - q.xy;
      particle_glow += exp(-dot(d, d) * 500.0) * 0.35 * q.z;
    }

    // Secondary fast ion population (audio-excited) — tighter shells, higher speed
    let fast_count = min(i32(clamp(bass * 5.0 + ionDrive * 6.0, 0.0, 10.0)), MAX_IONS);
    for (var i = 0; i < fast_count; i++) {
      let seed = f32(i) * 293.0;
      let h1 = hashf(seed + 7.0);
      let h2 = hashf(seed + 11.0);
      let h3 = hashf(seed + 13.0);
      let line_L = 0.06 + h2 * 0.16;
      let side = select(-1.0, 1.0, h3 > 0.5);
      let q = gyroMirrorParticle(dipole, dipole_moment, time, (0.35 + h3 * 0.6) * speed_scale * 0.5,
                                 line_L, h1, fract(h2 * 5.3 + h3), 1.0, side, lossFrac, speedPhase);
      let d = uv - q.xy;
      particle_glow += exp(-dot(d, d) * 700.0) * 0.28 * (1.0 + bass * 0.5) * q.z;
    }
  }

  let field_contrib = filed * intensity * 0.15;
  let total_intensity = field_contrib + particle_glow;
  let strength_norm = clamp(intensity * 0.3, 0.0, 1.0);
  var color = field_palette(strength_norm + filed * 0.2, p4) * total_intensity;
  let bg_glow = dipole_moment * 0.03 / (r_sq + 0.1);
  color += vec3<f32>(0.05, 0.08, 0.15) * bg_glow;
  color += vec3<f32>(0.8, 0.9, 1.0) * particle_glow * 0.5;
  return vec4<f32>(color, particle_glow);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let resolution = vec2<f32>(u.config.zw);
  // Bounds guard — mandatory
  if (pixel.x >= i32(resolution.x) || pixel.y >= i32(resolution.y)) { return; }

  let uv = (vec2<f32>(pixel) - resolution * 0.5) / min(resolution.x, resolution.y);
  let time = u.config.x;
  // Pointer and ripples arrive with y = 0 at the top; storage row 0 is the
  // bottom of the screen, so flip y into the same space as uv.
  let mouse = genPointerUv();
  let mouseDown = u.zoom_config.w > 0.5;
  let p1 = u.zoom_params.x;
  let p2 = u.zoom_params.y;
  let p3 = u.zoom_params.z;
  let p4 = u.zoom_params.w;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let depth = textureLoad(readDepthTexture, pixel, 0).r;
  let minRes = min(resolution.x, resolution.y);

  // Mid-band drives the fast-ion population (replaces fake extraBuffer FFT read)
  let ionDrive = clamp(mids * 0.75, 0.0, 1.5);

  // Click ripples → geomagnetic substorms: loss cone opens, oval brightens and
  // expands equatorward, a dipolarization front sweeps out from the click.
  var substorm = 0.0;
  var front = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rip = u.ripples[i];
    let age = time - rip.z;
    if (age >= 0.0 && age < 3.0) {
      substorm += exp(-age * 1.3);
      let ruv = (genRippleUv(i) * resolution - resolution * 0.5) / minRes;
      front = max(front, exp(-abs(length(uv - ruv) - age * 0.45) * 70.0) * exp(-age * 1.5));
    }
  }
  substorm = clamp(substorm, 0.0, 1.5);
  let lossFrac = clamp(0.12 + bass * 0.2 + substorm * 0.25, 0.0, 0.7);

  // Branchless dipole selection (mouse when pressed, slow auto-drift otherwise)
  let auto_dipole = vec2<f32>(0.0, sin(time * 0.0525 + (p2 - 0.35) * 1.2) * 0.1);
  let mouse_dipole = (mouse * resolution - resolution * 0.5) / minRes;  // same centred space as uv
  let dipole = select(auto_dipole, mouse_dipole, mouseDown);

  let dipole_moment = 1.0 + p1 * 2.0;
  let r = uv - dipole;
  let r_sq = dot(r, r);
  let field_intensity = dipole_moment / (r_sq + 0.02);

  // ── Single full field evaluation (was 4×: R/G/B chromatic + ghost) ──
  let gResult = sampleField(uv, time, p1, p2, p3, p4, dipole, bass, ionDrive, lossFrac, true);
  var color = gResult.rgb;

  // Ghost dipole orbiting for topological complexity — cheap variant, no particle loops
  let ghost_angle = time * 0.14 + (p2 - 0.35) * 2.0 + bass * 1.2;
  let ghost_dipole = dipole + vec2<f32>(cos(ghost_angle), sin(ghost_angle)) * 0.12;
  let ghostResult = sampleField(uv, time, p1 * 0.4, p2, p3, p4 + 0.3, ghost_dipole, bass, 0.0, 0.0, false);
  color += ghostResult.rgb * 0.12 * (1.0 + bass * 0.6);

  // Analytic chromatic split (replaces 2 extra full field evaluations):
  // tangential direction around the dipole tints R/B channels in opposition.
  let caStr = 0.25 * field_intensity / (1.0 + field_intensity) * (0.4 + bass * 0.6);
  let caDir = normalize(vec2<f32>(r.y, -r.x) + vec2<f32>(0.001));
  color = vec3<f32>(
    color.r * (1.0 + caDir.x * caStr),
    color.g,
    color.b * (1.0 - caDir.x * caStr * 0.6)
  );

  // Field magnitude contours
  let contour = abs(fract(log(field_intensity + 1.0) * 3.0) - 0.5) * 2.0;
  let contour_glow = exp(-contour * contour * 30.0) * 0.08 * depth;
  color += field_palette(fract(field_intensity * 0.05 + p4), p4) * contour_glow;

  // Magnetic storm shimmer — smooth temporal-coherent value noise (was per-frame
  // hash jitter → strobed at speed). Treble/FFT-driven.
  let storm = valueNoise(uv * 22.0 + vec2<f32>(time * 2.6, -time * 1.9));
  color += vec3<f32>(0.3, 0.5, 0.8) * (bass * 0.12 + treble * 0.3) * storm * min(field_intensity * 0.1, 1.0);

  // Aurora-like background glow
  let aurora = sin(uv.x * 3.0 + time * 0.21 + (p2 - 0.35) * 1.5) * exp(-abs(uv.y) * 2.0);
  color += vec3<f32>(0.1, 0.4, 0.3) * aurora * 0.05 * (1.0 + bass);

  // Subtle pulsing (time-warped, frame-rate independent)
  color *= 1.0 + sin(time * 1.9 + (p2 - 0.35) * 2.5) * 0.07;

  // Depth-based intensity falloff + bass modulation
  color *= 0.5 + 0.5 * depth;
  color *= 1.0 + bass * 0.4;
  color += vec3<f32>(0.5, 0.35, 1.0) * front * (0.6 + bass * 0.4);

  // ── FAST MOTION: velocity-aligned motion-blur feedback ──
  // Backtrace along the local field direction (particle velocity is tangent to
  // B) so fast particles streak along field lines. textureLoad only, integer
  // pixel offset, displacement clamped. C holds last frame's tone-mapped trail
  // layer, so the history is blended in display space: re-feeding it through
  // ACES with gain every frame latched the whole frame to grey within seconds.
  let Bv = dipoleB(r, dipole_moment);
  let Bv_len = length(Bv);
  let Bv_dir = Bv / max(Bv_len, 0.0001);
  let blur_px = clamp((2.0 + p2 * 14.0) * (0.5 + bass * 0.9), 0.0, 22.0);
  let max_px = vec2<i32>(resolution) - vec2<i32>(1);
  let back_px = clamp(pixel - vec2<i32>(round(Bv_dir * blur_px)), vec2<i32>(0), max_px);
  let hist = clamp(textureLoad(dataTextureC, back_px, 0).rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  let persistence = 0.86 - bass * 0.05;
  let gain = 1.3 + mids * 0.3;
  var trail = acesToneMap(min(color, vec3<f32>(HDR_CAP)) * gain);
  trail = max(trail, hist * persistence * (0.6 + depth * 0.4));
  // Everything below is drawn over the trail layer, so it never smears.
  color = vec3<f32>(0.0);

  // ── Planet body + auroral oval (after feedback so trails never smear the limb) ──
  let rp = length(r);
  let planetMask = smoothstep(PLANET_R - 0.003, PLANET_R + 0.001, rp);
  let nightSide = vec3<f32>(0.015, 0.02, 0.04) * (0.6 + 0.4 * smoothstep(0.0, PLANET_R, rp));
  // Stronger field (p1) = bigger magnetosphere = poleward (larger-L) oval;
  // substorms push it equatorward. Precipitating flux ∝ loss-cone fraction.
  let lAur = (0.2 + p1 * 0.14) * (1.0 - substorm * 0.18);
  let flux = (0.6 + lossFrac * 4.0 + treble * 0.4) * select(1.0, 1.35, mouseDown);
  let aurora_oval = auroralOval(r, time, lAur, flux);
  color += aurora_oval.rgb * 1.6;

  // Radiation belts + magnetopause (after feedback so they never smear)
  let belts = vanAllenBelts(r, time, dipole_moment, bass, substorm);
  color += belts.rgb * planetMask * (0.8 + mids * 0.3);

  // Plasmasphere — cold plasma inside the inner belt, hugging the planet.
  let spEq = clamp(abs(r.x) / max(rp, 0.0001), 0.0, 1.0);
  let lPix = rp / max(spEq * spEq, 0.0005);
  let plasmasphere = smoothstep(0.1, 0.04, lPix) * smoothstep(PLANET_R * 1.2, PLANET_R * 2.1, rp);
  color += vec3<f32>(0.15, 0.62, 0.72) * plasmasphere * 0.55 * planetMask;
  // Ring current — a thin equatorial current just outside the surface, seen in cross-section.
  let ringR = 0.072 + 0.008 * dipole_moment;
  let ringCurrent = exp(-r.y * r.y * 1400.0) * exp(-abs(abs(r.x) - ringR) * 55.0);
  color += vec3<f32>(1.0, 0.62, 0.22) * ringCurrent * 1.15 * planetMask;
  // Idea: compression pulse — the dent moves the curve itself, the shock follows.
  let sunAngle = abs(atan2(r.y, r.x));
  let dentMP = compressionPulse(sunAngle, time, bass, 0.0);
  let dentBS = compressionPulse(sunAngle, time, bass, 0.16);
  let mpause = magnetopause(r, time, dipole_moment, bass, substorm, dentMP, dentBS);
  color += (vec3<f32>(0.75, 0.6, 1.0) * mpause.x + vec3<f32>(0.4, 0.7, 1.0) * mpause.y) * 0.7;

  // Ideas: polar rain (treble), twisting line (mids, or a held pointer).
  var idea = 0.0;
  if (treble > 0.0) {
    let rain = polarRain(r, time) * smoothstep(0.0, 0.6, treble) * planetMask;
    color += vec3<f32>(0.72, 0.8, 1.0) * rain * 1.5;
    idea += rain;
  }
  let twistGate = clamp(smoothstep(0.0, 0.6, mids) + select(0.0, 0.7, mouseDown), 0.0, 1.0);
  if (twistGate > 0.0) {
    let twist = twistLine(r, time) * twistGate * planetMask;
    color += mix(field_palette(0.62, p4), vec3<f32>(1.0), 0.55) * twist.x * 1.3 + vec3<f32>(0.45, 1.0, 0.7) * twist.y;
    idea += twist.x + twist.y;
  }

  // ── Idea: magnetic null ─────────────────────────────────────────────
  // Where this dipole and the ghost cancel, the filings vanish and an X
  // lights up. Drawn after the history smear so the null does not streak.
  let Bghost = dipoleB(uv - ghost_dipole, dipole_moment * 0.4);
  let apart = min(length(r), length(uv - ghost_dipole));
  let nullGate = smoothstep(PLANET_R * 2.2, PLANET_R * 5.0, apart) * planetMask;
  let xpoint = exp(-length(Bv + Bghost) * 90.0) * nullGate;
  color += vec3<f32>(0.85, 0.8, 1.0) * xpoint * (0.55 + treble * 0.45);

  // Semantic alpha from field/particle/aurora energy (never constant)
  let particle_density = clamp(gResult.w, 0.0, 1.0);
  let f_intensity = clamp(field_intensity * 0.5, 0.0, 1.0) * planetMask;
  let alpha = clamp(f_intensity * 0.55 + particle_density * 0.85 + aurora_oval.w * 0.6 + front * 0.3 + belts.w * 0.35 + (mpause.x + mpause.y) * 0.3 + xpoint * 0.4 + idea * 0.4, 0.05, 1.0) * (0.45 + 0.55 * depth);

  // Overlays are tone-mapped on their own and screen-blended over the trail
  // layer; the planet's night side covers both. A keeps only the trail layer.
  let overlay = acesToneMap(min(color, vec3<f32>(HDR_CAP)) * gain);
  var display = vec3<f32>(1.0) - (vec3<f32>(1.0) - trail) * (vec3<f32>(1.0) - overlay);
  display = mix(nightSide + overlay, display, planetMask);
  let finalColor = vec4<f32>(display, alpha);

  textureStore(writeTexture, pixel, finalColor);
  textureStore(dataTextureA, pixel, vec4<f32>(trail * planetMask, alpha));
  let planetDepth = (1.0 - planetMask) * 0.9;
  textureStore(writeDepthTexture, pixel, vec4<f32>(clamp(max(f_intensity * 0.6 + particle_density * 0.4, planetDepth), 0.0, 1.0), 0.0, 0.0, 0.0));
}
