// ═══════════════════════════════════════════════════════════════════
//  Laser Chladni Stage (Weeks on Fire)
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-20
//  Upgraded: 2026-12-21
//  Ideas (2026-12-21): nodal dust (on treble, grains gather on the nodal
//         lines as sand does on a real plate and glitter where a beam or
//         a beam crossing passes through them); plate lean (a dragged
//         plate leans into the drag, the figure and the emitter rig tilt
//         with it, then settle); overtone ring (a click sends a ring out
//         across the plate, and inside it the next harmonic's nodal
//         lines show as a pale second figure the beams bead on)
//  Ideas: a multi-mode Chladni figure whose low / mid / high modes are
//         weighted by smoothed bass / mids / treble; three laser fans
//         (floor left, floor right, truss) whose beams light up where
//         they cross its nodal lines; white flares where beams of two
//         fans intersect; drifting volumetric stage haze that carries the
//         light; a drop that jumps the figure up a harmonic and throws
//         the fans wide; laser rim light on the cast's edges
//  A packing: display RGBA (ACES light over untouched footage);
//             texel (0,0) = (smoothed bass, mids, treble, 1),
//             texel (1,0) = (plate centre x, plate centre y, lean, 1)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid for the musical cutaway stage in Episode 3. Haze hangs over the
//  footage and three laser fans cut through it. Between them sits an
//  invisible Chladni plate: the beams glow where they pass its nodal lines,
//  so the figure appears as bright beads strung along every beam, and as
//  a faint sheet in the haze. The figure is a blend of three modes, low,
//  mid and high, weighted by bass, mids and treble (smoothed in C so the
//  figure flows instead of flickering).
//
//  Over each 10 s segment the hit at 0.7 (drop envelope from _wof.wgsl)
//  jumps the figure up a harmonic, throws the fans wide and flashes the
//  haze. A click does the same at once and aims the truss fan at the
//  click. Holding the pointer drags the plate; it stays where released.
//
//  Sliders:
//    p1 Beams       laser power and beam count
//    p2 Haze        haze density (how much of the beams' light is seen)
//    p3 Mode        harmonic order of the Chladni figure (low → high)
//    p4 Face Radius face guard from _wof.wgsl, default 0 = off: inside the
//                   ellipse the output is the source exactly
//
//  With no picture bound (generator stage, storage row 0 shown at the
//  bottom) a stand-in stage is drawn: truss, backdrop, a glossy floor
//  and a singer's silhouette.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const CL_PI = 3.14159265;
const CL_FANS = 3;
const CL_PLATE_SCALE = 0.42;

