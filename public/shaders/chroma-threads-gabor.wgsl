// ═══════════════════════════════════════════════════════════════════
//  Chroma Threads Gabor
//  Category: advanced-hybrid
//  Features: chroma-threads, gabor-texture-analysis, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-15, 2026-12-06, 2026-12-07
//  Ideas: grain-following nudge; filament core; ply twist on a lit cord; weft weight follows the tone; (2026-12-07) silk sheen lobe lit from the pointer (the glint slides across each cord toward the light); slub (each thread thickens and thins along its own length). Audio (plasma): bass = the pluck (the pointer-row shiver); mid = the twist (ply bands shift and sharpen); treble = sympathetic shimmer (every thread vibrates at its own pitch)
//  A packing: ACES display RGBA (unchanged; C is not read)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// _std_hash.wgsl, verbatim (pcg2d, u32ToUnit, hash12): per-thread phases and pitches for slub and shimmer.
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
fn hash12(p: f32) -> vec2<f32> {
  let h = pcg2d(vec2<u32>(bitcast<u32>(p), 0x9e3779b9u));
  return vec2<f32>(u32ToUnit(h.x), u32ToUnit(h.y));
}

fn gaborResponse(uv: vec2<f32>, theta: f32, freq: f32, sigma: f32, pixelSize: vec2<f32>) -> f32 {
    var response = 0.0;
    let radius = i32(ceil(sigma * 3.0));
    let maxRadius = min(radius, 4);
    let cosTheta = cos(theta);
    let sinTheta = sin(theta);
    for (var dy = -maxRadius; dy <= maxRadius; dy = dy + 1) {
        for (var dx = -maxRadius; dx <= maxRadius; dx = dx + 1) {
            let x = f32(dx);
            let y = f32(dy);
            let xTheta = x * cosTheta + y * sinTheta;
            let yTheta = -x * sinTheta + y * cosTheta;
            let gaussian = exp(-(xTheta * xTheta + yTheta * yTheta) / (2.0 * sigma * sigma + 0.001));
            let sinusoidal = cos(2.0 * 3.14159265 * freq * xTheta);
            let kernel = gaussian * sinusoidal;
            let offset = vec2<f32>(x, y) * pixelSize;
            let sampleUV = clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0));
            let luma = dot(textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb, vec3<f32>(0.299, 0.587, 0.114));
            response = response + luma * kernel;
        }
    }
    return response;
}

