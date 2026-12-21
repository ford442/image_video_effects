// ═══════════════════════════════════════════════════════════════════
//  Bauble Reflection Wall
//  Category: generative
//  Features: hybrid, audio-reactive, mouse-driven, click-reactive, temporal, upgraded-rgba
//  Complexity: High
//  Created: 2026-12-13
//  Upgraded: 2026-12-20
//  By: Claude Opus 5.5 (Christmas + Weeks on Fire shader day)
//  Ideas: staggered wall of hanging glass baubles; each one a convex
//         mirror holding its own fisheye of the picture; silvered vs
//         tinted glass with a Fresnel rim that shows the wall behind;
//         glitter bands, dots and stripes that turn with the swing;
//         pendulum swing that the pointer and clicks push around;
//         aurora thin-film glaze on about one ball in four (§12.2F, view
//         cosine + swing-rotated film thickness); rims that pick up the
//         neighbouring balls' tints; fairy-light bokeh glints that slide
//         with the swing; harmonic shimmer along the rows (§12.9K, mids
//         fundamental, treble octave)
//  A packing: display RGBA (not read back)
// ═══════════════════════════════════════════════════════════════════
//
//  Hybrid. A staggered wall of Christmas baubles hangs on short threads
//  in front of the picture. Every bauble is a convex mirror, so each
//  holds a small upright fisheye of the picture, seen from its own place
//  on the wall. Silvered baubles mirror it almost clean; tinted ones
//  colour it; frosted ones barely reflect. Near the rim the reflection
//  gives way to the wall behind, and a window glint and a warm fire
//  glint sit on every ball. Behind them the picture is dimmed and takes
//  their soft shadows and coloured bounce light.
//
//  Sliders:
//    p1 Baubles   how many: a few big ones at 0, a dense wall at 1
//    p2 Mirror    tinted glass at 0, mostly silvered mirrors at 1
//    p3 Swing     how far they swing on their threads
//    p4 Glitter   glitter bands, dots and stripes, and their sparkle
//
//  Pointer: hovering nudges the baubles near it, holding pushes them
//  away. A click sends a knock through the wall from that point. Audio:
//  bass bounces them on their threads, mids add a second swing, treble
//  sparkles the glitter. Every audio term is a bounded offset.
//
//  Second pass (2026-12-20). About one ball in four wears the iridescent
//  aurora coat (silvered coat only, so it follows Mirror): thin-film
//  colour that slides as the ball swings. A mirror in a wall of mirrors
//  shows its neighbours at the rim, so each rim takes the tint of the ball
//  beside it. Fairy lights in the room show as small coloured points with
//  a soft bokeh on every ball (scaled by Glitter, lifted by treble). The
//  wall also rings: a shimmer runs along each row, its fundamental at the
//  mids level and its octave at the treble level, zero in silence.
//
//  Screen space below is `scr` (y = 0 at the top). With a picture bound
//  this is the storage uv; with no picture (generator stage, row 0 shown
//  at the bottom) it is flipped, and a lamp-lit living room with a tree,
//  a window and a fireplace is what the baubles reflect, in front of a
//  velvet backdrop. The picture is never tone-mapped; only the glints
//  go through ACES.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TAU: f32 = 6.2831853;
const KEY_LIGHT = vec3<f32>(-0.42, -0.62, 0.66);   // window, upper left (y down)
const FIRE_LIGHT = vec3<f32>(0.55, 0.5, 0.67);     // fireplace, lower right

fn bwHash(p: vec2<f32>) -> f32 {
  var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
  p3 += dot(p3, p3.yzx + 33.33);
  return fract((p3.x + p3.y) * p3.z);
}

fn bwLuma(c: vec3<f32>) -> f32 {
  return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722));
}

