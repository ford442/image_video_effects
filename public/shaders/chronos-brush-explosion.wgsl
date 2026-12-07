// ═══════════════════════════════════════════════════════════════════
//  chronos-brush-explosion
//  Category: advanced-hybrid
//  Features: time-freeze, chromatic-explosion, mouse-driven, temporal, audio-reactive, upgraded-rgba
//  Complexity: High
//  Chunks From: chronos-brush.wgsl, mouse-chromatic-explosion.wgsl
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: rim prism on the thawing edge; rim thaw after Decay; meltwater meniscus on the thawing edge (§12.2D surface tension); freeze depth under dwell (§12.2C dwell pressure); (2026-12-07) fracture shards where the freeze is deep (§12.9G Voronoi cell walls, display only); stale-frame chill (frozen minus live)
//  Audio: bass holds the thaw (the beat stops time), mids slosh the meltwater meniscus, treble shivers the shards and flares their seams. All bounded offsets; silence is the picture without them.
//  REPAIR: prism swirl built in aspect-corrected space (was skewed radial/tangential on wide frames); straight-alpha freeze (rim and tail were up to 14 % dark); frozen taps outside the stroke fall back to live (a quarter of the tail had a dead R or B channel); texel-centre uv
//  A packing: raw freeze RGBA (rgb frozen photo, a coverage; a may exceed 1 = freeze depth, cap 4). ACES on writeTexture only.
// ═══════════════════════════════════════════════════════════════════
//  A time-freeze painting brush where frozen regions explode with
//  chromatic dispersion. The frozen canvas becomes a prism: RGB
//  channels separate based on distance from the frozen edge,
//  creating spectral halos around painted strokes. Click ripples
//  launch chromatic shockwaves through the time-frozen canvas.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Copied verbatim from _std/_std_hash.wgsl (pcg2d, u32ToUnit, hash22).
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

fn hash22(p: vec2<f32>) -> vec2<f32> {
  let h = pcg2d(bitcast<vec2<u32>>(p));
  return vec2<f32>(u32ToUnit(h.x), u32ToUnit(h.y));
}

// Idea 5 helper (§12.9G Voronoi cell walls, 3x3, branchless): x = F2 - F1 in cell units (0 on a wall),
// yz = hash of the nearest cell, which is that shard's own offset.
fn shardField(p: vec2<f32>) -> vec3<f32> {
  let ip = floor(p);
  let fp = p - ip;
  var f1 = 8.0;
  var f2 = 8.0;
  var id = vec2<f32>(0.0);
  for (var k: i32 = 0; k < 9; k = k + 1) {
    let g = vec2<f32>(f32(k % 3 - 1), f32(k / 3 - 1));
    let h = hash22(ip + g);
    let r = g + h - fp;
    let d = dot(r, r);
    let isNear = d < f1;
    let isSecond = d < f2;
    f2 = select(select(f2, d, isSecond), f1, isNear);
    f1 = select(f1, d, isNear);
    id = select(id, h, isNear);
  }
  return vec3<f32>(sqrt(f2) - sqrt(f1), id);
}

fn frozenAt(sampleUV: vec2<f32>, res: vec2<f32>) -> vec4<f32> {
  let maxTexel = max(vec2<i32>(i32(res.x) - 1, i32(res.y) - 1), vec2<i32>(0));
  let texel = clamp(vec2<i32>(i32(sampleUV.x * res.x), i32(sampleUV.y * res.y)), vec2<i32>(0), maxTexel);
  return textureLoad(dataTextureC, texel, 0);
}

