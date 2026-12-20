// ═══════════════════════════════════════════════════════════════════
//  Quantum Singularity-Forge
//  Category: generative
//  Features: mouse-driven, audio-reactive, multi-pass, simulation, upgraded-rgba
//  Complexity: Very High
//  Upgraded: 2026-12-14
//  Ideas: photon ring + lensed starfield (Lensing Intensity); relativistic Doppler beaming on the disk; Shakura–Sunyaev thermal ladder (T ∝ r^-3/4 (1-√(r_in/r))^1/4, luminosity T^4); plunging-region streamers (log-spiral infall inside the disk's inner edge, gravitationally redshifted at the horizon); Keplerian-shear hot-gas field (persistent multipass map: clumps wind into trailing spiral arms, Ω ∝ r^-3/2); magnetic-reconnection flares seeding hot clumps on the bass; click tidal-disruption streams
//  A packing: rgb = ACES display (read back as temporal persistence), w = disk gas field (from the -disk pass)
//  Pass graph: gen-quantum-singularity-forge-disk (Keplerian gas field) -> this render pass
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ─── Math Helpers ───
fn sat(x: f32) -> f32 { return clamp(x, 0.0, 1.0); }

fn hash3(p: vec3<f32>) -> f32 {
  var q = fract(p * vec3<f32>(0.1031, 0.1030, 0.0973));
  q = q + dot(q, q.yzx + 33.33);
  return fract((q.x + q.y) * q.z);
}

fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn rot2D(a: f32) -> mat2x2<f32> {
  let c = cos(a); let s = sin(a);
  return mat2x2<f32>(c, -s, s, c);
}

fn rot3X(a: f32) -> mat3x3<f32> {
  let c = cos(a); let s = sin(a);
  return mat3x3<f32>(1.0, 0.0, 0.0, 0.0, c, -s, 0.0, s, c);
}

fn rot3Y(a: f32) -> mat3x3<f32> {
  let c = cos(a); let s = sin(a);
  return mat3x3<f32>(c, 0.0, s, 0.0, 1.0, 0.0, -s, 0.0, c);
}

// ─── Noise ───
fn valueNoise3D(p: vec3<f32>) -> f32 {
  let i = floor(p);
  var f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  var n = 0.0;
  for (var k: i32 = 0; k <= 1; k = k + 1) {
    for (var j: i32 = 0; j <= 1; j = j + 1) {
      for (var i0: i32 = 0; i0 <= 1; i0 = i0 + 1) {
        let h = hash3(i + vec3<f32>(f32(i0), f32(j), f32(k)));
        n = n + h * abs(1.0 - f32(i0) - f.x) * abs(1.0 - f32(j) - f.y) * abs(1.0 - f32(k) - f.z);
      }
    }
  }
  return n;
}

fn fbm3(p: vec3<f32>, octaves: i32) -> f32 {
  var v = 0.0;
  var a = 0.5;
  var pp = p;
  for (var i: i32 = 0; i < octaves; i = i + 1) {
    v = v + a * valueNoise3D(pp);
    pp = pp * 2.0;
    a = a * 0.5;
  }
  return v;
}

// ─── SDF Primitives ───
fn sdSphere(p: vec3<f32>, r: f32) -> f32 { return length(p) - r; }

fn sdTorus(p: vec3<f32>, t: vec2<f32>) -> f32 {
  let q = vec2<f32>(length(p.xz) - t.x, p.y);
  return length(q) - t.y;
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
  let h = sat(0.5 + 0.5 * (b - a) / k);
  return mix(b, a, h) - k * h * (1.0 - h);
}

fn opRep(p: vec3<f32>, c: vec3<f32>) -> vec3<f32> {
  return p - c * round(p / c);
}

// ─── ACES Tone Map ───
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// ─── KIFS Constellation ───
fn kifsConstellation(p: vec3<f32>, time: f32, audio: f32) -> f32 {
  var z = p;
  var dr = 1.0;
  var d = 8.0;
  for (var i: i32 = 0; i < 4; i = i + 1) {
    z = abs(z);
    let fi = f32(i);
    let rot = rot3Y(time * 0.3 + fi * 1.047) * rot3X(time * 0.2 + fi * 0.785);
    z = rot * z;
    z = z - vec3<f32>(0.5 + audio * 0.2, 0.2, 0.0);
    dr = dr * 2.0;
    let dd = length(z) / dr;
    if (dd < d) { d = dd; }
  }
  return d;
}