fn palette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos(6.28318 * (c * t + d));
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let pixelSize = 1.0 / max(res, vec2<f32>(1.0));
    let time = u.config.x;
    let mousePos = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    // Audio (plasma): the string's own roles, bounded, stateless; silence is HEAD.
    // bass = the pluck, mid = the twist, treble = sympathetic shimmer.
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mid = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    let density = mix(50.0, 300.0, u.zoom_params.x);
    let amp = u.zoom_params.y * 0.2;
    let split = u.zoom_params.z * 0.05;

    let freq = mix(0.05, 0.3, u.zoom_params.y);
    let sigma = mix(1.5, 4.0, u.zoom_params.z);
    let responseScale = mix(0.5, 3.0, u.zoom_params.w);

    let r0 = gaborResponse(uv, 0.0, freq, sigma, pixelSize) * responseScale;
    let r45 = gaborResponse(uv, 0.785398, freq, sigma, pixelSize) * responseScale;
    let r90 = gaborResponse(uv, 1.570796, freq, sigma, pixelSize) * responseScale;

    // ── Idea 1: grain-following nudge — the Gabor orientation the colour already uses
    let w0 = abs(r0);
    let w45 = abs(r45);
    let w90 = abs(r90);
    let orient = (w45 * 0.785398 + w90 * 1.570796) / max(w0 + w45 + w90, 0.001);
    let grain = vec2<f32>(cos(orient), sin(orient)) * (0.006 + amp * 0.18);

    let threadID = floor(uv.y * density);
    let threadUVY = (threadID + 0.5) / max(density, 1.0);
    let distY = abs(threadUVY - mousePos.y);
    let mouseRadius = 0.2;
    let influence = smoothstep(mouseRadius, 0.0, distY);
    let distX = uv.x - mousePos.x;
    let vibration = sin(distX * 20.0 + orient * 5.0 - time * 10.0) * exp(-abs(distX) * 5.0);
    // bass = the pluck: a kick strikes the threads under the pointer (<= x1.8 on the existing shiver).
    let activeAmp = amp * (1.0 + mouseDown * 2.0) * (1.0 + 0.8 * bass);
    // treble = sympathetic shimmer: every thread (not only the pointer row) vibrates at its own pitch. The rate is
    // constant per thread, audio sets only the amplitude (<= 0.008 uv, about 4 px at 512), and it moves the sample, not the luma.
    var shimmer = 0.0;
    if (treble > 0.001) { // the hash and the sine only run while there is treble; silence is exactly HEAD
      let tS = hash12(threadID + 17.0);
      shimmer = treble * 0.008 * sin(uv.x * 55.0 - time * (7.0 + 6.0 * tS.x) + 6.28318 * tS.y);
    }
    let offset = vibration * influence * activeAmp + shimmer;

    let offsetR = offset * (1.0 + split * 10.0);
    let offsetG = offset;
    let offsetB = offset * (1.0 - split * 10.0);

    // Signed across-thread coordinate: -1 = upper edge, 0 = centreline, +1 = lower edge (row 0 is the top).
    let sAcross = (fract(uv.y * density) - 0.5) * 2.0;
    let threadPattern = abs(sAcross);

    let uvR = clamp(vec2<f32>(uv.x - offsetR, uv.y) + grain, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvG = clamp(vec2<f32>(uv.x - offsetG, uv.y) + grain, vec2<f32>(0.0), vec2<f32>(1.0));
    let uvB = clamp(vec2<f32>(uv.x - offsetB, uv.y) + grain, vec2<f32>(0.0), vec2<f32>(1.0));

    let r = textureSampleLevel(readTexture, u_sampler, uvR, 0.0).r;
    let gSample = textureSampleLevel(readTexture, u_sampler, uvG, 0.0);
    let b = textureSampleLevel(readTexture, u_sampler, uvB, 0.0).b;

    // ── Idea 4: weft weight follows the tone ──
    // The thread width edges (0.9 / 0.6, HEAD's constants) slide with the luma of the very sample the colour uses:
    // highlights fatten the thread, shadows thin it, so the picture is woven into the thread weight. 0.42 is about
    // the mean tone of a photograph, where the edges are HEAD's (the dark test scene averages 0.33, so it runs a little thin).
    let toneL = dot(vec3<f32>(r, gSample.g, b), vec3<f32>(0.299, 0.587, 0.114));
    let weftK = clamp((toneL - 0.42) * 0.32, -0.16, 0.16);

    // ── Idea 6: slub. Spun yarn is not uniform: each thread thickens and thins along its own length. Two
    // incommensurate slow waves (about 22 and 9 thread widths long) with phases from a hash of the thread id,
    // so neighbours do not match. It slides the same thread-width edges the tone already slides (clamped so the
    // two together never move them more than 0.2) and shades the thin places darker. Stateless: threadID and uv.x.
    let wPx = res.y / max(density, 1.0);
    let cordFade = smoothstep(2.5, 5.0, wPx);
    let tH = hash12(threadID);
    let xPx = uv.x * res.x / max(wPx, 1.0); // along the thread, in thread widths
    let slubWave = 0.6 * sin(6.28318 * (xPx * 0.045 + tH.x)) + 0.4 * sin(6.28318 * (xPx * 0.113 + tH.y));
    let weftT = clamp(weftK + 0.14 * slubWave, -0.2, 0.2);
    let mask = smoothstep(0.9 + weftT, 0.6 + weftT, threadPattern);

    let pal0 = palette(r0 * 0.5 + 0.5, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.0, 0.33, 0.67));
    let pal45 = palette(r45 * 0.5 + 0.5, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.33, 0.67, 0.0));
    let pal90 = palette(r90 * 0.5 + 0.5, vec3<f32>(0.5), vec3<f32>(0.5), vec3<f32>(1.0), vec3<f32>(0.67, 0.0, 0.33));

    let totalResponse = w0 + w45 + w90 + 0.001;
    var gaborColor = pal0 * w0 + pal45 * w45 + pal90 * w90;
    gaborColor = gaborColor / totalResponse;

    var threadColor = vec3<f32>(r, gSample.g, b) * mask;
    threadColor = mix(threadColor, gaborColor * mask, 0.5);

    // ── Idea 2: filament core — the thread centerline is brighter than its edge
    let core = smoothstep(0.42, 0.05, threadPattern);
    threadColor = threadColor * (1.0 + core * mask * 0.85);

    // ── Idea 3: ply twist on a lit cord ──
    // A yarn is a round cord, not a flat stripe: shade it as a cylinder lit from above (n = (0, s, sqrt(1 - s^2)); /0.75 keeps the mean at 1),
    // and cut the ply helix along it: bands about three thread widths apart, slanted across the width.
    // Faded out below ~4 px of thread width so a coarse render does not alias.
    // (wPx and cordFade are computed above, with the slub)
    let lambert = max(-0.5 * sAcross + 0.85 * sqrt(max(1.0 - sAcross * sAcross, 0.0)), 0.0) / 0.75;
    // mid = the twist: a mid hit shifts the ply bands along the cord by up to 0.2 of a ply and sharpens them a little
    // (bounded offsets on the existing helix; no continuous spin, no time multiplier).
    let plyWave = 0.5 + 0.5 * cos(6.28318 * (uv.x * res.x / max(wPx, 1.0) / 3.0 + sAcross * 0.25 + 0.2 * mid));
    let ply = smoothstep(0.15, 0.85, plyWave);
    threadColor = threadColor * mix(1.0, lambert, 0.5 * cordFade) * (1.0 + 0.45 * (1.0 + 0.4 * mid) * (ply - 0.5) * cordFade);
    // Idea 6 (cont.): the thin places of a slub carry less yarn, so they are darker (about -10 %).
    threadColor = threadColor * (1.0 + 0.12 * slubWave);

    // ── Idea 5: silk sheen lobe lit from the pointer. The cord is a cylinder, n = (0, s, sqrt(1 - s^2)) with
    // s = sAcross (+y is down the screen, row 0 is the top). Put a light at the pointer, a quarter of a frame
    // above the cloth, view straight on: the half vector H gives the lobe pow(n.H, 28). On every cord near the
    // pointer the glint sits at the cord's centre when the pointer is on its row and slides toward the
    // lower edge when the pointer is below it (upper edge when above), so the pointer lights the cloth instead
    // of laying a blob on it. Faded by distance, by the yarn mask and by cordFade (a cord under ~4 px has no
    // across-profile); an off-canvas pointer (-1,-1) is no light. The silk takes some of its dye.
    let aspect = res.x / max(res.y, 1.0);
    let toLight = vec3<f32>((mousePos.x - uv.x) * aspect, mousePos.y - uv.y, 0.25);
    let halfV = normalize(normalize(toLight) + vec3<f32>(0.0, 0.0, 1.0));
    let nDotH = max(sAcross * halfV.y + sqrt(max(1.0 - sAcross * sAcross, 0.0)) * halfV.z, 0.0);
    let pointerOn = select(0.0, 1.0, mousePos.x >= 0.0 && mousePos.y >= 0.0 && mousePos.x <= 1.0 && mousePos.y <= 1.0);
    // (a low light keeps a facing line on every cord far above or below it, so the glint needs a Gaussian fade, not an exponential one)
    let sheen = pow(nDotH, 28.0) * exp(-dot(toLight.xy, toLight.xy) * 12.0) * pointerOn * mask * cordFade;
    let dye = threadColor / max(max(threadColor.r, max(threadColor.g, threadColor.b)), 0.15);
    threadColor = threadColor + mix(vec3<f32>(1.0), dye, 0.45) * sheen * 0.8;

    let highlight = exp(-length(uv - mousePos) * 10.0) * 0.2;
    let display = aces(max(threadColor + highlight, vec3<f32>(0.0)));
    let alpha = clamp(0.42 + mask * 0.4 + core * mask * 0.18 + highlight + sheen * 0.12, 0.0, 1.0);
    let outColor = vec4<f32>(display, alpha);

    textureStore(writeTexture, gid.xy, outColor);
    textureStore(dataTextureA, gid.xy, outColor);

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, gid.xy, vec4<f32>(clamp(depth * 0.85 + core * mask * 0.15, 0.0, 1.0), 0.0, 0.0, 0.0));
}
