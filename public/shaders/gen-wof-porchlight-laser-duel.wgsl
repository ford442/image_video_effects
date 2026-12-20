// ═══════════════════════════════════════════════════════════════════
//  Porchlight Laser Duel (Weeks on Fire)
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  Ideas: contested light front; tungsten god rays from the porch lamp;
//         hazy cyan laser fan from the yard; spark seam where the two meet;
//         per-side relight with edge rims; lamp motes and moths (dust lit in
//         the god rays, moths circling the bulb); chromatic interference
//         sparks (two-source hyperbolic fringes in the seam, spectral sparks
//         spat out of it); pointer-aimed volley parry (the fan aims at a click
//         or the held pointer, and a parry flare bursts where it lands)
//  A packing: display RGBA, texel (0,0) = (0, 0, face centre x, face centre y)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid for Episode 3 "Laser Snakes" cast footage. A warm porch lamp
//  (upper left) and a cyan laser rig (right edge) fight over the frame.
//  A ragged front divides them: the porch side is relit in tungsten amber
//  with god rays raking through the picture, the yard side is graded cyan
//  with a fan of hazy beams that splash against the front. Where the two
//  lights meet, the seam crackles white and magenta.
//
//  Over each 10 s segment the porch swells, then the lasers fire a volley
//  at 0.7 of the segment and shove the front back toward the lamp, which
//  stutters. A click (or a strong bass) fires the same volley at once, aimed
//  at the click; while the pointer is held the fan tracks it, and a parry
//  flare bursts where the beams land (on the front, if the aim is past it).
//  Dust motes hang in the lamp's light and moths circle the bulb. Where the
//  two lights overlap in the seam they interfere: hyperbolic fringes split
//  into colour, and sparks spit out of the seam on both sides.
//
//  Sliders:
//    p1 Balance     who holds the frame (0 = porch, 1 = lasers)
//    p2 Lasers      beam brightness, haze and cyan grade
//    p3 Porchlight  lamp glow, god rays and amber grade
//    p4 Face Radius face guard from _wof.wgsl, default 0 = off. While it is
//                   on, holding the pointer parks the ellipse (kept in A at
//                   texel (0,0)) and clicks stop firing volleys.
//  With the guard off, holding the pointer drags the front instead.
//
//  The source is never tone-mapped: only the added light goes through
//  ACES, so inside the guard the output is the source exactly.
//
//  Screen space below is `scr` (y = 0 at the top of the screen). With a
//  picture bound this is the storage uv; with no picture (generator stage,
//  row 0 shown at the bottom) it is flipped, and a procedural backyard
//  stands in for the footage.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const LAMP_POS = vec2<f32>(0.15, 0.2);
const RIG_POS = vec2<f32>(0.97, 0.3);
const WARM = vec3<f32>(1.0, 0.56, 0.22);
const CYAN = vec3<f32>(0.16, 0.92, 1.0);
const BEAM_COUNT = 6;

fn duelLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn duelAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn duelHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

