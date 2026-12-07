// ═══════════════════════════════════════════════════════════════════
//  Impasto Swirl
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-10-27, 2026-12-06, 2026-12-07
//  Ideas: knife ridge from stored thickness; lip bead at the brush edge; linen weave showing through thin paint (the Canvas Texture slider); cast shadow of raised paint on the canvas; Kubelka-Munk pigment mix in the smudge (§12.9H). REPAIR: the stored paint carried the display grade, the canvas multiplier, the ridge shading and the specular, and C fed all of it back, so the whole canvas drifted to neon primaries within about 300 frames (now stored ungraded); the swirl rotates in aspect-corrected space (it sheared horizontally on wide frames); texel-centre uv; (2026-12-07) dry-brush tooth catch (an unloaded knife only catches on the tops of the weave: the stir, the deposit and the rim bead break up and paint builds only as high as the tooth allows; the Canvas Texture slider is the tooth depth, 0 = HEAD; a bass hit presses the paint into the valleys); craquelure in thick paint (Voronoi cell walls, §12.9G; fades as the film relaxes; display only). Audio (plasma): bass = knife pressure (brush radius, deposit, presses paint into the weave); mid = hand speed (swirl gain); treble = wet glint on the specular
//  A packing: linear paint RGB (ungraded) + thickness in A.a. ACES on the display write only. Unchanged: the 2026-12-07 terms only gate how much of HEAD's mix / deposit lands, or shade the display after the paint is stored.
// ═══════════════════════════════════════════════════════════════════
//  The catalog body is a wet swirl: the pointer drags history around the
//  brush, paint thickens under the knife, and the stroke dries back to the
//  photo. The file on main had been replaced by an unrelated stipple; this
//  puts the oil-paint path back; the ideas named above are marked in the code.

#include "_prelude.wgsl"

