// ═══════════════════════════════════════════════════════════════════
//  Thermal Vision
//  Category: artistic
//  Features: upgraded-rgba, thermal, color-remap, audio-reactive,
//            depth-aware, aces-tone-map, ign-dither, blackbody-temperature,
//            split-tone, hue-preserve-clamp, vignette
//  Complexity: Medium
//  Upgraded: 2026-07-12 (retry), 2026-11-01, 2026-12-07
//  Ideas: FLIR isotherms on the heat scalar; detail unsharp of the 5-tap blur (§12.2A); bolometer thermal lag; spot-meter reticle
//  A packing: state — r = lagged scene signal (the bolometer's own temperature, ~0..1.5), g,b = 0,
//             a = -230 - 0.99*fract(t/8) (band (-231,-230] tag + frame clock). C (previous A) is read at the same texel.
//             writeTexture = ACES display RGB + heat/iso alpha.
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
fn sampleLuma(uv: vec2<f32>) -> f32 { return luma(textureSampleLevel(readTexture, u_sampler, clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb); }
fn thermal_gradient(t: f32) -> vec3<f32> {
    let c0 = mix(vec3<f32>(0.0, 0.0, 0.0), vec3<f32>(0.0, 0.0, 1.0), clamp(t * 5.0, 0.0, 1.0));
    let c1 = mix(vec3<f32>(0.0, 0.0, 1.0), vec3<f32>(1.0, 0.0, 1.0), clamp((t - 0.2) * 5.0, 0.0, 1.0));
    let c2 = mix(vec3<f32>(1.0, 0.0, 1.0), vec3<f32>(1.0, 0.0, 0.0), clamp((t - 0.4) * 5.0, 0.0, 1.0));
    let c3 = mix(vec3<f32>(1.0, 0.0, 0.0), vec3<f32>(1.0, 1.0, 0.0), clamp((t - 0.6) * 5.0, 0.0, 1.0));
    let c4 = mix(vec3<f32>(1.0, 1.0, 0.0), vec3<f32>(1.0, 1.0, 1.0), clamp((t - 0.8) * 5.0, 0.0, 1.0));
    var color = c0;
    color = mix(color, c1, step(0.2, t));
    color = mix(color, c2, step(0.4, t));
    color = mix(color, c3, step(0.6, t));
    color = mix(color, c4, step(0.8, t));
    return color;
}

// Preserve hue when one channel is driven above 1.0 by normalising.
fn huePreserveClamp(c: vec3<f32>) -> vec3<f32> {
    let mx = max(max(c.r, c.g), c.b);
    return c / max(mx, 1.0);
}

// Approximate blackbody emission curve for a realistic heat source colour.
fn blackbody(t: f32) -> vec3<f32> {
    let k = mix(1000.0, 10000.0, clamp(t, 0.0, 1.0));
    let k2 = k * k;
    let k3 = k2 * k;
    let r = 1.0;
    let g = clamp(-4.959e-12 * k3 + 6.351e-8 * k2 - 0.0002776 * k + 0.4756, 0.0, 1.0);
    let b = clamp(4.22e-12 * k3 - 2.55e-7 * k2 + 0.0005156 * k - 0.3266, 0.0, 1.0);
    return vec3<f32>(r, g, b);
}

// Split-tone the thermal image: cool shadows and hot highlights.
fn splitTone(c: vec3<f32>, shadows: vec3<f32>, highlights: vec3<f32>, strength: f32) -> vec3<f32> {
    let y = luma(c);
    let mask = smoothstep(0.2, 0.75, y);
    let tint = mix(shadows, highlights, mask);
    return mix(c, c * tint, strength);
}

// Subtle vignette to draw attention toward the centre of the thermal view.
fn vignette(uv: vec2<f32>, strength: f32) -> f32 {
    let d = distance(uv, vec2<f32>(0.5));
    return 1.0 - d * d * strength;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let pixel = vec2<i32>(global_id.xy);
    let res = vec2<f32>(u.config.zw);
    if (pixel.x >= i32(res.x) || pixel.y >= i32(res.y)) { return; }
    let uv = vec2<f32>(pixel) / res;
    let time = u.config.x;
    let texel = 1.0 / res;
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    let p1 = clamp(u.zoom_params.x, 0.0, 1.0);
    let p2 = clamp(u.zoom_params.y, 0.0, 1.0);
    let p3 = clamp(u.zoom_params.z, 0.0, 1.0);
    let p4 = clamp(u.zoom_params.w, 0.0, 1.0);

    let base = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureLoad(readDepthTexture, pixel, 0).r;

    let sensitivity = mix(0.5, 3.0, p1) * (1.0 + bass * 0.2);
    let colorRange = p2;
    let sensorNoise = p3 * (1.0 + mids * 0.25);
    let thermalBlur = p4;

    let l = sampleLuma(uv);
    let boxLuma = (l + sampleLuma(uv + vec2<f32>(texel.x, 0.0)) + sampleLuma(uv - vec2<f32>(texel.x, 0.0)) + sampleLuma(uv + vec2<f32>(0.0, texel.y)) + sampleLuma(uv - vec2<f32>(0.0, texel.y))) / 5.0;
    let blurredLuma = mix(l, boxLuma, thermalBlur);
    let drift = 0.6 + treble * 1.6;
    let n = fbm(uv * res * 0.04 + vec2<f32>(time * drift, -time * drift * 0.6), 4) - 0.5;
    // ── Idea 2: detail unsharp (§12.2A). Thermal Blur still only mixes the box.
    let detail = l - boxLuma;
    // ── Idea 3: bolometer thermal lag — an uncooled microbolometer pixel is a small thermal mass, so its temperature
    // follows the scene with a first-order time constant (tau 0.12 s, real time). Moving hot things leave a fading warm
    // smear and freshly exposed cool areas read warm for a moment. Only the scene signal lags: sensor (read-out) noise is
    // electronic and is added after. C holds last frame's lagged scene signal (state, not colour).
    let sceneNow = blurredLuma + detail * 0.85;
    let clock = fract(time / 8.0) * 8.0;
    let prevS = textureLoad(dataTextureC, pixel, 0);
    let inBand = prevS.a <= -230.0 && prevS.a > -231.0;
    let prevClock = clamp(-230.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let lagK = select(0.0, exp(-dtS / 0.12) * 0.85, inBand && dtS > 0.0 && dtS <= 0.5);
    let scene = sceneNow + (clamp(prevS.r, -0.5, 1.5) - sceneNow) * lagK;
    let heat = clamp((scene + n * sensorNoise) * sensitivity, 0.0, 1.0);

    var thermalColor = thermal_gradient(pow(max(heat, 0.0), mix(1.5, 0.55, colorRange)));
    let bb = blackbody(heat);
    thermalColor = mix(thermalColor, bb, smoothstep(0.35, 0.9, heat) * colorRange * 0.7);
    // ── Idea 1: FLIR isotherms. Color Range sets the step count.
    let isoSteps = mix(4.0, 10.0, colorRange);
    let iso = 1.0 - smoothstep(0.0, 0.032, abs(fract(heat * isoSteps + 0.5) - 0.5));
    thermalColor = mix(thermalColor, vec3<f32>(1.0), iso * 0.7);

    let hotspot = smoothstep(0.75, 1.0, heat) * (0.15 + treble * 0.1);
    var color = mix(base.rgb * 0.25, thermalColor, 0.85) + vec3<f32>(hotspot);

    color = splitTone(color, vec3<f32>(0.7, 0.95, 1.1), vec3<f32>(1.2, 0.85, 0.55), colorRange * 0.5);

    let depthFade = exp(-depth * 1.5);
    let vig = vignette(uv, 0.35);
    color = acesToneMap(color * (1.0 + bass * 0.2) * depthFade * vig);
    color = huePreserveClamp(color);
    // ── Idea 4: spot-meter reticle — the FLIR centre-spot crosshair, here at the pointer: a thin cross with a gap and
    // an open box, inked black on hot ground and white on cool ground.
    let mPx = u.zoom_config.yz * res;
    let dPx = abs(vec2<f32>(pixel) + 0.5 - mPx);
    let crossArm = (dPx.x < 0.75 && dPx.y > 3.0 && dPx.y < 11.0) || (dPx.y < 0.75 && dPx.x > 3.0 && dPx.x < 11.0);
    let boxEdge = max(dPx.x, dPx.y);
    let onBox = boxEdge > 6.25 && boxEdge < 7.25 && min(dPx.x, dPx.y) > 3.0;
    if (crossArm || onBox) {
        color = mix(color, vec3<f32>(select(1.0, 0.05, heat > 0.6)), 0.85);
    }
    color += (ign(vec2<f32>(global_id.xy)) - 0.5) / 255.0;

    let alpha = clamp(base.a * 0.4 + heat * 0.4 + iso * 0.2 + bass * 0.05, 0.1, 1.0);
    let outDepth = clamp(depth + heat * 0.04, 0.0, 1.0);

    textureStore(writeTexture, pixel, vec4<f32>(color, alpha));
    textureStore(dataTextureA, pixel, vec4<f32>(scene, 0.0, 0.0, -230.0 - 0.99 * (clock / 8.0)));
    textureStore(writeDepthTexture, pixel, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
}