fn bwAces(x: vec3<f32>) -> vec3<f32> {
  let c = max(x, vec3<f32>(0.0));
  return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn rot2(v: vec2<f32>, a: f32) -> vec2<f32> {
  let c = cos(a);
  let s = sin(a);
  return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

// Thin-film reflectance per channel (650 / 550 / 450 nm) for a film of
// index 1.33 and thickness `thicknessNm`, seen at view cosine `cosT`.
fn thinFilm(cosT: f32, thicknessNm: f32) -> vec3<f32> {
  let lam = vec3<f32>(650.0, 550.0, 450.0);
  let delta = (4.0 * 3.14159265 * 1.33 * thicknessNm * max(cosT, 0.05)) / lam;
  let c = cos(delta * 0.5);
  return c * c;
}

fn baubleTint(h: f32) -> vec3<f32> {
  let k = i32(floor(h * 7.0));
  switch k {
    case 0: { return vec3<f32>(0.78, 0.05, 0.06); }    // red
    case 1: { return vec3<f32>(0.95, 0.66, 0.2); }     // gold
    case 2: { return vec3<f32>(0.05, 0.48, 0.2); }     // emerald
    case 3: { return vec3<f32>(0.08, 0.2, 0.78); }     // royal blue
    case 4: { return vec3<f32>(0.82, 0.84, 0.88); }    // silver
    case 5: { return vec3<f32>(0.72, 0.08, 0.45); }    // magenta
    default: { return vec3<f32>(0.85, 0.42, 0.22); }   // copper
  }
}

// Stand-in room for the reflections: lamp-lit walls, a window on the
// left, a tree with lights on the right, a fireplace low in the middle.
fn roomFallback(scr: vec2<f32>, t: f32) -> vec3<f32> {
  let x = scr.x;
  let y = scr.y;
  var col = mix(vec3<f32>(0.22, 0.1, 0.06), vec3<f32>(0.07, 0.03, 0.03), y);
  // window
  let win = smoothstep(0.012, 0.0, max(abs(x - 0.2) - 0.11, abs(y - 0.3) - 0.16));
  let bars = smoothstep(0.006, 0.0, min(abs(x - 0.2), abs(y - 0.3)));
  col = mix(col, vec3<f32>(0.25, 0.4, 0.75), win * (1.0 - bars * 0.8));
  // tree
  let ty = clamp((y - 0.25) / 0.6, 0.0, 1.0);
  let tree = smoothstep(0.01, 0.0, abs(x - 0.76) - ty * 0.17) * step(0.25, y) * step(y, 0.88);
  col = mix(col, vec3<f32>(0.02, 0.16, 0.06), tree);
  let lc = floor(vec2<f32>(x * 40.0, y * 30.0));
  let lh = bwHash(lc);
  let lf = fract(vec2<f32>(x * 40.0, y * 30.0)) - 0.5;
  let bulb = smoothstep(0.32, 0.12, length(lf)) * step(0.8, lh) * tree;
  let blink = 0.6 + 0.4 * sin(t * (1.0 + lh * 2.0) + lh * TAU);
  col += (0.55 + 0.45 * cos(TAU * (lh * 3.0 + vec3<f32>(0.0, 0.33, 0.67)))) * bulb * blink;
  // fireplace
  let fireBox = smoothstep(0.01, 0.0, max(abs(x - 0.45) - 0.14, abs(y - 0.86) - 0.08));
  let flick = 0.8 + 0.2 * sin(t * 6.0 + x * 20.0) * sin(t * 3.7);
  col = mix(col, vec3<f32>(1.0, 0.45, 0.12) * flick, fireBox);
  col += vec3<f32>(0.35, 0.15, 0.04) * exp(-length(vec2<f32>(x - 0.45, y - 0.86)) * 4.0) * flick;
  return clamp(col, vec3<f32>(0.0), vec3<f32>(1.0));
}

// Velvet backdrop behind the baubles when no picture is bound.
fn velvet(p: vec2<f32>, t: f32) -> vec3<f32> {
  let fold = 0.6 + 0.4 * sin(p.x * 13.0 + sin(p.y * 2.7 + p.x * 1.3) * 1.6);
  var col = vec3<f32>(0.13, 0.02, 0.04) * fold;
  let g = p * 9.0;
  let c = floor(g);
  let h = bwHash(c + vec2<f32>(3.0, 9.0));
  let f = fract(g) - 0.5;
  let bok = exp(-dot(f, f) * 30.0) * step(0.86, h) * (0.6 + 0.4 * sin(t * 0.7 + h * TAU));
  col += vec3<f32>(0.5, 0.35, 0.12) * bok * 0.35;
  return col;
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
  let px = 1.0 / max(dimsF.y, 1.0);

  let countAmt = clamp(u.zoom_params.x, 0.0, 1.0);
  let mirrorAmt = clamp(u.zoom_params.y, 0.0, 1.0);
  let swingAmt = clamp(u.zoom_params.z, 0.0, 1.0);
  let glitterAmt = clamp(u.zoom_params.w, 0.0, 1.0);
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
  let p = scr * vec2<f32>(aspect, 1.0);
  let mp = mouse * vec2<f32>(aspect, 1.0);

  var src = vec4<f32>(0.0, 0.0, 0.0, 1.0);
  var backdrop = velvet(p, t);
  if (hasSource) {
    src = textureSampleLevel(readTexture, u_sampler, scr, 0.0);
    backdrop = src.rgb;
  }

  let cs = mix(0.34, 0.13, countAmt);          // cell size (screen heights)
  let nRip = min(u32(u.config.y), 50u);

  var col = vec3<f32>(0.0);
  var cov = 0.0;
  var frontZ = -1.0;
  var emissive = vec3<f32>(0.0);
  var shadow = 0.0;
  var bounce = vec3<f32>(0.0);
  var depthBall = 0.0;

  let rowBase = floor(p.y / cs);
  for (var dy = -1; dy <= 0; dy++) {
    let row = rowBase + f32(dy);
    let odd = fract(row * 0.5) * 2.0;
    let colBase = floor(p.x / cs - 0.5 * odd);
    for (var dx = -1; dx <= 1; dx++) {
      let cl = colBase + f32(dx);
      let id = vec2<f32>(cl, row);
      let h1 = bwHash(id + vec2<f32>(0.1, 0.3));
      let h2 = bwHash(id + vec2<f32>(5.2, 1.7));
      let h3 = bwHash(id + vec2<f32>(9.4, 7.1));
      let h4 = bwHash(id + vec2<f32>(2.8, 4.6));
      let h5 = bwHash(id + vec2<f32>(6.3, 8.8));
      let h6 = bwHash(id + vec2<f32>(4.4, 2.2));

      let pivot = vec2<f32>((cl + 0.5 + 0.5 * odd) * cs, row * cs + 0.02 * cs);
      let r = cs * (0.27 + 0.1 * h2);
      let thread = cs * (0.12 + 0.3 * h1) * (1.0 + 0.12 * bass);
      let capH = 0.16 * r;
      let reachLen = thread + capH + r;

      // Swing: a pendulum, a second mids swing, the pointer, and clicks.
      let omega = 1.1 + 0.7 * h3;
      var theta = (0.03 + 0.28 * swingAmt) * sin(t * omega + h4 * TAU)
                + 0.12 * mids * sin(t * omega * 1.31 + h5 * TAU);
      let rest = pivot + vec2<f32>(0.0, reachLen);
      let toPtr = rest - mp;
      let near = exp(-dot(toPtr, toPtr) / max(2.0 * cs * cs, 1e-4));
      theta += sign(toPtr.x) * near * select(0.1, 0.45, down);
      for (var i = 0u; i < nRip; i++) {
        let rp = u.ripples[i];
        if (rp.z <= 0.0) {
          continue;
        }
        let age = t - rp.z;
        if (age < 0.0 || age > 3.5) {
          continue;
        }
        let dr = rest - rp.xy * vec2<f32>(aspect, 1.0);
        let dist = length(dr);
        // The knock travels outward, then rings down.
        let arrive = smoothstep(dist * 1.2, dist * 1.2 + 0.08, age);
        theta += sign(dr.x) * arrive * exp(-age * 1.3) * sin((age - dist * 1.2) * 6.5) * exp(-dist * 3.0) * 0.5;
      }
      // Keep the swing inside the neighbour search.
      theta = clamp(theta, -0.6, 0.6);
      let dir = vec2<f32>(sin(theta), cos(theta));
      let perp = vec2<f32>(dir.y, -dir.x);
      let capTop = pivot + dir * thread;
      let centre = pivot + dir * (thread + capH + r * 0.95);
      let z = 0.5 + 0.5 * h6;

      // Soft shadow and coloured bounce on the wall behind.
      let tint = baubleTint(h5);
      let sh = (p - centre - vec2<f32>(0.18, 0.22) * r) / r;
      shadow = max(shadow, smoothstep(1.35, 0.75, length(sh)));
      bounce += tint * exp(-length(p - centre) / r * 1.6) * 0.05;

      // ── Thread and cap.
      let rel = p - pivot;
      let along = dot(rel, dir);
      let across = dot(rel, perp);
      let threadW = max(0.0007, px * 0.6);
      let threadCov = smoothstep(threadW + px, threadW, abs(across))
                    * step(0.0, along) * step(along, thread);
      let capRel = p - capTop;
      let capA = dot(capRel, dir);
      let capX = dot(capRel, perp);
      let capW = 0.3 * r * (0.85 + 0.15 * clamp(capA / capH, 0.0, 1.0));
      let capCov = smoothstep(capW + px, capW - px, abs(capX))
                 * smoothstep(-px, px, capA) * smoothstep(capH + px, capH - px, capA);
      let loopD = abs(length(capRel + dir * 0.06 * r) - 0.06 * r);
      let loopCov = smoothstep(0.018 * r + px, 0.018 * r, loopD) * step(capA, 0.0);
      let capShade = 0.55 + 0.45 * sin(capX / max(capW, 1e-4) * 9.0);
      let capCol = vec3<f32>(0.85, 0.66, 0.3) * (0.35 + 0.5 * capShade);
      let hardCov = max(capCov, loopCov);

      // ── The ball.
      let q = (p - centre) / r;
      let rq = length(q);
      let ballCov = smoothstep(1.0, 1.0 - 1.5 * px / r, rq);

      var piece = vec3<f32>(0.0);
      var pieceCov = 0.0;
      var pieceEm = vec3<f32>(0.0);
      if (ballCov > 0.001) {
        let d2 = min(dot(q, q), 1.0);
        let nz = sqrt(max(1.0 - d2, 0.0));
        let nrm = vec3<f32>(q.x, q.y, nz);
        let qr = rot2(q, -theta);
        let refl = vec3<f32>(2.0 * nz * nrm.x, 2.0 * nz * nrm.y, 2.0 * nz * nz - 1.0);
        // Sphere map of the reflected direction, nudged by where the ball hangs.
        let m = 2.0 * sqrt(refl.x * refl.x + refl.y * refl.y + (refl.z + 1.0) * (refl.z + 1.0));
        let off = refl.xy / max(m, 1e-3);
        let cScr = centre / vec2<f32>(aspect, 1.0);
        let envScr = clamp(vec2<f32>(0.5) + off * 0.95 + (cScr - 0.5) * 0.3, vec2<f32>(0.0), vec2<f32>(1.0));
        var env = roomFallback(envScr, t);
        if (hasSource) {
          env = textureSampleLevel(readTexture, u_sampler, envScr, 0.0).rgb;
        }
        // The rim reflects the wall behind the ball.
        env = mix(env, backdrop * 0.8, smoothstep(0.78, 1.0, rq));

        let fres = 0.25 + 0.75 * pow(1.0 - nz, 3.0);
        let silver = clamp(mirrorAmt * 1.3 - 0.15 + (h4 - 0.5) * 0.5, 0.0, 1.0);

        // ── Idea 2: neighbour inter-reflection. A convex mirror in a wall of
        // mirrors shows the balls beside it at the rim: blend the tints of the
        // six lattice neighbours (left, right and the two above and below,
        // which sit half a cell across because of the brick offset) by how
        // closely each lies along the reflected ray. The weights are smooth
        // in angle, so there are no seams. The outer rim stays the wall.
        let rl = length(refl.xy);
        let nbrW = smoothstep(0.35, 0.8, rl) * smoothstep(0.42, 0.7, rq)
                 * (1.0 - smoothstep(0.84, 1.0, rq)) * (0.3 + 0.5 * silver);
        if (nbrW > 0.002) {
          let rd = refl.xy / max(rl, 1e-4);
          let dxl = select(-1.0, 0.0, odd > 0.5);
          var nsum = vec3<f32>(0.0);
          var wsum = 0.0;
          for (var k = 0; k < 6; k++) {
            // directions: right, down-right, down-left, left, up-left, up-right
            var dirv = vec2<f32>(1.0, 0.0);
            var off = vec2<f32>(1.0, 0.0);
            if (k == 1) { dirv = vec2<f32>(0.447, 0.894); off = vec2<f32>(dxl + 1.0, 1.0); }
            if (k == 2) { dirv = vec2<f32>(-0.447, 0.894); off = vec2<f32>(dxl, 1.0); }
            if (k == 3) { dirv = vec2<f32>(-1.0, 0.0); off = vec2<f32>(-1.0, 0.0); }
            if (k == 4) { dirv = vec2<f32>(-0.447, -0.894); off = vec2<f32>(dxl, -1.0); }
            if (k == 5) { dirv = vec2<f32>(0.447, -0.894); off = vec2<f32>(dxl + 1.0, -1.0); }
            let a = max(dot(rd, dirv), 0.0);
            let w = a * a * a;
            nsum += baubleTint(bwHash(id + off + vec2<f32>(6.3, 8.8))) * w;
            wsum += w;
          }
          env = mix(env, nsum / max(wsum, 1e-3) * 0.5 + vec3<f32>(0.05), nbrW * 0.6);
        }

        // ── Idea 4: harmonic shimmer along the rows. The mids ring the
        // fundamental (broad, one lobe per few balls), the treble rings the
        // octave (finer, brighter); rows alternate direction. Constant phase
        // rate, audio only sets the amplitude, so there is no jump and no
        // change in silence.
        let rowDir = 1.0 - 2.0 * odd;
        let ph = TAU * (id.x * 0.17 + rowDir * t * 0.4 + id.y * 0.29);
        let fund = 0.5 + 0.5 * cos(ph);
        let oct = 0.5 + 0.5 * cos(2.0 * ph + 1.3);
        let shim = fund * fund * fund * mids * 0.9 + pow(oct, 6.0) * treble * 1.1;
        env = env * (1.0 + 0.8 * shim);
        pieceEm += tint * (0.4 + 0.6 * env) * shim * 0.3 * (0.4 + 0.6 * fres) * ballCov;
        let glassCol = tint * 0.1 + env * tint * 1.4 * (0.4 + 0.6 * fres);
        let mirrorCol = env * mix(vec3<f32>(0.92), tint * 1.1, 0.2) * (0.8 + 0.2 * fres);
        var ball = mix(glassCol, mirrorCol, silver);
        let lambert = max(dot(nrm, normalize(KEY_LIGHT)), 0.0);
        let frosted = step(h3, 0.18) * (1.0 - mirrorAmt * 0.6);
        ball = mix(ball, tint * (0.18 + 0.7 * lambert) + env * 0.08, frosted);

        // ── Idea 1: aurora thin-film glaze. The iridescent AB coat: about one
        // ball in four, silvered coat only (so it follows Mirror), never on a
        // frosted ball. Interference colour from the view cosine nz; the film
        // thickness flows across the swing-rotated frame qr, so the hue slides
        // as the ball turns on its thread. Stronger toward the rim (grazing).
        let h7 = bwHash(id + vec2<f32>(1.9, 6.1));
        let aurora = step(0.74, h7) * smoothstep(0.15, 0.6, mirrorAmt) * (1.0 - frosted);
        if (aurora > 0.001) {
          let thick = 360.0 + 170.0 * sin(qr.y * 2.3 + qr.x * 1.4 + t * 0.3 + h7 * TAU);
          let film = thinFilm(nz, thick);
          ball = mix(ball, env * (0.3 + 1.15 * film), aurora * 0.6 * (0.35 + 0.65 * (1.0 - nz)));
        }

        // Decoration turns with the swing: band, dots, or stripes.
        let deco = h1 * 3.0;
        if (glitterAmt > 0.001) {
          let gc = floor(qr * 42.0);
          let gh = bwHash(gc + id * 17.0);
          let tw = pow(0.5 + 0.5 * sin(t * (2.0 + 3.0 * gh) + gh * TAU), 10.0);
          let gold = mix(vec3<f32>(1.0, 0.82, 0.4), vec3<f32>(0.95, 0.95, 1.0), step(0.5, h2));
          var mark = 0.0;
          if (deco < 1.4) {
            let b0 = (h3 - 0.5) * 0.5;
            mark = smoothstep(0.14, 0.1, abs(qr.y - b0));
          } else if (deco < 2.2) {
            let dc = fract(qr * 5.0) - 0.5;
            mark = smoothstep(0.2, 0.12, length(dc));
          } else {
            let lat = sqrt(max(1.0 - qr.y * qr.y, 1e-4));
            let lon = asin(clamp(qr.x / lat, -1.0, 1.0));
            mark = smoothstep(0.12, 0.06, abs(fract(lon * 1.9) - 0.5)) * 0.9;
          }
          mark *= glitterAmt;
          ball = mix(ball, gold * (0.3 + 0.5 * lambert), mark * 0.85);
          pieceEm += gold * tw * step(0.55, gh) * mark * ballCov * (0.8 + 2.0 * treble) * nz;
        }

        // Window glint and warm fire glint.
        let key = pow(max(dot(refl, normalize(KEY_LIGHT)), 0.0), 90.0);
        let fire = pow(max(dot(refl, normalize(FIRE_LIGHT)), 0.0), 30.0);
        let gloss = 1.0 - frosted * 0.8;
        pieceEm += (vec3<f32>(1.0, 0.97, 0.9) * key * 3.2 + vec3<f32>(1.0, 0.55, 0.25) * fire * 0.7)
                  * gloss * ballCov * (1.0 + 0.6 * bass);
        // ── Idea 3: fairy-light bokeh glints. A string of fairy lights in the
        // room shows as small coloured points with a soft bokeh on every ball.
        // Positions are hashed in reflected-direction space, offset by where
        // the ball hangs (so they slide as it swings), twinkle with time and
        // treble, and scale with Glitter.
        if (glitterAmt > 0.001) {
          let fg = (refl.xy + (cScr - vec2<f32>(0.5)) * 0.6) * 2.2 + vec2<f32>(h5, h6) * 11.0;
          let fc = floor(fg);
          let fh = bwHash(fc + vec2<f32>(21.3, 5.7));
          let fh2 = bwHash(fc + vec2<f32>(3.1, 17.9));
          let fd = length(fract(fg) - (vec2<f32>(0.5) + (vec2<f32>(fh, fh2) - 0.5) * 0.3));
          let fon = step(0.7, fh);
          let fcol = 0.6 + 0.4 * cos(TAU * (fh2 + vec3<f32>(0.0, 0.33, 0.67)));
          let ftw = 0.55 + 0.45 * sin(t * (1.3 + 1.7 * fh2) + fh * TAU);
          let fglint = exp(-fd * fd * 140.0) * 3.0 + exp(-fd * fd * 24.0) * 0.4;
          pieceEm += fcol * fglint * fon * ftw * (0.45 + 1.1 * treble) * glitterAmt
                   * gloss * ballCov * nz;
        }
        piece = ball;
        pieceCov = ballCov;
      }
      // Thread and cap sit with their ball (the cap over the ball's top).
      piece = mix(piece, capCol, hardCov);
      pieceCov = max(pieceCov, hardCov);
      piece = mix(piece, vec3<f32>(0.55, 0.12, 0.1), threadCov * (1.0 - pieceCov));
      pieceCov = max(pieceCov, threadCov);

      if (pieceCov > 0.001) {
        if (z > frontZ) {
          col = mix(col, piece, pieceCov);
          emissive = mix(emissive, pieceEm, pieceCov);
          frontZ = z;
          depthBall = 0.5 + 0.4 * z;
        } else {
          col = mix(piece, col, cov);
          emissive = mix(pieceEm, emissive, cov);
        }
        cov = max(cov, pieceCov);
      }
    }
  }

  // ── Wall behind: the picture, dimmed, with shadows and bounce light.
  let wall = clamp(backdrop * (0.62 - 0.32 * shadow) + bounce * (0.5 + 0.5 * bwLuma(backdrop)),
                   vec3<f32>(0.0), vec3<f32>(1.0));
  let base = mix(wall, clamp(col, vec3<f32>(0.0), vec3<f32>(1.0)), cov);
  emissive = min(emissive, vec3<f32>(8.0));
  let light = bwAces(emissive);
  let lit = base + light * (vec3<f32>(1.0) - base);

  let alpha = clamp(max(src.a, cov), 0.0, 1.0);
  let outColor = vec4<f32>(lit, alpha);
  textureStore(writeTexture, coord, outColor);
  let depth = clamp(mix(0.15 + 0.1 * bwLuma(backdrop), depthBall, cov), 0.0, 1.0);
  textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
  textureStore(dataTextureA, coord, outColor);
}