// REPAIR: the swirl is built in aspect-corrected space and mapped back to uv. HEAD took the
// perpendicular in uv, so on a wide frame it was radial off the axes. The deflection carries
// `aspect` so the pixel displacement at the four axis points equals the old one; a square frame
// is unchanged.
fn prismDisplace(uv: vec2<f32>, mousePos: vec2<f32>, wavelengthOffset: f32, strength: f32, aspect: f32) -> vec2<f32> {
    let toMouse = (uv - mousePos) * vec2<f32>(aspect, 1.0);
    let dist = length(toMouse);
    let deflection = wavelengthOffset * strength * aspect / max(dist, 0.02);
    let perpendicular = vec2<f32>(-toMouse.y, toMouse.x) / max(dist, 0.0001);
    return uv + perpendicular * deflection / vec2<f32>(aspect, 1.0);
}

fn coverAt(c: vec2<i32>, dims: vec2<i32>) -> f32 {
    return min(textureLoad(dataTextureC, clamp(c, vec2<i32>(0), dims - vec2<i32>(1)), 0).a, 1.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) { return; }
    let coord = vec2<i32>(gid.xy);
    let uv = (vec2<f32>(gid.xy) + 0.5) / res;  // REPAIR: texel centre
    let aspect = res.x / res.y;
    let time = u.config.x;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    // ═══ Chronos Brush Parameters ═══
    let brushSize = max(0.01, u.zoom_params.x * 0.2);
    let decay = u.zoom_params.y;
    let prismStrength = mix(0.02, 0.12, u.zoom_params.z);
    let dispersion = mix(0.5, 3.0, u.zoom_params.w);

    var mouse = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w > 0.5;

    let currentFrame = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    var canvasState = textureLoad(dataTextureC, coord, 0);

    let distVec = (uv - mouse) * vec2<f32>(aspect, 1.0);
    let dist = length(distVec);

    let brushSoftness = smoothstep(brushSize, brushSize * 0.5, dist) * select(0.0, 1.0, mouseDown) * step(dist, brushSize);
    // REPAIR: straight alpha. HEAD blended the frozen rgb from the empty (black) canvas by the soft
    // mask, so a rim pixel stored `soft * frame` under coverage `soft`. An empty pixel now takes
    // the frame as it is; a full pixel keeps HEAD's blend.
    let prevCover = min(canvasState.a, 1.0);
    let fresh = brushSoftness / max(brushSoftness + prevCover * (1.0 - brushSoftness), 0.001);
    let coverNow = canvasState.a + max(1.0 - canvasState.a, 0.0) * brushSoftness;
    // ── Idea 4: freeze depth under dwell. Coverage keeps rising past 1 (cap 4) while the brush
    // stays on a pixel; Decay and the rim thaw spend that depth first, so a slow stroke or a held
    // click leaves a long tapered tail and a fast flick stays thin. No velocity state is read.
    let depthNow = coverNow + brushSoftness * brushSoftness * 0.12 * (4.0 - coverNow);
    canvasState = vec4<f32>(mix(canvasState.rgb, currentFrame.rgb, fresh), depthNow);

    // Audio (bass): the beat holds time. The thaw rate is still the Decay slider's; a kick lifts it
    // toward "no thaw" by at most 0.30 of the slider range, so the stroke melts between beats.
    let heldAlpha = canvasState.a * mix(0.9, 1.0, clamp(decay + 0.30 * bass, 0.0, 1.0));
    // ── Idea 2: the rim thaws first. Decay still holds the stroke.
    let rim = 1.0 - abs(clamp(heldAlpha, 0.0, 1.0) * 2.0 - 1.0);
    canvasState = vec4<f32>(canvasState.rgb, heldAlpha * mix(1.0, 0.90, rim));

    textureStore(dataTextureA, coord, canvasState);

    let mixFactor = smoothstep(0.0, 1.0, canvasState.a);
    let edgeMask = rim;

    // ── Idea 3: meltwater meniscus. Where the freeze melts, the slope of its coverage bends the
    // picture like the edge of a water drop: both the frozen and the live taps are pulled along
    // the slope of last frame's coverage. Prism Strength sets how far, so the slider stays live.
    let dims = vec2<i32>(res);
    let slope = vec2<f32>(
      coverAt(coord + vec2<i32>(1, 0), dims) - coverAt(coord + vec2<i32>(-1, 0), dims),
      coverAt(coord + vec2<i32>(0, 1), dims) - coverAt(coord + vec2<i32>(0, -1), dims)) * 0.5;
    // Audio (mids): the film of meltwater is shaken by the body of the sound.
    let meniscus = vec2<f32>(slope.x / aspect, slope.y) * res.y * (prismStrength * 0.024) * (1.0 + 1.6 * mids);

    // ── Idea 5: fracture shards in the deep freeze. Idea 4 stores a freeze DEPTH in C.a (1..4)
    // under dwell. Above 1 the frozen layer cracks into shards (cells of 1/16 of the frame height):
    // each shard of the FROZEN taps is shifted by its own hash (about 2.5 px at 384 px high), and the
    // cell walls show as a pale cold seam. A flick stays clean; a slow stroke or a held click cracks,
    // then heals as the depth thaws. Display only: A is stored above and is not touched. Audio
    // (treble): the shards shiver, offset x (1 + 1.5 treble), and the seams flare (below).
    let deep = smoothstep(1.0, 2.4, canvasState.a);
    var shardOff = vec2<f32>(0.0);
    var seam = 0.0;
    if (deep > 0.002) {
        let sf = shardField(uv * vec2<f32>(aspect, 1.0) * 16.0);
        shardOff = (sf.yz - vec2<f32>(0.5)) * 0.013 * deep * (1.0 + 1.5 * treble) * vec2<f32>(1.0 / aspect, 1.0);
        seam = (1.0 - smoothstep(0.02, 0.10, sf.x)) * deep;
    }

    // ── Idea 1: prism follows the thawing rim. The frozen interior keeps a smaller share.
    let prismAmt = prismStrength * mix(mixFactor * 0.22, 1.0, rim);
    let rUV = prismDisplace(uv, mouse, -1.0 * dispersion, prismAmt, aspect);
    let gUV = prismDisplace(uv, mouse, 0.0, prismAmt, aspect);
    let bUV = prismDisplace(uv, mouse, 1.0 * dispersion, prismAmt, aspect);

    // Ripple chromatic shockwaves through frozen canvas
    let rippleCount = min(u32(u.config.y), 50u);
    var rOffset = vec2<f32>(0.0);
    var gOffset = vec2<f32>(0.0);
    var bOffset = vec2<f32>(0.0);

    for (var i: u32 = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let elapsed = time - ripple.z;
        if (elapsed > 0.0 && elapsed < 2.5) {
            let rPos = ripple.xy;
            let rDist = length((uv - rPos) * vec2<f32>(aspect, 1.0));
            let wave = sin(rDist * 30.0 - elapsed * 10.0) * exp(-elapsed * 1.5) * smoothstep(0.5, 0.0, rDist);
            let rWave = sin(rDist * 30.0 - elapsed * 10.0 - 0.5) * exp(-elapsed * 1.5) * smoothstep(0.5, 0.0, rDist);
            let bWave = sin(rDist * 30.0 - elapsed * 10.0 + 0.5) * exp(-elapsed * 1.5) * smoothstep(0.5, 0.0, rDist);
            let dir = select(vec2<f32>(0.0), normalize((uv - rPos) * vec2<f32>(aspect, 1.0)), rDist > 0.001);
            rOffset += dir * rWave * mixFactor * 0.05;
            gOffset += dir * wave * mixFactor * 0.05;
            bOffset += dir * bWave * mixFactor * 0.05;
        }
    }

    let intensity = select(1.0, 2.5, mouseDown);

    let rTap = clamp(rUV + rOffset * intensity + meniscus, vec2<f32>(0.0), vec2<f32>(1.0));
    let gTap = clamp(gUV + gOffset * intensity + meniscus, vec2<f32>(0.0), vec2<f32>(1.0));
    let bTap = clamp(bUV + bOffset * intensity + meniscus, vec2<f32>(0.0), vec2<f32>(1.0));

    let liveR = textureSampleLevel(readTexture, u_sampler, rTap, 0.0).r;
    let liveGrgb = textureSampleLevel(readTexture, u_sampler, gTap, 0.0).rgb;  // whole pixel: Idea 6 reads its lag from it
    let liveG = liveGrgb.g;
    let liveB = textureSampleLevel(readTexture, u_sampler, bTap, 0.0).b;

    // REPAIR: a frozen tap that the prism pushes outside the stroke used to read the empty canvas
    // (rgb 0) and drop that channel to black (20-25 % of the thawing tail on HEAD, in a static
    // scene where frozen must equal live). The tap now falls back to the live pixel in proportion
    // to its own coverage.
    // Idea 5: the FROZEN taps are read through the shard's own offset (the live layer below the ice is
    // not cracked). Outside the deep freeze shardOff is 0 and these are HEAD's reads.
    let fzR = frozenAt(rTap + shardOff, res);
    let fzG0 = frozenAt(gTap, res);
    var fzG = fzG0;
    if (deep > 0.002) { fzG = frozenAt(gTap + shardOff, res); }
    let fzB = frozenAt(bTap + shardOff, res);
    let frozenR = mix(liveR, fzR.r, smoothstep(0.0, 1.0, fzR.a));
    let frozenG = mix(liveG, fzG.g, smoothstep(0.0, 1.0, fzG.a));
    let frozenB = mix(liveB, fzB.b, smoothstep(0.0, 1.0, fzB.a));

    var color = mix(vec3<f32>(liveR, liveG, liveB), vec3<f32>(frozenR, frozenG, frozenB), mixFactor);

    // Saturation boost on frozen edges
    let lum = dot(color, vec3<f32>(0.299, 0.587, 0.114));
    color = mix(vec3<f32>(lum), color, 1.0 + edgeMask * 0.5);

    // ── Idea 6: stale-frame chill. frozen minus live is how far the held frame has fallen behind the
    // scene under it (read at the un-shifted G tap, so the shards of Idea 5 do not count as lag). A
    // frozen pixel that is out of sync takes a cool, slightly desaturated cast in proportion. A static
    // still has zero lag, so there the picture is unchanged; on video a held stroke "ages".
    let staleRgb = abs(fzG0.rgb - liveGrgb);
    let stale = clamp(staleRgb.r + staleRgb.g + staleRgb.b, 0.0, 1.0) * smoothstep(0.0, 1.0, fzG0.a) * mixFactor;
    color = mix(color, vec3<f32>(dot(color, vec3<f32>(0.299, 0.587, 0.114))) * vec3<f32>(0.80, 0.93, 1.10), 0.45 * stale);
    // Idea 5 seam: pale, cold cell walls of the cracked layer.
    // Audio (treble, second half): the seams flare as the shards chatter.
    color = color * (1.0 - 0.25 * seam) + vec3<f32>(0.60, 0.82, 1.0) * (0.30 * seam * (1.0 + 1.2 * treble));

    // Spectral glow near mouse on frozen regions
    let mouseDist = length((uv - mouse) * vec2<f32>(aspect, 1.0));
    let glow = exp(-mouseDist * mouseDist * 100.0) * prismStrength * 10.0 * mixFactor;
    color = color + vec3<f32>(0.5, 0.3, 0.8) * glow;

    // Alpha = chromatic displacement magnitude scaled by freeze amount
    let totalDisp = length(rUV - gUV) + length(gUV - bUV);
    let alpha = clamp(totalDisp * 5.0 * mixFactor + mixFactor * 0.5 + seam * 0.25, 0.0, 1.0);

    let display = acesToneMap(max(color, vec3<f32>(0.0)));
    textureStore(writeTexture, coord, vec4<f32>(display, alpha));

    let d = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(d, 0.0, 0.0, 0.0));
}
