// ═══════════════════════════════════════════════════════════════════
//  Halftone Reveal
//  Category: artistic
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-09, 2026-11-02, 2026-12-07
//  Ideas: per-plate newsprint gain; highlight knockout; loupe twist; bitten dot edge; drying-ink wake; black-plate misregistration
//  A packing: state — r = held reveal coverage (drying ink), g,b = 0, a = -232 - 0.99*fract(t/8) (band (-233,-232] tag + clock).
//             C (previous A) is read at the same texel. writeTexture = ACES display RGBA (alpha unchanged).
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash2(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}

fn rotate2d(v: vec2<f32>, a: f32) -> vec2<f32> {
    let s = sin(a);
    let c = cos(a);
    return vec2<f32>(v.x * c - v.y * s, v.x * s + v.y * c);
}

fn rgbToCmyk(rgb: vec3<f32>) -> vec4<f32> {
    let k = 1.0 - max(max(rgb.r, rgb.g), rgb.b);
    let c = (1.0 - rgb.r - k) / (1.0 - k + 0.001);
    let m = (1.0 - rgb.g - k) / (1.0 - k + 0.001);
    let y = (1.0 - rgb.b - k) / (1.0 - k + 0.001);
    return vec4<f32>(c, m, y, k);
}

fn cmykToRgb(cmyk: vec4<f32>) -> vec3<f32> {
    return vec3<f32>(
        (1.0 - cmyk.x) * (1.0 - cmyk.w),
        (1.0 - cmyk.y) * (1.0 - cmyk.w),
        (1.0 - cmyk.z) * (1.0 - cmyk.w)
    );
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }

    let uv = vec2<f32>(global_id.xy) / resolution;
    let mouse = clamp(u.zoom_config.yz, vec2<f32>(0.0), vec2<f32>(1.0));
    let aspect = resolution.x / resolution.y;
    let dotSizeBase = mix(8.0, 140.0, u.zoom_params.x);
    let baseAngle = u.zoom_params.y * 3.14159265;
    let revealSize = u.zoom_params.z * 0.5 + 0.05;
    let magnify = mix(1.0, 3.5, u.zoom_params.w);
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x;
    let mids = audio.y;
    let treble = audio.z;

    let revealProgress = revealSize + bass * 0.06;
    let mouseDist = distance((uv - mouse) * vec2<f32>(aspect, 1.0), vec2<f32>(0.0));
    let revealMask = 1.0 - smoothstep(revealProgress, revealProgress + 0.1, mouseDist);

    // ── Idea 5: drying-ink wake — where the loupe has just passed, the screened ink is still wet and keeps showing,
    // then soaks back into the photo (real-time tau 0.2 s). A holds the reveal coverage as STATE, never colour.
    let coordI = vec2<i32>(global_id.xy);
    let time = u.config.x;
    let clock = fract(time / 8.0) * 8.0;
    let prevS = textureLoad(dataTextureC, coordI, 0);
    let inBand = prevS.a <= -232.0 && prevS.a > -233.0;
    let prevClock = clamp(-232.0 - prevS.a, 0.0, 0.99) / 0.99 * 8.0;
    let dtS = fract((clock - prevClock) / 8.0) * 8.0;
    let validS = inBand && dtS > 0.0 && dtS <= 0.5;
    let heldReveal = max(revealMask, select(0.0, clamp(prevS.r, 0.0, 1.0) * exp(-dtS / 0.2), validS));

    let loupe = smoothstep(0.12, 0.0, mouseDist);
    let effectiveDotSize = dotSizeBase * mix(1.0, 0.35, loupe);

    let zoomedUV = clamp((uv - mouse) / magnify + mouse, vec2<f32>(0.001), vec2<f32>(0.999));
    let depth = clamp(textureSampleLevel(readDepthTexture, non_filtering_sampler, zoomedUV, 0.0).r, 0.0, 1.0);
    let depthDotSize = effectiveDotSize * mix(1.2, 0.6, depth);

    let baseColor = textureSampleLevel(readTexture, u_sampler, mix(uv, zoomedUV, revealMask), 0.0).rgb;
    let lum = dot(baseColor, vec3<f32>(0.299, 0.587, 0.114));

    let cmyk = rgbToCmyk(baseColor);
    // ── Idea 1: loupe twist — the glass turns the screens a few degrees at its center
    let angles = vec4<f32>(baseAngle, baseAngle + 0.5236, baseAngle - 0.5236, baseAngle + 1.5708) + loupe * 0.22;
    let gridPos = (uv - mouse) * depthDotSize;

    let stippleScale = mix(1.4, 0.6, lum);

    let cGrid = rotate2d(gridPos * stippleScale, angles.x);
    let mGrid = rotate2d(gridPos * stippleScale, angles.y);
    let yGrid = rotate2d(gridPos * stippleScale, angles.z);
    // ── Idea 6: black-plate misregistration — the K plate lands a fraction of a cell off the CMY plates
    let kGrid = rotate2d(gridPos * stippleScale, angles.w) + vec2<f32>(0.12, -0.08);

    // ── Idea 2: bitten dot edge — the paper tooth nibbles each plate, and only under the glass
    let cBite = (hash2(floor(cGrid)) - 0.5) * 0.07 * revealMask;
    let mBite = (hash2(floor(mGrid) + vec2<f32>(19.0, 7.0)) - 0.5) * 0.07 * revealMask;
    let yBite = (hash2(floor(yGrid) + vec2<f32>(3.0, 23.0)) - 0.5) * 0.07 * revealMask;
    let kBite = (hash2(floor(kGrid) + vec2<f32>(11.0, 13.0)) - 0.5) * 0.07 * revealMask;
    let cDot = 1.0 - smoothstep(0.2, 0.55 + cBite, length(fract(cGrid) - 0.5)) * cmyk.x;
    let mDot = 1.0 - smoothstep(0.2, 0.55 + mBite, length(fract(mGrid) - 0.5)) * cmyk.y;
    let yDot = 1.0 - smoothstep(0.2, 0.55 + yBite, length(fract(yGrid) - 0.5)) * cmyk.z;
    let kDot = 1.0 - smoothstep(0.2, 0.55 + kBite, length(fract(kGrid) - 0.5)) * cmyk.w;

    // Idea 1: per-plate newsprint gain — cyan spreads more than black.
    let gainBase = 0.88 + mids * 0.08;
    let gainC = gainBase * 1.08;
    let gainM = gainBase * 1.04;
    let gainY = gainBase * 1.02;
    let gainK = gainBase * 0.96;
    let overlap = max(0.0, cDot + mDot - 1.0) * 0.08;
    var screened = vec4<f32>(
        clamp(1.0 - (1.0 - cDot) * gainC, 0.0, 1.0),
        clamp(1.0 - (1.0 - mDot) * gainM, 0.0, 1.0),
        clamp(1.0 - (1.0 - yDot) * gainY, 0.0, 1.0),
        clamp(1.0 - (1.0 - kDot) * gainK, 0.0, 1.0)
    );

    // Idea 2: highlight knockout — coated-stock specular punches AM holes.
    let knockout = smoothstep(0.72, 0.94, lum);
    screened = mix(screened, vec4<f32>(1.0), knockout * 0.85);

    let halftone = cmykToRgb(screened) + vec3<f32>(overlap);

    let paper = vec3<f32>(1.0, 0.98, 0.94) * (0.06 + hash2(uv * 600.0) * 0.03);

    let srcA = textureSampleLevel(readTexture, u_sampler, mix(uv, zoomedUV, revealMask), 0.0).a;
    let finalColor = acesToneMap(baseColor * (1.0 - heldReveal * 0.5) + halftone * heldReveal + paper);

    let dotDensity = (cmyk.x + cmyk.y + cmyk.z + cmyk.w) * 0.25;
    let alpha = clamp(revealMask * 0.35 + dotDensity * 0.3 + depth * 0.2 + bass * 0.05 + srcA * 0.1, 0.1, 0.92);
    let outDepth = clamp(depth + revealMask * 0.06, 0.0, 1.0);
    let outCol = vec4<f32>(finalColor, alpha);

    textureStore(writeTexture, vec2<i32>(global_id.xy), outCol);
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coordI, vec4<f32>(heldReveal, 0.0, 0.0, -232.0 - 0.99 * (clock / 8.0)));
}
