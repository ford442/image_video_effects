// ═══════════════════════════════════════════════════════════════════
//  hyb-iridescent-fbm-glow
//  Category: hybrid
//  Features: upgraded-rgba, fbm-noise, iridescence, image-glow,
//            domain-warp, audio-reactive, aces-tone-map, ign-dither,
//            depth-aware, chromatic-aberration, fresnel-rim, oklab-mix
//  Complexity: Medium
//  Upgraded: 2026-07-12, 2026-11-15, 2026-12-07
//  Ideas: thin-film thickness; energy-conserving glow; soap-film glow persistence; gravity drainage bands
//  A packing: state — rgb = held film-glow light (0..1, per channel), a = -216 - 0.99*fract(t/8) (band (-217,-216] tag + clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGBA (+ glow deficit), alpha as before.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

fn hash21(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123); }
fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x), mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 { var s = 0.0; var a = 0.5; var f = 1.0; for (var i = 0; i < oct; i = i + 1) { s += a * valueNoise(p * f); f *= 2.0; a *= 0.5; } return s; }
fn acesToneMap(x: vec3<f32>) -> vec3<f32> { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0)); }
fn ign(p: vec2<f32>) -> f32 { return fract(52.9829181 * fract(dot(p, vec2<f32>(0.06711056, 0.00583715)))); }
fn luma(c: vec3<f32>) -> f32 { return dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)); }
// ── Idea 1: thin-film (§12.2F) — thickness and angle set the interference colour
fn thinFilm(thicknessNm: f32, cosT: f32) -> vec3<f32> {
    let lam = vec3<f32>(650.0, 550.0, 450.0);
    let delta = (12.566370614 * 1.38 * max(thicknessNm, 0.0) * max(cosT, 0.08)) / lam;
    let c = cos(delta * 0.5);
    return c * c;
}

// Approximate sRGB -> OkLab conversion for perceptually even colour mixing.
fn srgbToOkLab(c: vec3<f32>) -> vec3<f32> {
    var lms = vec3<f32>(
        dot(c, vec3<f32>(0.8189330101, 0.3618667424, -0.1288597137)),
        dot(c, vec3<f32>(0.0329845436, 0.9293118715, 0.0361456387)),
        dot(c, vec3<f32>(0.0482003018, 0.2643662691, 0.6338517070))
    );
    lms = sign(lms) * pow(abs(lms), vec3<f32>(1.0 / 3.0));
    return vec3<f32>(
        dot(lms, vec3<f32>(0.2104542553, 0.7936177850, -0.0040720468)),
        dot(lms, vec3<f32>(1.9779984951, -2.4285922050, 0.4505937099)),
        dot(lms, vec3<f32>(0.0259040371, 0.7827717662, -0.8086757660))
    );
}

// Approximate OkLab -> sRGB conversion.
fn okLabToSrgb(c: vec3<f32>) -> vec3<f32> {
    var lms = vec3<f32>(
        dot(c, vec3<f32>(1.0, 0.3963377774, 0.2158037573)),
        dot(c, vec3<f32>(1.0, -0.1055613458, -0.0638541728)),
        dot(c, vec3<f32>(1.0, -0.0894841775, -1.2914855480))
    );
    lms = lms * lms * lms;
    return vec3<f32>(
        dot(lms, vec3<f32>(1.2270138510, -0.5577992887, 0.2812561490)),
        dot(lms, vec3<f32>(-0.0405801784, 1.1122568696, -0.0716766787)),
        dot(lms, vec3<f32>(-0.0763812845, -0.4214819784, 1.5861632204))
    );
}

fn oklabMix(a: vec3<f32>, b: vec3<f32>, t: f32) -> vec3<f32> {
    return okLabToSrgb(mix(srgbToOkLab(a), srgbToOkLab(b), t));
}

