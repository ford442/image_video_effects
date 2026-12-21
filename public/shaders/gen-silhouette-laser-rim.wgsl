// ═══════════════════════════════════════════════════════════════════════════════
//  gen-silhouette-laser-rim
//
//  Category: generative
//  Created: 2026-12-13
//  Upgraded: 2026-12-21
//  Ideas: counter-sweeping cyan / magenta rim chase on mids and treble;
//         held-pointer key-light rim flare; click spark ring off the edges
//  A packing: state in texel (0,0) only, zero elsewhere
//
//  Hybrid. Cyan rims the Sobel edges of a portrait or, with no picture bound,
//  a porch, a fence, and a cat. Three neon beams crawl across the frame and
//  brighten where they cross an edge. Over a 10s segment they charge and fire;
//  a bass onset or a click does the same at once, with the decay slider setting
//  both the tail and the beam width.
//
//  Face Radius (zoom_params.w, default 0 = off) drives faceGuardMask from
//  _wof.wgsl. While the button is down the ellipse centre follows the pointer
//  (uv, y = 0 at the top) and is kept in dataTextureA (0,0):
//    x previous bass, y hit time, z centre x, w centre y.
//  Inside the ellipse the lasers fade out and the picture stays still.
//  Clicks use dropFromClicks. The 10 s charge uses segmentPhase, so a click
//  does not also restart the segment. Drawing space has y = 1 at the top.
//
//  Second pass. Mids and treble run two chase pulses along the rim in
//  opposite diagonals, cyan against magenta, white where they meet; bass
//  nudges their phase. The held pointer is a key light: edges near it and
//  facing it flare, with a short streak. A click sends a thin ring out from
//  where it landed, striking warm sparks wherever it crosses an edge. All
//  three go through the face guard and are zero in silence with no pointer.
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

fn luma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn hash21(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(0.1031, 0.11369));
  return fract(q.x * (q.y + 33.33) + q.y * (q.x + 33.33));
}

