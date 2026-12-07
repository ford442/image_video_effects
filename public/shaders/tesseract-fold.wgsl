// ═══════════════════════════════════════════════════════════════════
//  Tesseract Fold  (Phase B Multi-Pass-Architect upgrade)
//  Category: geometric
//  Features: mouse-driven, upgraded-rgba, audio-reactive, depth-aware
//  Upgrade: distance-based LOD, precomputed 4D/fold constants,
//           branchless safe divisors
//  Upgraded: 2026-11-08, 2026-11-29, 2026-11-30, 2026-12-07
//  Ideas: true 4D XW/YW double rotation with perspective divide; crease-trap lead came (orbit trap, §12.2E); fold-count as glass thickness (§12.2E);
//         far cell seen through the near glass (opposite-w projection through the same folds); soldered joints where the cames cross;
//         seed bubbles in the pane hash; silver stain on odd fold-count faces;
//         hypercube came echo (C read: the lattice the 4D turn just swept off a pane stays as a fading shadow line);
//         grozed pane edges (chipped, frosted fringe where the glass was nibbled to fit the came)
//  Rescue: noise octaves stepped with distance from the pointer and drew hard stair-stepped seams (now faded
//          continuously, unchanged where distance/scale <= 1); the early-exit showed the raw photo outside a hard
//          circle at low Edge Glow + Face Opacity (removed)
//  A packing: A.rgb = display RGB (post-ACES, gamma-encoded, = writeTexture rgb); A.a = -20 - 0.48*E, E = came echo
//             coverage 0..1 (C.a in (-20.49, -20] = ours; zero C / other effects read as E = 0). writeTexture alpha unchanged.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=4D Rotation Speed, y=Projection Scale, z=Edge Glow Width, w=Face Opacity

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
const INV_PI: f32 = 0.31830988618;