fn clLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn clAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn clHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn clNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  return mix(mix(clHash(i), clHash(i + vec2<f32>(1.0, 0.0)), w.x),
             mix(clHash(i + vec2<f32>(0.0, 1.0)), clHash(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn clFbm(p: vec2<f32>) -> f32 {
  var q = p;
  var a = 0.5;
  var s = 0.0;
  for (var i = 0; i < 4; i++) {
    s += a * clNoise(q);
    q = q * 2.03 + vec2<f32>(1.7, 9.2);
    a *= 0.5;
  }
  return s;
}

// One Chladni mode of a square plate free at its edges.
fn clMode(p: vec2<f32>, n: f32, m: f32) -> f32 {
  return cos(n * CL_PI * p.x) * cos(m * CL_PI * p.y) - cos(m * CL_PI * p.x) * cos(n * CL_PI * p.y);
}

// The blended figure: low, mid and high modes weighted by the bands.
fn clField(p: vec2<f32>, w: vec3<f32>, order: f32, t: f32) -> f32 {
  let drift = 0.12 * sin(t * 0.21);
  let lo = clMode(p, 1.0 + order, 3.0 + order + drift);
  let mi = clMode(p, 3.0 + order, 5.0 + order - drift);
  let hi = clMode(p, 5.0 + order + drift, 8.0 + order);
  return (w.x * lo + w.y * mi + w.z * hi) / max(w.x + w.y + w.z, 1e-3);
}

fn clEmitter(k: i32, aspect: f32) -> vec2<f32> {
  if (k == 0) {
    return vec2<f32>(0.03 * aspect, 0.93);
  }
  if (k == 1) {
    return vec2<f32>(0.97 * aspect, 0.93);
  }
  return vec2<f32>(0.5 * aspect, 0.03);
}

fn clFanColor(k: i32) -> vec3<f32> {
  if (k == 0) {
    return vec3<f32>(1.0, 0.08, 0.22);
  }
  if (k == 1) {
    return vec3<f32>(0.15, 1.0, 0.32);
  }
  return vec3<f32>(0.32, 0.36, 1.0);
}

// Stand-in stage when nothing is bound.
fn clStage(scr: vec2<f32>, aspect: f32, pxH: f32, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.02, 0.012, 0.035), vec3<f32>(0.045, 0.02, 0.05), scr.y);
  // Backdrop pleats.
  col *= 0.75 + 0.25 * (0.5 + 0.5 * sin(scr.x * aspect * 70.0 + 1.5 * sin(scr.y * 4.0)));
  // Truss along the top.
  let trussBand = (1.0 - smoothstep(0.035, 0.035 + pxH, abs(scr.y - 0.055)));
  let tx = fract(scr.x * aspect * 18.0);
  let diag = abs(tx - (scr.y - 0.02) / 0.07);
  let truss = max(1.0 - smoothstep(0.004, 0.004 + pxH, abs(abs(scr.y - 0.055) - 0.03)),
                  (1.0 - smoothstep(0.06, 0.1, diag)) * trussBand);
  col = mix(col, vec3<f32>(0.07, 0.07, 0.08), truss * trussBand);
  // Glossy floor.
  let floorM = smoothstep(0.78 - pxH, 0.78 + pxH, scr.y);
  let floorCol = vec3<f32>(0.012, 0.01, 0.016) + vec3<f32>(0.05, 0.03, 0.08) * (1.0 - smoothstep(0.78, 1.0, scr.y));
  col = mix(col, floorCol, floorM);
  // Singer silhouette, centre stage, swaying a little.
  let sway = 0.006 * sin(t * 1.3);
  let p = vec2<f32>((scr.x - 0.5) * aspect - sway * (0.8 - scr.y) * 3.0, scr.y);
  let body = abs(p.x) - mix(0.055, 0.035, smoothstep(0.55, 0.78, p.y)) * smoothstep(0.43, 0.5, p.y);
  let bodyM = (1.0 - smoothstep(0.0, pxH * 1.5, body)) * smoothstep(0.45, 0.47, p.y) * (1.0 - smoothstep(0.79, 0.8, p.y));
  let head = length((p - vec2<f32>(0.0, 0.41)) / vec2<f32>(0.032, 0.04)) - 1.0;
  let headM = 1.0 - smoothstep(0.0, 0.06, head);
  col = mix(col, vec3<f32>(0.006, 0.005, 0.008), max(bodyM, headM));
  return col;
}

fn clSampleLuma(uv: vec2<f32>) -> f32 {
  return clLuma(textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let coord = vec2<i32>(gid.xy);
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let asp = vec2<f32>(aspect, 1.0);
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;

  let beamAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let hazeAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let modeAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bands = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
  let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
  let down = u.zoom_config.w > 0.5;

  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  // ── Persistent state: smoothed bands and the plate centre.
  let s0 = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let s1 = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
  let inited = s0.w > 0.5 && s0.w < 1.5 && s1.w > 0.5 && s1.w < 1.5;
  let prevBands = select(bands, clamp(s0.xyz, vec3<f32>(0.0), vec3<f32>(1.0)), inited);
  let smBands = mix(prevBands, bands, 0.08);
  var plateC = select(vec2<f32>(0.5, 0.48), clamp(s1.xy, vec2<f32>(0.1), vec2<f32>(0.9)), inited);
  // Plate lean (state in s1.z): how far the held pointer is ahead of the
  // plate, eased. Zero until the plate is dragged, and settles back to zero.
  var leanAim = 0.0;
  if (down) {
    leanAim = clamp((mouse.x - plateC.x) * 3.0, -1.0, 1.0);
    plateC = mix(plateC, clamp(mouse, vec2<f32>(0.1), vec2<f32>(0.9)), 0.25);
  }
  var lean = mix(select(0.0, clamp(s1.z, -1.0, 1.0), inited), leanAim, 0.12);
  if (abs(lean) < 0.0005) {
    lean = 0.0;
  }

  // ── Drop: the segment hit at 0.7, or a click.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let segHit = segmentDrop(seg, 0.7, SEGMENT_10S, 0.04, 1.8);
  let clickHit = dropFromClicks(t, 0.04, 1.8);
  let drop = max(segHit, clickHit);
  let lastHit = dropLastHit();

  // ── Chladni figure at this pixel: distance to the nearest nodal line.
  let w = vec3<f32>(0.25) + smBands * vec3<f32>(1.6, 1.3, 1.1);
  let order = modeAmt * 3.0 + 1.5 * drop;
  let pp0 = (scr - plateC) * asp / CL_PLATE_SCALE;
  let leanA = lean * 0.7;
  let pp = vec2<f32>(pp0.x * cos(leanA) - pp0.y * sin(leanA), pp0.x * sin(leanA) + pp0.y * cos(leanA));
  let f0 = clField(pp, w, order, t);
  let e = 0.004;
  let fx = clField(pp + vec2<f32>(e, 0.0), w, order, t);
  let fy = clField(pp + vec2<f32>(0.0, e), w, order, t);
  let grad = length(vec2<f32>(fx - f0, fy - f0)) / e;
  let nodeD = abs(f0) / max(grad, 0.4) * CL_PLATE_SCALE;      // in screen-height units
  let lineW = 0.006 + 0.003 * smBands.x;
  let nodeBase = exp(-(nodeD * nodeD) / (lineW * lineW));
  let plateFade = 1.0 - smoothstep(1.0, 1.35, max(abs(pp.x), abs(pp.y)));

  // Overtone ring: a click sends a ring out across the plate; inside it the
  // next harmonic's nodal lines show as a second figure.
  var over = 0.0;
  let ringAge = t - lastHit.z;
  if (lastHit.z > 0.0 && ringAge >= 0.0 && ringAge < 3.0) {
    let rd = length((scr - lastHit.xy) * asp) - ringAge * 0.42;
    let ringM = exp(-rd * rd / 0.012) * exp(-ringAge * 1.1);
    if (ringM > 0.003) {
      let o2 = order + 1.0;
      let g0 = clField(pp, w, o2, t);
      let gx2 = clField(pp + vec2<f32>(e, 0.0), w, o2, t);
      let gy2 = clField(pp + vec2<f32>(0.0, e), w, o2, t);
      let grad2 = length(vec2<f32>(gx2 - g0, gy2 - g0)) / e;
      let d2 = abs(g0) / max(grad2, 0.4) * CL_PLATE_SCALE;
      over = exp(-(d2 * d2) / (lineW * lineW)) * ringM;
    }
  }
  let node = max(nodeBase, over);

  // ── Haze: two drifting layers, denser near the floor.
  let hz1 = clFbm(scr * asp * vec2<f32>(2.2, 3.0) + vec2<f32>(t * 0.05, -t * 0.02));
  let hz2 = clFbm(scr * asp * vec2<f32>(4.5, 5.5) + vec2<f32>(-t * 0.09, t * 0.03) + hz1);
  let floorFog = 0.6 + 0.6 * smoothstep(0.3, 1.0, scr.y);
  let density = clamp((0.35 + 0.9 * hz1 * hz2) * floorFog * (0.25 + 1.1 * hazeAmt), 0.0, 2.0);

  // ── Laser fans.
  let nBeams = 7.0 + floor(beamAmt * 8.0);
  let spread = (0.75 + 0.35 * beamAmt) * (1.0 + 0.6 * drop);
  var beamLight = vec3<f32>(0.0);
  var beamSum = 0.0;
  var fanI = array<f32, 3>(0.0, 0.0, 0.0);
  for (var k = 0; k < CL_FANS; k++) {
    let E = clEmitter(k, aspect);
    var aimPt = plateC;
    if (k == 2 && lastHit.z > 0.0) {
      aimPt = mix(plateC, lastHit.xy, clickHit);
    }
    let swing = 0.22 * sin(t * 0.37 + f32(k) * 2.1) + 0.08 * smBands.y * sin(t * 0.9 + f32(k))
              + lean * select(0.32, -0.45, k == 2);
    let c0 = normalize(aimPt * asp - E + vec2<f32>(1e-4, 0.0));
    let cs = cos(swing);
    let sn = sin(swing);
    let dirC = vec2<f32>(c0.x * cs - c0.y * sn, c0.x * sn + c0.y * cs);
    let v = scr * asp - E;
    let r = length(v);
    let a = atan2(v.x * dirC.y - v.y * dirC.x, dot(v, dirC));
    let beamStep = spread / max(nBeams - 1.0, 1.0);
    let halfN = (nBeams - 1.0) * 0.5;
    let j = clamp(round(a / beamStep), -halfN, halfN);
    let dAng = a - j * beamStep;
    let perp = r * sin(dAng);
    let width = 0.0016 + 0.003 * r;
    // Beams chase on and off along the fan.
    let gate = 0.55 + 0.45 * sin(t * 1.9 + j * 0.8 + f32(k) * 1.7);
    let core = exp(-(perp * perp) / (width * width)) * gate * select(0.0, 1.0, abs(dAng) < beamStep * 0.5 + 0.05 && dot(v, dirC) > 0.0);
    // Brightest where the beam crosses a nodal line of the plate.
    let along = core * (0.18 + 2.6 * node * plateFade) * (0.4 + density);
    fanI[k] = core;
    beamLight += clFanColor(k) * along;
    beamSum += core;
  }
  // Intersections of beams from two different fans flare white.
  let crossI = fanI[0] * fanI[1] + fanI[1] * fanI[2] + fanI[0] * fanI[2];
  let flare = vec3<f32>(1.0, 0.95, 1.0) * crossI * (1.5 + 3.0 * node * plateFade);

  // The figure as a faint sheet in the haze, tinted by the nearest fan colours.
  let sheetTint = normalize(clFanColor(0) * (1.0 - scr.x) + clFanColor(1) * scr.x + clFanColor(2) * (1.0 - scr.y) + vec3<f32>(0.05));
  let sheet = sheetTint * node * plateFade * density * (0.08 + 0.25 * smBands.y + 0.5 * drop) * (0.3 + 0.7 * hazeAmt);
  // Haze lifted by the lasers as a whole, plus the drop flash.
  let hazeGlow = vec3<f32>(0.35, 0.3, 0.5) * density * (0.03 + 0.05 * beamAmt + 0.35 * drop);

  // Nodal dust (treble): grains sit on the nodal lines and glitter where a
  // beam, or a crossing of two beams, passes through them.
  var dust = vec3<f32>(0.0);
  if (smBands.z > 0.001) {
    let dq = pp * 52.0;
    let dc = floor(dq);
    let dh = clHash(dc + vec2<f32>(3.0, 17.0));
    let dj = vec2<f32>(clHash(dc + vec2<f32>(9.1, 2.3)), clHash(dc + vec2<f32>(5.7, 8.9))) - 0.5;
    let dd = length(fract(dq) - 0.5 - dj * 0.5);
    let grain = (1.0 - smoothstep(0.12, 0.36, dd)) * step(0.35, dh);
    let twinkle = 0.55 + 0.45 * sin(t * (2.0 + 4.0 * dh) + dh * 40.0);
    let lit = 0.3 + 1.8 * beamSum + 4.0 * crossI;
    let dustTint = mix(vec3<f32>(1.0, 0.96, 0.9), beamLight / max(max(beamLight.r, max(beamLight.g, beamLight.b)), 1e-3), 0.6 * clamp(beamSum, 0.0, 1.0));
    dust = dustTint * grain * twinkle * node * plateFade * lit * smBands.z * 2.2;
  }
  // The overtone figure also hangs in the haze as a pale sheet.
  let overSheet = vec3<f32>(0.75, 0.88, 1.0) * over * plateFade * density * 0.45;

  // ── Source.
  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var edge = 0.0;
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, suv, 0.0);
    let rd = vec2<f32>(textureDimensions(readTexture));
    let o = 1.5 / max(rd, vec2<f32>(1.0));
    let gx = clSampleLuma(suv + vec2<f32>(o.x, 0.0)) - clSampleLuma(suv - vec2<f32>(o.x, 0.0));
    let gy = clSampleLuma(suv + vec2<f32>(0.0, o.y)) - clSampleLuma(suv - vec2<f32>(0.0, o.y));
    edge = smoothstep(0.05, 0.3, length(vec2<f32>(gx, gy)));
  } else {
    src = vec4<f32>(clStage(scr, aspect, pxH, t), 1.0);
    let sR = clLuma(clStage(scr + vec2<f32>(pxH * 1.5 / aspect, 0.0), aspect, pxH, t));
    let sD = clLuma(clStage(scr + vec2<f32>(0.0, pxH * 1.5), aspect, pxH, t));
    let l0 = clLuma(src.rgb);
    edge = smoothstep(0.004, 0.02, length(vec2<f32>(sR - l0, sD - l0)));
  }
  // Laser rim light where the fans graze the cast's edges.
  let rim = (beamLight * 0.5 + vec3<f32>(beamSum) * 0.15 + sheet) * edge * 2.0;

  var emissive = beamLight * (0.6 + 0.8 * beamAmt) + flare + sheet + hazeGlow + rim + dust + overSheet;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = clAces(emissive);
  let base = clamp(src.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
  let lit = base + light * (vec3<f32>(1.0) - base);

  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(vec2<f32>(0.5, 0.36), vec2<f32>(faceR / aspect, faceR * 1.25), 0.03));
  let outRgb = mix(src.rgb, lit, guard);
  let alpha = clamp(max(src.a, clLuma(light) * guard), 0.0, 1.0);
  let outColor = vec4<f32>(outRgb, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.35 + 0.3 * clLuma(src.rgb) + 0.3 * clLuma(light) * guard, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = outColor;
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(smBands, 1.0);
  } else if (coord.x == 1 && coord.y == 0) {
    stored = vec4<f32>(plateC, lean, 1.0);
  }
  textureStore(dataTextureA, coord, stored);
}