fn canvasTexture(uv: vec2<f32>) -> f32 {
  let noise = fract(sin(dot(uv * 200.0, vec2<f32>(12.9898, 78.233))) * 43758.5453);
  return 0.9 + 0.1 * noise;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// _std_hash.wgsl, verbatim (pcg2d, u32ToUnit, hashCell22): the craquelure cell points.
fn pcg2d(v_in: vec2<u32>) -> vec2<u32> {
  var v = v_in * 1664525u + 1013904223u;
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  v.x += v.y * 1664525u;
  v.y += v.x * 1664525u;
  v = v ^ (v >> vec2<u32>(16u));
  return v;
}
fn u32ToUnit(x: u32) -> f32 {
  return f32(x >> 8u) * (1.0 / 16777216.0);
}
fn hashCell22(c: vec2<i32>) -> vec2<f32> {
  let h = pcg2d(bitcast<vec2<u32>>(c));
  return vec2<f32>(u32ToUnit(h.x), u32ToUnit(h.y));
}

fn loadC(c: vec2<i32>, dims: vec2<i32>) -> vec4<f32> {
  let hi = dims - vec2<i32>(1);
  return textureLoad(dataTextureC, clamp(c, vec2<i32>(0), hi), 0);
}

// Kubelka-Munk (§12.9.1 H): reflectance <-> K/S, so two pigments mix the way paint does.
fn kmAbsorb(r: vec3<f32>) -> vec3<f32> {
  let rc = clamp(r, vec3<f32>(0.02), vec3<f32>(0.98));
  return (1.0 - rc) * (1.0 - rc) / (2.0 * rc);
}
fn kmReflect(ks: vec3<f32>) -> vec3<f32> { return 1.0 + ks - sqrt(ks * ks + 2.0 * ks); }

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
  let dims = vec2<i32>(textureDimensions(writeTexture));
  if (global_id.x >= u32(dims.x) || global_id.y >= u32(dims.y)) {
    return;
  }
  let coord = vec2<i32>(global_id.xy);
  let resolution = vec2<f32>(dims);
  let uv = (vec2<f32>(coord) + 0.5) / resolution; // REPAIR: texel centre
  let mousePos = u.zoom_config.yz;

  // Audio (plasma): bounded multipliers on terms the file already has; silence is HEAD.
  // bass = knife pressure, mid = hand speed, treble = wet glint.
  let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
  let mid = clamp(plasmaBuffer[0].y, 0.0, 1.0);
  let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
  let pressure = 1.0 + 0.6 * bass;

  let brushSize = (u.zoom_params.x * 0.1 + 0.01) * (1.0 + 0.3 * bass);
  let smudgeStrength = u.zoom_params.y;
  let drySpeed = u.zoom_params.z * 0.1 + 0.001;
  let paintLoad = u.zoom_params.w;
  let paintDeposit = paintLoad * pressure; // the knife leans in on a bass hit; the weave display below keeps the raw slider

  let aspect = resolution.x / max(resolution.y, 1.0);
  let dVec = uv - mousePos;
  let dAsp = vec2<f32>(dVec.x * aspect, dVec.y); // screen-isotropic offset from the knife
  let dist = length(dAsp);
  let brushMask = smoothstep(brushSize, brushSize * 0.5, dist);

  // The weave's thread-height field. Idea 3 shows it through thin paint (display, below); Idea 7 uses it as
  // the tooth the knife catches on, so it is computed once, here, before the mix.
  let weaveRate = clamp(resolution.y * 0.25, 56.0, 140.0); // threads per frame height
  let wp = vec2<f32>(uv.x * aspect, uv.y) * weaveRate;
  let wc = floor(wp);
  let wf = fract(wp);
  let warpOver = fract((wc.x + wc.y) * 0.5) * 2.0;
  let threadRise = mix(sin(3.14159265 * wf.y), sin(3.14159265 * wf.x), warpOver);

  // ── Idea 7: dry-brush tooth catch. A knife that is not fully loaded skates over the canvas and only
  // catches on the tops of the weave threads; paint skips the valleys. The loaded core of the stroke is
  // HEAD (catch = 1); the fringe breaks up on the weave. A bass hit leans the knife in and presses the
  // paint into the valleys (up to 70 % loaded), a gap between hits lets it skate. It only ever scales
  // how much of HEAD's mix / deposit lands (<= 1), so nothing it does can feed back above HEAD.
  // The Canvas Texture slider is the depth of the tooth: 0 is HEAD (everything catches), a coarser canvas skips more.
  let skipAmt = clamp(paintLoad * 3.0, 0.0, 1.0);
  let loaded = max(smoothstep(0.6, 1.0, brushMask) * (1.0 - 0.6 * skipAmt), 0.7 * bass);
  let tooth0 = smoothstep(0.55, 0.9, threadRise);
  let tooth = mix(1.0, tooth0, skipAmt);
  let catchP = mix(tooth, 1.0, loaded);
  // Where the knife is not fully loaded, paint also builds up only as high as the weave lets it: the thread
  // tops reach full thickness, the valleys stop short (cap 0.55 at the deepest valley, full skip), so the
  // stroke edge carries the canvas tooth as relief that the knife ridge and cast shadow then light.
  // A cap on the deposit only: thickness already above it is never reduced.
  let tooCap = mix(1.0, 0.55 + 0.45 * tooth0, skipAmt * (1.0 - loaded));

  let currentFrame = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
  let historyFrame = loadC(coord, dims);

  let prev_thickness = historyFrame.a;
  var finalColor = currentFrame;
  var paint_thickness = prev_thickness;

  if (historyFrame.a == 0.0) {
    finalColor = currentFrame;
    paint_thickness = 0.5;
  } else {
    if (brushMask > 0.0) {
      // REPAIR: rotate around the knife in aspect-corrected space, then map back to uv.
      // mid = hand speed: the same turn of the knife, driven a little harder on a mid hit (<= x1.5).
      let swirl = vec2<f32>(dAsp.y, -dAsp.x) * smudgeStrength * 2.0 * (1.0 + 0.5 * mid);
      let rotUV = clamp(uv + vec2<f32>(swirl.x / aspect, swirl.y), vec2<f32>(0.0), vec2<f32>(1.0));
      let rotCoord = clamp(vec2<i32>(rotUV * resolution), vec2<i32>(0), dims - vec2<i32>(1));
      let mixedSample = loadC(rotCoord, dims);
      // ── Idea 5: Kubelka-Munk pigment mix (§12.9H). Oil mixes subtractively: sky stirred into a
      // warm horizon stays a colour instead of going grey. The clamp round-trip is subtracted so a
      // zero mix is exactly the photo.
      let sw = smudgeStrength * brushMask * catchP;
      let ksPhoto = kmAbsorb(currentFrame.rgb);
      let ksPaint = kmAbsorb(mixedSample.rgb);
      let kmMixed = currentFrame.rgb + kmReflect(mix(ksPhoto, ksPaint, sw)) - kmReflect(ksPhoto);
      finalColor = vec4<f32>(kmMixed, currentFrame.a);
      let added_thickness = brushMask * paintDeposit * 0.5 * catchP;
      paint_thickness = min(min(1.0, paint_thickness + added_thickness), max(tooCap, paint_thickness));
    } else {
      finalColor = vec4<f32>(mix(historyFrame.rgb, currentFrame.rgb, drySpeed), currentFrame.a);
      paint_thickness = mix(paint_thickness, 0.7, drySpeed * 0.1);
    }
  }

  // ── Idea: lip bead. Paint piles where the knife is halfway on, halfway off.
  let lip = brushMask * (1.0 - brushMask) * 4.0;
  // Idea 7 (cont.): the rim bead breaks on the tooth too: an unloaded knife piles it only on the thread tops.
  paint_thickness = min(min(1.0, paint_thickness + lip * paintDeposit * 0.45 * catchP), max(tooCap, paint_thickness));

  // REPAIR: this is the paint as stored. Everything below is display shading and is never written to A.
  let paintStored = finalColor.rgb;

  let canvas = canvasTexture(uv);
  finalColor = vec4<f32>(mix(finalColor.rgb, finalColor.rgb * (0.9 + 0.2 * canvas), 0.3), finalColor.a);

  var paint_alpha = mix(0.3, 0.95, paint_thickness * paint_thickness);
  let wet_factor = clamp(1.0 - drySpeed * 5.0, 0.0, 1.0);
  paint_alpha = mix(paint_alpha * 0.85, paint_alpha, wet_factor);
  paint_alpha = paint_alpha * mix(0.9, 1.0, canvas);
  let edge_thinning = smoothstep(0.0, 0.8, brushMask);
  let onLip = brushMask * (1.0 - step(0.8, brushMask));
  paint_alpha = paint_alpha * mix(1.0, mix(0.6, 1.0, edge_thinning), onLip);

  let thickness_saturation = mix(0.85, 1.15, paint_thickness);
  let thickness_value = mix(1.1, 0.9, paint_thickness);
  let luminance = dot(finalColor.rgb, vec3<f32>(0.299, 0.587, 0.114));
  let chroma = finalColor.rgb - vec3<f32>(luminance);
  var rgb = (vec3<f32>(luminance) + chroma * thickness_saturation) * thickness_value;

  // ── Idea 3: linen weave through thin paint. A plain over-under weave (the thread that rides on
  // top alternates by cell) lights the ground; thin paint lets it show, thick paint buries it.
  // The Canvas Texture slider sets how strongly; it still sets the deposit under the knife too.
  // (the weave's threadRise field is computed above, before the mix)
  let weaveShows = 1.0 - smoothstep(0.65, 1.0, paint_thickness);
  rgb = rgb * (1.0 + (threadRise - 0.64) * paintLoad * 0.4 * weaveShows);

  // treble = wet glint: the speckle of lit paint on thick, wet oil brightens on a treble hit (x1..x4). Gated to a real
  // stroke (stored thickness above ~0.75): unstroked paint relaxes toward 0.7, where the base specular is already
  // non-zero, and a treble hit must not lift the whole frame.
  let glintGate = smoothstep(0.75, 0.95, paint_thickness);
  let specular = pow(max(canvas * paint_thickness - 0.3, 0.0), 4.0) * 0.3 * wet_factor * (1.0 + 3.0 * treble * glintGate);
  rgb = rgb + vec3<f32>(specular);

  // ── Idea 4: cast shadow of raised paint. Thick paint stands proud of the canvas and shades the
  // ground on its lee side. Two exact taps of last frame's thickness toward the light (upper left,
  // the side the ridge below is lit from) at a fixed fraction of the frame height; a rise of more
  // than the grazing margin between here and the tap shadows this pixel.
  let shStep = max(i32(round(resolution.y / 75.0)), 2);
  let hHere = historyFrame.a;
  let hNear = loadC(coord - vec2<i32>(shStep, shStep), dims).a;
  let hFar = loadC(coord - vec2<i32>(2 * shStep, 2 * shStep), dims).a;
  let shadow = clamp(max(hNear - hHere - 0.08, hFar - hHere - 0.16) * 3.0, 0.0, 1.0) * step(0.001, hHere);
  rgb = rgb * (1.0 - 0.3 * shadow);

  // ── Idea: knife ridge. The slope of last frame's thickness shades the stroke.
  let tR = loadC(coord + vec2<i32>(1, 0), dims).a;
  let tL = loadC(coord + vec2<i32>(-1, 0), dims).a;
  let tD = loadC(coord + vec2<i32>(0, 1), dims).a;
  let tU = loadC(coord + vec2<i32>(0, -1), dims).a;
  let slope = clamp((tR - tL) * 0.55 + (tD - tU) * 0.4, -0.4, 0.4);
  rgb = rgb * (1.0 + slope * paint_thickness * 1.4);
  rgb = rgb + vec3<f32>(1.0, 0.96, 0.9) * max(slope, 0.0) * paint_thickness * 0.35;

  // ── Idea 8: craquelure in thick paint. Old thick oil cracks into a network of hairline fissures. Cell-wall
  // distance of a jittered Voronoi (F2 - F1 over the 3x3 neighbourhood, cells ~1/20 of the frame height), drawn
  // only in thick paint (stored thickness > ~0.82, so it fades as the film relaxes back toward the photo) and
  // never under the live knife. Display only: it is applied after paintStored, so it cannot compound through C.
  let crackAmt = 0.45 * smoothstep(0.82, 1.0, paint_thickness) * (1.0 - brushMask);
  if (crackAmt > 0.01) { // thin paint (most of the frame) and the live knife skip the cell search; the cut-off step is under 0.5 %
    let crP = vec2<f32>(uv.x * aspect, uv.y) * 20.0;
    let crI = vec2<i32>(floor(crP));
    let crF = fract(crP);
    var crD1 = 8.0;
    var crD2 = 8.0;
    for (var j = -1; j <= 1; j = j + 1) {
      for (var i = -1; i <= 1; i = i + 1) {
        let g = vec2<f32>(f32(i), f32(j));
        let rv = g + hashCell22(crI + vec2<i32>(i, j)) - crF;
        let dd = dot(rv, rv);
        crD2 = select(min(crD2, dd), crD1, dd < crD1);
        crD1 = min(crD1, dd);
      }
    }
    let crWall = sqrt(crD2) - sqrt(crD1);
    let crack = 1.0 - smoothstep(0.0, 0.08, crWall);
    rgb = rgb * (1.0 - 0.5 * crack * crackAmt);
  }

  textureStore(dataTextureA, coord, vec4<f32>(max(paintStored, vec3<f32>(0.0)), paint_thickness));
  textureStore(writeTexture, coord, vec4<f32>(aces(max(rgb, vec3<f32>(0.0))), clamp(paint_alpha, 0.0, 1.0)));

  let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
  let depthOut = clamp(d - paint_thickness * 0.06, 0.0, 1.0);
  textureStore(writeDepthTexture, coord, vec4<f32>(depthOut, 0.0, 0.0, 0.0));
}