// ─── Scene Map ───
struct MapResult {
  d: f32,
  mat: f32,
  glow: f32,
};

fn map(p_in: vec3<f32>, time: f32, audio: f32, gravity: f32, accretionSpeed: f32,
       ejectionRate: f32, mousePos: vec3<f32>) -> MapResult {
  var p = p_in;

  // Gravitational lensing distortion from mouse
  let md = p - mousePos;
  let mDist = length(md);
  let lensRadius = 4.0;
  if (mDist < lensRadius) {
    let lens = (1.0 - mDist / lensRadius) * gravity * 0.5;
    p = p + normalize(md) * lens * sin(mDist * 3.0 + time);
  }

  // Central singularity (black hole)
  let bhDist = length(p);
  let bhRadius = 0.3 + audio * 0.05;
  let singularity = sdSphere(p, bhRadius);

  // Accretion disk (distorted torus)
  let diskAngle = time * accretionSpeed;
  let diskP = rot3Y(diskAngle) * p;
  // Warp the disk
  let warp = vec3<f32>(
    sin(diskP.y * 2.0 + time) * 0.2,
    cos(diskP.x * 2.0 + time * 0.7) * 0.15,
    sin(diskP.z * 1.5 + time * 0.5) * 0.1
  );
  let diskDist = sdTorus(diskP + warp, vec2<f32>(1.2 + audio * 0.1, 0.25 + audio * 0.05));
  let disk = diskDist - 0.1 * fbm3(diskP * 3.0 + time, 3);

  // Event horizon glow
  var glow = sat(0.0 - singularity) * 3.0;
  glow = glow + sat(0.0 - disk) * (1.0 + audio * 2.0);

  // Ejected constellations (KIFS crystals)
  var constellation = 8.0;
  let beatPhase = sin(time * 3.0 + audio * 5.0) * ejectionRate;
  if (beatPhase > 0.0) {
    let ejectionP = p - vec3<f32>(0.0, 0.0, 0.0);
    let rotAngle = time * 0.5 + audio * 2.0;
    var ec = rot3Y(rotAngle) * ejectionP;
    ec = ec - vec3<f32>(2.0 + beatPhase * 2.0, 0.0, 0.0);
    constellation = kifsConstellation(ec, time, audio);
  }

  // Combine
  let d = min(min(disk, constellation), singularity);

  var mat = 1.0; // 1.0 = accretion disk
  if (singularity < 0.001) { mat = 0.0; } // black hole
  if (constellation < disk && constellation < singularity) { mat = 2.0; } // crystal

  return MapResult(d, mat, glow);
}

