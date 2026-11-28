// ═══════════════════════════════════════════════════════════════════
//  Abyssal Leviathan Iridescence
//  Category: advanced-hybrid
//  Features: raymarching, thin-film-interference, spectral-render, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Very High
//  Chunks From: gen-abyssal-leviathan-scales.wgsl, spec-iridescence-engine.wgsl
//  Created: 2026-04-18
//  By: Agent CB-20 — Generative Nature Enhancer
//  Upgraded: 2026-11-01, 2026-11-28
//  Ideas: meniscus film pooling (concentric thickness rings per scale); breathing-coupled film thickness; plasma transmission bleed through lifted scales; photophore wake on disturbed scales (C, reprojected along the drift); growth circuli ridges with film-thickness steps and radial grooves
//  A packing: RGB = ACES display, a = photophore wake 0..1; texel (0,0).a = fract(time) for the reprojection step
// ═══════════════════════════════════════════════════════════════════
//  Leviathan scales rendered with physically-correct thin-film
//  interference. Each scale acts as an oil-slick surface where
//  viewing angle and film thickness determine spectral color.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash21(p: vec2<f32>) -> f32 { return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453); }
fn rot2D(a: f32) -> mat2x2<f32> { let c = cos(a); let s = sin(a); return mat2x2<f32>(c, -s, s, c); }

fn hash31(p: vec3<f32>) -> f32 {
    var p3 = fract(p * 0.1031);
    p3 += dot(p3, p3.yzx + vec3<f32>(33.33));
    return fract((p3.x + p3.y) * p3.z);
}
fn noise3(p: vec3<f32>) -> f32 {
    let i = floor(p); let f = fract(p); let u = f*f*(vec3<f32>(3.0)-2.0*f); let n = i.x + i.y*157.0 + 113.0*i.z;
    return mix(mix(mix(hash31(vec3<f32>(n+0.0)), hash31(vec3<f32>(n+1.0)), u.x), mix(hash31(vec3<f32>(n+157.0)), hash31(vec3<f32>(n+158.0)), u.x), u.y), mix(mix(hash31(vec3<f32>(n+113.0)), hash31(vec3<f32>(n+114.0)), u.x), mix(hash31(vec3<f32>(n+270.0)), hash31(vec3<f32>(n+271.0)), u.x), u.y), u.z);
}
fn fbm(p: vec3<f32>) -> f32 {
    var f = 0.0; var w = 0.5; var pp = p;
    for (var i = 0; i < 4; i++) { f += w * noise3(pp); pp *= 2.0; w *= 0.5; }
    return f;
}

fn sdScale(p: vec3<f32>, size: vec2<f32>) -> f32 {
    let d = vec2<f32>(length(p.xz), p.y);
    return length(max(abs(d) - size, vec2<f32>(0.0))) + min(max(abs(d.x) - size.x, abs(d.y) - size.y), 0.0) - 0.1;
}

// ═══ CHUNK: wavelengthToRGB (from spec-iridescence-engine.wgsl) ═══
fn wavelengthToRGB(lambda: f32) -> vec3<f32> {
    let t = clamp((lambda - 380.0) / (700.0 - 380.0), 0.0, 1.0);
    let r = smoothstep(0.5, 0.85, t) + smoothstep(0.0, 0.2, t) * 0.2;
    let g = 1.0 - abs(t - 0.45) * 2.5;
    let b = 1.0 - smoothstep(0.0, 0.45, t);
    return max(vec3<f32>(r, g, b), vec3<f32>(0.0));
}

// ═══ CHUNK: thinFilmColor (from spec-iridescence-engine.wgsl) ═══
fn thinFilmColor(thicknessNm: f32, cosTheta: f32, filmIOR: f32) -> vec3<f32> {
    let sinTheta_t = sqrt(max(1.0 - cosTheta * cosTheta, 0.0)) / filmIOR;
    let cosTheta_t = sqrt(max(1.0 - sinTheta_t * sinTheta_t, 0.0));
    let opd = 2.0 * filmIOR * thicknessNm * cosTheta_t;
    var color = vec3<f32>(0.0);
    var sampleCount = 0.0;
    for (var lambda = 380.0; lambda <= 700.0; lambda = lambda + 20.0) {
        let phase = opd / lambda;
        let interference = cos(phase * 6.28318530718) * 0.5 + 0.5;
        color += wavelengthToRGB(lambda) * interference;
        sampleCount = sampleCount + 1.0;
    }
    return color / max(sampleCount, 1.0);
}

