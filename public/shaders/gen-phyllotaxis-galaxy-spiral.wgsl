// ═══════════════════════════════════════════════════════════════════
//  Phyllotaxis Galaxy Spiral
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-10-25, 2026-11-29, 2026-12-07
//  Ideas: Sersic bulge and disk; dust lanes and HII knots; flat-curve shear; parastichy sheen; seed-scale bracts; meristem rim; golden-angle globular-cluster halo (§12.2E); supernova light echo on the dust lanes with Airy disc and spider spikes (§12.2F); supernova decline tail (hot history held in C, co-rotating with the disk, reddening as it fades; §12.9 I per-channel lag); stellar bar at its own pattern speed
//  A packing: A.rgb = ACES display RGB (= writeTexture rgb); A.a = writeTexture alpha + 2, so C.a >= 1.5 marks
//             our own history (the decline tail ignores a zero or foreign C); C.rgb read back as display colour
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: .x = Star Spread, .y = Star Size, .z = Disk Rotation, .w = Wave Density

const PHI: f32 = 2.39996323; // golden angle in radians
const TAU: f32 = 6.283185307;

fn hash11(n: f32) -> f32 {
  return fract(sin(n * 127.1) * 43758.5453);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Native idea 1: unresolved starlight — Sersic (n=2) bulge plus an
// exponential disk whose surface brightness is lifted on density-wave crests.
fn diffuseStarlight(p: vec2<f32>, armCrest: f32, waveGain: f32) -> vec3<f32> {
  let r = length(p);
  let bulge = exp(-3.67 * sqrt(r / 0.25)) * 0.9;
  let disk = exp(-r / 0.38) * 0.07 * (1.0 + armCrest * 1.6 * waveGain);
  return vec3<f32>(1.0, 0.8, 0.55) * bulge + vec3<f32>(0.75, 0.8, 1.0) * disk;
}

// The floret layout, shared by the star loop and the supernova sites. Returns (position, radius).
fn floretPos(n: f32, c: f32, time: f32, spin: f32, waveAmp: f32) -> vec3<f32> {
  let r = c * sqrt(n);
  // Idea: flat rotation curve — inner florets lap the outer ones. Disk rotation still scales the spin.
  let theta = n * PHI + time * (0.012 + 0.028 / (0.18 + r)) * spin * (1.0 + hash11(n) * 0.5);
  // Lin-Shu density wave perturbation
  let wave = sin(theta * 2.0 + r * 40.0) * waveAmp;
  let rWave = r + wave * r;
  return vec3<f32>(cos(theta) * rWave, sin(theta) * rWave, r);
}

// Airy pattern (2·J1(x)/x)^2 of a circular aperture; series J1, valid to x = 8
fn airy(x: f32) -> f32 {
  if (x >= 8.0) { return 0.0; }
  let q = x * x * 0.25;
  var term = 1.0;
  var sum = 1.0;                       // 2·J1(x)/x as a series in q
  for (var m = 1; m <= 12; m = m + 1) {
    term *= -q / (f32(m) * f32(m + 1));
    sum += term;
  }
  return sum * sum;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let res = vec2<f32>(u.config.zw);
  let coord = vec2<i32>(global_id.xy);
  if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) { return; }
  let uv = (vec2<f32>(global_id.xy) + 0.5) / res;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let p1 = u.zoom_params.x;                         // Star Spread
  let p2 = u.zoom_params.y;                         // Star Size
  let diskRotation = u.zoom_params.z;               // Disk Rotation (0.3 = original rate)
  let waveGain = clamp(u.zoom_params.w, 0.0, 1.0) * 2.0; // Wave Density (0.5 = original amplitude)

  // 3D viewpoint offset from mouse. Applied in SCREEN space (before the disk rotation) so the pan
  // direction no longer turns with time; Generative present shows row 0 at the bottom, so y flips.
  var viewOffset = vec2<f32>(0.0, 0.0);
  if (u.zoom_config.w > 0.5) {
    viewOffset = vec2<f32>(mouse.x - 0.5, 0.5 - mouse.y) * 1.5;
  }

  // Galaxy center with rotation from mids
  let rotAngle = time * 0.08 * (diskRotation / 0.3) + mids * TAU * 0.25;
  let cosR = cos(rotAngle);
  let sinR = sin(rotAngle);
  let centered = (uv - 0.5) * 2.0;
  let panned = centered + viewOffset;
  let sampleUV = vec2<f32>(panned.x * cosR - panned.y * sinR,
                           panned.x * sinR + panned.y * cosR);

  // Click ripples = star-formation shock fronts: a compression ring expands
  // from the click and ignites young blue stars wherever it passes.
  var shock = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (age >= 0.0 && age < 3.0) {
      let rpos = (vec2<f32>(rp.x, 1.0 - rp.y) - 0.5) * 2.0; // Generative present: row 0 is the bottom
      let front = length(centered - rpos) - age * 0.55;
      shock += exp(-front * front * 140.0) * exp(-age * 1.1);
    }
  }
  shock = clamp(shock, 0.0, 2.0);

  // Star accumulation
  var accum = vec3<f32>(0.0, 0.0, 0.0);
  var alphaAcc = 0.0;
  var maxDepth = 0.0;
  let starCount = 350;
  let c = 0.012 + p1 * 0.015;
  let densityWaveAmp = (0.15 + bass * 0.25) * waveGain;
  let spinRate = diskRotation / 0.3;
  let diskR = c * sqrt(f32(starCount));

  for (var i: i32 = 1; i <= starCount; i = i + 1) {
    let n = f32(i);
    let floret = floretPos(n, c, time, spinRate, densityWaveAmp);
    let pos = floret.xy;
    let r = floret.z;
    let delta = sampleUV - pos;
    let dist = length(delta);

    // Perspective depth based on ring radius + hash
    let depth = clamp(1.0 - r * 0.9 + (hash11(n * 3.7) - 0.5) * 0.3, 0.0, 1.0);
    let size = (0.003 + hash11(n * 13.0) * 0.006) * (0.6 + depth * 0.8) * (1.0 + p2);

    let starShape = exp(-dist * dist / (size * size));
    // ── Idea: seed-scale bracts ──
    // A short streak on the outer side of the floret, along the position vector already used to place it.
    let radialDir = pos / max(r, 0.001);
    let outward = dot(delta, radialDir);
    let acrossBract = length(delta - radialDir * outward);
    let bract = exp(-acrossBract * acrossBract / max(size * size * 0.12, 1e-8))
      * smoothstep(0.0, size * 1.6, outward)
      * exp(-outward / max(size * 7.0, 1e-4));
    if (starShape < 0.001 && bract < 0.02) { continue; }

    // Hubble palette: young=blue, old=red, dust=yellow
    let starType = hash11(n * 7.3);
    var starColor: vec3<f32>;
    if (starType < 0.25) {
      starColor = vec3<f32>(0.4, 0.6, 1.0) * (1.0 + shock * 2.5); // young blue (shock-triggered)
    } else if (starType < 0.6) {
      starColor = vec3<f32>(1.0, 0.85, 0.6); // yellow main seq
    } else if (starType < 0.9) {
      starColor = vec3<f32>(1.0, 0.5, 0.3); // old red
    } else {
      starColor = vec3<f32>(1.0, 0.3, 0.5); // supernova candidate
    }

    // Treble triggers supernova flare on rare stars
    let isSupernova = step(0.96, starType) * step(0.7, fract(hash11(n) + time * 0.5 + treble));
    starColor += vec3<f32>(1.0, 0.9, 0.7) * isSupernova * treble * 3.0;
    // ── Idea: meristem rim ──
    // The youngest florets are the outer ring of the capitulum. Inner Hubble colors stay.
    let rimR = c * sqrt(350.0);
    let young = smoothstep(0.62, 0.96, r / max(rimR, 0.001));
    starColor = mix(starColor, vec3<f32>(0.55, 0.78, 1.0), young * (0.35 + treble * 0.4));

    // Depth fade
    let depthFade = smoothstep(0.0, 0.15, depth) * smoothstep(1.0, 0.6, depth);
    let dust = smoothstep(0.3, 0.7, hash11(n * 19.0)) * 0.4;
    let extinction = 1.0 - dust * r * 2.0;

    accum += starColor * starShape * depthFade * extinction;
    accum += starColor * bract * 0.42 * depthFade * extinction;
    alphaAcc += starShape * depthFade * extinction;
    maxDepth = max(maxDepth, depth * starShape);
  }

  // Density-wave arm phase at this pixel (same 2-arm phase as the stars).
  let pr = length(sampleUV);
  let pAng = atan2(sampleUV.y, sampleUV.x);
  let armPhase = pAng * 2.0 + pr * 40.0;
  let armCrest = smoothstep(0.35, 1.0, sin(armPhase));

  // Idea 1: bulge + disk starlight.
  let diffuse = diffuseStarlight(sampleUV, armCrest, waveGain);
  // Idea: parastichy sheen — the two spiral families of the same golden angle, in the unresolved disk.
  // Whole Fibonacci arm counts (3 and 5): HEAD's pAng/PHI was 2.618 turns per turn and broke at the atan2 cut.
  let turn = pAng / TAU;
  let parA = abs(fract(turn * 3.0 - pr * 7.0) - 0.5);
  let parB = abs(fract(turn * 5.0 - pr * 11.0) - 0.5);
  let parastichy = (exp(-parA * 26.0) + exp(-parB * 34.0) * 0.65) * exp(-pr * 1.15) * smoothstep(0.02, 0.08, pr);
  accum += diffuse * (1.0 + mids * 0.3);
  // ── Idea 10: stellar bar ──────────────────────────────────────────
  // Most spirals are barred: a prolate bar of old yellow stars runs through the bulge and turns at its
  // own pattern speed, slower than the inner florets that stream through it. Added to the unresolved
  // light, so the dust lanes below still absorb it. Wave Density strengthens it, bass breathes it.
  let barAng = time * 0.03 * spinRate;
  let barC = cos(barAng);
  let barS = sin(barAng);
  let barQ = vec2<f32>(sampleUV.x * barC + sampleUV.y * barS, sampleUV.y * barC - sampleUV.x * barS);
  let barLen = diskR * 0.42;
  let barProfile = exp(-pow(abs(barQ.x) / max(barLen, 1e-3), 2.6) - pow(barQ.y / max(barLen * 0.24, 1e-3), 2.0));
  accum += vec3<f32>(1.0, 0.82, 0.58) * barProfile * 0.16 * (0.55 + 0.45 * min(waveGain, 1.5)) * (1.0 + bass * 0.25);
  accum += vec3<f32>(0.55, 0.68, 0.95) * parastichy * (0.035 + p1 * 0.04);

  // Idea 2: trailing dust lane (just upstream of the crest, where gas is
  // shocked) absorbs; HII knots glow pink-red on the crest itself.
  let lane = smoothstep(0.55, 1.0, sin(armPhase + 0.9)) * smoothstep(0.03, 0.2, pr) * exp(-pr * 1.4);
  let absorb = clamp(lane * 0.6 * min(waveGain, 1.5), 0.0, 0.85);
  accum *= 1.0 - absorb;
  let knotAng = (turn + 0.5) * 56.0;                 // whole cells per turn, so no cut at ±π
  let knotCell = vec2<f32>(floor(pr * 34.0), floor(knotAng) % 56.0);
  let knotLocal = vec2<f32>(fract(pr * 34.0), fract(knotAng)) - 0.5;
  let knotOn = step(0.72, hash21(knotCell));
  // Rescue: HII regions live in the disk; unbounded cells drew dashed red rings out to the frame corners.
  let inDisk = 1.0 - smoothstep(diskR * 1.15, diskR * 1.8, pr);
  let knot = exp(-dot(knotLocal, knotLocal) * 22.0) * knotOn * armCrest * smoothstep(0.08, 0.25, pr) * exp(-pr * 1.2) * inDisk;
  let hii = vec3<f32>(1.0, 0.32, 0.5) * knot * 0.35 * min(waveGain, 1.5) * (1.0 + mids * 0.4 + shock * 1.5);
  accum += hii;

  // ── Idea 8: supernova light echo (§12.2F Airy disc) ──────────────
  // Stateless epochs: two staggered 7 s cycles each pick a floret to explode. The telescope sees a
  // flash (Airy rings plus four spider-vane spikes, fixed to the CAMERA while the disk turns); the
  // light then sweeps outward through the disk and only returns where there is gas and dust to
  // scatter it — the lanes and arm crests computed above — reddening as the shell grows.
  let aspect = res.x / max(res.y, 1.0);
  var echoLight = vec3<f32>(0.0);
  var echoCover = 0.0;
  let albedo = (0.10 + 1.25 * lane + 0.55 * armCrest * exp(-pr * 1.5)) * (1.0 - smoothstep(diskR * 1.1, diskR * 1.7, pr));
  let footprint = 2.0 / max(res.y, 1.0);              // one pixel, in half-height units
  for (var k = 0; k < 2; k = k + 1) {
    let clock = time / 7.0 + f32(k) * 0.5 + 0.31;
    let epoch = floor(clock);
    let age = fract(clock) * 7.0;
    let site = floretPos(floor(30.0 + 200.0 * hash11(epoch * 3.17 + f32(k) * 11.3)), c, time, spinRate, densityWaveAmp);
    let fade = (1.0 - smoothstep(5.2, 7.0, age)) * smoothstep(0.05, 0.5, age);
    let shell = (length(sampleUV - site.xy) - (0.012 + age * 0.040)) / (0.006 + age * 0.0022);
    let ring = exp(-shell * shell) * fade / (1.0 + age * 0.45);
    let tint = mix(vec3<f32>(0.55, 0.78, 1.0), vec3<f32>(1.0, 0.62, 0.36), clamp(age / 5.0, 0.0, 1.0));
    echoLight += tint * ring * albedo * 1.15;
    echoCover += ring * albedo * 0.5;

    // Flash on screen: undo the pan and rotation to find where the floret sits
    let home = vec2<f32>(site.x * cosR + site.y * sinR, site.y * cosR - site.x * sinR) - viewOffset;
    let d = (centered - home) * vec2<f32>(aspect, 1.0);
    let flash = exp(-age * 1.1) * smoothstep(0.0, 0.15, age) * (1.0 + treble * 0.6);
    if (flash > 0.004 && dot(d, d) < 0.16) {
      let arm = vec2<f32>(d.x + d.y, d.x - d.y) * 0.70710678;
      let width = max(0.0035, footprint * 0.75);
      let spikes = exp(-arm.y * arm.y / (width * width)) * exp(-abs(arm.x) / 0.085)
                 + exp(-arm.x * arm.x / (width * width)) * exp(-abs(arm.y) / 0.085);
      let disc = airy(length(d) / max(0.010, footprint * 1.3));
      let star = flash * (disc * 4.5 + spikes * 1.2);
      echoLight += vec3<f32>(0.80, 0.90, 1.0) * star;
      echoCover += star * 0.5;
    }
  }
  accum += echoLight;

  // ── Idea 7: golden-angle globular-cluster halo (§12.2E golden-angle layout) ─
  // 34 old clusters on a Fibonacci sphere (the 3D sibling of the floret layout) around the disk,
  // seen at the disk's own inclination (its x-stretch). Far-side clusters dim and are swallowed by
  // the disk; a held pointer shifts near and far clusters by different amounts.
  var halo = vec3<f32>(0.0);
  var haloCover = 0.0;
  let haloR = diskR * aspect;
  let screenP = centered * vec2<f32>(aspect, 1.0);
  let reach = haloR * 1.35 + length(viewOffset * vec2<f32>(aspect, 1.0)) * 1.4 + 0.12;
  if (dot(screenP, screenP) < reach * reach) {
    let cosI = clamp(1.0 / max(aspect, 1.0), 0.35, 1.0);
    let sinI = sqrt(1.0 - cosI * cosI);
    let haloSpin = time * 0.035 * spinRate;
    var dir = vec2<f32>(cos(haloSpin), sin(haloSpin));
    let golden = vec2<f32>(cos(PHI), sin(PHI));
    let clusterSize = max(0.017 * (0.6 + p2 * 0.8), footprint * 1.4);
    let dim = 1.0 - 0.8 * (1.0 - smoothstep(diskR * 0.2, diskR * 1.1, pr));
    for (var j = 0; j < 34; j = j + 1) {
      dir = vec2<f32>(dir.x * golden.x - dir.y * golden.y, dir.x * golden.y + dir.y * golden.x);
      let fj = f32(j);
      let h = 1.0 - (2.0 * fj + 1.0) / 34.0;
      let h1 = hash11(fj * 5.37 + 1.0);
      let radius = haloR * (0.50 + 0.85 * h1);
      let ringR = sqrt(max(1.0 - h * h, 0.0)) * radius;
      let w = vec3<f32>(dir.x * ringR, dir.y * ringR, h * radius);
      let near = clamp((w.z * cosI - w.y * sinI) / haloR, -1.0, 1.0);   // + toward the viewer
      let scr = vec2<f32>(w.x, w.y * cosI + w.z * sinI)
              - viewOffset * vec2<f32>(aspect, 1.0) * (1.0 + 0.4 * near);
      let dd = screenP - scr;
      let size = clusterSize * (0.8 + 0.5 * fract(h1 * 7.13)) * (1.0 + 0.2 * near);
      let q = dot(dd, dd) / (size * size);
      if (q < 36.0) {
        // dense core inside a soft envelope of resolved giants; it reaches zero at the cut (no disc edge)
        let grain = hash21(floor(dd / (size * 0.50)) + vec2<f32>(fj * 17.0, fj * 5.0));
        let envelope = max(0.42 / ((1.0 + 0.32 * q) * (1.0 + 0.32 * q)) - 0.0027, 0.0);
        let king = 0.75 * exp(-q * 2.2) + envelope * (0.70 + 0.60 * grain * grain);
        let lum = king * (0.50 + 0.30 * near) * select(dim, 1.0, near > 0.0);
        halo += mix(vec3<f32>(1.0, 0.92, 0.72), vec3<f32>(1.0, 0.74, 0.50), fract(h1 * 3.71)) * lum;
        haloCover += lum;
      }
    }
  }
  accum += halo * (1.0 + mids * 0.25);

  // Chromatic aberration on bright giants
  let caStrength = 0.008 * treble;
  let caR = exp(-pow(length(sampleUV * (1.0 + caStrength) - sampleUV), 2.0) * 200.0);
  accum.r *= 1.0 + caR * 0.2;
  accum.b *= 1.0 - caR * 0.15;

  // Former primary-control twinkle (Star Size sets the pulse rate) + hover glow.
  let speedPulse = 0.92 + 0.16 * (0.5 + 0.5 * sin(time * mix(0.25, 5.0, clamp(p2, 0.0, 1.0))));
  let mouseDistance = length(mouse - vec2<f32>(0.5));
  let mouseInfluence = mix(0.95, 1.15, clamp(0.5 * mouseDistance * 2.0, 0.0, 1.0));

  // ACES tone mapping (single pass)
  let display = acesToneMap(accum * 1.1 * speedPulse * mouseInfluence * (1.0 + bass * 0.15));

  // Alpha: star coverage x depth fade x extinction, plus unresolved-light density
  let alpha = clamp(alphaAcc * 0.5 * (1.0 + maxDepth) + length(diffuse) * 0.4 + knot * 0.2 - absorb * 0.2
                    + clamp(echoCover + haloCover, 0.0, 0.8), 0.0, 1.0);
  // ── Idea 9: supernova decline tail (THE READ, §12.9 I per-channel lag) ──
  // A supernova rises in days and declines for months on the Ni-56 -> Co-56 -> Fe decay tail, reddening as
  // it cools. Hot history (the treble flares, the Idea-8 flash cores, the brightest giants) is held from C
  // where this disk point sat ONE FRAME AGO (inverse of one 60 fps step of the disk rotation), so the tail
  // co-rotates with the galaxy instead of smearing the frame; blue fades first. Display space (A is ACES
  // display), max() never darkens, gain < 1 per frame; zero C adds nothing. Only inside the galaxy, so a
  // foreign picture left in C after a slot switch is rejected by the C.a >= 1.5 tag.
  var shown = display;
  let inGalaxy = 1.0 - smoothstep(diskR * 1.3, diskR * 1.9, pr);
  if (inGalaxy > 0.0) {
    let dTheta = (1.0 / 60.0) * 0.08 * spinRate;
    let pc = cos(dTheta);
    let ps = sin(dTheta);
    let pannedNow = centered + viewOffset;
    let pannedPrev = vec2<f32>(pannedNow.x * pc - pannedNow.y * ps, pannedNow.x * ps + pannedNow.y * pc);
    let uvPrev = (pannedPrev - viewOffset) * 0.5 + 0.5;
    let pcoord = clamp(vec2<i32>(floor(uvPrev * res)), vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1));
    let prev = textureLoad(dataTextureC, pcoord, 0);
    let LW = vec3<f32>(0.2126, 0.7152, 0.0722);
    let prevL = dot(prev.rgb, LW);
    // C.a >= 1.5 marks history this shader wrote (A.a = alpha + 2 below): a zero C, another effect's
    // picture (a <= 1) or another sweep shader's negative-tagged A left after a slot switch is rejected.
    let ours = step(1.5, prev.a);
    let hot = smoothstep(0.12, 0.3, prevL) * inGalaxy * ours;
    let held = prev.rgb * vec3<f32>(0.992, 0.984, 0.955);
    shown = max(display, mix(display, held, hot));
  }
  let out = vec4<f32>(shown, alpha);

  // Depth: brightest/nearest stars occlude the background field
  let depthOut = clamp(maxDepth, 0.0, 1.0);
  textureStore(writeTexture, coord, out);
  textureStore(writeDepthTexture, coord, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
  // A.a carries the 'this is our history' tag for the decline tail (writeTexture keeps the real alpha)
  textureStore(dataTextureA, coord, vec4<f32>(shown, alpha + 2.0));
}
