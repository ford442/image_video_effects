// ═══════════════════════════════════════════════════════════════════
//  Radial Hex Lens
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, depth-aware, hex-bokeh, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-11-01, 2026-12-07
//  Ideas: compound eye — every hex cell is a tiny parallaxed lens; domed facets lit from the cursor side; pseudopupil — cells whose axis points at the cursor go dark and the dark spot tracks it; tapetum eyeshine — a hashed gold/green retro-reflected ring on the cells fringing the pseudopupil; photoreceptor light adaptation (ON/OFF transients from the adapted luma held in A, read back from C); corneal thin-film iridescence
//  A packing: STATE (adapted display luma, clock = time mod 8 s, 0, tag -125.5), read back from dataTextureC;
//             B diagnostics (historyBlend, zoom, dist/radius, fog)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const HEX_TAPS = array<vec2<f32>, 7>(
    vec2<f32>(0.0, 0.0), vec2<f32>(1.0, 0.0), vec2<f32>(0.5, 0.866),
    vec2<f32>(-0.5, 0.866), vec2<f32>(-1.0, 0.0), vec2<f32>(-0.5, -0.866), vec2<f32>(0.5, -0.866)
);


fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}
fn ign(p: vec2<f32>) -> f32 { return fract(52.9829189 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715)))); }
fn hash21(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123); }
fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
    var s = 0.0; var a = 0.5; var f = 1.0;
    for (var i = 0; i < oct; i++) { s += a * valueNoise(p * f); f *= 2.0; a *= 0.5; }
    return s;
}
fn getHexCenter(uv: vec2<f32>, scale: f32) -> vec2<f32> {
    let r = vec2<f32>(1.0, 1.7320508);
    let spacing = vec2<f32>(scale, scale * r.y);
    let a = (fract(uv / spacing) - 0.5) * spacing;
    let b = (fract((uv - spacing * 0.5) / spacing) - 0.5) * spacing;
    return select(uv - b, uv - a, dot(a, a) < dot(b, b));
}

// LOD scales with the hex cell frequency and the lens magnification so that
// highly magnified cells do not alias when the source is minified.
fn hexLOD(hexSize: f32, zoom: f32, res: vec2<f32>) -> f32 {
    let cellFreq = 1.0 / max(hexSize, 1.0e-4);
    let screenFreq = length(vec2<f32>(1.0 / res.x, 1.0 / res.y));
    let lod = log2(screenFreq * cellFreq * zoom);
    return clamp(lod * 0.5 + 0.25, 0.0, 4.0);
}

// Anti-moiré bias: nudge the sample coordinate by a sub-cell IGN dither when the
// cell is small relative to the screen, breaking regular aliasing patterns.
fn antiMoireBias(uv: vec2<f32>, hexSize: f32, res: vec2<f32>, id: vec2<u32>) -> vec2<f32> {
    let threshold = 2.5 * length(vec2<f32>(1.0 / res.x, 1.0 / res.y));
    let jitter = (ign(vec2<f32>(id.xy)) - 0.5) * threshold;
    return uv + jitter * select(0.0, 1.0, hexSize < threshold * 4.0);
}