fn scaleSpacing() -> f32 {
    // HEAD took max(1, slider) so the 0..1 slider was dead; 0.5 still reproduces HEAD's density.
    return 10.0 / mix(0.5, 1.5, u.zoom_params.x);
}

struct HexCell { pos: vec2<f32>, id: vec2<f32>, };
fn hexCell(pxz: vec2<f32>, spacing: f32) -> HexCell {
    let grid = vec2<f32>(1.0, 1.7320508) * spacing;
    // floored modulo: WGSL % keeps the dividend's sign, which left the x < 0 half of the sea empty
    let h1 = pxz - grid * floor(pxz / grid) - grid * 0.5;
    let sh = pxz + grid * 0.5;
    let h2 = sh - grid * floor(sh / grid) - grid * 0.5;
    var c: HexCell;
    c.pos = h1;
    c.id = floor(pxz / grid);
    if (length(h1) > length(h2)) {
        c.pos = h2;
        c.id = floor((pxz + grid * 0.5) / grid) + 0.5;
    }
    return c;
}

var<private> g_time: f32;
var<private> g_audio: f32;
var<private> g_mouse: vec2<f32>;   // pointer ray's hit on the scale layer, world xz
var<private> g_press: f32;         // 0.5 hovering, 1.0 held

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let c = max(x, vec3<f32>(0.0));
    return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Wake memory with manual bilinear taps (the drift is a fraction of a pixel per frame)
fn wakeAt(pix: vec2<f32>, size: vec2<i32>) -> f32 {
    let base = floor(pix);
    let f = pix - base;
    let i = vec2<i32>(base);
    if (i.x < 0 || i.y < 0 || i.x >= size.x - 1 || i.y >= size.y - 1) { return 0.0; }
    if (i.x == 0 && i.y == 0) { return 0.0; }   // clock texel
    let a = textureLoad(dataTextureC, i, 0).a;
    let b = textureLoad(dataTextureC, i + vec2<i32>(1, 0), 0).a;
    let c = textureLoad(dataTextureC, i + vec2<i32>(0, 1), 0).a;
    let d = textureLoad(dataTextureC, i + vec2<i32>(1, 1), 0).a;
    return clamp(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), 0.0, 1.0);
}

fn disturbance(pxz: vec2<f32>) -> f32 {
    return (1.0 - smoothstep(0.0, 5.0, length(pxz - g_mouse))) * g_press;
}

