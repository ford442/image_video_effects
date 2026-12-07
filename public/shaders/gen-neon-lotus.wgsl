// ═══════════════════════════════════════════════════════════════════
//  Neon Lotus
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-27, 2026-10-25, 2026-11-28, 2026-12-07
//  Ideas: Nelumbo seed-pod receptacle with carpel pits on a Vogel golden-angle spiral ringed by stamen filaments; lotus-effect water beads rolling along petal midlines and shed at the tips, shaken loose by click pond-ripples; nyctinasty (petals fold on a slow circadian of Speed, bass and held ease them open); peltate lily pad with radiating veins under the blossom; Cauchy-dispersed bead rims (§12.2F); coalescing mercury drops on the pad, smooth-min merged (§12.2D surface tension); apex-converging parallel venation along each petal; cupped petals with side shading and Fresnel-Schlick grazing margins (§12.2F); imbricate whorls — upper petals occlude and contact-shadow the whorl and pad beneath; bead glint wake (C read: rolling beads drag a short glint comet); receptacle thermogenesis (closed flower warms its pod)
//  Rescue (2026-11-28): petals rendered as circular arcs (flat disc) — outline now spans the petal's own sector with a pointed apex; pointer lean and click rings were vertically mirrored in the presented view
//  A packing: ACES display RGBA in A; C read back as display colour (bead glint wake)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Petal Count, y=Bloom, z=Speed, w=Glow Scale

// ACES filmic tonemap
const TAU: f32 = 6.28318530718;
const GOLDEN_ANGLE: f32 = 2.399963229728653;

fn aces(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash2(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn noise2d(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash2(i), hash2(i + vec2<f32>(1.0, 0.0)), u.x),
    mix(hash2(i + vec2<f32>(0.0, 1.0)), hash2(i + vec2<f32>(1.0, 1.0)), u.x),
    u.y
  );
}

// Lotus petal outline in polar coords. `lat` runs -1..1 across the petal's own
// angular sector; the edge falls from a pointed apex (tipR) to the notch it
// shares with its neighbours (baseR).
// `shape` = sqrt(1 - |lat|); the caller reuses it for the edge slope.
fn petalRadius(shape: f32, tipR: f32, baseR: f32) -> f32 {
  return baseR + (tipR - baseR) * shape;
}

fn hash1(n: f32) -> f32 {
  return fract(sin(n * 127.1) * 43758.5453123);
}

// Idea 1 helper — Cauchy n(λ)=A+B/λ² (λ in µm) relative to green: (<1, 1, >1).
fn cauchyScale(B: f32) -> vec3<f32> {
  let lam = vec3<f32>(0.650, 0.550, 0.450);
  let n = vec3<f32>(1.0) + B / (lam * lam);
  return n / n.y;
}

// Idea 2 helper — surface-tension drop field on the lily pad: a jittered 3x3 cell
// lattice of spheres merged with a polynomial smooth-min (coalescence). Negative inside.
fn padDropField(p: vec2<f32>, shake: f32, t: f32) -> f32 {
  let G = 11.0;
  let cell = floor(p * G);
  var d = 1e3;
  for (var j = -1; j <= 1; j++) {
    for (var i = -1; i <= 1; i++) {
      let c = cell + vec2<f32>(f32(i), f32(j));
      let hx = hash2(c + 3.7);
      let hy = hash2(c + 19.1);
      let hr = hash2(c + 41.3);
      var ctr = (c + vec2<f32>(0.2 + 0.6 * hx, 0.2 + 0.6 * hy)) / G;
      // pond swell shoves drops toward the peltate centre and jostles them
      ctr -= normalize(ctr + vec2<f32>(1e-4)) * shake * 0.012;
      ctr += vec2<f32>(sin(t * 17.0 + hx * 40.0), cos(t * 13.0 + hy * 30.0)) * shake * 0.003;
      let di = length(p - ctr) - (0.16 + 0.22 * hr) / G;
      let k = 0.5 / G;
      let h = max(k - abs(d - di), 0.0) / k;
      d = min(d, di) - h * h * k * 0.25;
    }
  }
  return d;
}

