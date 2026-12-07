// ═══════════════════════════════════════════════════════════════════
//  Magnetic Chroma
//  Category: image
//  Features: mouse-driven, audio-reactive, depth-aware, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-05, 2026-11-09, 2026-11-29, 2026-12-07
//  Ideas: per-channel RK2 field-line smear; compass hue (field angle → hue wheel); true N/S pole pair around the cursor; Lorentz gyration (R and B streamlines are rotated ±θ per RK2 step, opposite "charges" curl opposite ways, θ ∝ Chromatic); iron filings (jittered needle per cell, oriented by the same magnetic_field() at the needle centre); dipole flux lines (exact N→S field lines as iso-contours of the pole pair's stream function, flux pulses, R/B fringe ∝ Chromatic); colour-purity error (|B| of the same field mis-lands the three beams onto neighbouring channels in bands, amount ∝ Chromatic); remanent shadow-mask magnetisation (C read: the purity bands stay where the magnet was and degauss over about a second); Barkhausen crackle (domain-wall jumps spark on filing cells where the magnetisation is changing)
//  A packing: raw field record (fieldStrength, influence, chromaticSep, tag) — r,g,b as HEAD; A.a = -30.51 - 0.49*clamp(S/4.2)
//             = remanent purity shift S (band [-31.0, -30.51] = ours; writeTexture keeps the semantic alpha). C.a is read back as S.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

// Idea 5: iron-filing cell size, aspect space (16 px at 576 px tall; floored to 7 px on small canvases in main)
const FILING_CELL: f32 = 0.028;

// Half-separation of the N/S pole pair, aspect space (set once per invocation)
var<private> gPoleOffset: vec2<f32> = vec2<f32>(0.05, 0.0);

fn hash22(p: vec2<f32>) -> vec2<f32> {
  let q = vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)));
  return fract(sin(q) * 43758.5453);
}

fn noise2(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let fw = f * f * (3.0 - 2.0 * f);
  let n = mix(
    mix(hash22(i + vec2<f32>(0.0, 0.0)).x, hash22(i + vec2<f32>(1.0, 0.0)).x, fw.x),
    mix(hash22(i + vec2<f32>(0.0, 1.0)).x, hash22(i + vec2<f32>(1.0, 1.0)).x, fw.x),
    fw.y
  );
  return n;
}

fn rgb2hsv(c: vec3<f32>) -> vec3<f32> {
  let v = max(c.r, max(c.g, c.b));
  let minc = min(c.r, min(c.g, c.b));
  let s = select(0.0, (v - minc) / v, v > 0.0);
  let d = v - minc;
  var h = 0.0;
  if (d <= 1e-6) {
    // Floor fix: greys have no hue — HEAD divided by d = 0 here (NaN)
    h = 0.0;
  } else if (c.r == v) {
    h = (c.g - c.b) / d;
  } else if (c.g == v) {
    h = (c.b - c.r) / d + 2.0;
  } else {
    h = (c.r - c.g) / d + 4.0;
  }
  return vec3<f32>(fract(h / 6.0), s, v);
}

fn hsv2rgb(c: vec3<f32>) -> vec3<f32> {
  let h = c.x * 6.0;
  let i = floor(h);
  let f = h - i;
  let p = c.z * (1.0 - c.y);
  let q = c.z * (1.0 - f * c.y);
  let t = c.z * (1.0 - (1.0 - f) * c.y);
  if (i == 0.0) { return vec3<f32>(c.z, t, p); }
  if (i == 1.0) { return vec3<f32>(q, c.z, p); }
  if (i == 2.0) { return vec3<f32>(p, c.z, t); }
  if (i == 3.0) { return vec3<f32>(p, q, c.z); }
  if (i == 4.0) { return vec3<f32>(t, p, c.z); }
  return vec3<f32>(c.z, p, q);
}