fn map(pos: vec3<f32>) -> vec2<f32> {
    var p = pos;
    let breathingSpeed = u.zoom_params.z;
    let spacing = scaleSpacing();
    let hc = hexCell(p.xz, spacing);
    let cellPos = hc.pos;
    let cellId = hc.id;
    var q = p;
    q.x = cellPos.x;
    q.z = cellPos.y;
    let fbmVal = fbm(vec3<f32>(cellId.x, cellId.y, g_time * breathingSpeed * 0.5));
    let localTime = g_time * breathingSpeed + fbmVal * 6.28;
    var lift = sin(localTime) * 0.2 + 0.2;
    var tilt = cos(localTime) * 0.3;
    let repel = disturbance(p.xz);
    lift += repel * 1.5;
    tilt += repel * 1.5;
    q.y -= lift;
    let rM = rot2D(tilt);
    let tmp = rM * vec2<f32>(q.y, q.z);
    q.y = tmp.x;
    q.z = tmp.y;
    let size = vec2<f32>(spacing * 0.45, 0.05);
    let dScale = sdScale(q, size);
    let plasmaWarp = fbm(p * 0.5 + vec3<f32>(0.0, 0.0, -g_time * 2.0));
    let dPlasma = p.y + 1.0 - plasmaWarp * 0.5;
    if (dScale < dPlasma) {
        return vec2<f32>(dScale * 0.6, 1.0);
    }
    return vec2<f32>(dPlasma * 0.6, 2.0);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dims = vec2<f32>(u.config.z, u.config.w);
    let fragCoord = vec2<f32>(id.xy);
    if (fragCoord.x >= dims.x || fragCoord.y >= dims.y) { return; }
    var uv = (fragCoord * 2.0 - dims) / dims.y;
    uv.y = -uv.y; // texture row 0 is the top: world +y must point up the image (HEAD drew the sea upside down)
    g_time = u.config.x;
    g_audio = plasmaBuffer[0].x * 0.5;
    var ro = vec3<f32>(0.0, 5.0, g_time);
    let ta = ro + vec3<f32>(0.0, -1.0, 1.0);
    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));
    let rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    // pointer → sea: cast the pointer's own ray onto the scale layer with the same camera
    var muv = (u.zoom_config.yz * 2.0 - 1.0) * vec2<f32>(dims.x / dims.y, 1.0);
    muv.y = -muv.y;
    let mrd = normalize(muv.x * uu + muv.y * vv + 1.5 * ww);
    g_mouse = ro.xz + mrd.xz * min((0.2 - ro.y) / min(mrd.y, -0.02), 30.0);
    g_press = select(0.5, 1.0, u.zoom_config.w > 0.5);

    var t = 0.0;
    var d = 0.0;
    var m = 0.0;
    var glow = 0.0;
    let maxT = 30.0;
    for (var i = 0; i < 100; i++) {
        let p = ro + rd * t;
        let res = map(p);
        d = res.x;
        m = res.y;
        if (m == 2.0) {
            glow += 0.01 / (0.01 + abs(d));
        }
        if (d < 0.001 || t > maxT) { break; }
        t += d;
    }

    var col = vec3<f32>(0.0);
    var wake = 0.0;
    var alpha = 0.15;
    let size = vec2<i32>(textureDimensions(dataTextureC));
    let prevPhase = textureLoad(dataTextureC, vec2<i32>(0), 0).a;
    let dtFrame = min(fract(fract(g_time) - prevPhase), 0.1);
    let plasmaIntensity = u.zoom_params.y;
    let coreHeat = u.zoom_params.w;
    let audioPulse = 1.0 + g_audio * 5.0;

    // Iridescence parameters
    let filmThicknessBase = mix(200.0, 800.0, u.zoom_params.y);
    let filmIOR = mix(1.2f, 2.4f, 0.3f);
    let iridIntensity = mix(0.3, 1.5, u.zoom_params.z);

    if (t < maxT) {
        let p = ro + rd * t;
        let n = calcNormal(p);
        let v = -rd;
        alpha = mix(0.35, 1.0, exp(-t * 0.05));   // near water is opaque, distant haze thins out

        if (m == 1.0) {
            // ── Idea 5: growth circuli ──────────────────────────────────────
            // Fish scales grow in annual rings crossed by radial grooves: ridges tilt the normal
            // and step the film thickness, fading with distance before they can alias.
            let hc = hexCell(p.xz, scaleSpacing());
            let rN = clamp(length(hc.pos) / (scaleSpacing() * 0.45), 0.0, 1.0);
            let ridgePhase = rN * rN * 44.0 + hash21(hc.id) * 6.28;
            let ridgeFade = exp(-t * 0.09) * smoothstep(0.12, 0.35, rN);
            let radial = hc.pos / max(length(hc.pos), 1e-3);
            let groove = pow(abs(cos(atan2(radial.y, radial.x) * 9.0)), 24.0) * smoothstep(0.45, 0.8, rN) * ridgeFade;
            let nR = normalize(n + vec3<f32>(radial.x, 0.0, radial.y) * cos(ridgePhase) * 0.22 * ridgeFade);

            let l = normalize(vec3<f32>(1.0, 2.0, -1.0));
            let h = normalize(l + v);
            let ndotl = max(dot(nR, l), 0.0);
            let ndoth = max(dot(nR, h), 0.0);
            let fresnel = pow(1.0 - max(dot(n, v), 0.0), 5.0);

            // ═══ CHUNK: thin-film iridescence on scales ═══
            let cosTheta = sqrt(max(1.0 - (1.0 - max(dot(n, v), 0.0)) * 0.5, 0.01));
            let noiseVal = hash21(p.xz * 12.0 + g_time * 0.1) * 0.5
                         + hash21(p.xz * 25.0 - g_time * 0.15) * 0.25;
            // Idea 1 — meniscus pooling: the film drains toward each scale's rim, so
            // thickness climbs with radius from the cell centre -> concentric interference rings.
            // Idea 2 — breathing coupling: a lifted scale stretches its film (same per-cell phase as map()).
            let phase = g_time * u.zoom_params.z + fbm(vec3<f32>(hc.id.x, hc.id.y, g_time * u.zoom_params.z * 0.5)) * 6.28;
            let lifted = sin(phase) * 0.5 + 0.5;
            var thickness = filmThicknessBase * (0.7 + noiseVal) * mix(0.6, 1.25, rN * rN) * 0.55 + lifted * 160.0
                + sin(ridgePhase) * 55.0 * ridgeFade;
            // The 17-sample average is nearly grey at HEAD thicknesses; re-saturate around its luma.
            let filmRaw = thinFilmColor(thickness, cosTheta, filmIOR);
            let filmL = dot(filmRaw, vec3<f32>(0.299, 0.587, 0.114));
            let iridescent = max(mix(vec3<f32>(filmL), filmRaw, 2.6), vec3<f32>(0.0)) * iridIntensity;

            let diff = vec3<f32>(0.05, 0.05, 0.06) * ndotl;
            let spec = iridescent * pow(ndoth, 32.0) * 0.5;
            // HEAD showed the film only in a pow-32 spec lobe (scales read as flat brown); a body sheen keeps it visible.
            col = diff + spec + iridescent * fresnel * 0.2 + iridescent * (0.08 + 0.3 * ndotl) * 0.5;
            col *= (1.0 + sin(ridgePhase) * 0.14 * ridgeFade) * (1.0 - groove * 0.45);

            let plasmaProximity = exp(-p.y * 2.0);
            col += vec3<f32>(0.8, 0.2, 0.1) * plasmaProximity * 0.2 * plasmaIntensity * audioPulse;
            // Idea 3 — plasma transmission: a lifted scale lets the heat below shine through its
            // thin rim, tinted by the same film (back-lit, strongest on faces turned from the key light).
            let bleed = lifted * rN * (1.0 - ndotl) * plasmaProximity;
            col += iridescent * vec3<f32>(1.0, 0.45, 0.2) * bleed * 0.9 * plasmaIntensity * audioPulse;

            // ── Idea 4: photophore wake ─────────────────────────────────────
            // A disturbed scale lights a ring of cyan photophores that keeps glowing after the
            // pointer has gone. The memory lives in C.a; the camera drifts +z at 1 unit/s, so
            // this world point is looked up where last frame's camera saw it.
            let pv = p - (ro - vec3<f32>(0.0, 0.0, dtFrame));
            let pz = max(dot(pv, ww), 0.1);
            let puv = vec2<f32>(dot(pv, uu), dot(pv, vv)) * 1.5 / pz;
            let prevPix = (vec2<f32>(puv.x, -puv.y) * dims.y + dims) * 0.5;
            wake = max(disturbance(p.xz), wakeAt(prevPix, size) * 0.965 - 0.002);
            let pa = atan2(radial.y, radial.x);
            let dotRing = exp(-pow((rN - 0.8) * 9.0, 2.0)) * pow(0.5 + 0.5 * cos(pa * 16.0 + hash21(hc.id) * 6.28), 6.0);
            col += vec3<f32>(0.1, 0.95, 0.85) * wake * wake * (dotRing * 2.2 + 0.07) * (1.0 + g_audio);

        } else if (m == 2.0) {
            let heat = fbm(p * 2.0 - vec3<f32>(0.0, 0.0, g_time * 4.0)) * coreHeat;
            col = vec3<f32>(1.0, 0.2, 0.05) * heat * audioPulse * plasmaIntensity;
            col += vec3<f32>(0.1, 0.5, 1.0) * pow(heat, 3.0) * audioPulse * plasmaIntensity;
        }
    }

    col += vec3<f32>(1.0, 0.3, 0.1) * glow * 0.05 * plasmaIntensity * audioPulse * coreHeat;
    col = mix(col, vec3<f32>(0.01, 0.01, 0.02), 1.0 - exp(-t * 0.05));
    // ACES then display gamma (0.8 exposure keeps the picture's level close to HEAD's col / (col + 1))
    col = pow(acesToneMap(col * 0.8), vec3<f32>(0.4545));

    let isClock = id.x == 0u && id.y == 0u;
    textureStore(writeTexture, vec2<i32>(id.xy), vec4<f32>(col, clamp(alpha + wake * 0.2, 0.0, 1.0)));
    textureStore(dataTextureA, vec2<i32>(id.xy), vec4<f32>(col, select(wake, fract(g_time), isClock)));
    textureStore(writeDepthTexture, id.xy, vec4<f32>(t / maxT, 0.0, 0.0, 0.0));
}