fn calcNormal(p: vec3<f32>, time: f32, audio: f32, gravity: f32, accretionSpeed: f32,
              ejectionRate: f32, mousePos: vec3<f32>) -> vec3<f32> {
  let e = vec2<f32>(0.001, 0.0);
  let m1 = map(p + e.xyy, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
  let m2 = map(p - e.xyy, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
  let m3 = map(p + e.yxy, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
  let m4 = map(p - e.yxy, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
  let m5 = map(p + e.yyx, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
  let m6 = map(p - e.yyx, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
  return normalize(vec3<f32>(m1.d - m2.d, m3.d - m4.d, m5.d - m6.d));
}

// ─── Disk gas field (written by gen-quantum-singularity-forge-disk) ───
// Polar map over the whole texture: x = azimuth, y = radius in [0.3, 2.6].
fn diskGas(pw: vec3<f32>) -> f32 {
  let dims = vec2<f32>(u.config.zw);
  let r = length(pw.xz);
  let v = (r - 0.3) / 2.3;
  if (v < 0.0 || v > 1.0) { return 0.0; }
  var a = atan2(pw.z, pw.x);
  if (a < 0.0) { a = a + 6.28318530718; }
  let cell = vec2<f32>(a / 6.28318530718 * dims.x, v * dims.y) - 0.5;
  let i = floor(cell);
  let f = cell - i;
  let w = i32(dims.x);
  let x0 = ((i32(i.x) % w) + w) % w;
  let x1 = (x0 + 1) % w;
  let y0 = clamp(i32(i.y), 0, i32(dims.y) - 1);
  let y1 = clamp(i32(i.y) + 1, 0, i32(dims.y) - 1);
  let g00 = textureLoad(dataTextureC, vec2<i32>(x0, y0), 0).w;
  let g10 = textureLoad(dataTextureC, vec2<i32>(x1, y0), 0).w;
  let g01 = textureLoad(dataTextureC, vec2<i32>(x0, y1), 0).w;
  let g11 = textureLoad(dataTextureC, vec2<i32>(x1, y1), 0).w;
  return mix(mix(g00, g10, f.x), mix(g01, g11, f.x), f.y);
}

// ─── Heat Gradient (black -> indigo -> cyan -> white) ───
fn heatGradient(t: f32) -> vec3<f32> {
  let tt = clamp(t, 0.0, 1.0);
  return mix(
    mix(vec3<f32>(0.0, 0.0, 0.05), vec3<f32>(0.1, 0.0, 0.3), tt * 3.0),
    mix(vec3<f32>(0.0, 0.8, 1.0), vec3<f32>(1.0, 1.0, 1.0), (tt - 0.5) * 2.0),
    sat(tt * 2.0 - 0.5)
  );
}

// ─── Raymarch ───
fn raymarch(ro: vec3<f32>, rd: vec3<f32>, time: f32, audio: f32, bass: f32, mids: f32,
            gravity: f32, accretionSpeed: f32, ejectionRate: f32, mousePos: vec3<f32>,
            lensIntensity: f32) -> vec4<f32> {
  var t = 0.0;
  var col = vec3<f32>(0.0);
  var alpha = 0.0;
  var hit = false;
  var hitGlow = 0.0;
  var hitMat = 0.0;

  for (var i: i32 = 0; i < 96; i = i + 1) {
    let p = ro + rd * t;
    let res = map(p, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);
    let d = res.d;

    if (d < 0.003) {
      hit = true;
      hitGlow = res.glow;
      hitMat = res.mat;
      let n = calcNormal(p, time, audio, gravity, accretionSpeed, ejectionRate, mousePos);

      if (hitMat < 0.5) {
        // Black hole - pure black with rim glow
        let rim = pow(1.0 - abs(dot(rd, n)), 4.0);
        col = vec3<f32>(0.0, 0.0, 0.0) + vec3<f32>(0.0, 0.3, 0.6) * rim * 2.0;
        alpha = rim * 0.8;
      } else if (hitMat > 1.5) {
        // Crystal constellation - iridescent chromatic dispersion
        let viewAngle = dot(-rd, n);
        let irid = vec3<f32>(
          0.5 + 0.5 * cos(viewAngle * 8.0 + 0.0),
          0.5 + 0.5 * cos(viewAngle * 8.0 + 2.1),
          0.5 + 0.5 * cos(viewAngle * 8.0 + 4.2)
        );
        col = irid * (1.0 + bass * 2.0) * 0.8;
        col = col + vec3<f32>(0.8, 0.9, 1.0) * pow(max(viewAngle, 0.0), 3.0) * 0.5;
        alpha = 0.9;
      } else {
        // Accretion disk - heat gradient
        let temp = hitGlow * (0.5 + bass * 0.5);
        col = heatGradient(temp) * (1.0 + bass * 0.5);
        // Add emissive swirl
        let swirl = sin(p.x * 3.0 + time * 2.0 + p.z * 2.0) * 0.5 + 0.5;
        col = col + vec3<f32>(0.2, 0.4, 0.8) * swirl * bass * 0.3;

        // Idea 3: Shakura–Sunyaev thermal ladder. A thin accretion disk's
        // effective temperature runs T ∝ r^-3/4 (1 - sqrt(r_in/r))^1/4; the
        // inner flank of the tube glows white-cyan, the outer flank cools to
        // indigo, and brightness follows Stefan–Boltzmann (T^4). Applied before
        // the Doppler factor so beaming acts on the thermal light too.
        let xr = max(length(p.xz) / 0.6, 1.0);
        let ssProfile = pow(xr, -0.75) * pow(max(1.0 - inverseSqrt(xr), 1e-6), 0.25) / 0.488;
        let ssT = sat(ssProfile) * (1.0 + bass * 0.12);
        let ssLum = ssT * ssT * ssT * ssT;
        let ssCol = heatGradient(0.35 + 0.6 * sat((ssT - 0.78) / 0.22));
        col = col + ssCol * ssLum * 0.9;

        // Idea 5: Keplerian-shear hot gas. The persistent field's clumps,
        // flares and tidal streams ride on the disk surface as white-hot
        // spiral arms of gold flare-gas over the cyan disk (before beaming, so
        // the approaching side flares).
        let gas = diskGas(p);
        col = mix(col, vec3<f32>(2.2, 1.1, 0.35) * (1.0 + gas), sat(gas * 3.0));

        // Idea 2: relativistic Doppler beaming. The side of the disk moving
        // toward the camera brightens and blue-shifts; the receding side dims
        // and reddens. Faster accretion = higher orbital beta.
        let orbitDir = normalize(vec3<f32>(p.z, 0.0, -p.x) + vec3<f32>(1e-4, 0.0, 0.0));
        let beta = clamp(0.18 + accretionSpeed * 0.16, 0.0, 0.6);
        let cosT = dot(orbitDir, -rd);
        let dopp = sqrt(1.0 - beta * beta) / (1.0 - beta * cosT);
        let beaming = clamp(dopp * dopp * dopp, 0.25, 3.5);
        col = col * beaming;
        col = mix(col, col * vec3<f32>(0.65, 0.9, 1.35), sat(dopp - 1.0) * 1.5);
        col = mix(col, col * vec3<f32>(1.35, 0.7, 0.45), sat(1.0 - dopp) * 1.5);
        alpha = sat(0.3 + hitGlow * 0.7);
      }
      break;
    }

    if (t > 40.0) { break; }
    t = t + d * 0.6;

    // Volumetric glow along ray (accretion fog)
    let glowSample = res.glow;
    if (glowSample > 0.01) {
      let glowCol = heatGradient(glowSample * 0.5) * glowSample * 0.05 * (1.0 + bass * 0.5);
      col = col + glowCol * exp(-t * 0.1);
    }
  }

  // Idea 4: plunging-region streamers. Inside the disk's inner edge gas
  // stops orbiting and spirals into the hole along log-spiral lanes. The
  // ray is intersected once with the disk plane (y = 0); the lanes show
  // wherever that crossing lies in front of the first surface hit, and dim
  // with the Schwarzschild redshift sqrt(1 - r_s/r) as they reach the horizon.
  if (abs(rd.y) > 1e-4) {
    let tp = -ro.y / rd.y;
    if (tp > 0.0 && (!hit || tp < t)) {
      let pp = ro + rd * tp;
      let r = length(pp.xz);
      let bhR = 0.3 + audio * 0.05;
      let window = smoothstep(bhR, bhR * 1.5, r) * (1.0 - smoothstep(0.7, 0.98, r));
      if (window > 0.0) {
        let phase = 2.0 * atan2(pp.z, pp.x) + 6.0 * log(r) - time * accretionSpeed * 2.0;
        let lane = 0.5 + 0.5 * cos(phase);
        let lane2 = lane * lane;
        let lanes = lane2 * lane2 * lane2;
        let redshift = sqrt(max(1.0 - bhR / r, 0.0));
        let heat = sat((0.98 - r) / (0.98 - bhR));
        let graze = min(1.0 / max(abs(rd.y), 0.2), 3.0);
        let gasP = diskGas(pp);
        let stream = (lanes + gasP * 1.5) * window * redshift * graze * (0.35 + bass * 0.5);
        col = col + heatGradient(0.55 + 0.4 * heat) * stream * 0.6;
        alpha = max(alpha, sat(stream * 0.5));
      }
    }
  }

  if (!hit) {
    // Idea 1: gravitational lensing of the sky. The impact parameter b of the
    // missed ray bends it toward the hole (∝ Lensing Intensity / b), and a thin
    // photon ring sits at the critical impact parameter.
    let along = dot(-ro, rd);
    let closest = ro + rd * max(along, 0.0);
    let b = max(length(closest), 0.05);
    let bhR = 0.3 + audio * 0.05;
    let inFront = step(0.0, along);
    let deflect = min(lensIntensity * bhR * 0.45 / b, 1.2) * inFront;
    let rdL = normalize(rd - closest / b * deflect);
    let bCrit = bhR * 2.6;
    let ringW = 0.035 + bass * 0.01;
    let ringX = (b - bCrit) / ringW;
    let ring = exp(-ringX * ringX) * inFront * (0.35 + 0.45 * lensIntensity);

    // Starfield background, sampled along the lensed ray
    var bg = vec3<f32>(0.0, 0.0, 0.01);
    let starfield = fbm3(rdL * 5.0 + time * 0.05, 4);
    bg = bg + vec3<f32>(0.8, 0.85, 1.0) * pow(starfield, 4.0) * 0.3 * (1.0 + deflect * 2.0);
    // Distant nebula glow
    bg = bg + vec3<f32>(0.05, 0.0, 0.1) * (0.1 + bass * 0.1) * sat(0.5 / (abs(rdL.y) + 0.1));
    bg = bg + vec3<f32>(1.0, 0.82, 0.55) * ring * (1.2 + bass * 0.8);
    col = bg;
    alpha = sat(ring * 0.7);
  }

  return vec4<f32>(col, alpha);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dims.x || gid.y >= dims.y) { return; }

  let uv = (vec2<f32>(gid.xy) + 0.5) / vec2<f32>(dims);
  let coord = vec2<i32>(gid.xy);
  let time = u.config.x;
  let audio = plasmaBuffer[0].x;
  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Parameters from zoom_params (clamp to normalized range)
  let zparams = clamp(u.zoom_params, vec4<f32>(0.0), vec4<f32>(1.0));
  let gravity = mix(0.1, 1.0, zparams.x);
  let accretionSpeed = mix(0.1, 2.0, zparams.y);
  let ejectionRate = mix(0.0, 1.0, zparams.z);
  let lensIntensity = mix(0.5, 2.0, zparams.w);

  // Camera orbiting the singularity (mouse up = camera up)
  let aspect = f32(dims.x) / max(f32(dims.y), 1.0);
  // Off-canvas pointer parks at (-1,-1): treat it as idle centre.
  var mouseUV = u.zoom_config.yz;
  if (mouseUV.x < 0.0 || mouseUV.y < 0.0) { mouseUV = vec2<f32>(0.5, 0.5); }
  let camDist = 4.0 + sin(time * 0.15) * 0.3;
  let camAng = time * 0.2 + mouseUV.x * 0.5;
  // Lifted 0.6 above the disk plane at idle: an exactly edge-on camera made
  // every ray's disk-plane crossing tp = 0, hiding the plunging streamers.
  let camHeight = 0.6 + (0.5 - mouseUV.y);
  let ro = vec3<f32>(cos(camAng) * camDist, camHeight, sin(camAng) * camDist);
  let ta = vec3<f32>(0.0, 0.0, 0.0);
  let ww = normalize(ta - ro);
  // uu = cross(Y, ww) is screen-LEFT and vv is up, while uv.y grows down:
  // rays use (-p.x, -p.y) so the picture is not rotated 180°.
  let uu = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), ww));
  let vv = cross(ww, uu);

  // Gravity well under the pointer, on the focal plane through the hole
  // (idle 0.5,0.5 = the hole itself, as before).
  let focal = camDist / 2.5;
  let mousePos = (-uu * (mouseUV.x * 2.0 - 1.0) * aspect + vv * (2.0 * mouseUV.y - 1.0)) * focal;
  // (the generative present shows storage row 0 at the bottom, so the ray
  // for world-up lands low on screen; the well now sits under the pointer)

  // Ray direction
  var p = uv * 2.0 - 1.0;
  p.x = p.x * aspect;
  let rd = normalize(-p.x * uu - p.y * vv + 2.5 * ww);

  // Raymarch
  let result = raymarch(ro, rd, time, audio, bass, mids, gravity, accretionSpeed, ejectionRate, mousePos, lensIntensity);
  var col = result.rgb;
  var alpha = result.a;

  // Audio-reactive bloom overlay
  col = col + vec3<f32>(0.0, 0.2, 0.4) * bass * 0.15;
  col = col + vec3<f32>(0.3, 0.1, 0.5) * mids * 0.1;

  // Temporal persistence from the previous frame (exact load)
  let prev = textureLoad(dataTextureC, coord, 0);
  let gasCell = prev.w;
  col = mix(col, prev.rgb * 0.92, 0.05);

  // Tone map
  col = acesToneMap(max(col, vec3<f32>(0.0)) * 1.5);

  let finalDepth = sat(0.95 - alpha * 0.3);
  // Semantic alpha: surface/ring coverage plus emitted light (void stays thin).
  let outAlpha = clamp(alpha + dot(col, vec3<f32>(0.2126, 0.7152, 0.0722)) * 0.3, 0.04, 1.0);

  textureStore(writeTexture, coord, vec4<f32>(col, outAlpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(finalDepth, 0.0, 0.0, 1.0));
  textureStore(dataTextureA, coord, vec4<f32>(col, gasCell));
}