// ── Hashes & noise ─────────────────────────────────────────────
fn hash21(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn valueNoise(p: vec2<f32>) -> f32 {
  let i = floor(p); let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
             mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

// LOD-aware FBM: cheaper octaves for distant pixels. Rescue: the level of detail is fractional,
// so an octave fades into its mean (0.5) instead of switching off along a ring (HEAD's integer
// step shifted the drift and cut hard seams). Identical to HEAD wherever all octaves are on.
fn fbmLod(p: vec2<f32>, oct: i32, lod: f32) -> f32 {
  var s = 0.0; var a = 0.5; var f = 1.0;
  for (var i: i32 = 0; i < oct; i = i + 1) {
    let w = clamp(lod - f32(i), 0.0, 1.0);
    var n = 0.5;
    if (w > 0.0) { n = mix(0.5, valueNoise(p * f), w); }
    s += a * n; f *= 2.0; a *= 0.5;
  }
  return s;
}

fn organicDriftLod(uv: vec2<f32>, time: f32, scale: f32, lod: f32) -> vec2<f32> {
  let safeScale = max(scale, 0.001);
  let p = uv * safeScale;
  let slow = vec2<f32>(time * 0.11, -time * 0.08);
  let q = vec2<f32>(fbmLod(p + slow, 3, lod), fbmLod(p * 1.37 + vec2<f32>(5.2, 1.3) - slow.yx, 3, lod));
  let r = vec2<f32>(fbmLod(p * 0.73 + q * 2.0 + vec2<f32>(1.7, 9.2), 2, lod),
                    fbmLod(p * 0.91 - q.yx * 2.0 + vec2<f32>(8.1, 2.8), 2, lod));
  return ((q + r * 0.5) * 2.0 - vec2<f32>(1.5)) / safeScale;
}

// ── Geometry helpers ───────────────────────────────────────────
fn rot2(angle: f32) -> mat2x2<f32> {
  let c = cos(angle); let s = sin(angle);
  return mat2x2<f32>(c, -s, s, c);
}
fn kaleido(uv: vec2<f32>, segAngle: f32) -> vec2<f32> {
  let r = length(uv);
  let a = atan2(uv.y, uv.x);
  let safeSeg = select(0.001, segAngle, segAngle > 0.0);
  let a2 = abs(fract(a / safeSeg + 0.5) - 0.5) * safeSeg;
  return vec2<f32>(cos(a2), sin(a2)) * r;
}

// ── Color tools ────────────────────────────────────────────────
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
  return a + b * cos(TAU * (c * t + d));
}
fn luma(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)); }
fn neonGlow(color: vec3<f32>, intensity: f32) -> vec3<f32> {
  let safe = max(color, vec3<f32>(0.0));
  let lum = luma(safe);
  let mask = smoothstep(0.22, 1.0, lum);
  let chroma = normalize(safe + vec3<f32>(0.001)) * max(lum, 0.18);
  let bloom = (safe * safe + chroma) * mask * max(intensity, 0.0);
  return safe + bloom;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let pixel = vec2<i32>(global_id.xy);
  let res = vec2<f32>(u.config.zw);
  if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }

  let uv01 = vec2<f32>(pixel) / res;
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let held = f32(u.zoom_config.w > 0.5);
  let p1 = u.zoom_params.x;
  let p2 = u.zoom_params.y;
  let p3 = u.zoom_params.z;
  let p4 = u.zoom_params.w;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let depth = textureLoad(readDepthTexture, pixel, 0).r;

  let aspect = res.x / res.y;
  var p = (uv01 - mouse) * vec2<f32>(aspect, 1.0);

  // Precompute reciprocal scale for the LOD
  let scale = mix(0.5, 2.5, p2);
  let invScale = 1.0 / max(scale, 0.001);
  let d0 = length(p);

  var clickShell = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var ri: u32 = 0u; ri < rippleCount; ri = ri + 1u) {
    let rp = u.ripples[ri];
    let age = time - rp.z;
    if (rp.z > 0.0 && age >= 0.0 && age < 1.5) {
      clickShell = max(clickShell,
        exp(-abs(distance(uv01, rp.xy) - age * 0.5) * 72.0) * (1.0 - age / 1.5));
    }
  }

  // Compound 4D-style rotation via single combined matrix
  let a1 = time * p1 * 0.7 + bass * 0.25;
  let a2 = time * p1 * 0.4 + treble * 0.35;
  let R = rot2(a2) * rot2(a1);
  p = R * p + rot2(a2) * vec2<f32>(0.04 * sin(time * 0.7));
  // Held projection-plane deformation shears the hypercube toward the pointer.
  let planeShear = held * (mouse - 0.5) * vec2<f32>(aspect, 1.0);
  p += vec2<f32>(planeShear.x * p.y, planeShear.y * p.x) * 0.7;
  p += normalize(p + vec2<f32>(0.0001)) * clickShell * 0.08;

  // ── Idea 1: true 4-D double rotation + perspective divide ──────────────
  // `R` above is two rotations about the SAME axis (a single 2-D spin). Lift p to
  // (p.x, p.y, 0, 0), rotate in the XW then YW planes (bounded rocking so the plane never goes
  // edge-on), and divide by (D - w'): cells swung toward the viewer in w swell, far ones shrink,
  // the way a hypercube's cell-in-cell structure breathes. Amplitude rides 4D Rotation Speed.
  let tilt = p1 * (1.0 + bass * 0.3);
  let aXW = 0.8 * tilt * sin(time * 0.6);
  let aYW = 0.65 * tilt * sin(time * 0.43 + 1.3);
  let cXW = cos(aXW); let sXW = sin(aXW);
  let cYW = cos(aYW); let sYW = sin(aYW);
  let wA = p.x * sXW;                              // w after the XW plane
  let wB = p.y * sYW + wA * cYW;                   // w after the YW plane
  let pTilt = vec2<f32>(p.x * cXW, p.y * cYW - wA * sYW);
  // sampling coordinate = screen coordinate / magnification, magnification = 1/(1 - 0.9 w')
  p = pTilt * clamp(1.0 - 0.9 * wB, 0.45, 1.8);
  // ── Idea 4: far cell ───────────────────────────────────────────────────
  // The same point on the hypercube's other w-face: the divide takes the opposite sign, and the
  // far (inner) cell is drawn smaller, so its sampling coordinate is larger.
  var farP = pTilt * clamp(1.0 + 0.9 * wB, 0.45, 1.8) * 1.65;

  // Distance-based LOD: fewer noise octaves far from fold center
  let lod = clamp(5.0 - d0 * invScale * 2.0, 1.0, 5.0);

  // Domain-warped organic drift with LOD
  let drift = organicDriftLod(p * 3.0, time, 2.0, lod) * (0.04 + p3 * 0.08 + bass * 0.03);
  p += drift;
  farP += drift;

  // Polar kaleidoscope fold with audio-reactive segment count
  let segs = 4.0 + p1 * 8.0 + bass * 4.0;
  let seg = select(1.0, segs, segs > 1.0);
  let segAngle = TAU / seg;
  p = kaleido(p, segAngle);
  farP = kaleido(farP, segAngle);

  // Projection scale
  p *= scale;
  farP *= scale;

  // Iterated branchless fold with precomputed base angle
  let folds = 4.0 + p1 * 6.0;
  let baseAngle = TAU / select(1.0, folds, folds > 1.0);
  // ── Idea 2 / 3 accumulators (read inside the existing fold loop) ──────
  var creaseTrap = 1000.0;   // orbit trap: closest approach to a mirror crease
  var foldCount = 0.0;       // reflections this pixel went through
  var farTrap = 1000.0;      // Idea 4: crease trap of the far cell
  var jointTrap = 1000.0;    // Idea 5: closest approach to a point where two cames cross
  for (var i: i32 = 0; i < 3; i = i + 1) {
    creaseTrap = min(creaseTrap, min(abs(p.x), abs(p.y)));
    farTrap = min(farTrap, min(abs(farP.x), abs(farP.y)));
    jointTrap = min(jointTrap, length(p));
    foldCount += f32(p.x < 0.0) + f32(p.y < 0.0);
    p = abs(p);
    p = p - vec2<f32>(0.12 + p3 * 0.12);
    let ang = baseAngle * (1.0 + 0.2 * sin(time + f32(i) * 1.7));
    let foldRot = rot2(ang);
    p = foldRot * p;
    farP = foldRot * (abs(farP) - vec2<f32>(0.12 + p3 * 0.12));
  }

  let sampleUv = clamp(mouse + p / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0));

  // Radial chromatic aberration from the fold center
  let dir = normalize(p + vec2<f32>(0.0001));
  let ca = 0.004 * (1.0 + p3) + depth * 0.002 + treble * 0.002;
  let r = textureSampleLevel(readTexture, u_sampler, clamp(sampleUv + dir * ca, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
  let g = textureSampleLevel(readTexture, u_sampler, sampleUv, 0.0).g;
  let b = textureSampleLevel(readTexture, u_sampler, clamp(sampleUv - dir * ca * 0.7, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
  var color = pow(vec3<f32>(r, g, b), vec3<f32>(2.2));

  // Iridescent color grading
  let radius = length(p);
  let angle = atan2(p.y, p.x);
  let hue = (angle * INV_PI * 0.5 + 0.5) + radius * 0.6 + time * 0.05;
  let grade = palette(hue,
                      vec3<f32>(0.5, 0.5, 0.5),
                      vec3<f32>(0.5, 0.5, 0.5),
                      vec3<f32>(1.0, 1.0, 0.8),
                      vec3<f32>(0.0, 0.15, 0.25));
  color = mix(color, color * grade * 2.0, 0.3 + mids * 0.2);

  // Neon stained-glass faces, spectral edge diffraction, and inner-face interference.
  let faceCells = abs(fract(p * (6.0 + p2 * 8.0)) - 0.5);
  let lead = 1.0 - smoothstep(0.035, 0.09, min(faceCells.x, faceCells.y));
  let innerWave = pow(0.5 + 0.5 * sin((p.x + p.y) * 28.0 - time * 4.0 + angle * 3.0), 6.0);
  let glass = palette(hue + hash21(floor(p * 8.0)) * 0.35,
                      vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.0, 0.33, 0.67));
  color = mix(color, color * glass * 1.8, 0.26 + p4 * 0.25);
  color += glass * (innerWave * 0.14 + clickShell * 0.32);
  color *= 1.0 - lead * 0.42;

  // ── Idea (2026-11-30): seed bubbles. Antique glass keeps a round inclusion
  // in panes the iridescence hash already names. The lead still covers them.
  let bubblePane = floor(p * 3.0);
  let bubbleOn = step(0.78, hash21(bubblePane + vec2<f32>(4.2, 9.1)));
  let bubbleQ = p * 3.0 - (bubblePane + vec2<f32>(0.38, 0.62));
  let bubbleR = length(bubbleQ);
  let bubbleCore = (1.0 - smoothstep(0.0, 0.075, bubbleR)) * bubbleOn * (1.0 - lead);
  let bubbleRim = (1.0 - smoothstep(0.045, 0.09, abs(bubbleR - 0.08))) * bubbleOn * (1.0 - lead);
  color = mix(color, color * vec3<f32>(0.52, 0.60, 0.70), bubbleCore * 0.8);
  color += vec3<f32>(0.88, 0.94, 1.0) * bubbleRim * 0.32;

  // ── Idea (2026-11-30): silver stain. An odd fold count is the reverse face,
  // and that face carries the yellow stain in the open pane.
  let reverseFace = step(0.25, fract(foldCount * 0.5));
  color = mix(color, color * vec3<f32>(1.22, 0.92, 0.38) + vec3<f32>(0.04, 0.025, 0.0), reverseFace * (1.0 - lead) * 0.4);

  // ── Idea 2: crease-trap lead came (orbit trap to the fold axis, §12.2E) ─
  // The kaleidoscope's own mirror seams get a lead came with a bevel glint on the lit side, so
  // the cames follow where the glass was really folded, not only the fixed square grid.
  let cameW = 0.006 + 0.010 * p3;
  let came = 1.0 - smoothstep(cameW * 0.6, cameW * 1.4, creaseTrap);
  let bevel = smoothstep(cameW * 1.2, cameW * 2.0, creaseTrap) * (1.0 - smoothstep(cameW * 2.0, cameW * 3.4, creaseTrap));
  color *= 1.0 - came * 0.5;
  color += glass * bevel * 0.10;

  // ── Idea 9 (2026-12-07): grozed pane edges ─────────────────────────────
  // A glazier nibbles each pane to fit the came with grozing pliers: the glass just outside the
  // lead is chipped and frosted, a fringe whose width wanders bite by bite along the crease.
  if (creaseTrap < cameW * 3.8) {
    let bite = hash21(floor(p * 90.0) + vec2<f32>(2.3, 7.7));
    let grozeW = cameW * (1.6 + 1.6 * bite);
    let grozed = smoothstep(cameW * 1.1, cameW * 1.5, creaseTrap) * (1.0 - smoothstep(grozeW, grozeW + cameW * 0.6, creaseTrap));
    color = mix(color, color * 0.72 + vec3<f32>(0.05, 0.055, 0.06) * (0.6 + 0.8 * bite), grozed * 0.55);
  }

  // ── Idea 3: fold count as glass thickness (§12.2E) ─────────────────────
  // Panes reflected more often read as thicker glass: Beer-Lambert absorption toward the
  // pane's own colour, with a touch of density darkening.
  let thickness = foldCount * (1.0 / 6.0);
  let absorb = 1.0 - exp(-foldCount * (0.22 + p4 * 0.2));
  color = mix(color, color * glass * 1.7, absorb * 0.5) * exp(-foldCount * 0.04);

  // ── Idea 4: far cell seen through the near glass ───────────────────────
  // The inner cell's cames show as a thin, dim lattice of coloured light behind the near panes:
  // fainter where the near glass is thicker (fold count) and hidden behind the near lead.
  let farW = 0.007 + 0.008 * p3;
  let farLine = 1.0 - smoothstep(farW * 0.35, farW * 1.8, farTrap);
  let farSeen = farLine * exp(-foldCount * 0.12) * (1.0 - came);
  let farTint = palette(hue + 0.45, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.0, 0.33, 0.67));
  color = mix(color, color * 0.45 + farTint * (0.30 + 0.20 * mids), farSeen * 0.8);

  // ── Idea 5: soldered came joints ───────────────────────────────────────
  // Where two cames cross, the leadworker flows a bead of solder: a low metal dome with a
  // small highlight. Beads sit on every crossing of the square lead grid (signed cell offset
  // about the came centre) and, larger, where the two mirror creases of a fold cross (second
  // orbit trap). Size rides Edge Glow Width with the cames.
  let gridK = 6.0 + p2 * 8.0;
  let jointCell = fract(p * gridK) - vec2<f32>(0.5);
  // beads shrink (in cell units) when Projection Scale magnifies the glass, so they stay beads
  let gridQ = jointCell / ((0.095 + 0.04 * p3) * clamp(sqrt(gridK * scale / 15.0), 0.4, 1.0));
  let foldR = jointTrap / (cameW * 1.9 * clamp(sqrt(scale / 1.5), 0.55, 1.0));
  let beadR = min(length(gridQ), foldR);
  let bead = 1.0 - smoothstep(0.78, 1.12, beadR);
  let dome = sqrt(max(1.0 - beadR * beadR, 0.0));
  let spotGrid = max(1.0 - length(gridQ + vec2<f32>(0.28, 0.34)) * 2.1, 0.0);
  let spotFold = max(1.0 - abs(foldR - 0.35) * 3.2, 0.0);
  let spot = select(spotGrid, spotFold, foldR < length(gridQ));
  let solder = vec3<f32>(0.016, 0.018, 0.022) + vec3<f32>(0.070, 0.076, 0.088) * dome * dome
             + vec3<f32>(0.34, 0.36, 0.40) * spot * spot * (0.45 + treble * 0.6);
  // metal only shows what light reaches it: beads in dark panes stay dim
  let beadLight = mix(0.3, 1.0, smoothstep(0.02, 0.30, luma(color)));
  color = mix(color, (solder + glass * 0.04) * beadLight, bead * 0.88);

  // Atmospheric vignette around the mouse
  let vignette = exp(-radius * radius * (2.5 + p3 * 2.0));
  color = mix(color * 0.15, color, vignette);

  // Treble-driven edge glow at fold boundaries
  let edgeDist = abs(fract(angle / segAngle + 0.5) - 0.5) * 2.0;
  let diffraction = pow(0.5 + 0.5 * cos(edgeDist * 18.0 - time * 5.0), 8.0);
  let edgeGlow = smoothstep(1.0 - p3 * 0.4, 1.0, edgeDist) * (0.6 + treble * 0.6)
               + diffraction * (0.12 + p3 * 0.22);
  color = neonGlow(color, 0.25 + edgeGlow * 0.35);

  // Tone map and gamma encode
  color = pow(acesToneMap(color), vec3<f32>(1.0 / 2.2));

  // Semantic alpha: bloom weight modulated by opacity, edge, and depth
  let lum = luma(color);
  let bloom = pow(max(0.0, lum - 0.5), 2.0) * 3.0 * (1.0 + treble);
  let alpha = clamp(mix(p4 * (0.4 + bloom) * (0.8 + 0.4 * thickness), 1.0, max(max(edgeGlow, came), max(bead, max(farSeen * 0.6, bubbleRim))) * 0.45), 0.0, 1.0);
  // ── Idea 8 (2026-12-07): hypercube came echo (THE READ) ──────────────────
  // The 4D turn sweeps the lead lattice across the glass; a chronophotograph keeps where it just
  // was. Came coverage E lives in A.a as -20 - 0.48*E (band (-20.49, -20]: zero C, another
  // effect's alpha or its key read as E = 0). E_now = max(came now, E_prev * 0.72): only the deficit
  // (lead that has moved off this pixel) shows, as a dim cool shadow line on the open glass, so a
  // still lattice adds nothing and the photo itself is never carried. E <= 1, gain < 1: bounded.
  let prevA = textureLoad(dataTextureC, clamp(pixel, vec2<i32>(0), vec2<i32>(res) - vec2<i32>(1)), 0).a;
  let ePrev = select(0.0, (-20.0 - prevA) / 0.48, prevA <= -20.0 && prevA > -20.49);
  let cameNow = came;
  let eNow = max(cameNow, clamp(ePrev, 0.0, 1.0) * 0.72);
  let echo = (eNow - cameNow) * vignette;
  color = mix(color, color * vec3<f32>(0.62, 0.66, 0.74), echo * 0.85);

  textureStore(writeTexture, pixel, vec4<f32>(color, alpha));
  textureStore(dataTextureA, pixel, vec4<f32>(color, -20.0 - 0.48 * eNow));

  textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