fn aces_tone_map(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Monopole term of HEAD's field (aspect space): radial push with a soft core
fn pole_term(da: vec2<f32>) -> vec2<f32> {
  let dist = length(da);
  let radial = da / max(dist, 0.0001);
  return radial * (1.0 / (dist * dist + 0.01));
}

// Idea 3: true N/S dipole. HEAD's radial pinch is now the north pole and a
// mirrored south pole sits on the other side of the cursor along a slowly
// turning axis, so the old tangential "dipole" swirl is replaced by real arcs
// that leave N and land on S.
fn magnetic_field(uv: vec2<f32>, mouse: vec2<f32>, aspect: f32, strength: f32) -> vec2<f32> {
  let d = uv - mouse;
  let da = vec2<f32>(d.x * aspect, d.y);
  let fN = pole_term(da - gPoleOffset);
  let fS = pole_term(da + gPoleOffset);
  let field = (fN - fS) * 0.6 * strength;
  return vec2<f32>(field.x / aspect, field.y);
}

// Idea 4: Lorentz gyration. A charge moving through B is pushed sideways, with the sign set by
// its charge: the field vector that steps a channel's streamline is rotated by `cs` = (cos θ, sin θ)
// in aspect space. cs = (1, 0) is HEAD's pure field-line step.
fn lorentz_field(uv: vec2<f32>, mouse: vec2<f32>, aspect: f32, strength: f32, cs: vec2<f32>) -> vec2<f32> {
  let f = magnetic_field(uv, mouse, aspect, strength);
  let fa = vec2<f32>(f.x * aspect, f.y);
  let r = vec2<f32>(fa.x * cs.x - fa.y * cs.y, fa.x * cs.y + fa.y * cs.x);
  return vec2<f32>(r.x / aspect, r.y);
}

fn rk2_advect(uv: vec2<f32>, mouse: vec2<f32>, aspect: f32, strength: f32, dt: f32, cs: vec2<f32>) -> vec2<f32> {
  let k1 = lorentz_field(uv, mouse, aspect, strength, cs);
  let k2 = lorentz_field(uv + k1 * dt * 0.5, mouse, aspect, strength, cs);
  return uv + k2 * dt;
}

// Idea 7 helper: periodic hat — share of a beam shifted to phosphor position x (period 3).
// The three shares always sum to 1, so a mis-landed beam moves light between channels, never adds it.
fn landing_share(x: vec3<f32>) -> vec3<f32> {
  let m = x - 3.0 * floor(x / 3.0);
  return max(vec3<f32>(1.0) - min(m, vec3<f32>(3.0) - m), vec3<f32>(0.0));
}

fn purity_error(c: vec3<f32>, shift: f32) -> vec3<f32> {
  let phosphor = vec3<f32>(0.0, 1.0, 2.0);
  // The three guns sit at different angles, so each is deflected slightly differently
  // (that spread is why even a white area picks up colour blotches).
  return c.r * landing_share(phosphor - vec3<f32>(shift * 0.82))
       + c.g * landing_share(phosphor - vec3<f32>(1.0 + shift))
       + c.b * landing_share(phosphor - vec3<f32>(2.0 + shift * 1.18));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let resolution = u.config.zw;
  if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

  let uv = vec2<f32>(global_id.xy) / resolution;
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let aspect = resolution.x / resolution.y;
  let time = u.config.x;
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let depth = clamp(textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r, 0.0, 1.0);

  let fieldStrength = u.zoom_params.x * (1.0 + bass * 0.6);
  let radius = u.zoom_params.y * 0.5 + 0.02;
  let chromatic = u.zoom_params.z * 0.04;
  let falloff = clamp(u.zoom_params.w, 0.0, 0.99);

  let d = uv - mouse;
  let da = vec2<f32>(d.x * aspect, d.y);
  let dist = length(da);
  let influence = 1.0 - smoothstep(radius * (1.0 - falloff), radius, dist);
  let highField = smoothstep(0.3, 0.0, dist) * fieldStrength;

  // Idea 3: pole pair straddles the cursor; axis turns slowly with time
  let poleAngle = time * 0.15;
  let poleHalf = max(radius * 0.4, 0.03);
  gPoleOffset = vec2<f32>(cos(poleAngle), sin(poleAngle)) * poleHalf;

  let dt = 0.003 * (1.0 + treble * 0.5);
  // Idea 4: gyration angle rides the Chromatic slider (0 = HEAD): R curls +θ, G straight, B −θ.
  let lorentz = u.zoom_params.z * 1.2;
  let sepR = chromatic * (1.0 + depth * 0.5);
  let sepG = chromatic * 0.5;
  let sepB = -chromatic * (1.0 + mids * 0.3);

  // Idea 1: per-channel field-line advection. Each channel starts at its own
  // chromatic offset and walks 4 RK2 sub-steps along its own streamline; the
  // samples are accumulated (later steps weighted up) so the channel smears
  // along the field line. A small per-channel step factor (driven by the
  // chromatic slider) lets the three streamlines diverge like dispersion.
  var starts = mat3x2<f32>(uv + vec2<f32>(sepR, 0.0), uv + vec2<f32>(sepG, 0.0), uv + vec2<f32>(sepB, 0.0));
  var smear = vec3<f32>(0.0);
  for (var ch: i32 = 0; ch < 3; ch = ch + 1) {
    let dtc = dt * 0.4 * (1.0 + chromatic * 8.0 * f32(ch));
    let gyro = lorentz * (1.0 - f32(ch));
    let cs = vec2<f32>(cos(gyro), sin(gyro));
    var p = starts[ch];
    var acc = 0.0;
    var wsum = 0.0;
    for (var k: i32 = 0; k < 4; k = k + 1) {
      p = clamp(rk2_advect(p, mouse, aspect, fieldStrength, dtc, cs), vec2<f32>(0.001), vec2<f32>(0.999));
      let w = f32(k + 1);
      let s = textureSampleLevel(readTexture, u_sampler, p, 0.0);
      acc = acc + w * select(select(s.b, s.g, ch == 1), s.r, ch == 0);
      wsum = wsum + w;
    }
    smear[ch] = acc / wsum;
  }
  var baseColor = smear;

  let hsv = rgb2hsv(baseColor);
  let hueWarp = hsv.x + influence * fieldStrength * 0.25 + bass * 0.08;
  let satBoost = clamp(hsv.y * (1.0 + highField * 0.4), 0.0, 1.0);
  baseColor = hsv2rgb(vec3<f32>(fract(hueWarp), satBoost, hsv.z));

  // Idea 2: compass hue — like a magnetometer map, hue encodes the local field
  // angle. Blended in RGB (hsv2rgb is continuous across the wrap) so there is
  // no seam where atan2 jumps.
  let fHere = magnetic_field(uv, mouse, aspect, 1.0);
  let fAng = atan2(fHere.y, fHere.x * aspect);
  let compassRGB = hsv2rgb(vec3<f32>(fract(fAng / 6.2831853 + bass * 0.08), max(satBoost, 0.35), hsv.z));
  let compassW = clamp(influence * fieldStrength * 0.6, 0.0, 1.0);
  baseColor = mix(baseColor, compassRGB, compassW);

  // ── Idea 7: colour-purity error. Hold a magnet to a colour screen and each beam lands partly on
  // the wrong phosphor; the miss grows with |B|, so the swapped-colour blotches band along the
  // iso-strength lobes of THIS dipole (the compass above reads the angle of the same field, this
  // reads its magnitude). Compressed and capped so the bands stay wide near the poles. Chromatic
  // sets the amount (0 = clean tube), Field Strength pushes the bands outwards.
  let bMag = length(vec2<f32>(fHere.x * aspect, fHere.y));
  let bLog = log2(1.0 + bMag * fieldStrength * 0.3);
  let deflectNow = bLog / (1.0 + bLog * 0.24);
  // ── Idea 8 (2026-12-07): remanent shadow-mask magnetisation (THE READ). Take the magnet away from a
  // colour tube and the blotches stay: the steel shadow mask keeps the magnetisation until the set
  // degausses. Last frame's shift S is stored in A.a (band [-31.0, -30.51], written only here, so a
  // zero C or another effect's picture reads as S = 0) at this same pixel — the mask does not move.
  // S_rem = max(S_now, 0.95·S_prev): bounded (gain < 1, S clamped), a still magnet gives HEAD's
  // picture, and where the magnet has left the bands fade over ~1 s (a gentle, finite degauss).
  let prevTag = textureLoad(dataTextureC, clamp(vec2<i32>(global_id.xy), vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1)), 0).a;
  let sPrev = select(0.0, (-30.51 - prevTag) / 0.49 * 4.2, prevTag <= -30.51 && prevTag >= -31.005);
  let deflect = min(max(deflectNow, clamp(sPrev, 0.0, 4.2) * 0.95), 4.2);
  let purityW = clamp(u.zoom_params.z * 2.2, 0.0, 0.85) * smoothstep(0.15, 0.75, deflect);
  baseColor = mix(baseColor, purity_error(baseColor, deflect), purityW);

  // Idea 5: iron filings. One jittered needle per cell (aspect space), oriented along the SAME
  // magnetic_field() evaluated at the needle's centre, so it agrees with the RK2 smear by
  // construction; real filings never align perfectly and never fill every cell, so the angle,
  // length and presence are jittered per cell. Dark metallic needles fade in with the field
  // region and sit under the neon. Cell is at least 7 px so small canvases do not turn to dots.
  let filingCell = max(FILING_CELL, 7.0 / resolution.y);
  let pa = vec2<f32>(uv.x * aspect, uv.y);
  let cellId = floor(pa / filingCell);
  let cj = hash22(cellId);
  let hLen = fract(cj.x * 7.31 + cj.y * 3.17);
  let hPres = fract(cj.y * 13.7 + cj.x * 5.3);
  let needleC = (cellId + 0.38 + 0.24 * cj) * filingCell;
  let fc = magnetic_field(vec2<f32>(needleC.x / aspect, needleC.y), mouse, aspect, 1.0);
  let fcA = vec2<f32>(fc.x * aspect, fc.y);
  let fDir = fcA / max(length(fcA), 0.0001);
  let jitA = (hPres - 0.5) * 0.35;                                      // ±10° misalignment
  let needleDir = vec2<f32>(fDir.x * cos(jitA) - fDir.y * sin(jitA), fDir.x * sin(jitA) + fDir.y * cos(jitA));
  let nRel = pa - needleC;
  let nAlong = dot(nRel, needleDir);
  let nAcross = abs(nRel.x * needleDir.y - nRel.y * needleDir.x);
  let halfLen = filingCell * (0.18 + 0.18 * hLen);
  let needle = (1.0 - smoothstep(filingCell * 0.05, filingCell * 0.14, nAcross))
             * (1.0 - smoothstep(halfLen * 0.7, halfLen, abs(nAlong)))
             * smoothstep(0.12, 0.45, hPres);
  let filing = needle * clamp(influence * fieldStrength * 1.5 + highField * 0.6, 0.0, 1.0);
  baseColor = mix(baseColor, baseColor * 0.18 + vec3<f32>(0.02, 0.03, 0.05), filing * 0.75);

  // ── Idea 9 (2026-12-07): Barkhausen crackle. Magnetisation does not change smoothly: domain walls
  // stick and jump in avalanches (the clicks a pickup coil hears). Where the mask's magnetisation is
  // changing this frame (|S_now − S_prev|, the same C read), a few filing cells, re-drawn every frame,
  // flash as tiny sparks on the needle. Still magnet, empty or foreign history: no sparks.
  let histOK = prevTag <= -30.51 && prevTag >= -31.005;
  let dM = select(0.0, abs(deflectNow - sPrev), histOK);
  let spark = step(0.93, fract(hLen * 91.7 + time * 37.0 + hPres * 13.1)) * needle;
  baseColor = baseColor + vec3<f32>(1.0, 0.92, 0.75) * spark * smoothstep(0.02, 0.25, dM) * 0.7;

  // ── Idea 6: dipole flux lines. The field lines of the same N/S pair, exactly: for two opposite
  // point poles ψ = cos α_N − cos α_S (α measured from the pole axis) is constant along a line and
  // runs over [−2, 0], so its iso-contours are the textbook dipole arcs, evenly spaced in flux.
  // Drawn with an analytic gradient (constant pixel width), faded where the arcs would pack closer
  // than a few pixels (at the poles), with pulses of flux running N → S. The R and B copies are
  // offset a few pixels either side by the Chromatic slider.
  let axis = gPoleOffset / max(length(gPoleOffset), 1e-5);
  let vN = da - gPoleOffset;
  let vS = da + gPoleOffset;
  let rN = max(length(vN), 1e-4);
  let rS = max(length(vS), 1e-4);
  let hN = vN / rN;
  let hS = vS / rS;
  let cN = dot(hN, axis);
  let cS = dot(hS, axis);
  let fluxQ = (cN - cS) * 4.0;
  let gradQ = max(length((axis - hN * cN) / rN - (axis - hS * cS) / rS) * 4.0, 1e-4);
  let spacing = 1.0 / gradQ;
  let fringe = u.zoom_params.z * 5.0 * gradQ / resolution.y;
  let qRGB = vec3<f32>(fluxQ + fringe, fluxQ, fluxQ - fringe);
  let lineDist = abs(fract(qRGB) - vec3<f32>(0.5)) / gradQ;
  let lineW = max(1.2 / resolution.y, 0.0017);
  let linePx = lineDist / lineW;
  // bell profile without exp(): (1 − x²/2.6)² clipped at zero
  let bell = max(vec3<f32>(1.0) - linePx * linePx * 0.38, vec3<f32>(0.0));
  let lineRGB = bell * bell;
  // flux pulses: 1 − cos(angle from the axis) rises steadily from the N end of a line to the S end
  let arc = 1.0 - dot(da, axis) / max(dist, 1e-4);
  let tri = abs(fract(arc * 3.5 - time * 0.5) - 0.5) * 2.0;
  let pulse = tri * tri * tri * tri;
  let reach = radius * 2.8 + 0.06;
  let fluxEnv = (1.0 - smoothstep(reach * 0.55, reach, dist))
              * smoothstep(max(3.0 * lineW, 0.011), max(9.0 * lineW, 0.03), spacing)
              * clamp(fieldStrength * 1.6, 0.0, 1.0);
  let flux = lineRGB * fluxEnv;
  // dark casing first so the arcs read over bright sky as well as over dark water
  let wide = max(1.0 - linePx.g * linePx.g * 0.07, 0.0);
  let casing = wide * wide * fluxEnv;
  baseColor = baseColor * (1.0 - 0.28 * casing);
  let fluxLight = vec3<f32>(0.78, 0.95, 1.15) * (0.42 + 0.75 * pulse * (1.0 + treble * 0.6));
  baseColor = mix(baseColor, fluxLight, clamp(flux * (0.55 + 0.4 * pulse), vec3<f32>(0.0), vec3<f32>(1.0)));

  let neon = vec3<f32>(0.15, 0.85 + treble * 0.15, 1.0) * highField * (0.25 + bass * 0.12);
  let bloom = vec3<f32>(1.0, 0.3 + mids * 0.2, 0.7) * influence * fieldStrength * 0.18;
  let finalColor = aces_tone_map(max(baseColor + neon + bloom, vec3<f32>(0.0)));

  let chromaticSep = abs(sepR) + abs(sepB);
  // Semantic coverage: the photo covers the frame; the field region is fully opaque
  let alpha = mix(0.8, 1.0, clamp(influence + highField + fieldStrength * chromaticSep * depth + filing + flux.g, 0.0, 1.0));
  let outDepth = clamp(depth + influence * 0.04 + highField * 0.03, 0.0, 1.0);

  textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(finalColor, alpha));
  textureStore(writeDepthTexture, global_id.xy, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, vec2<i32>(global_id.xy), vec4<f32>(fieldStrength, influence, chromaticSep, -30.51 - 0.49 * clamp(deflect / 4.2, 0.0, 1.0)));
}