fn duelNoise(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = duelHash(i);
  let b = duelHash(i + vec2<f32>(1.0, 0.0));
  let c = duelHash(i + vec2<f32>(0.0, 1.0));
  let d = duelHash(i + vec2<f32>(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn duelFbm(p: vec2<f32>) -> f32 {
  var s = 0.0;
  var amp = 0.5;
  var q = p;
  for (var i = 0; i < 4; i++) {
    s += amp * duelNoise(q);
    q = q * 2.03 + vec2<f32>(5.2, 1.3);
    amp *= 0.5;
  }
  return s;
}

// Procedural stand-in for the footage: a suburban backyard at night, porch
// wall and door on the left, fence and lawn, a tree line on the right, a
// black cat on the step. `scr` has y = 0 at the top.
fn duelBackyard(scr: vec2<f32>, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.035, 0.04, 0.08), vec3<f32>(0.01, 0.012, 0.03), 1.0 - scr.y);
  // Tree line against the sky.
  let ridge = 0.42 + 0.06 * duelFbm(vec2<f32>(scr.x * 6.0, 1.7)) + 0.03 * sin(scr.x * 23.0);
  col = mix(col, vec3<f32>(0.012, 0.018, 0.016), smoothstep(ridge - 0.004, ridge + 0.004, scr.y));
  // Lawn.
  let lawn = smoothstep(0.7, 0.72, scr.y);
  col = mix(col, vec3<f32>(0.03, 0.05, 0.03) * (0.7 + 0.6 * duelNoise(scr * vec2<f32>(90.0, 30.0))), lawn);
  // Fence across the yard.
  let picket = 1.0 - smoothstep(0.38, 0.44, abs(fract(scr.x * 22.0) - 0.5));
  let fenceBand = smoothstep(0.5, 0.51, scr.y) * (1.0 - smoothstep(0.71, 0.72, scr.y));
  let rail = 1.0 - smoothstep(0.004, 0.007, abs(scr.y - 0.56));
  col = mix(col, vec3<f32>(0.09, 0.08, 0.07), max(picket * fenceBand, rail) * step(0.3, scr.x));
  // Porch wall with siding, a dark door and the step.
  let wall = 1.0 - smoothstep(0.33, 0.34, scr.x);
  let siding = 1.0 - smoothstep(0.0, 0.05, abs(fract(scr.y * 30.0) - 0.5) - 0.42);
  col = mix(col, vec3<f32>(0.11, 0.08, 0.06) + vec3<f32>(0.03, 0.02, 0.012) * siding, wall);
  let door = step(0.05, scr.x) * step(scr.x, 0.15) * step(0.34, scr.y) * step(scr.y, 0.78);
  col = mix(col, vec3<f32>(0.06, 0.035, 0.025), door);
  let porchStep = step(scr.x, 0.36) * smoothstep(0.78, 0.785, scr.y) * (1.0 - smoothstep(0.83, 0.835, scr.y));
  col = mix(col, vec3<f32>(0.12, 0.11, 0.1), porchStep);
  // Black cat on the step, eyes catching the light.
  let q = (scr - vec2<f32>(0.25, 0.745)) * vec2<f32>(1.0, 1.6);
  let body = 1.0 - smoothstep(0.03, 0.04, length(q));
  let head = 1.0 - smoothstep(0.018, 0.024, length(scr - vec2<f32>(0.27, 0.71)));
  let earL = 1.0 - smoothstep(0.006, 0.01, length(scr - vec2<f32>(0.262, 0.69)));
  let earR = 1.0 - smoothstep(0.006, 0.01, length(scr - vec2<f32>(0.279, 0.69)));
  col = mix(col, vec3<f32>(0.008, 0.007, 0.01), max(max(body, head), max(earL, earR)));
  let eyes = (1.0 - smoothstep(0.002, 0.004, length(scr - vec2<f32>(0.265, 0.708))))
           + (1.0 - smoothstep(0.002, 0.004, length(scr - vec2<f32>(0.276, 0.708))));
  col += vec3<f32>(0.7, 0.75, 0.2) * eyes * (0.6 + 0.4 * sin(t * 0.9));
  // The lamp fixture.
  let fixture = 1.0 - smoothstep(0.012, 0.018, length((scr - LAMP_POS) * vec2<f32>(1.0, 0.7)));
  col = mix(col, vec3<f32>(0.9, 0.7, 0.45), fixture);
  return col;
}

// Storage uv for a screen point.
fn duelStorageUv(scr: vec2<f32>, hasSource: bool) -> vec2<f32> {
  return vec2<f32>(scr.x, select(1.0 - scr.y, scr.y, hasSource));
}

// The footage at a screen point, or the backyard when nothing is bound.
fn duelSource(scr: vec2<f32>, hasSource: bool, t: f32) -> vec4<f32> {
  if (hasSource) {
    let suv = clamp(duelStorageUv(scr, true), vec2<f32>(0.0), vec2<f32>(1.0));
    return textureSampleLevel(readTexture, u_sampler, suv, 0.0);
  }
  return vec4<f32>(duelBackyard(scr, t), 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let coord = vec2<i32>(gid.xy);
  if (gid.x >= dims.x || gid.y >= dims.y) {
    return;
  }
  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let t = u.config.x;

  let balance = clamp(u.zoom_params.x, 0.0, 1.0);
  let laserAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let porchAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let faceRadius = clamp(u.zoom_params.w, 0.0, 1.0);
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  // Is a picture bound? (The generator stage clears the source to black.)
  var probe = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    probe += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = probe > 0.02;
  let scr = vec2<f32>(suv.x, select(1.0 - suv.y, suv.y, hasSource));

  // Face centre lives in C texel (0,0); default a little above the middle.
  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  var faceC = vec2<f32>(0.5, 0.36);
  if (st.z > 0.001 || st.w > 0.001) {
    faceC = clamp(st.zw, vec2<f32>(0.0), vec2<f32>(1.0));
  }
  let guardOn = faceRadius > 0.004;
  if (guardOn && down) {
    faceC = clamp(mouse, vec2<f32>(0.0), vec2<f32>(1.0));
  }
  let faceR = faceRadius * 0.4;
  let guard = faceGuardMask(scr, FaceGuard(faceC, vec2<f32>(faceR / aspect, faceR * 1.25), 0.04));

  // ── The volley: segment build → hit → settle, a click, or a bass slam.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let swell = segmentBuild(seg, 0.7);
  let volleySeg = segmentDrop(seg, 0.7, SEGMENT_10S, 0.04, 1.2);
  let volleyClick = select(dropFromClicks(t, 0.03, 1.2), 0.0, guardOn);
  let volleyBass = smoothstep(0.62, 0.9, bass);
  let volley = clamp(max(max(volleySeg, volleyClick), volleyBass), 0.0, 1.0);

  // Idea: pointer-aimed volley parry. A click aims the volley at the click; a held
  // pointer (guard off) makes the fan track it. aimW blends the fan toward the aim.
  let lastHit = dropLastHit();
  var aimPt = mouse;
  var aimW = select(0.0, 1.0, down && !guardOn);
  if (aimW < 0.5 && lastHit.z >= 0.0) {
    aimPt = lastHit.xy;
    aimW = volleyClick;
  }

  // ── The front. Positive `side` is laser territory.
  var frontX = mix(0.78, 0.22, balance);
  frontX += 0.12 * swell * (1.0 - balance * 0.5);        // the porch swells toward the yard
  frontX -= 0.26 * volley;                                // the volley shoves it back
  frontX += 0.05 * sin(t * 0.37) + 0.03 * sin(t * 0.83 + 1.3);
  frontX -= 0.04 * bass;
  if (!guardOn && down) {
    frontX = mouse.x;
  }
  let ragged = 0.07 * (duelFbm(vec2<f32>(scr.y * 3.5, t * 0.21)) - 0.5)
             + 0.025 * (duelFbm(scr * 9.0 + vec2<f32>(t * 0.4, 0.0)) - 0.5);
  let side = scr.x - (frontX + ragged + 0.06 * (scr.y - 0.5));
  let seamW = 0.035 + 0.03 * volley;
  let laserSide = smoothstep(-seamW, seamW, side);
  let porchSide = 1.0 - laserSide;

  // ── Footage and its edges (for rim light).
  let src = duelSource(scr, hasSource, t);
  let px = 1.5 / dimsF;
  let lL = duelLuma(duelSource(scr - vec2<f32>(px.x, 0.0), hasSource, t).rgb);
  let lR = duelLuma(duelSource(scr + vec2<f32>(px.x, 0.0), hasSource, t).rgb);
  let lU = duelLuma(duelSource(scr - vec2<f32>(0.0, px.y), hasSource, t).rgb);
  let lD = duelLuma(duelSource(scr + vec2<f32>(0.0, px.y), hasSource, t).rgb);
  let grad = vec2<f32>(lR - lL, lD - lU);
  let edge = clamp(length(grad) * 2.5, 0.0, 1.0);
  let srcL = duelLuma(src.rgb);

  // ── Porch lamp: falloff, stutter on the volley, god rays through the picture.
  let toLamp = (scr - LAMP_POS) * vec2<f32>(aspect, 1.0);
  let lampDist = length(toLamp);
  let stutter = 1.0 - 0.45 * volley * (0.5 + 0.5 * sin(t * 13.0 + duelNoise(vec2<f32>(t * 7.0, 3.0)) * 6.0));
  let lampPower = porchAmt * (0.55 + 0.45 * swell) * (0.9 + 0.2 * mids) * stutter;
  let lampFall = 1.0 / (1.0 + 9.0 * lampDist * lampDist);
  var rays = 0.0;
  for (var k = 1; k <= 8; k++) {
    let f = f32(k) / 8.0;
    let p = mix(scr, LAMP_POS, f);
    let sl = duelLuma(duelSource(p, hasSource, t).rgb);
    rays += smoothstep(0.08, 0.6, sl) * (1.0 - f * 0.6);
  }
  rays = rays / 8.0 * exp(-lampDist * 2.2);
  let lampCore = exp(-lampDist * 40.0) * 3.0 + exp(-lampDist * 9.0) * 0.6;

  // Idea: lamp motes and moths. Dust drifts in slow Lissajous loops inside its
  // cell and only shows where the lamp (and its god rays) light it; three moths
  // circle the bulb on wobbling orbits, wing beats catching the light.
  let ma = scr * vec2<f32>(aspect, 1.0) * 26.0;
  let mCell = floor(ma);
  let mh = vec3<f32>(duelHash(mCell), duelHash(mCell + vec2<f32>(17.3, 5.1)), duelHash(mCell + vec2<f32>(41.9, 23.7)));
  let mDrift = vec2<f32>(sin(t * 0.37 + mh.y * 6.283) * 0.26 + sin(t * 0.71 + mh.z * 9.0) * 0.1,
                         cos(t * 0.29 + mh.z * 6.283) * 0.26 + cos(t * 0.53 + mh.y * 7.0) * 0.1);
  let moteD = length(fract(ma) - 0.5 - mDrift);
  let mote = step(mh.x, 0.3) * smoothstep(0.09, 0.025, moteD) * (0.6 + 0.4 * sin(t * 2.3 + mh.y * 20.0));
  var moth = 0.0;
  for (var i = 0; i < 3; i++) {
    let fi = f32(i);
    let ang = t * (1.9 + 0.6 * fi) + fi * 2.1 + 0.8 * sin(t * 3.1 + fi * 5.0);
    let orbit = 0.05 + 0.02 * sin(t * 1.7 + fi * 3.0) + 0.018 * fi;
    let mo = vec2<f32>(cos(ang), 0.7 * sin(ang)) * orbit;
    let rel = toLamp - mo;
    let wing = 0.5 + 0.5 * sin(t * 38.0 + fi * 2.0);
    let heading = normalize(vec2<f32>(-sin(ang), 0.7 * cos(ang)) + vec2<f32>(1e-5, 0.0));
    let along = dot(rel, heading);                      // body axis
    let span = length(rel - along * heading);           // wings open across it
    moth += smoothstep(0.0035 + 0.003 * wing, 0.001, length(vec2<f32>(along * 1.8, span))) * (0.5 + 1.1 * wing * wing);
  }
  let dustLight = (mote * (0.15 + 2.6 * rays + 1.4 * exp(-lampDist * 4.0)) + moth * 1.6)
                * lampPower * porchSide;

  // The porch only lights its own side of the front.
  let porchReach = porchSide * (0.35 + 0.65 * (1.0 - smoothstep(0.0, 1.2, lampDist)));
  let warmLight = WARM * lampPower * (0.5 + 1.6 * lampFall) * porchReach;
  // Rim from the lamp direction: edges that face the lamp catch amber.
  let lampDir = normalize(vec2<f32>(1e-4, 0.0) - toLamp);
  let gradDir = normalize(grad + vec2<f32>(1e-4, 0.0));
  let warmRim = WARM * edge * max(dot(gradDir, lampDir), 0.0) * lampPower * porchSide * 0.9;

  // ── The laser rig: a fan of beams through haze that dies at the front.
  let toRig = (scr - RIG_POS) * vec2<f32>(aspect, 1.0);
  let rigDist = length(toRig);
  let haze = 0.55 + 0.45 * duelFbm(scr * vec2<f32>(4.0, 7.0) + vec2<f32>(-t * 0.18, t * 0.05));
  let beamPower = laserAmt * (0.45 + 0.35 * (1.0 - swell) + 1.2 * volley) * (0.85 + 0.3 * treble);
  var beams = 0.0;
  var splash = 0.0;
  for (var b = 0; b < BEAM_COUNT; b++) {
    let fb = f32(b);
    // Each beam sweeps on its own slow clock; the volley flattens the fan toward the porch.
    let sweep = 0.32 * sin(t * (0.23 + 0.07 * fb) + fb * 1.9);
    let fanOff = (fb / f32(BEAM_COUNT - 1) - 0.5) * (1.1 - 0.5 * volley) + sweep * (1.0 - 0.6 * volley);
    let aimV = (aimPt - RIG_POS) * vec2<f32>(aspect, 1.0);
    // Angle of the aim relative to straight-at-the-porch (pi), wrapped to [-pi, pi].
    // Wrapping instead of atan2(-y, -x): atan2 of a signed zero differs between backends.
    let aimRaw = atan2(aimV.y, aimV.x) - 3.14159265;
    let aimRel = aimRaw - 6.2831853 * round(aimRaw / 6.2831853);
    let ang = 3.14159265 + mix(fanOff, aimRel + fanOff * 0.25, aimW);
    let dir = vec2<f32>(cos(ang), sin(ang));
    let along = dot(toRig, dir);
    let perp = abs(toRig.x * dir.y - toRig.y * dir.x);
    let width = 0.0025 + 0.004 * volley + 0.0015 * bass;
    let core = exp(-perp * perp / (width * width));
    let glow = exp(-perp / (0.03 + 0.03 * volley)) * 0.35;
    let flick = 0.75 + 0.25 * duelNoise(vec2<f32>(fb * 3.1, t * 2.0));
    beams += (core + glow * haze) * step(0.0, along) * flick;
    // Where a beam meets the front it splashes.
    splash += exp(-perp / 0.02) * exp(-abs(side) / 0.02) * step(0.0, along);
  }
  beams *= beamPower * laserSide;
  let cyanLight = CYAN * laserAmt * (0.35 + 0.4 * volley + 0.25 * bass) * laserSide * (0.6 + 0.4 * exp(-rigDist * 1.5));
  let cyanRim = CYAN * edge * laserAmt * laserSide * (0.7 + 0.8 * volley);

  // ── The seam: white-hot where the lights cancel, magenta at the fringes.
  let seamCore = exp(-abs(side) / (0.006 + 0.01 * volley));
  let crackle = smoothstep(0.55, 0.9, duelNoise(vec2<f32>(scr.y * 60.0 + t * 3.0, side * 40.0)));
  let seamGlow = (seamCore * (0.4 + 1.4 * crackle) + splash * 0.6)
               * (0.35 + 0.65 * min(laserAmt + porchAmt, 1.0)) * (0.6 + 1.2 * volley);
  let seamCol = mix(vec3<f32>(1.0, 0.35, 0.85), vec3<f32>(1.0, 0.95, 0.9), seamCore);

  // Idea: chromatic interference. In the seam the two lights overlap, and the
  // path difference to the lamp and to the rig sets two-source fringes: true
  // hyperbolas, with a fringe spacing per channel (red widest), so they split
  // into colour. Amplitude needs both lights.
  let pathDiff = lampDist - rigDist;
  let kWave = vec3<f32>(0.82, 1.0, 1.22) * 240.0;
  let fringes = 0.5 + 0.5 * cos(pathDiff * kWave - vec3<f32>(t * 2.0));
  let fringeBand = exp(-abs(side) / (0.018 + 0.02 * volley));
  let fringeGain = 2.0 * sqrt(laserAmt * porchAmt) * (0.25 + 0.9 * volley + 0.25 * treble);
  let interference = fringes * fringes * fringeBand * fringeGain;

  // ...and sparks spit out of the seam on both sides in short falling arcs, in
  // seam space (side, y); denser on the volley.
  var sparks = vec3<f32>(0.0);
  let SPARK_ROW = 0.028;
  let sparkRow = floor(scr.y / SPARK_ROW);
  for (var j = 0; j < 2; j++) {
    let sgn = f32(j) * 2.0 - 1.0;
    for (var r = 0; r < 3; r++) {
      let rowId = sparkRow - f32(r);
      let h1 = duelHash(vec2<f32>(rowId, f32(j) * 7.0 + 3.0));
      let h2 = duelHash(vec2<f32>(rowId + 19.0, f32(j) * 5.0 + 1.0));
      let period = 0.7 + 0.9 * h1;
      let life = fract(t / period + h2);
      let launch = floor(t / period + h2);
      let h3 = duelHash(vec2<f32>(rowId * 1.3 + launch * 0.71, f32(j) + 11.0));
      let live = step(h3, 0.3 + 0.6 * volley);
      let vx = (0.05 + 0.09 * h3) * sgn;
      let head = vec2<f32>(vx * life * aspect, (rowId + 0.5) * SPARK_ROW + 0.05 * life * life);
      let vel = normalize(vec2<f32>(vx * aspect, 0.1 * life) + vec2<f32>(1e-5, 0.0));
      let tail = head - vel * 0.014;
      let ps = vec2<f32>(side * aspect, scr.y);
      let pa = ps - tail;
      let ba = head - tail;
      let hseg = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
      let dSeg = length(pa - ba * hseg);
      let fade = (1.0 - life) * (1.0 - life);
      let sCol = mix(vec3<f32>(1.0, 0.4, 0.9), vec3<f32>(0.45, 1.0, 1.0), h3) + vec3<f32>(0.6);
      sparks += sCol * exp(-dSeg * dSeg / 0.0000035) * fade * live * (0.4 + 0.6 * hseg);
    }
  }
  sparks *= 1.4 * (0.35 + 0.65 * min(laserAmt + porchAmt, 1.0));

  // Parry flare where the aimed beams land: at the aim point, or on the front
  // if the aim is past it (the beams die at the front). A click's ring expands.
  let aimRagged = 0.07 * (duelFbm(vec2<f32>(aimPt.y * 3.5, t * 0.21)) - 0.5)
                + 0.025 * (duelFbm(aimPt * 9.0 + vec2<f32>(t * 0.4, 0.0)) - 0.5);
  let aimSide = aimPt.x - (frontX + aimRagged + 0.06 * (aimPt.y - 0.5));
  let flarePt = vec2<f32>(aimPt.x - min(aimSide, 0.0), aimPt.y);
  let dFlare = length((scr - flarePt) * vec2<f32>(aspect, 1.0));
  let clickAge = select(t - lastHit.z, 0.0, down && !guardOn);
  let ringR = select(0.02 + 0.22 * clickAge, 0.035 + 0.008 * sin(t * 8.0), down && !guardOn);
  let ringI = select(exp(-clickAge * 2.5), 0.45, down && !guardOn);
  let flare = aimW * laserAmt * (exp(-dFlare * dFlare / 0.0005) * 1.6
            + exp(-pow((dFlare - ringR) / 0.005, 2.0)) * ringI);
  let flareCol = mix(CYAN, vec3<f32>(1.0, 0.92, 1.0), exp(-dFlare * dFlare / 0.00015));

  // ── Compose. The footage is relit multiplicatively (it stays the footage);
  // the emissive light is clamped, tone-mapped with ACES and screened on top.
  let ambient = 0.55 + 0.45 * (1.0 - max(porchAmt, laserAmt) * 0.6);
  let tint = vec3<f32>(ambient) + warmLight + cyanLight * 0.9;
  let relit = clamp(src.rgb * tint, vec3<f32>(0.0), vec3<f32>(1.0));
  var emissive = WARM * (rays * lampPower * 1.6 + lampCore * lampPower * porchSide)
               + warmRim
               + CYAN * beams * 1.6
               + cyanRim * 0.6
               + seamCol * seamGlow
               + WARM * dustLight
               + interference
               + sparks
               + flareCol * flare;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = duelAces(emissive);
  let lit = relit + light * (vec3<f32>(1.0) - relit);

  // Face guard: the source, exactly, inside the ellipse.
  let outRgb = mix(src.rgb, lit, guard);
  let lightL = duelLuma(light) * guard;
  let alpha = clamp(max(src.a, lightL), 0.0, 1.0);
  let outColor = vec4<f32>(outRgb, alpha);
  textureStore(writeTexture, coord, outColor);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(0.3 + 0.4 * srcL + 0.3 * lightL, 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = outColor;
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(0.0, 0.0, faceC);
  }
  textureStore(dataTextureA, coord, stored);
}
