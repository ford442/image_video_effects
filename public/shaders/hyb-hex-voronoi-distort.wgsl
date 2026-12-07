// ═══════════════════════════════════════════════════════════════════
//  hyb-hex-voronoi-distort
//  Category: hybrid
//  Features: hex-grid, voronoi, image-distortion, depth-passthrough, mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-09-10, 2026-11-15, 2026-12-07
//  Ideas: F2−F1 crack ridge; hex mortar (distort only in cell interior); site pull; crack kick; cooling crack embers; hex grout line
//  A packing: state — r = held crack heat, g,b = 0, a = -233 - 0.99*fract(t/8) (band (-234,-233] tag + clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGBA (alpha unchanged).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

struct VoronoiResult {
    dist: f32,
    dist2: f32,
    point: vec2<f32>,
    cell: vec2<f32>,
};

fn voronoi2D(st: vec2<f32>, time: f32, chaos: f32) -> VoronoiResult {
    let i_st = floor(st);
    let f_st = fract(st);
    var result = VoronoiResult(1.0, 1.0, vec2<f32>(0.0), vec2<f32>(0.0));
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            var point = hash22(i_st + neighbor);
            point = 0.5 + 0.5 * sin(time * chaos + 6.2831 * point);
            let d = length(neighbor + point - f_st);
            if (d < result.dist) {
                result.dist2 = result.dist;
                result.dist = d;
                result.point = point;
                result.cell = i_st + neighbor;
            } else if (d < result.dist2) {
                result.dist2 = d;
            }
        }
    }
    return result;
}

fn nearestHexCenter(uv: vec2<f32>, scale: f32) -> vec2<f32> {
    let r = vec2<f32>(1.0, 1.7320508);
    let h = r * 0.5;
    let uvScaled = uv * scale;
    let uvA = uvScaled / r;
    let idA = floor(uvA + 0.5);
    let uvB = (uvScaled - h) / r;
    let idB = floor(uvB + 0.5);
    let centerA = idA * r;
    let centerB = idB * r + h;
    let distA = distance(uvScaled, centerA);
    let distB = distance(uvScaled, centerB);
    return select(centerB, centerA, distA < distB);
}

fn hexEdgeDist(local: vec2<f32>) -> f32 {
    let q = abs(local);
    return max(q.x * 0.5 + q.y * 0.866025, q.x);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = u.config.zw;
    let coord = vec2<i32>(gid.xy);
    if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
        return;
    }

    let uv = (vec2<f32>(coord) + 0.5) / dims;
    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let mousePos = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let mouseFalloff = 1.0 - smoothstep(0.0, 0.4, length(uv - mousePos));

    let hexScale = mix(6.0, 48.0, clamp(u.zoom_params.x, 0.0, 1.0));
    let voronoiDensity = mix(3.0, 28.0, clamp(u.zoom_params.y, 0.0, 1.0)) * (1.0 + mids * 0.3);
    let distortAmount = mix(0.0, 0.12, clamp(u.zoom_params.z, 0.0, 1.0))
                        * (1.0 + bass * 0.5 + mouseFalloff * 0.8);
    let blend = mix(0.0, 1.0, clamp(u.zoom_params.w, 0.0, 1.0));

    let hexCenterScaled = nearestHexCenter(uv, hexScale);
    let hexCenter = hexCenterScaled / hexScale;
    let localHex = uv * hexScale - hexCenterScaled;
    let mortar = 1.0 - smoothstep(0.38, 0.50, hexEdgeDist(localHex));

    let voro = voronoi2D(uv * voronoiDensity, time, 0.6);
    let phase = sin(time * 0.8 + voro.dist * 6.28318) * 0.5 + 0.5;
    let crack = 1.0 - smoothstep(0.0, 0.08 + treble * 0.04, voro.dist2 - voro.dist);

    // ── Idea 1: the Voronoi site pulls along with the hex centre
    let site = (voro.cell + voro.point) / max(voronoiDensity, 0.001);
    let cellTarget = mix(hexCenter, site, 0.42);
    // ── Idea 2: the F2−F1 crack kicks the sample toward that site
    let toSite = site - uv;
    let seamDir = toSite / max(length(toSite), 0.0001);
    let distortedUV = mix(uv, cellTarget, distortAmount * phase * mortar) + seamDir * crack * distortAmount * 0.28;
    let clampedUV = clamp(distortedUV, vec2<f32>(0.0), vec2<f32>(1.0));
    let distorted = textureSampleLevel(readTexture, u_sampler, clampedUV, 0.0);

    let edge = smoothstep(0.02, 0.22, voro.dist);
    let tint = mix(vec3<f32>(1.0, 0.95, 0.85), vec3<f32>(1.0), edge);
    let wall = (1.0 - edge) * bass;
    let glow = vec3<f32>(0.35, 0.75, 1.0) * wall * 0.8;
    let crackGlow = vec3<f32>(0.95, 0.55, 0.25) * crack * (0.25 + bass * 0.35);

    // ── Idea 6: hex grout line — the mosaic is tiled: the mortar band gets a faint recessed grout shade
    let grout = 1.0 - smoothstep(0.42, 0.50, hexEdgeDist(localHex));
    let effectRGB = (distorted.rgb * tint) * (1.0 - (1.0 - grout) * 0.08) + glow + crackGlow;
    let outRGB = mix(src.rgb, effectRGB, blend);
    let alpha = clamp(src.a * (0.85 + wall * 0.6) + wall * 0.2 + crack * 0.15, 0.0, 1.0);
    // ── Idea 5: cooling crack embers — the seams drift as the sites move; the rock a seam has just left keeps glowing
    // and cools to dull red (real-time tau 0.18 s). A holds the raw crack heat as STATE; only the deficit is drawn,
    // after ACES, on writeTexture only.
    let clock = fract(time / 8.0) * 8.0;
    let prevS = textureLoad(dataTextureC, coord, 0);
    let inBand = prevS.a <= -233.0 && prevS.a > -234.0;
    let prevClock = clamp(-233.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let validS = inBand && dtS > 0.0 && dtS <= 0.5;
    let heldCrack = max(crack, select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.18), validS));
    let ember = clamp(heldCrack - crack, 0.0, 1.0) * blend;
    let display = min(acesToneMap(outRGB) + vec3<f32>(0.75, 0.22, 0.06) * ember * 0.3, vec3<f32>(1.0));
    let outColor = vec4<f32>(display, alpha);

    textureStore(writeTexture, coord, outColor);
    textureStore(dataTextureA, coord, vec4<f32>(heldCrack, 0.0, 0.0, -233.0 - 0.99 * (clock / 8.0)));
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth + crack * 0.04, 0.0, 1.0), 0.0, 0.0, 0.0));
}
