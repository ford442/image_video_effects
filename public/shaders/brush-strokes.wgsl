// ═══════════════════════════════════════════════════════════════════
//  Brush Strokes
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba, fast-motion
//  Complexity: High
//  Upgraded: 2026-12-30 (prev 2026-11-01, 2026-10-04)
//  Ideas: bristle combing along the stroke tangent; dry-brush skips at speed; raking light on impasto grooves; wet pickup smear along the tangent; side ridges at the brush edges
//  Ideas (2026-12-30): open time (paint stays, then sinks in); double-loaded brush; canvas tooth; drying cracks
//  A packing: ACES display RGBA (history decoded with acesInverse); texel (0,0) = cursor state (prevMouse.xy, vel.xy);
//    texel (1,0) = a fixed mark that tells our own history from another shader's
//  Motion: tangent-combed bristle stroke + wet paint ripple spatters
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=BrushSize, y=TextureAmount, z=ColorIntensity, w=Speed

fn hash21(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn noise2(p: vec2<f32>) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let u = f * f * (3.0 - 2.0 * f);
  return mix(
    mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
    mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
    u.y
  );
}

fn fbm(p0: vec2<f32>) -> f32 {
  var p = p0;
  var a = 0.5;
  var s = 0.0;
  for (var i = 0; i < 4; i = i + 1) {
    s += noise2(p) * a;
    p = p * 2.08 + vec2<f32>(13.7, 5.9);
    a *= 0.5;
  }
  return s;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn acesInverse(yIn: vec3<f32>) -> vec3<f32> {
  let y = clamp(yIn, vec3<f32>(0.0), vec3<f32>(0.98));
  let qa = 2.51 - 2.43 * y;
  let qb = 0.03 - 0.59 * y;
  let qc = -0.14 * y;
  return (-qb + sqrt(max(qb * qb - 4.0 * qa * qc, vec3<f32>(0.0)))) / (2.0 * qa);
}

// Paint relief height: HEAD's drifting bristle noise at rest, blending into
// grooves combed parallel to the stroke (across-axis frequency high, along-axis low).
fn grooveHeight(p: vec2<f32>, brush: vec2<f32>, aspectVec: vec2<f32>, tangent: vec2<f32>,
                speedN: f32, time: f32, strokeSpeed: f32) -> f32 {
  let bristleCoord = p * vec2<f32>(45.0, 140.0) + vec2<f32>(time * 0.15 * strokeSpeed, -time * 0.08 * strokeSpeed);
  let rest = noise2(bristleCoord);
  let local = (p - brush) * aspectVec;
  let across = dot(local, vec2<f32>(-tangent.y, tangent.x));
  let along = dot(local, tangent);
  let comb = noise2(vec2<f32>(across * 260.0, along * 9.0 - time * strokeSpeed * 0.5));
  return mix(rest, comb, speedN);
}

// Plain weave: each crossing shows one thread on top. 1 = crown of a thread, 0 = hollow.
fn weaveHeight(p: vec2<f32>) -> f32 {
  let cell = floor(p);
  let c = cos((fract(p) - 0.5) * 3.14159265);
  let warpOnTop = fract((cell.x + cell.y) * 0.5) < 0.25;
  return select(c.y * (0.5 + 0.5 * c.x), c.x * (0.5 + 0.5 * c.y), warpOnTop);
}

// Distance to the nearest wall between shrinking islands of paint, and the island's own random number.
fn crackNet(p: vec2<f32>) -> vec2<f32> {
  let n = floor(p);
  let f = fract(p);
  var mr = vec2<f32>(0.0);
  var mg = vec2<f32>(0.0);
  var md = 8.0;
  for (var j = -1; j <= 1; j = j + 1) {
    for (var i = -1; i <= 1; i = i + 1) {
      let g = vec2<f32>(f32(i), f32(j));
      let r = g + 0.1 + 0.8 * vec2<f32>(hash21(n + g + 2.7), hash21(n + g + 19.3)) - f;
      let d = dot(r, r);
      let closer = d < md;
      md = select(md, d, closer);
      mr = select(mr, r, closer);
      mg = select(mg, g, closer);
    }
  }
  var wall = 8.0;
  for (var j = -1; j <= 1; j = j + 1) {
    for (var i = -1; i <= 1; i = i + 1) {
      let g = mg + vec2<f32>(f32(i), f32(j));
      let r = g + 0.1 + 0.8 * vec2<f32>(hash21(n + g + 2.7), hash21(n + g + 19.3)) - f;
      let dv = r - mr;
      let d = dot(0.5 * (mr + r), dv / max(length(dv), 1e-5));
      wall = select(wall, min(wall, d), dot(dv, dv) > 1e-5);
    }
  }
  return vec2<f32>(wall, hash21(n + mg + 41.0));
}

// Stored in A(1,0) every frame. Only this file writes it, and an alpha of 3.5 is
// in no picture, so finding it in C proves that C is our own last frame.
// Each number is exact in a 16-bit float.
const OWN_MARK = vec4<f32>(0.0625, 0.9375, 0.1875, 3.5);

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let dims = u.config.zw;
  if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
    return;
  }

  let coord = vec2<i32>(gid.xy);
  let uv = (vec2<f32>(gid.xy) + 0.5) / dims;
  let aspect = dims.x / max(dims.y, 1.0);
  let aspectVec = vec2<f32>(aspect, 1.0);
  let time = u.config.x;
  let mouse = u.zoom_config.yz;
  let held = u.zoom_config.w > 0.5;

  let bass = plasmaBuffer[0].x;
  let mids = plasmaBuffer[0].y;
  let treble = plasmaBuffer[0].z;

  // Four saved controls preserved
  let brushRadius = mix(0.04, 0.45, u.zoom_params.x) * (1.0 + bass * 0.25);
  let textureAmount = u.zoom_params.y;
  let colorIntensity = u.zoom_params.z;
  let strokeSpeed = mix(0.2, 2.5, u.zoom_params.w);

  // Depth sampling
  let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depthFade = mix(0.7, 1.3, depth);

  // Capped click ripple paint spatters
  var spatterEnergy = 0.0;
  let rippleCount = min(u32(u.config.y), 50u);
  for (var i = 0u; i < rippleCount; i = i + 1u) {
    let r = u.ripples[i];
    let age = time - r.z;
    if (age > 0.0 && age < 2.2) {
      let d = length((uv - r.xy) * aspectVec);
      let ring = exp(-abs(d - age * 0.45) * 30.0) * exp(-age * 1.5);
      // Organic droplet spatter around ring
      let dropNoise = hash21(floor(uv * 120.0));
      let drops = smoothstep(0.7, 0.95, dropNoise) * ring;
      spatterEnergy += ring * 0.7 + drops * 1.5;
    }
  }

  // Cursor state texel: A(0,0) holds (prevMouse.xy, smoothed per-frame velocity.xy);
  // every pixel reads last frame's copy exactly from C, only (0,0) writes it.
  // C holds another shader's data after a switch, and always when an effect runs
  // before this one in the stack. Without our mark there is no cursor state and no
  // paint to read, so the brush starts at rest on a clean canvas.
  let isStateTexel = gid.x == 0u && gid.y == 0u;
  let isMarkTexel = gid.x == 1u && gid.y == 0u;
  let ownHistory = all(textureLoad(dataTextureC, vec2<i32>(1, 0), 0) == OWN_MARK);
  let mouseValid = all(mouse >= vec2<f32>(0.0)) && all(mouse <= vec2<f32>(1.0));
  let restState = vec4<f32>(select(vec2<f32>(0.5), mouse, mouseValid), 0.0, 0.0);
  let stateC = select(restState, textureLoad(dataTextureC, vec2<i32>(0, 0), 0), ownHistory);
  let rawVel = select(vec2<f32>(0.0), clamp(mouse - stateC.xy, vec2<f32>(-0.08), vec2<f32>(0.08)), mouseValid);
  let strokeVel = mix(clamp(stateC.zw, vec2<f32>(-0.08), vec2<f32>(0.08)), rawVel, 0.35);
  let velA = strokeVel * aspectVec;
  let speedN = smoothstep(0.002, 0.025, length(velA));
  let tangent = select(vec2<f32>(1.0, 0.0), velA / max(length(velA), 1e-5), length(velA) > 1e-5);

  // Brush proximity
  let toBrush = (uv - mouse) * aspectVec;
  let dist = length(toBrush);
  let strokeActive = smoothstep(brushRadius, brushRadius * 0.15, dist) * select(1.0, 1.7, held);

  // Bristle friction field
  let strokeAngle = atan2(toBrush.y, toBrush.x);
  let bristleCoord = uv * vec2<f32>(45.0, 140.0) + vec2<f32>(time * 0.15 * strokeSpeed, -time * 0.08 * strokeSpeed);
  let bristleNoise = fbm(bristleCoord);
  let restFlow = sin(strokeAngle * 4.0 + time * strokeSpeed * 3.0 + bristleNoise * 3.5) * 0.5 + 0.5;

  // Idea 1 — bristle combing: a moving brush leaves grooves parallel to its path.
  let px = 2.0 / dims;
  let groove = grooveHeight(uv, mouse, aspectVec, tangent, speedN, time, strokeSpeed);
  let strokeFlow = mix(restFlow, smoothstep(0.2, 0.8, groove), speedN);

  // Idea 4 — wet pickup: inside a moving brush the photo is dragged back along the stroke tangent
  let pickupMask = strokeActive * speedN;
  let smearUV = clamp(uv - tangent * (brushRadius * 0.12 * speedN) / aspectVec, vec2<f32>(0.0), vec2<f32>(1.0));
  let sharpBase = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
  let smearBase = (textureSampleLevel(readTexture, u_sampler, smearUV, 0.0).rgb
    + textureSampleLevel(readTexture, u_sampler, mix(uv, smearUV, 0.5), 0.0).rgb) * 0.5;
  let baseColor = mix(sharpBase, smearBase, clamp(pickupMask, 0.0, 1.0) * 0.8);

  // Glaze palette cycling
  let hue = fract(time * 0.06 + colorIntensity * 0.35 + mids * 0.25);
  let glazePalette = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + hue * 6.28318);

  // ── Idea (2026-12-30): double-loaded brush ──────────────────────
  // A brush loaded from two piles leaves both colours side by side. Tufts of
  // bristles across the brush carry a warmer or a cooler neighbour of the
  // glaze, and the streaks run along the stroke.
  let acrossAxis = dot(toBrush, vec2<f32>(-tangent.y, tangent.x));
  let alongAxis = dot(toBrush, tangent);
  let tuft = mix(noise2(uv * vec2<f32>(7.0, 42.0)), noise2(vec2<f32>(acrossAxis * 62.0, alongAxis * 3.0)), speedN);
  let tuftHue = hue + mix(-0.16, 0.16, smoothstep(0.32, 0.68, tuft));
  let tuftPalette = 0.5 + 0.5 * cos(vec3<f32>(0.0, 2.094, 4.188) + tuftHue * 6.28318);
  let pigment = mix(glazePalette, tuftPalette, clamp(colorIntensity * 1.6, 0.0, 1.0));
  let pigmentGlaze = mix(pigment, vec3<f32>(1.0, 0.75, 0.45), bass * 0.4);

  // Impasto layer formulation
  // Idea 2 — dry-brush skips: faster strokes carry thinner paint, so groove valleys drop out.
  let dryThreshold = speedN * (0.55 - colorIntensity * 0.2);
  let paintLoad = mix(1.0, smoothstep(dryThreshold - 0.08, dryThreshold + 0.08, groove), speedN);
  let paintMask = clamp(strokeActive * (0.35 + strokeFlow * 0.65) * (0.8 + bass * 0.4) * paintLoad + spatterEnergy * 0.6, 0.0, 1.0);
  // ── Idea (2026-12-30): canvas tooth ─────────────────────────────
  // Thin paint only catches on the crowns of the canvas threads. A full load
  // bridges the hollows; the rim of the stroke and dry skips do not.
  let weave = weaveHeight(uv * aspectVec * 118.0);
  let bare = clamp(1.0 - paintMask * 1.6, 0.0, 1.0);
  let tooth = mix(1.0, smoothstep(bare - 0.22, bare + 0.22, weave), clamp(textureAmount * 1.6, 0.0, 1.0));
  let brushMask = paintMask * tooth;
  // Idea 5 — side ridges: a moving brush shoves paint into two raised lips along its edges
  let ridgeArg = (abs(acrossAxis) - brushRadius * 0.55) / max(brushRadius * 0.09, 1e-4);
  let ridgeBand = exp(-ridgeArg * ridgeArg);
  let sideRidge = ridgeBand * speedN * smoothstep(brushRadius * 1.1, brushRadius * 0.4, dist);
  let impastoRelief = pow(brushMask, 2.0) * (0.3 + bristleNoise * 0.7 * textureAmount) + sideRidge * 0.35 * textureAmount;
  let wetBorder = smoothstep(brushRadius * 0.9, brushRadius * 0.5, dist) * smoothstep(brushRadius * 0.1, brushRadius * 0.5, dist) * mix(1.0, tooth, 0.6);

  let glazedColor = mix(baseColor, baseColor * pigmentGlaze * 1.45, colorIntensity * 0.55);
  var hdr = mix(baseColor, glazedColor, brushMask);
  hdr += pigment * impastoRelief * (0.5 + mids * 0.6);
  hdr += vec3<f32>(1.0, 0.9, 0.7) * wetBorder * (0.2 + treble * 0.9);

  // Idea 3 — raking light: upper-left light across the groove relief (y=0 is top).
  let hR = grooveHeight(uv + vec2<f32>(px.x, 0.0), mouse, aspectVec, tangent, speedN, time, strokeSpeed);
  let hL = grooveHeight(uv - vec2<f32>(px.x, 0.0), mouse, aspectVec, tangent, speedN, time, strokeSpeed);
  let hD = grooveHeight(uv + vec2<f32>(0.0, px.y), mouse, aspectVec, tangent, speedN, time, strokeSpeed);
  let hU = grooveHeight(uv - vec2<f32>(0.0, px.y), mouse, aspectVec, tangent, speedN, time, strokeSpeed);
  let rake = clamp(((hR - hL) + (hD - hU)) * 0.7, -1.0, 1.0);
  hdr *= 1.0 + rake * brushMask * textureAmount * (0.7 + mids * 0.3);
  hdr += glazePalette * sideRidge * 0.18 * (1.0 + mids * 0.4);

  // Canvas grain relief
  let canvasGrain = (noise2(uv * 400.0) - 0.5) * 0.06 * textureAmount * (1.0 + treble * 0.4);
  hdr += vec3<f32>(canvasGrain);

  // Exact previous frame history load from dataTextureC for persistent paint accumulation
  // A is ACES display, so decode it back to scene-linear before mixing into HDR.
  let hist = textureLoad(dataTextureC, coord, 0);
  let isPaint = ownHistory && !isStateTexel && !isMarkTexel;
  let histHdr = select(hdr, acesInverse(hist.rgb), isPaint);
  let paintPersistence = mix(0.06, 0.30, brushMask);
  hdr = mix(hdr, histHdr, paintPersistence);

  let semanticAlpha = clamp(0.75 + brushMask * 0.2 + wetBorder * 0.2 + spatterEnergy * 0.3, 0.0, 1.0);

  // ── Idea (2026-12-30): open time ────────────────────────────────
  // Oil stays where the brush put it. The alpha this file stores already says
  // how much paint lies here, so the trail needs no new state: behind the
  // brush the stored colour is kept, the coverage dries down by a small step
  // a frame, and old paint sinks in and gives the photo back.
  let oldCover = select(0.0, clamp((hist.a - 0.75) * 5.0, 0.0, 1.0), isPaint);
  let behind = smoothstep(brushRadius * 0.05, -brushRadius * 0.12, alongAxis) * smoothstep(0.08, 0.35, speedN);
  let lifted = max(behind, smoothstep(brushRadius * 0.9, brushRadius, dist));
  // Hollows of the weave hold less paint, so they dry out first.
  let dryStep = 0.0007 + 0.0009 * (1.0 - weave) * textureAmount;
  let sinking = 0.003 + 0.12 * pow(1.0 - smoothstep(0.02, 0.55, oldCover), 2.0);
  var kept = smoothstep(0.0, 0.05, oldCover) * lifted * (1.0 - sinking) * (1.0 - clamp(spatterEnergy, 0.0, 1.0));

  // ── Idea (2026-12-30): drying cracks ────────────────────────────
  // The skin dries before the body and shrinks: old paint opens a fine net of
  // cracks, island by island, and the photo shows through them.
  var crackShade = 0.0;
  if (kept > 0.0 && oldCover < 0.7) {
    let net = crackNet(uv * aspectVec * 24.0 + noise2(uv * 60.0) * 0.25);
    // The skin spans the weave, so it is judged on coverage averaged over a few threads.
    var skin = 0.0;
    for (var i = 0; i < 4; i = i + 1) {
      let o = vec2<i32>(select(-1, 1, (i & 1) == 1), select(-1, 1, (i & 2) == 2)) * 3;
      skin += textureLoad(dataTextureC, clamp(coord + o, vec2<i32>(0, 1), vec2<i32>(dims) - vec2<i32>(1)), 0).a;
    }
    skin = clamp((skin * 0.25 - 0.75) * 5.0, 0.0, 1.0);
    let opening = smoothstep(0.52, 0.16, skin + (net.y - 0.5) * 0.24) * smoothstep(0.08, 0.24, skin);
    let crack = smoothstep(0.015 + 0.06 * opening, 0.0, net.x) * opening;
    kept *= 1.0 - crack * 0.35;
    crackShade = crack * lifted;
  }
  hdr = mix(hdr, histHdr, kept);

  let finalRGB = acesToneMap(hdr);
  let paintAlpha = max(semanticAlpha, (hist.a - dryStep) * step(0.001, kept));
  let stored = vec4<f32>(finalRGB, min(paintAlpha, 0.97));
  let outCol = vec4<f32>(finalRGB * (1.0 - crackShade * 0.22), paintAlpha);

  textureStore(writeTexture, coord, outCol);
  let state = vec4<f32>(select(stateC.xy, mouse, mouseValid), strokeVel);
  textureStore(dataTextureA, coord, select(select(stored, state, isStateTexel), OWN_MARK, isMarkTexel));
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(depth, depth * depthFade + impastoRelief * 0.4, 0.35), 0.0, 1.0), 0.0, 0.0, 0.0));
}