// Nelumbo receptacle: flat-topped seed pod whose carpels sit in pits arranged
// on Vogel's golden-angle spiral (r_k = R*sqrt(k/N), a_k = k*GOLDEN_ANGLE),
// ringed by a fringe of stamen filaments. Returns (rgb, coverage).
fn receptacle(p: vec2<f32>, R: f32, nCarpels: i32, t: f32, bass: f32, mids: f32) -> vec4<f32> {
  let r = length(p);
  let disc = smoothstep(R, R * 0.92, r);
  var pits = 0.0;
  var rims = 0.0;
  let spin = t * 0.05;
  let pitR = R * 0.55 / sqrt(f32(nCarpels));
  for (var k = 0; k < nCarpels; k++) {
    let fk = f32(k);
    let rk = R * 0.84 * sqrt((fk + 0.5) / f32(nCarpels));
    let ak = fk * GOLDEN_ANGLE + spin;
    let c = vec2<f32>(cos(ak), sin(ak)) * rk;
    let dk = length(p - c) / pitR;
    pits = max(pits, smoothstep(1.0, 0.6, dk));
    rims = max(rims, exp(-pow((dk - 1.0) * 4.0, 2.0)));
  }
  let podBody = vec3<f32>(0.25, 0.9, 0.35) * (0.35 + 0.25 * mids);
  let pitGlow = vec3<f32>(1.0, 0.85, 0.2) * (0.6 + bass * 0.8);
  var col = podBody * disc * (1.0 - pits * 0.85) + pitGlow * rims * disc * 1.2;
  // Stamen filaments: thin radial threads with anthers at their tips
  let ang = atan2(p.y, p.x);
  let fil = pow(abs(sin(ang * 36.0 + sin(ang * 7.0 + t) * 0.3)), 24.0);
  let stamenLen = R * (1.55 + bass * 0.25);
  let band = smoothstep(R * 0.95, R * 1.05, r) * smoothstep(stamenLen, stamenLen * 0.9, r);
  let anther = exp(-pow((r - stamenLen * 0.93) / (R * 0.06), 2.0)) * smoothstep(0.2, 0.8, fil);
  col += vec3<f32>(1.0, 0.75, 0.25) * (fil * band * 0.9 + anther * 1.4);
  let cover = clamp(disc + fil * band * 0.6 + anther, 0.0, 1.0);
  return vec4<f32>(col, cover);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
  if (gid.x >= dims.x || gid.y >= dims.y) { return; }
  let coord = vec2<i32>(gid.xy);
  let uv = vec2<f32>(gid.xy) / vec2<f32>(dims);
  let t = u.config.x;

  // Audio
  let bass   = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids   = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

  // Params
  // Integer petal count: a fractional count cannot close around the atan2 cut (hard seam).
  let nPetals   = floor(mix(4.0, 16.0, u.zoom_params.x) + 0.5);
  let bloomAmt  = mix(0.3, 1.0, u.zoom_params.y) * (1.0 + bass * 0.35);
  let speed     = mix(0.1, 0.8, u.zoom_params.z);
  let glowScale = mix(0.5, 2.5, u.zoom_params.w) * (1.0 + mids * 0.25);

  // Mouse: shift center. Generative present shows storage row 0 at the screen
  // bottom while pointer/click y is top-down, so y is mirrored here.
  let mouse = vec2<f32>(u.zoom_config.y * 2.0 - 1.0, 1.0 - u.zoom_config.z * 2.0);
  let aspect = u.config.z / max(u.config.w, 1.0);
  var p = (uv * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
  p -= mouse * 0.4 * u.zoom_config.w;

  // Click ripples: rings spreading across the pond surface the lotus floats
  // on; the passing swell refracts the view and shakes water beads loose.
  var pondGlow = 0.0;
  var shake = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let rp = u.ripples[i];
    let age = t - rp.z;
    if (age >= 0.0 && age < 3.0) {
      let rpos = vec2<f32>(rp.x * 2.0 - 1.0, 1.0 - rp.y * 2.0) * vec2<f32>(aspect, 1.0);
      let dv = p - rpos;
      let dl = max(length(dv), 1e-4);
      let front = dl - age * 0.7;
      let env = exp(-front * front * 14.0) * exp(-age * 1.1);
      let swell = sin(front * 42.0) * env;
      p += (dv / dl) * swell * 0.012;
      pondGlow += max(swell, 0.0) * 0.6;
      shake += env;
    }
  }

  let r = length(p);
  let theta = atan2(p.y, p.x);

  // Idea 1 — nyctinasty: petals fold on a slow circadian of Speed;
  // bloom slider remains max open; bass + held ease them open.
  let nyct = 0.5 + 0.5 * sin(t * speed * 0.22);
  var openAmt = mix(0.36, 1.0, nyct);
  openAmt = mix(openAmt, 1.0, bass * 0.38);
  openAmt = mix(openAmt, mix(openAmt, 1.0, 0.6), u.zoom_config.w);

  // Idea 2 — peltate lily pad under the blossom (stem at the disc centre).
  let padR = 0.64 + 0.08 * u.zoom_params.y;
  let padBody = smoothstep(padR, padR - 0.04, r);
  let padVein = pow(abs(cos(theta * 10.0)), 18.0) * padBody * smoothstep(padR * 0.92, 0.07, r);
  let peltate = exp(-r * r / 0.0045);
  var col = vec3<f32>(0.07, 0.38, 0.18) * padBody * 0.85;
  col += vec3<f32>(0.12, 0.62, 0.30) * padVein * 0.75;
  col += vec3<f32>(0.16, 0.32, 0.12) * peltate * 0.45;
  // ── Idea 2: coalescing mercury drops on the pad (§12.2D surface tension) ──
  // The pad is as superhydrophobic as the petals: water stands in near-spherical drops
  // that merge when they touch; the swell shoves them toward the stem and jostles them.
  var padDrop = 0.0;
  if (padBody > 0.01) {
    let px = 2.0 / max(u.config.w, 1.0);
    let e = px * 1.5;
    let d0 = padDropField(p, shake, t);
    let gx = (padDropField(p + vec2<f32>(e, 0.0), shake, t) - d0) / e;
    let gy = (padDropField(p + vec2<f32>(0.0, e), shake, t) - d0) / e;
    let nrm = vec2<f32>(gx, gy) / max(length(vec2<f32>(gx, gy)), 1e-4);
    let dropMask = smoothstep(0.2, 0.32, r) * smoothstep(padR - 0.02, padR - 0.09, r);
    let body = smoothstep(px, -px, d0) * padBody * dropMask;
    let depthIn = clamp(-d0 / 0.012, 0.0, 1.0);
    let rimDark = mix(0.3, 1.0, smoothstep(0.0, 0.4, depthIn));
    let lightDir2 = normalize(vec2<f32>(-0.6, -0.8));
    let spec = pow(max(dot(nrm, -lightDir2), 0.0), 5.0) * (1.0 - depthIn) * smoothstep(0.0, 0.25, depthIn + 0.05);
    let dropCol = (col * 0.55 + vec3<f32>(0.10, 0.30, 0.42) * 0.5) * rimDark
                + vec3<f32>(0.85, 1.0, 1.0) * spec * (0.5 + treble * 1.0);
    col = mix(col, dropCol, body * 0.9);
    padDrop = body;
  }
  var totalGlow = 0.0;
  var coverage = padBody * 0.62;
  var beadDepth = 0.0;

  let nLayers = 3u;
  for (var layer = 0u; layer < nLayers; layer++) {
    let lf = f32(layer);
    let layerScale = 1.0 - lf * 0.3;
    let layerR = r / layerScale;
    let layerT = theta + lf * GOLDEN_ANGLE + t * speed * (1.0 - lf * 0.2);
    let nP = nPetals + lf * 4.0;
    let petalAngle = TAU / nP;
    let sector = floor(layerT / petalAngle + 0.5);
    let localTheta = layerT - sector * petalAngle;
    // Periodic in sector (period nP) so the petal shape closes across the atan2 cut.
    let phase = 0.05 * nP * sin(TAU * sector / nP);
    let bloom = bloomAmt * layerScale * (0.8 + 0.2 * sin(t * 0.5 + lf)) * openAmt;
    let halfAngle = petalAngle * 0.5;
    let lat = clamp(localTheta / halfAngle, -1.0, 1.0);
    let baseR = bloom * 0.25;   // shared by all sectors, so the outline is continuous
    let petalLen = max(bloom * 0.5 * cos(phase), bloom * 0.31);
    let shape = sqrt(max(1.0 - abs(lat), 0.002));
    let slope = (petalLen - baseR) * 0.5 / (max(shape, 0.22) * halfAngle * max(layerR, 0.05));
    let sdf = (layerR - petalRadius(shape, petalLen, baseR)) / sqrt(1.0 + min(slope * slope, 4.0));
    let petalMask = smoothstep(0.012, -0.012, sdf);
    // Hue blends across each notch so the outer glow has no wedge step.
    let hueSector = sector + 0.5 * sign(localTheta) * smoothstep(0.7, 1.0, abs(lat));
    let hue = fract(lf * 0.33 + t * 0.05 + bass * 0.15 + hueSector / nP);
    let petalColor = vec3<f32>(
      0.5 + 0.5 * cos(6.2832 * hue),
      0.5 + 0.5 * cos(6.2832 * (hue + 0.33)),
      0.5 + 0.5 * cos(6.2832 * (hue + 0.67))
    );
    let edgeGlow = exp(-abs(sdf) * 30.0) * glowScale * (1.0 + treble * 0.4);
    let vein = exp(-abs(localTheta) * 26.0) * petalMask;

    // ── Idea 3: imbricate whorls — this petal sits ON TOP of what is drawn so far:
    // it hides most of it and drops a soft contact shadow just outside its edge.
    let contact = exp(-max(sdf * layerScale, 0.0) * 24.0) * (1.0 - petalMask);
    col *= (1.0 - contact * 0.6) * (1.0 - petalMask * 0.62);

    // Width-normalised petal coordinates: `along` 0..1 claw-to-apex, `across`
    // -1..1 between the margins at this radius.
    let along = clamp((layerR - baseR) / max(petalLen - baseR, 1e-3), 0.0, 1.0);
    let halfWidth = 1.0 - along * along;   // inverse of the sqrt outline
    let across = clamp(lat / max(halfWidth, 0.04), -1.0, 1.0);

    // ── Idea 2: cupped petal + Fresnel-Schlick margins (§12.2F). The blade is a
    // spoon: its normal tips outward toward both margins and up toward the apex.
    let cl = cos(localTheta);
    let sl = sin(localTheta);
    let unitP = p / max(r, 1e-4);
    let radialDir = vec2<f32>(unitP.x * cl + unitP.y * sl, unitP.y * cl - unitP.x * sl);
    let sideDir = vec2<f32>(-radialDir.y, radialDir.x);
    let tilt = sideDir * across * 0.97 - radialDir * along * along * 0.35;
    let cosView = sqrt(max(1.0 - dot(tilt, tilt), 0.015));
    let lit = max(dot(tilt, vec2<f32>(-0.55, -0.62)) + cosView * 0.56, 0.0);
    let shade = 0.2 + 1.1 * lit;
    let om = 1.0 - cosView;
    let fresnel = (0.03 + 0.97 * om * om * om * om * om) * petalMask;

    col += petalColor * (petalMask * 0.7 * shade + edgeGlow * 0.8 + vein * 0.55);
    col += mix(petalColor, vec3<f32>(1.0), 0.55) * fresnel * (0.7 + 0.45 * glowScale);

    // ── Idea 1: apex-converging venation — veins hold a constant fraction of the
    // local half-width, so they fan out from the claw and meet at the tip.
    let veinSpacingPx = max(halfWidth, 0.04) * halfAngle * r * u.config.w * 0.5 * 0.5;
    let veinWave = abs(cos(across * TAU));
    let w2 = veinWave * veinWave;
    let w4 = w2 * w2;
    let venation = w4 * w4 * smoothstep(0.9, 2.2, veinSpacingPx) * petalMask;
    col = mix(col, col * 0.45 + mix(petalColor, vec3<f32>(1.0), 0.6), venation * 0.5);
    totalGlow += edgeGlow;
    coverage = max(coverage, petalMask);

    // Lotus effect: the superhydrophobic papillae keep water beaded, so drops
    // roll down the midline groove toward the petal tip and fly off there.
    // Petal tilt (Speed) sets roll rate; pond swell jolts them forward.
    // Seed from the wrapped sector so a bead is not split at the atan2 cut.
    let seed = (sector - nP * floor(sector / nP)) * 7.13 + lf * 31.7;
    let roll = fract(hash1(seed) + t * speed * (0.25 + 0.3 * hash1(seed + 3.0)) + shake * 0.15);
    let beadPos = vec2<f32>(mix(0.15, 1.0, roll) * petalLen, sin(t * 23.0 + seed) * shake * 0.004);
    let beadLocal = vec2<f32>(layerR * cl, layerR * sl);
    let beadR = (0.010 + 0.008 * hash1(seed + 9.0)) * (1.0 - smoothstep(0.8, 1.0, roll) * 0.7);
    let bd = length(beadLocal - beadPos) * layerScale / beadR;
    let beadBody = smoothstep(1.0, 0.8, bd) * petalMask;
    // ── Idea 1: Cauchy dispersion on the bead rim (§12.2F) ──────────────────
    // A water drop is a prism: red bends least so its rim sits outside, blue inside.
    let cs = cauchyScale(0.09);
    let rimMask = smoothstep(1.15, 0.85, bd) * petalMask;
    let beadRimRGB = vec3<f32>(exp(-pow((bd * cs.x - 0.9) * 6.0, 2.0)),
                               exp(-pow((bd * cs.y - 0.9) * 6.0, 2.0)),
                               exp(-pow((bd * cs.z - 0.9) * 6.0, 2.0))) * rimMask;
    let glint = exp(-length((beadLocal - beadPos) * layerScale / beadR - vec2<f32>(-0.35, -0.35)) * 9.0) * beadBody;
    col = mix(col, col * 0.55 + petalColor * 0.25, beadBody * 0.6);
    col += vec3<f32>(0.75, 0.95, 1.0) * (beadRimRGB * 0.5 * glowScale + vec3<f32>(glint * (1.2 + treble * 1.5)));
    beadDepth = max(beadDepth, beadBody);
  }

  // ── Idea 11: receptacle thermogenesis ──
  // Nelumbo heats its receptacle (to ~30–35 °C), hardest while the flower is closed at night, to keep
  // its pollinating beetles warm. A warm amber bloom around the pod, scaled by how closed the
  // nyctinastic petals are, breathing slowly (< 0.2 Hz), shows through the petal bases.
  let closedness = 1.0 - smoothstep(0.36, 1.0, openAmt);
  let breathe = 0.8 + 0.2 * sin(t * 0.9);
  let warmth = exp(-r * r / 0.018) * (0.25 + 0.75 * closedness) * breathe;
  col += vec3<f32>(1.0, 0.42, 0.12) * warmth * 0.55 * (0.7 + 0.3 * glowScale);

  // Stamens at center
  let centerDist = smoothstep(0.08, 0.0, r) * (1.0 + bass * 0.5);
  let nCarpels = 8 + i32(u.zoom_params.x * 16.0);
  let pod = receptacle(p, 0.06 + 0.04 * u.zoom_params.y, nCarpels, t, bass, mids);
  let centerHue = fract(t * 0.1 + mids * 0.2);
  let centerColor = vec3<f32>(
    0.5 + 0.5 * cos(6.2832 * centerHue),
    0.5 + 0.5 * cos(6.2832 * (centerHue + 0.33)),
    0.5 + 0.5 * cos(6.2832 * (centerHue + 0.67))
  );
  col += centerColor * centerDist * 0.6;
  col = mix(col, col * 0.4 + pod.rgb * glowScale * 0.8, pod.a);
  coverage = max(coverage, pod.a);

  // Pond swell light
  col += vec3<f32>(0.3, 0.7, 1.0) * pondGlow * glowScale;

  // Fine noise shimmer on treble
  let shimmer = noise2d(p * 40.0 + vec2<f32>(t * 0.5)) * treble * 0.08;
  col += shimmer;

  // Vignette
  col *= 1.0 - smoothstep(0.8, 1.5, r);

  // Tonemap (single ACES pass on the display colour)
  var display = aces(max(col, vec3<f32>(0.0)) * 1.1);

  // ── Idea 10: bead glint wake (THE READ) ──
  // The lotus effect rolls beads down each midline and flings them off the tips; their glints, the wet
  // Fresnel margins and the crests of a pond swell are the brightest moving water light here. Last
  // frame's display picture (A = ACES display, so C is used in display space) is held
  // ×(0.86, 0.89, 0.92) per frame (it cools to blue-white as it fades), but only its bright, cool
  // water light (blue ≥ red), and only on the flower/pad or a passing swell: when the blossom is
  // dragged, pulsed open by bass or jolted by a click, glints drag short comets. A still blossom is
  // unchanged (0.86·C < now). max() never darkens; zero C adds nothing; history far brighter than
  // this frame (another effect left in C after a slot switch) is dropped by the lead gate; gain < 1.
  let prev = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1)), 0).rgb;
  let lw = vec3<f32>(0.2126, 0.7152, 0.0722);
  let glintness = smoothstep(0.30, 0.55, dot(prev, lw)) * smoothstep(-0.10, 0.02, prev.b - prev.r);
  let heldGlint = prev * vec3<f32>(0.86, 0.89, 0.92);
  let lead = dot(heldGlint - display, lw);
  let wakeW = glintness * clamp(smoothstep(0.2, 0.6, coverage) + pondGlow * 2.0, 0.0, 1.0) * (1.0 - smoothstep(0.35, 0.6, lead));
  display = max(display, mix(display, heldGlint, wakeW));

  // Alpha: flower coverage (petals, receptacle) plus edge glow and pond swell
  let luma = dot(display, vec3<f32>(0.299, 0.587, 0.114));
  let alpha = clamp(coverage * 0.75 + min(totalGlow, 1.0) * 0.15 + luma * 0.25 + pondGlow * 0.2, 0.02, 1.0);

  // Depth: dome of the flower, beads and receptacle sit proud
  let depth = clamp(1.0 - r * 0.6 + beadDepth * 0.08 + padDrop * 0.05 + pod.a * 0.1, 0.0, 1.0);

  let finalColor = vec4<f32>(display, alpha);
  textureStore(writeTexture,      coord, finalColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA,      coord, finalColor);
}
