// ═══════════════════════════════════════════════════════════════════
//  Black Lace Veil (Weeks on Fire)
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  Ideas: three-layer lace (hex tulle, rosette motifs with eyelets and jet
//         beads, scroll vines); scalloped hem with a cord border and picots;
//         drape that sways, pleats and takes a gust down its length;
//         lace shadow on the footage; warm/cyan sheen on the threads;
//         backlight laser rim along the filaments, flaring on the drop;
//         silk tension ripples from a click and creases round a held
//         pointer; crimson/cyan stage-gel bleed through the lace on bass
//  A packing: display RGBA, texel (0,0) = (0, 0, face centre x, face centre y)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid for Episode 3 "Laser Snakes" cast footage (the black-lace cast).
//  A sheer black lace veil hangs from the top of the frame over the
//  footage: a fine hexagonal tulle, rows of rosettes with eyelet centres
//  and jet beads, scroll vines between the rows, and a scalloped hem with a
//  cord border and picot loops. It sways and pleats, casts a faint lace
//  shadow onto the picture behind it, and its threads catch the porch amber
//  on the left and the laser cyan on the right.
//
//  Over each 10 s segment the drape breathes, and at 0.7 a gust runs down
//  the veil and lifts the hem. A click sends the same gust at once.
//
//  Sliders:
//    p1 Lace        thread weight and opacity
//    p2 Length      where the hem falls (0 = a short veil, 1 = past the frame)
//    p3 Billow      sway, pleats and how much bass moves the cloth
//    p4 Face Radius face guard from _wof.wgsl, default 0 = off. While it is
//                   on, the veil is cut away over a parked ellipse (hold the
//                   pointer to move it; kept in A at texel (0,0)) and a lace
//                   trim edges the opening, and clicks stop sending gusts.
//  With the guard off, holding the pointer brushes the lace aside.
//
//  Second pass (2026-12-20). A cyan laser sheet sweeps slowly behind the
//  veil and the threads it grazes catch a hot rim (the thread edge is the
//  difference between two lace samples the shadow already takes); on the
//  drop the same rim flares down the veil with the gust. A click throws a
//  damped ripple through the silk from the point struck, and a held pointer
//  pulls radial tension creases around the fingertip (both off while the
//  face guard is on, as gusts are). On a bass hit the thread sheen takes the
//  stage gels, crimson one side and cyan the other, and a wash of that gel
//  falls through the lace holes onto the footage, cut by the thread pattern
//  (the lace is a gobo). Ripples and gel are zero at rest and in silence.
//
//  The footage is never tone-mapped: the lace darkens it and only the
//  added light (sheen, laser rim, gel wash) goes through ACES, so inside
//  the guard the output is the source exactly.
//
//  Screen space below is `scr` (y = 0 at the top of the screen). With a
//  picture bound this is the storage uv; with no picture (generator stage,
//  row 0 shown at the bottom) it is flipped, and a stand-in portrait
//  replaces the footage.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_wof.wgsl"

const VEIL_WARM = vec3<f32>(1.0, 0.6, 0.28);
const VEIL_CYAN = vec3<f32>(0.2, 0.9, 1.0);
const VEIL_CRIMSON = vec3<f32>(1.0, 0.08, 0.2);
const VEIL_THREAD = vec3<f32>(0.016, 0.012, 0.018);
const VEIL_PI = 3.14159265;
const NET_SCALE = 95.0;       // tulle cells per screen height
const MOTIF_SCALE = 6.5;      // rosette rows per screen height
const HEM_LOBES = 14.0;       // scallops across the width

fn veilLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn veilAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn veilHash(p: vec2<f32>) -> f32 {
  let q = fract(p * vec2<f32>(127.1, 311.7));
  return fract((q.x + q.y + 19.19) * (q.x * 3.7 + q.y * 1.3 + 7.1) * 43.7585);
}

// An anti-aliased thread: 1 within `w` of the curve, 0 beyond.
fn veilLine(d: f32, w: f32, aa: f32) -> f32 {
  return 1.0 - smoothstep(w - aa, w + aa, d);
}

// Distance to the nearest edge of a pointy-top hex cell of inradius 0.5.
fn veilHexEdge(p: vec2<f32>) -> f32 {
  let r = vec2<f32>(1.0, 1.7320508);
  let h = r * 0.5;
  let a = p - r * floor(p / r) - h;
  let b = (p - h) - r * floor((p - h) / r) - h;
  var g = b;
  if (dot(a, a) < dot(b, b)) {
    g = a;
  }
  let q = abs(g);
  let d = max(dot(q, vec2<f32>(0.5, 0.8660254)), q.x);
  return 0.5 - d;
}

// Stand-in for the footage when nothing is bound: a cast portrait in a
// black dress, porch amber on the left, laser cyan on the right.
fn veilStandIn(scr: vec2<f32>, aspect: f32, t: f32) -> vec3<f32> {
  let sideMix = smoothstep(0.15, 0.9, scr.x);
  var col = mix(vec3<f32>(0.2, 0.11, 0.06), vec3<f32>(0.02, 0.07, 0.1), sideMix);
  col *= 0.6 + 0.4 * (1.0 - smoothstep(0.2, 0.9, length(scr - vec2<f32>(0.45, 0.4))));
  let p = (scr - vec2<f32>(0.5, 0.37)) * vec2<f32>(aspect, 1.0);
  // Shoulders and dress.
  let shoulders = 1.0 - smoothstep(0.98, 1.02, length((p - vec2<f32>(0.0, 0.42)) / vec2<f32>(0.34, 0.24)));
  col = mix(col, vec3<f32>(0.03, 0.025, 0.03), shoulders);
  // Neck.
  let neck = (1.0 - smoothstep(0.028, 0.034, abs(p.x))) * smoothstep(0.08, 0.1, p.y) * (1.0 - smoothstep(0.19, 0.21, p.y));
  col = mix(col, vec3<f32>(0.55, 0.4, 0.34), neck);
  // Face, lit warm from the left and cyan from the right.
  let e = length(p / vec2<f32>(0.085, 0.115));
  let face = 1.0 - smoothstep(0.96, 1.03, e);
  let lx = clamp(p.x / 0.085, -1.0, 1.0);
  let skin = vec3<f32>(0.78, 0.6, 0.52) * (0.55 + 0.35 * max(-lx, 0.0))
           + VEIL_CYAN * 0.18 * max(lx, 0.0) * (0.85 + 0.15 * sin(t * 0.7));
  col = mix(col, skin, face);
  // Eyes and lips.
  let eyes = (1.0 - smoothstep(0.006, 0.01, length(p - vec2<f32>(-0.03, -0.01))))
           + (1.0 - smoothstep(0.006, 0.01, length(p - vec2<f32>(0.03, -0.01))));
  col = mix(col, vec3<f32>(0.04, 0.03, 0.03), clamp(eyes, 0.0, 1.0) * face);
  let lips = 1.0 - smoothstep(0.8, 1.0, length((p - vec2<f32>(0.0, 0.055)) / vec2<f32>(0.025, 0.009)));
  col = mix(col, vec3<f32>(0.35, 0.08, 0.1), lips * face);
  // Dark hair framing the face.
  let hairShape = (1.0 - smoothstep(1.08, 1.16, e)) * (1.0 - smoothstep(-0.05, 0.03, p.y));
  let sideHair = (1.0 - smoothstep(1.1, 1.25, e)) * smoothstep(0.9, 1.0, e);
  col = mix(col, vec3<f32>(0.025, 0.02, 0.022), max(hairShape * (1.0 - face * 0.85), sideHair));
  return col;
}

fn veilStorageUv(scr: vec2<f32>, hasSource: bool) -> vec2<f32> {
  return vec2<f32>(scr.x, select(1.0 - scr.y, scr.y, hasSource));
}

fn veilSource(scr: vec2<f32>, hasSource: bool, aspect: f32, t: f32) -> vec4<f32> {
  if (hasSource) {
    let suv = clamp(veilStorageUv(scr, true), vec2<f32>(0.0), vec2<f32>(1.0));
    return textureSampleLevel(readTexture, u_sampler, suv, 0.0);
  }
  return vec4<f32>(veilStandIn(scr, aspect, t), 1.0);
}

// Cloth drape at a screen point: xy = where the cloth there came from
// (offset added to scr), z = fold height for shading. Pinned at the top.
fn veilDrape(scr: vec2<f32>, t: f32, billow: f32, bass: f32, gustAmt: f32, gustAge: f32, brush: vec3<f32>,
             ring: vec4<f32>, aspect: f32) -> vec3<f32> {
  let pin = smoothstep(0.0, 0.35, scr.y);
  let sway = 0.6 * sin(scr.x * 5.0 + t * 0.9 + 2.0 * sin(scr.y * 2.3 + t * 0.31))
           + 0.4 * sin(scr.y * 8.0 - t * 1.3 + scr.x * 3.1);
  let pleat = sin(scr.x * 21.0 + 1.5 * sin(scr.y * 3.0 + t * 0.5));
  var h = ((0.004 + 0.014 * billow) * sway + 0.004 * pleat) * pin;
  h += 0.01 * billow * bass * sin(scr.x * 7.0 + t * 0.6) * pin;
  // A gust runs down from the top.
  let gy = (scr.y - gustAge * 0.9) / 0.18;
  let gustWave = exp(-gy * gy) * gustAmt;
  h += 0.03 * gustWave * sin(scr.x * 9.0 + scr.y * 12.0 - gustAge * 8.0) * pin;
  // ── Idea 2: silk tension ripples. A click throws a damped travelling ring
  // through the cloth from the point struck (ring = click uv, age, amplitude).
  if (ring.w > 0.001) {
    let rr = length((scr - ring.xy) * vec2<f32>(aspect, 1.0));
    let front = ring.z * 0.55;
    let rq = (rr - front) / 0.11;
    h += 0.014 * ring.w * exp(-rq * rq) * cos((rr - front) * 48.0) * pin;
  }
  // A held pointer pulls the silk taut: radial creases round the fingertip
  // (an integer multiple of the angle, so there is no seam).
  if (brush.z > 0.5) {
    let dd = (scr - brush.xy) * vec2<f32>(aspect, 1.0);
    let rr = length(dd);
    let crease = cos(atan2(dd.y, dd.x + 1e-5) * 9.0);
    h += 0.009 * crease * smoothstep(0.02, 0.08, rr) * exp(-rr * rr / 0.03) * pin;
  }
  var off = vec2<f32>(h, 0.25 * h);
  // The pointer brushes the lace aside.
  if (brush.z > 0.5) {
    let d = scr - brush.xy;
    off += normalize(d + vec2<f32>(1e-5, 0.0)) * 0.06 * exp(-dot(d, d) / 0.012);
  }
  return vec3<f32>(off, h + 0.003 * pleat * pin);
}

// Lace coverage at cloth coordinate `c` (aspect corrected, y down).
// Returns (coverage 0..1, jet bead mask, cell hash for the bead glint).
fn veilLace(c: vec2<f32>, hemCuvY: f32, hemBase: f32, weight: f32, pxH: f32) -> vec3<f32> {
  // ── Tulle: a fine hex net, faded to its average where cells get too small.
  let netAa = NET_SCALE * pxH;
  let lw = 0.045 + 0.04 * weight;
  let netLine = veilLine(veilHexEdge(c * NET_SCALE), lw, netAa);
  let netAvg = 1.0 - (0.5 - lw) * (0.5 - lw) * 4.0;
  let net = mix(netLine, netAvg, smoothstep(0.15, 0.45, netAa));

  // ── Motifs on a brick lattice.
  var m = c * MOTIF_SCALE;
  let row = floor(m.y);
  m.x += 0.5 * (row - 2.0 * floor(row * 0.5));
  let cell = floor(m);
  let lc = fract(m) - 0.5;
  let cellHash = veilHash(cell + vec2<f32>(3.7, 11.1));
  let mAa = MOTIF_SCALE * pxH * 1.5;
  let tw = 0.01 + 0.012 * weight;
  let small = step(0.72, cellHash);                 // some cells hold a small sprig instead
  let scale = mix(1.0, 1.6, small);
  let lp = lc * scale;
  let r = length(lp);
  let th = atan2(lp.y, lp.x) + cellHash * 6.2831853;
  // Scalloped outer ring, six filled petals with a corded edge, eyelet, bead.
  let ringR = 0.34 + 0.03 * cos(12.0 * th);
  let ring = veilLine(abs(r - ringR), tw, mAa) * (1.0 - small);
  let petalR = 0.27 * (0.55 + 0.45 * cos(6.0 * th));
  let petalFill = (1.0 - smoothstep(petalR - mAa, petalR + mAa, r)) * (0.62 + 0.18 * sin((lp.x - lp.y) * 140.0));
  let petalCord = veilLine(abs(r - petalR), tw * 1.5, mAa);
  let eyelet = 1.0 - smoothstep(0.05 - mAa, 0.05 + mAa, r);
  let eyeRing = veilLine(abs(r - 0.065), tw * 1.2, mAa);
  let bead = 1.0 - smoothstep(0.028 - mAa, 0.028 + mAa, r);
  var motif = max(max(petalFill * (1.0 - eyelet), petalCord), max(ring, eyeRing));
  motif = max(motif, bead);
  // Scroll vines along the row borders, continuous across rows.
  let gx = c.x * MOTIF_SCALE;
  let vy = 0.06 * sin(gx * 6.2831853);
  let vine = min(abs(lc.y - (0.5 + vy)), abs(lc.y - (-0.5 + vy)));
  motif = max(motif, veilLine(vine, tw * 1.3, mAa));
  let dotX = (fract(gx * 4.0) - 0.5) / (4.0 * MOTIF_SCALE) * MOTIF_SCALE;
  let picotV = veilLine(length(vec2<f32>(dotX, vine - 0.035)), 0.018, mAa);
  motif = max(motif, picotV * 0.9);

  // ── Hem border: two cords and a band of dense net above the scallops.
  let bandTop = hemBase - 0.055;
  let inBand = smoothstep(bandTop - pxH, bandTop + pxH, c.y);
  let cordAa = pxH * 1.5;
  let edgeCord = veilLine(abs(c.y - hemCuvY + 0.003), 0.0028, cordAa);
  let upperCord = veilLine(abs(c.y - bandTop), 0.002, cordAa);
  let denseNet = mix(veilLine(veilHexEdge(c * NET_SCALE * 0.5), lw * 1.6, netAa * 0.5), netAvg * 1.5, smoothstep(0.15, 0.45, netAa * 0.5));
  var lace = max(net * 0.55, motif * (1.0 - inBand));
  lace = max(lace, max(edgeCord, upperCord));
  lace = max(lace, denseNet * 0.8 * inBand);

  // Inside the veil only; picot loops hang just below each scallop.
  let inside = 1.0 - smoothstep(hemCuvY - pxH, hemCuvY + pxH, c.y);
  return vec3<f32>(clamp(lace * inside, 0.0, 1.0), bead * (1.0 - inBand) * inside, cellHash);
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
  let pxH = 1.0 / max(dimsF.y, 1.0);
  let t = u.config.x;

  let laceAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let lengthAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let billowAmt = clamp(u.zoom_params.z, 0.0, 1.0);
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
  let radii = vec2<f32>(faceR / aspect, faceR * 1.25);
  let feather = 0.03;
  let guard = faceGuardMask(scr, FaceGuard(faceC, radii, feather));

  // ── Gusts: the segment's hit at 0.7, or the newest click.
  let seg = segmentPhase(t, SEGMENT_10S, 0.0);
  let breathe = segmentBuild(seg, 0.7);
  var gustAge = (seg - 0.7) * SEGMENT_10S;
  var gustAmt = segmentDrop(seg, 0.7, SEGMENT_10S, 0.05, 1.6);
  let lastHit = dropLastHit();
  if (!guardOn && lastHit.z > 0.0) {
    let clickAge = t - lastHit.z;
    let clickAmt = dropEnvelope(clickAge, 0.05, 1.6);
    if (clickAmt > gustAmt) {
      gustAmt = clickAmt;
      gustAge = clickAge;
    }
  }
  // Idea 2: the newest click's ripple (off while the guard is on, like the gusts).
  var ring = vec4<f32>(0.0);
  if (!guardOn && lastHit.z > 0.0) {
    let ringAge = t - lastHit.z;
    ring = vec4<f32>(lastHit.xy, ringAge, dropEnvelope(ringAge, 0.02, 1.4));
  }
  let billow = clamp(billowAmt * (0.75 + 0.35 * breathe), 0.0, 1.2);
  let brush = vec3<f32>(mouse, select(0.0, 1.0, down && !guardOn));

  // ── Drape and fold shading.
  let drape = veilDrape(scr, t, billow, bass, gustAmt, gustAge, brush, ring, aspect);
  let eps = 0.004;
  let hR = veilDrape(scr + vec2<f32>(eps, 0.0), t, billow, bass, gustAmt, gustAge, brush, ring, aspect).z;
  let hL = veilDrape(scr - vec2<f32>(eps, 0.0), t, billow, bass, gustAmt, gustAge, brush, ring, aspect).z;
  let slope = clamp((hR - hL) / (2.0 * eps) * 1.5, -1.0, 1.0);
  let cuv = scr + drape.xy;
  let c = vec2<f32>(cuv.x * aspect, cuv.y);

  // ── Hem: scallops in cloth space, lifted by the gust.
  let hemBase = mix(0.3, 1.08, lengthAmt) - 0.12 * gustAmt;
  let lobe = abs(sin(cuv.x * VEIL_PI * HEM_LOBES));
  let hemY = hemBase + 0.028 * sqrt(lobe);

  let lace = veilLace(c, hemY, hemBase, laceAmt, pxH);
  // The lace shadow falls a little down and to the right on the footage.
  let shadowC = c - vec2<f32>(0.006 * aspect, 0.009);
  let shadowLace = veilLace(shadowC, hemY, hemBase, laceAmt, pxH).x;

  // Picot loops below each scallop.
  let lobeX = (floor(cuv.x * HEM_LOBES) + 0.5) / HEM_LOBES;
  let picotD = length(vec2<f32>((cuv.x - lobeX) * aspect, cuv.y - (hemBase + 0.028 + 0.009)));
  let picot = veilLine(abs(picotD - 0.006), 0.0018, pxH * 1.5);

  // Lace trim around the face opening, just outside the feather.
  var trim = 0.0;
  if (guardOn && faceR > 0.0) {
    let ed = length((scr - faceC) / radii);
    let outside = (ed - 1.0) * min(radii.x, radii.y);
    trim = veilLine(abs(outside - feather - 0.006), 0.0022, pxH * 1.5)
         + 0.7 * veilLine(abs(outside - feather - 0.013), 0.0012, pxH * 1.5);
    trim = clamp(trim, 0.0, 1.0);
  }

  let insideVeil = 1.0 - smoothstep(hemY - pxH, hemY + pxH, cuv.y);
  let coverage = clamp(max(max(lace.x, picot), trim), 0.0, 1.0);
  let opacity = coverage * (0.5 + 0.5 * laceAmt);

  // ── Compose. The footage is only darkened (sheer tulle body + lace
  // shadow); the thread sheen is the only light added, through ACES.
  let src = veilSource(scr, hasSource, aspect, t);
  let sheer = insideVeil * (0.05 + 0.2 * laceAmt);
  let shade = 1.0 - shadowLace * 0.3 * (0.4 + 0.6 * laceAmt);
  let under = src.rgb * (1.0 - sheer) * shade;
  let facing = 0.5 + 0.5 * slope;
  let threadCol = VEIL_THREAD * (0.6 + 0.8 * facing);
  let veiled = mix(under, threadCol, opacity);

  // ── Idea 3: stage-gel bleed on bass hits. The thread sheen takes the gels
  // (crimson one side, cyan the other, the split drifting) and a wash of the
  // same gel falls through the lace holes onto the footage; the lace is the
  // gobo, so the wash is cut by the thread pattern (1 - shadowLace).
  let bassHit = smoothstep(0.25, 0.75, bass);
  let gel = mix(VEIL_CRIMSON, VEIL_CYAN, smoothstep(0.25, 0.75, scr.x + 0.2 * sin(t * 0.4)));
  let gelWash = gel * bassHit * insideVeil * (1.0 - shadowLace) * 0.13 * (0.5 + 0.5 * laceAmt);
  let sheenBase = mix(VEIL_WARM, VEIL_CYAN, smoothstep(0.25, 0.85, scr.x));
  let sheenTint = mix(sheenBase, gel, bassHit * 0.75);
  let spec = pow(clamp(facing, 0.0, 1.0), 6.0);
  let sheen = sheenTint * spec * opacity * (0.12 + 0.18 * mids + 0.1 * breathe);
  let glintPulse = 0.5 + 0.5 * sin(t * 1.7 + lace.z * 40.0);
  let glint = sheenTint * lace.y * (0.25 + 0.9 * treble * glintPulse + 0.6 * spec);
  // ── Idea 1: backlight laser rim along the filaments. A cyan laser sheet
  // sweeps slowly behind the veil; a thread's lit edge is the lace coverage
  // minus the same lace one shadow-offset away (no extra lace sample), and
  // the rim is bright where the sheet crosses it. On the drop the rim flares
  // down the veil on the gust front, so the segment hit and a click flash the
  // filaments as the hem lifts.
  let rimEdge = clamp(lace.x - shadowLace, 0.0, 1.0);
  let beamAng = 0.55 + 0.35 * sin(t * 0.29);
  let beamN = vec2<f32>(cos(beamAng), sin(beamAng));
  let bd = dot((scr - vec2<f32>(0.5)) * vec2<f32>(aspect, 1.0), beamN) - 0.35 * sin(t * 0.21);
  let bq = bd / (0.09 + 0.1 * gustAmt);
  let beam = exp(-bq * bq);
  let flareY = (scr.y - gustAge * 0.9) / 0.18;
  let flare = exp(-flareY * flareY) * gustAmt;
  let beamCol = mix(VEIL_CYAN, vec3<f32>(1.0), 0.35 * beam * beam);
  let rimLight = beamCol * rimEdge * (0.5 * beam + 1.4 * flare) * (0.5 + 0.5 * laceAmt);

  var emissive = sheen + glint + rimLight + gelWash;
  emissive = min(emissive, vec3<f32>(8.0));
  let light = veilAces(emissive);
  let lit = veiled + light * (vec3<f32>(1.0) - veiled);

  // Face guard: the source, exactly, inside the ellipse.
  let outRgb = mix(src.rgb, lit, guard);
  let alpha = clamp(max(src.a, opacity * guard), 0.0, 1.0);
  let outColor = vec4<f32>(outRgb, alpha);
  textureStore(writeTexture, coord, outColor);
  let srcL = veilLuma(src.rgb);
  textureStore(writeDepthTexture, coord, vec4<f32>(clamp(mix(0.3 + 0.3 * srcL, 0.85, opacity * guard), 0.0, 1.0), 0.0, 0.0, 0.0));

  var stored = outColor;
  if (coord.x == 0 && coord.y == 0) {
    stored = vec4<f32>(0.0, 0.0, faceC);
  }
  textureStore(dataTextureA, coord, stored);
}