// Weighted hex-bokeh sample at the given coordinate and LOD.
fn sampleHexBokeh(uv: vec2<f32>, hexSize: f32, lod: f32) -> vec3<f32> {
    var acc = vec3<f32>(0.0);
    var wt = 0.0;
    let scale = hexSize * 0.35;
    for (var i = 0; i < 7; i = i + 1) {
        let off = HEX_TAPS[i] * scale;
        let w = select(0.65, 1.25, i == 0);
        acc += textureSampleLevel(readTexture, u_sampler, clamp(uv + off, vec2<f32>(0.0), vec2<f32>(1.0)), lod).rgb * w;
        wt += w;
    }
    return acc / max(wt, 1.0e-4);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let res = u.config.zw;
    if (global_id.x >= u32(res.x) || global_id.y >= u32(res.y)) { return; }
    let uv = vec2<f32>(global_id.xy) / res;
    let aspect = res.x / res.y;
    let mouse = u.zoom_config.yz;
    let mouseA = vec2<f32>(mouse.x * aspect, mouse.y);
    let p1 = u.zoom_params.x; let p2 = u.zoom_params.y; let p3 = u.zoom_params.z; let p4 = u.zoom_params.w;
    let bass = plasmaBuffer[0].x;

    let uvA = uv * vec2<f32>(aspect, 1.0);
    let offset = uvA - mouseA;
    let dist = length(offset);

    // Lens radius with audio-reactive breathing.
    let radius = p2 * 1.5 * (1.0 + bass * 0.05);
    let falloff = smoothstep(radius, 0.0, dist);

    // Early-exit optimization: outside the lens we still write a stable pass-
    // through result so the slot chain remains valid, but skip hex distortion.
    let inside = step(dist, radius * 1.15);

    let zoom = 1.0 - p3 * falloff * 0.5;
    let distorted = mouseA + offset * zoom;
    let hex_size = mix(0.01, 0.1, p1);

    // Organic warp driven by FBM and audio energy.
    let warp = fbm(distorted * 12.0 + u.config.x * 0.2, 3) * 0.02 * falloff * (1.0 + bass);
    let warped = distorted + vec2<f32>(warp);

    // Apply anti-moiré jitter before snapping to hex center.
    let biased = antiMoireBias(warped, hex_size, res, global_id.xy);
    let center = getHexCenter(biased, hex_size);
    let sample_uv = vec2<f32>(center.x / aspect, center.y);

    // Fractional LOD for the hex cell.
    let lod = hexLOD(hex_size, zoom, res);

    // Hex-bokeh color sample for the lens interior; pass-through outside.
    // Idea 1: compound eye. Each hex cell is its own small lens: it shows a
    // magnified view of the scene around its centre, and cells look out in
    // slightly different directions (parallax away from the cursor axis).
    let local = distorted - center;
    let eyeMag = mix(0.45, 0.2, p3);
    let eyeA = center + local * eyeMag + (center - mouseA) * 0.12 * falloff;
    let eyeUV = clamp(vec2<f32>(eyeA.x / aspect, eyeA.y), vec2<f32>(0.0), vec2<f32>(1.0));
    let cellColor = sampleHexBokeh(clamp(sample_uv, vec2<f32>(0.0), vec2<f32>(1.0)), hex_size, lod);
    let eyeColor = sampleHexBokeh(eyeUV, hex_size * 0.3, max(lod - 1.0, 0.0));
    var lensColor = mix(cellColor, eyeColor, 0.75);

    // Idea 2: domed facets. Each cell is a little dome; the side facing the
    // cursor catches a highlight and the far side falls into shade.
    let q = local / max(hex_size * 0.5, 1.0e-4);
    let qz = sqrt(max(1.0 - dot(q, q), 0.0));
    let domeN = normalize(vec3<f32>(q, qz + 0.05));
    let toLight = mouseA - center;
    let L = normalize(vec3<f32>(toLight, 0.35));
    let H = normalize(L + vec3<f32>(0.0, 0.0, 1.0));
    let domeShade = 0.72 + 0.28 * max(dot(domeN, L), 0.0);
    let domeGlint = pow(max(dot(domeN, H), 0.0), 40.0) * 0.45 * (1.0 + bass * 0.5);
    lensColor = lensColor * domeShade + vec3<f32>(domeGlint);
    // Idea 3: pseudopupil. In a real compound eye the ommatidia whose axis points at the viewer absorb
    // the light and look dark, and that dark spot follows the viewing direction. Cells near the cursor
    // get a dark pupil disc, weighted by how closely the cell is aligned to the cursor.
    let cellOff = center - mouseA;
    let alignSigma = max(radius * 0.22, hex_size * 2.0);
    let axisAlign = exp(-dot(cellOff, cellOff) / (alignSigma * alignSigma));
    let localLen = length(local);
    let pupilR = hex_size * 0.22;
    let pupil = (1.0 - smoothstep(pupilR * 0.7, pupilR, localLen)) * axisAlign * falloff;
    lensColor = lensColor * (1.0 - 0.65 * pupil);

    // Idea 4: tapetum eyeshine. Cells just outside the aligned patch retro-reflect: a thin sheen ring at
    // the dome's rim whose colour is fixed per cell (gold to green), brightest where alignment is half.
    let cellKey = round(center / max(hex_size, 1.0e-4));
    let shineTint = mix(vec3<f32>(0.95, 0.78, 0.25), vec3<f32>(0.3, 0.95, 0.55), hash21(cellKey));
    let fringe = exp(-dot(cellOff, cellOff) / (alignSigma * alignSigma * 2.8)) * (1.0 - axisAlign * 0.7);
    let shineRing = exp(-pow((localLen - hex_size * 0.36) / max(hex_size * 0.05, 1.0e-4), 2.0));
    lensColor = lensColor + shineTint * shineRing * fringe * falloff * 0.5 * (1.0 + bass * 0.5);
    // Idea 5: corneal thin-film iridescence. Insect corneal facets carry nanostructured thin films that
    // show interference colour where the dome tilts away from the eye; the film's optical path grows with
    // the tilt, so the hue walks across each rim. Lens interior only.
    let tilt = 1.0 - qz;
    let filmHue = 0.5 + 0.5 * cos(6.2831853 * (tilt * 1.6 + vec3<f32>(0.0, 0.33, 0.67)));
    let film = pow(tilt, 1.5) * step(dot(q, q), 1.0) * falloff;
    lensColor = lensColor + (filmHue - vec3<f32>(0.5)) * film * 0.45;
    let baseColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    let color = mix(baseColor, lensColor, falloff);

    // Hex edge mask with p4-controlled hardness.
    let dist_to_center = length(distorted - center);
    let hex_mask = smoothstep(hex_size * 0.5, mix(hex_size * 0.3, hex_size * 0.55, p4), dist_to_center);

    // Depth-aware fog increases near the lens edge.
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let fog = exp(-depth * (1.0 + falloff));

    // Tone and alpha with branchless inside/outside handling.
    let tone = aces(color * hex_mask * fog * (1.0 + bass * 0.1));
    let baseAlpha = clamp(hex_mask * (0.75 + falloff * 0.2), 0.0, 0.95);
    let alpha = mix(1.0, baseAlpha, inside);

    // Hex-bokeh blur for the lens fringe, mixed in based on magnification.
    var blur = vec3<f32>(0.0); var wt = 0.0;
    for (var i = 0; i < 7; i = i + 1) {
        let off = HEX_TAPS[i] * hex_size * 0.5;
        blur += textureSampleLevel(readTexture, u_sampler, clamp(sample_uv + off, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
        wt += 1.0;
    }
    let final_col0 = mix(tone, blur / wt * fog, falloff * 0.3 * p3);

    // Idea 6: photoreceptor light adaptation (reads the previous frame). Each ommatidium adapts to the
    // light it sees (tau 0.3 s): a cell that suddenly sees brighter light flares (ON transient), one that
    // sees darker dips (OFF), and both settle back to the plain lens image. A holds the adapted display
    // luma, a frame clock and this shader's tag; zero, foreign or stale (> 0.5 s) C means "already
    // adapted", so the picture equals the plain lens. Gain bounded to 0.6..1.6, display space, lens only.
    let curL = dot(final_col0, vec3<f32>(0.299, 0.587, 0.114));
    let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0);
    let clk = fract(u.config.x / 8.0) * 8.0;
    let dtC = fract((clk - prevC.g) / 8.0) * 8.0;
    let histOk = prevC.a <= -125.0 && prevC.a > -126.0 && dtC <= 0.5;
    let adapted = select(curL, curL + (clamp(prevC.r, 0.0, 1.0) - curL) * exp(-dtC / 0.3), histOk);
    let transient = curL - adapted;
    let adaptGain = clamp(1.0 + 1.6 * transient * falloff, 0.6, 1.6);
    let final_col = clamp(final_col0 * adaptGain + vec3<f32>(max(transient, 0.0) * 0.25 * falloff), vec3<f32>(0.0), vec3<f32>(1.0));

    // Temporal feedback: record lens state for cross-frame blending.
    let historyBlend = clamp(falloff * 0.25 + bass * 0.05, 0.0, 0.5);

    textureStore(writeTexture, vec2<i32>(global_id.xy), vec4<f32>(final_col, alpha));
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(adapted, clk, 0.0, -125.5));
    textureStore(dataTextureB, global_id.xy, vec4<f32>(historyBlend, zoom, dist / radius, fog));
}