fn chasePulse(f: f32) -> f32 {
  let x = (f - 0.5) / 0.09;
  return exp(-x * x);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn porch(uv: vec2<f32>, t: f32) -> vec3<f32> {
  var col = mix(vec3<f32>(0.015, 0.02, 0.045), vec3<f32>(0.04, 0.025, 0.03), smoothstep(0.35, 0.0, uv.y));
  let lamp = vec2<f32>(0.74, 0.78);
  let ld = length((uv - lamp) * vec2<f32>(1.0, 1.35));
  col += vec3<f32>(1.35, 0.62, 0.22) * exp(-ld * 6.5);
  let wall = smoothstep(0.18, 0.26, uv.x) * smoothstep(0.96, 0.88, uv.x) * smoothstep(0.22, 0.34, uv.y);
  col = mix(col, vec3<f32>(0.16, 0.1, 0.07), wall * 0.9);
  let siding = smoothstep(0.018, 0.0, abs(fract(uv.y * 16.0) - 0.5) - 0.46);
  col += vec3<f32>(0.07, 0.04, 0.025) * siding * wall;
  let post = smoothstep(0.01, 0.0, abs(fract(uv.x * 9.0) - 0.5) - 0.44);
  let fence = post * step(uv.y, 0.4) * step(0.06, uv.y);
  col = mix(col, vec3<f32>(0.045, 0.04, 0.038), fence);
  let q = (uv - vec2<f32>(0.3, 0.24)) * vec2<f32>(1.15, 2.4);
  let body = smoothstep(0.085, 0.06, length(q));
  let earL = smoothstep(0.045, 0.02, length(uv - vec2<f32>(0.26, 0.3)));
  let earR = smoothstep(0.045, 0.02, length(uv - vec2<f32>(0.35, 0.3)));
  let cat = max(body, max(earL, earR));
  col = mix(col, vec3<f32>(0.012, 0.01, 0.014), cat);
  let eye = smoothstep(0.012, 0.004, length(uv - vec2<f32>(0.28, 0.25))) + smoothstep(0.012, 0.004, length(uv - vec2<f32>(0.33, 0.25)));
  col += vec3<f32>(0.9, 0.75, 0.3) * eye * (0.6 + 0.4 * sin(t * 1.5));
  return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = textureDimensions(writeTexture);
  let dimsI = vec2<i32>(dims);
  let coord = vec2<i32>(gid.xy);
  if (any(coord >= dimsI)) { return; }

  let dimsF = vec2<f32>(dims);
  let suv = (vec2<f32>(coord) + 0.5) / dimsF;
  let t = u.config.x;
  let px = vec2<f32>(1.0 / dimsF.x, 0.0);
  let py = vec2<f32>(0.0, 1.0 / dimsF.y);

  let rimAmt = u.zoom_params.x;
  let beamAmt = u.zoom_params.y;
  let decay = u.zoom_params.z;
  let faceRadius = u.zoom_params.w;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;
  let aspect = dimsF.x / max(dimsF.y, 1.0);
  let mouse = u.zoom_config.yz;
  let down = u.zoom_config.w > 0.5;

  var srcSum = 0.0;
  for (var i = 0; i < 5; i++) {
    let o = vec2<f32>(0.2 + 0.15 * f32(i), 0.3 + 0.1 * f32(i));
    srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
  }
  let hasSource = srcSum > 0.02;
  // y = 1 at the top of the screen in both presentation modes.
  let up = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, hasSource));

  let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
  let virgin = st.z < 0.02 && st.w < 0.02;
  var faceC = vec2<f32>(0.5, 0.36);
  if (!virgin) { faceC = st.zw; }
  var hitT = select(st.y, -10.0, virgin);
  let prevBass = select(st.x, bass, virgin);
  if (down) { faceC = mouse; }
  if (bass >= 0.4 && prevBass < 0.4) { hitT = t; }

  let decayT = mix(0.12, 1.5, decay);
  let env = max(dropEnvelope(t - hitT, 0.028, decayT), dropFromClicks(t, 0.028, decayT));
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let charge = segmentBuild(seg, 0.7);
  let fire = segmentDrop(seg, 0.72, SEGMENT_10S, 0.04, 0.5);
  let burst = max(env, fire);

  // up.y is 1 at the top; FaceGuard is y = 0 at the top.
  let guardUv = vec2<f32>(up.x, 1.0 - up.y);
  let faceR = faceRadius * 0.42;
  let guard = faceGuardMask(guardUv, FaceGuard(faceC, vec2<f32>(faceR, faceR * 1.3), 0.035));

  var base: vec3<f32>;
  var lC: f32;
  var lL: f32;
  var lR: f32;
  var lU: f32;
  var lD: f32;
  if (hasSource) {
    base = textureSampleLevel(readTexture, u_sampler, clamp(suv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    lC = luma(base);
    lL = luma(textureSampleLevel(readTexture, u_sampler, clamp(suv - px * 1.5, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    lR = luma(textureSampleLevel(readTexture, u_sampler, clamp(suv + px * 1.5, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    lU = luma(textureSampleLevel(readTexture, u_sampler, clamp(suv + py * 1.5, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
    lD = luma(textureSampleLevel(readTexture, u_sampler, clamp(suv - py * 1.5, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb);
  } else {
    base = porch(up, t);
    lC = luma(base);
    lL = luma(porch(up - px * 1.5, t));
    lR = luma(porch(up + px * 1.5, t));
    lU = luma(porch(up + py * 1.5, t));
    lD = luma(porch(up - py * 1.5, t));
  }
  let edge = clamp(abs(lR - lL) + abs(lU - lD), 0.0, 1.0);

  let rim = vec3<f32>(0.25, 1.15, 1.35) * smoothstep(0.04, 0.28, edge) * rimAmt * (0.55 + 0.45 * charge);
  // Spill a little cyan into the dark side of the edge, still killed by the guard.
  let spill = vec3<f32>(0.05, 0.22, 0.28) * smoothstep(0.02, 0.2, edge) * rimAmt;

  let width = mix(0.0022, 0.012, decay);
  var beams = vec3<f32>(0.0);
  for (var b = 0; b < 3; b++) {
    let fb = f32(b);
    let baseY = 0.22 + fb * 0.2;
    let yLine = baseY + 0.045 * sin(up.x * 9.0 + t * 0.32 + fb * 1.7);
    let d = abs(up.y - yLine);
    let crawl = 0.45 + 0.55 * sin(up.x * 16.0 - t * 0.7 + fb * 2.1);
    let onEdge = smoothstep(0.03, 0.22, edge);
    let core = exp(-d * d / max(width * width, 1e-8));
    let body = core * (0.3 + 0.7 * onEdge) * crawl * (0.4 + 0.6 * charge);
    beams += vec3<f32>(0.25, 1.25, 1.45) * body * beamAmt;
    let xFire = fract(0.18 + fb * 0.27 + seg * 0.15);
    let ray = exp(-abs(up.x - xFire) * (18.0 + 40.0 * (1.0 - burst))) * step(yLine, up.y) * exp(-(up.y - yLine) * 2.4);
    beams += vec3<f32>(0.55, 1.5, 1.9) * ray * burst * beamAmt * 1.4;
  }

  let edgeM = smoothstep(0.04, 0.28, edge);

  // Rim chase: two pulses run the edges in opposite diagonals on a fixed
  // clock. Mids / treble set the level, bass nudges the phase.
  var chase = vec3<f32>(0.0);
  let chaseAmt = rimAmt * smoothstep(0.05, 0.45, max(mids, treble));
  if (chaseAmt > 0.0) {
    let kick = 0.18 * bass;
    let pa = chasePulse(fract((up.x + up.y) * 2.5 - t * 0.22 - kick));
    let pb = chasePulse(fract((up.x - up.y) * 2.5 + t * 0.22 + kick + 0.5));
    chase = (vec3<f32>(0.5, 1.5, 1.7) * pa + vec3<f32>(1.6, 0.22, 1.25) * pb
      + vec3<f32>(1.6) * pa * pb) * edgeM * chaseAmt;
  }

  // Key light: the held pointer flares the edges near it and facing it.
  var flare = vec3<f32>(0.0);
  if (down) {
    let toM = (mouse - guardUv) * vec2<f32>(aspect, 1.0);
    let dm = length(toM);
    let grad = vec2<f32>(lR - lL, select(lD - lU, lU - lD, hasSource));
    let gl = length(grad);
    var facing = 0.5;
    if (gl > 1e-4 && dm > 1e-4) { facing = 0.5 + 0.5 * dot(grad / gl, toM / dm); }
    let hot = exp(-dm * dm / 0.035);
    let streak = exp(-toM.y * toM.y / 0.00005) * exp(-abs(toM.x) * 7.0);
    flare = (vec3<f32>(1.5, 1.6, 1.7) * edgeM * hot * (0.25 + 0.75 * facing) * 1.6
      + vec3<f32>(0.35, 1.1, 1.3) * streak * 0.4) * rimAmt;
  }

  // Spark ring: each of the last four clicks sends a ring out from where it
  // landed. Sparks sit in fixed cells, so they fade with age and never re-roll.
  var sparks = vec3<f32>(0.0);
  let nRip = min(u32(u.config.y), 50u);
  for (var k = 0u; k < min(nRip, 4u); k++) {
    let rp = u.ripples[nRip - 1u - k];
    let age = t - rp.z;
    if (rp.z <= 0.0 || age < 0.0 || age > 1.6) { continue; }
    let rc = length((guardUv - rp.xy) * vec2<f32>(aspect, 1.0));
    let rq = (rc - age * 0.55) / 0.02;
    let cell = floor(guardUv * vec2<f32>(aspect, 1.0) * 140.0) + vec2<f32>(f32(k) * 17.0, 0.0);
    let grit = step(0.72, hash21(cell));
    sparks += vec3<f32>(1.7, 1.25, 0.6) * exp(-rq * rq) * exp(-age * 2.2) * (edgeM * (0.5 + 2.0 * grit) + 0.06);
  }

  var col = base + (rim + spill + beams + chase + flare + sparks) * guard;
  if (faceR > 0.004) {
    let ed = length((guardUv - faceC) / vec2<f32>(faceR, faceR * 1.3));
    let ring = smoothstep(0.08, 0.0, abs(ed - 1.0));
    col += vec3<f32>(0.45, 0.7, 0.75) * ring * 0.35;
  }

  col = clamp(col, vec3<f32>(0.0), vec3<f32>(10.0));
  let outL = luma(acesToneMap(col));
  let alpha = clamp(0.2 + 0.8 * max(lC, edge) + outL * guard * 0.4, 0.0, 1.0);
  textureStore(writeTexture, coord, vec4<f32>(acesToneMap(col), alpha));
  textureStore(writeDepthTexture, coord, vec4<f32>(0.35 + 0.4 * edge * guard, 0.0, 0.0, 0.0));

  var state = vec4<f32>(0.0);
  if (coord.x == 0 && coord.y == 0) {
    state = vec4<f32>(bass, hitT, faceC);
  }
  textureStore(dataTextureA, coord, state);
}