// Directional RGB split pulled from bright areas of the source image.
fn chromaticAberration(uv: vec2<f32>, amount: f32) -> vec3<f32> {
    let center = vec2<f32>(0.5);
    let delta = uv - center;
    let lenSq = max(dot(delta, delta), 0.000001);
    let dir = delta * inverseSqrt(lenSq);
    let offset = dir * amount;
    let r = textureSampleLevel(readTexture, u_sampler, clamp(uv + offset, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).r;
    let g = textureSampleLevel(readTexture, u_sampler, uv, 0.0).g;
    let b = textureSampleLevel(readTexture, u_sampler, clamp(uv - offset * 0.6, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).b;
    return vec3<f32>(r, g, b);
}

// Fresnel rim that adds a thin-film edge glow around the viewport.
fn fresnelRim(uv: vec2<f32>, bias: f32, power: f32) -> f32 {
    let d = distance(uv, vec2<f32>(0.5));
    let f = 1.0 - pow(clamp(d * 2.0, 0.0, 1.0), power);
    return bias + (1.0 - bias) * f;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let pixel = vec2<i32>(global_id.xy);
    let res = vec2<f32>(u.config.zw);
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
    let uv = (vec2<f32>(pixel) + 0.5) / res;
    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;

    let p1 = clamp(u.zoom_params.x, 0.0, 1.0);
    let p2 = clamp(u.zoom_params.y, 0.0, 1.0);
    let p3 = clamp(u.zoom_params.z, 0.0, 1.0);
    let p4 = clamp(u.zoom_params.w, 0.0, 1.0);

    let fbmScale = mix(1.5, 18.0, p1);
    let octaves = i32(mix(2.0, 7.0, p2));
    let shiftSpeed = mix(0.0, 3.0, p3);
    let glowMix = p4;

    let q = vec2<f32>(
        fbm(uv * fbmScale + vec2<f32>(time * 0.07 * (1.0 + bass * 0.3), 0.0), octaves),
        fbm(uv * fbmScale + vec2<f32>(5.2, 1.3 + time * 0.07), octaves)
    );
    let warped = uv * fbmScale + 4.0 * q + vec2<f32>(time * 0.05);
    let noise = fbm(warped, octaves);
    // ── Idea 4: gravity drainage bands — a vertical film drains, so it is thicker toward the bottom and the
    // interference colours stack in horizontal bands.
    let drainNm = uv.y * uv.y * 24.0;
    let thicknessNm = 160.0 + noise * 640.0 + time * shiftSpeed * 48.0 + drainNm;
    let cosT = clamp(0.25 + noise * 0.75, 0.08, 1.0);
    let ird = thinFilm(thicknessNm, cosT);
    let glowLayer = ird * noise * noise;

    // Layer the new upgrades over the original FBM glow.
    let brightness = smoothstep(0.25, 0.85, luma(src.rgb) + noise);
    let ca = chromaticAberration(uv, 0.003 * brightness);
    let rim = fresnelRim(uv, 0.06, 2.0) * ird * 0.35;

    let depthFog = exp(-depth * 2.0);
    let glow = glowLayer * glowMix * (1.0 + bass * 0.5) * depthFog;
    // ── Idea 2: energy-conserving glow (§12.2F) — the film borrows light from the photo
    let spent = clamp(luma(glow) * 0.55, 0.0, 0.7);
    let paid = ca * (1.0 - spent);
    var outRGB = oklabMix(paid, paid + glow + rim, glowMix);
    outRGB = acesToneMap(max(outRGB, vec3<f32>(0.0)));
    // ── Idea 3: soap-film glow persistence — the film's interference light is the emissive layer: where a bright fringe
    // has just drifted or a bass pump has just released, it keeps glowing in its own colour and fades in real time
    // (tau 0.4 s). Only the deficit (held - now) is drawn, after ACES; the photo is never stored, so nothing smears.
    let lightNow = clamp(ird * noise * glowMix * 2.0 * (1.0 + bass * 0.5) * depthFog, vec3<f32>(0.0), vec3<f32>(1.0));
    let prevS = textureLoad(dataTextureC, pixel, 0);
    let clock = fract(time / 8.0) * 8.0;
    let inBand = prevS.a <= -216.0 && prevS.a > -217.0;
    let prevClock = clamp(-216.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let validS = inBand && dtS > 0.0 && dtS <= 0.5;
    let decayed = select(vec3<f32>(0.0), clamp(prevS.rgb, vec3<f32>(0.0), vec3<f32>(1.0)) * exp(-dtS / 0.4), validS);
    let held = max(lightNow, decayed);
    outRGB = min(outRGB + min(held - lightNow, vec3<f32>(0.12)) * 0.5, vec3<f32>(1.0));
    outRGB += (ign(vec2<f32>(global_id.xy)) - 0.5) / 255.0;

    let energy = length(glow) * 0.5;
    let alpha = clamp(src.a + energy * (1.0 - depth * 0.3), 0.0, 1.0);

    textureStore(writeTexture, pixel, vec4<f32>(outRGB, alpha));
    textureStore(dataTextureA, pixel, vec4<f32>(held, -216.0 - 0.99 * (clock / 8.0)));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
