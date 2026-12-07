// ═══════════════════════════════════════════════════════════════════
//  Reality Tear
//  Category: interactive-mouse
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-05-23, 2026-11-19, 2026-12-06, 2026-12-07
//  Ideas: torn-paper curl; fiber pull; void parallax; charred inner lip and ash lip; fiber bridges across the void; ember wake; scorch trail
//  A packing: STATE (read back as dataTextureC): r = held burn heat, g = frame clock (time mod 8 s), b = held scorch,
//             a = tag in (-114,-113]. writeTexture keeps ACES display RGB + torn alpha
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;
// Ember wake / scorch trail (Ideas 6-7): real-time fade constants (s), A.a validity tag, frame-clock period (s).
const EMBER_TAU: f32 = 0.35;
const SCORCH_TAU: f32 = 1.6;
const WAKE_TAG: f32 = -113.5;
const CLOCK_P: f32 = 8.0;

fn hash21(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

fn aces(x_in: vec3<f32>) -> vec3<f32> {
    let x = max(x_in, vec3<f32>(0.0));
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn valueNoise2D(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let a = hash21(i + vec2<f32>(0.0, 0.0));
    let b = hash21(i + vec2<f32>(1.0, 0.0));
    let c = hash21(i + vec2<f32>(0.0, 1.0));
    let d = hash21(i + vec2<f32>(1.0, 1.0));
    let uu = f * f * (3.0 - 2.0 * f);
    return mix(mix(a, b, uu.x), mix(c, d, uu.x), uu.y);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) { return; }

    let coord = vec2<i32>(global_id.xy);
    let time = u.config.x;
    let uv = vec2<f32>(global_id.xy) / resolution;

    // Audio reactivity
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Params with audio modulation
    let radiusBase = u.zoom_params.x * 0.5 * (1.0 + bass * 0.4);
    let jaggedness = u.zoom_params.y * (1.0 + mids * 0.5);
    let borderWidth = u.zoom_params.z * 0.05 * (1.0 + treble * 0.6);
    let staticAmt = u.zoom_params.w;

    // Rescue: the spring in extraBuffer[133..137] was wiped every frame
    // (the engine rewrites all 256 floats), so the tear already sat on the
    // raw pointer. Pinned there; no dead write.
    let tearPos = u.zoom_config.yz;

    let aspectRatio = resolution.x / resolution.y;
    let uv_c = vec2<f32>(uv.x * aspectRatio, uv.y);
    let mouse_c = vec2<f32>(tearPos.x * aspectRatio, tearPos.y);

    let dist = distance(uv_c, mouse_c);
    let angle = atan2(uv_c.y - mouse_c.y, uv_c.x - mouse_c.x);

    // ── Angular FFT voices ────────────────────────────────────────────
    // 8 angular sectors around the tear edge, each voiced by its own
    // FFT bin so different wedges of the rim writhe to different
    // frequencies.
    let sector = u32((angle + PI) / TAU * 8.0) % 8u;
    // Rescue: plasmaBuffer[1..] is never uploaded. Wedges take bass and
    // treble, shaped around the circle, plus the live FFT bin.
    let sectorWave = 0.5 + 0.5 * sin(f32(sector) * 1.7 + time * 0.35);
    let fft = extraBuffer[5u + sector * 16u];
    let sectorVoice = bass * sectorWave * 0.85 + fft * 0.5;
    let sectorTreble = (0.25 + treble) * sectorWave;

    let noiseBase = valueNoise2D(vec2<f32>(angle * 3.0, time * 0.5)) * 0.5 +
                    valueNoise2D(vec2<f32>(angle * 10.0, time * 2.0)) * 0.5;
    let noiseVal = noiseBase * (1.0 + sectorVoice);

    let currentRadius = radiusBase + (noiseVal - 0.5) * jaggedness * radiusBase;

    // ── Idea 1: torn-paper curl ───────────────────────────────────
    // The lip lifts along the tangent of the existing rim. Away from
    // the rim the offset is zero and the photo is unmoved.
    let radial = uv_c - mouse_c;
    let radialDir = radial / max(length(radial), 0.0001);
    let tangent = vec2<f32>(-radialDir.y, radialDir.x);
    let edgeLift = 1.0 - smoothstep(0.0, max(borderWidth * 3.0, 0.004), abs(dist - currentRadius));
    let curl = tangent * edgeLift * max(borderWidth, 0.002) * (1.4 + jaggedness);
    // ── Idea 2: fiber pull ────────────────────────────────────────
    // Sparse angle bins just outside the hole yank the photo inward.
    // Jaggedness still owns how hard they pull.
    let fiber = smoothstep(0.62, 0.9, hash21(vec2<f32>(floor((angle + PI) * 18.0), 3.7)));
    let pastRim = dist - currentRadius;
    let outsideBand = smoothstep(0.0, max(borderWidth, 0.004), pastRim)
                    * (1.0 - smoothstep(0.0, 0.05 + jaggedness * 0.06, pastRim));
    let pull = -radialDir * fiber * outsideBand * (0.01 + jaggedness * 0.028);
    let tearWarp = curl + pull;
    let photoUV = clamp(uv + vec2<f32>(tearWarp.x / aspectRatio, tearWarp.y), vec2<f32>(0.0), vec2<f32>(1.0));

    let baseSample = textureSampleLevel(readTexture, u_sampler, photoUV, 0.0);
    let baseRGB = baseSample.rgb;
    let baseA = baseSample.a;

    // ── Idea 3: void parallax ─────────────────────────────────────
    // The hole looks through to a slightly enlarged copy. Static Noise
    // still scales the hash that is mixed over that copy.
    // Rescue: raw time re-rolled the void snow every frame. Hold each draw.
    let staticNoise = hash21(uv * 100.0 + floor(time * 4.0));
    let through = tearPos + (uv - tearPos) * 1.12;
    let distUV = clamp(through + vec2<f32>(staticNoise * 0.05), vec2<f32>(0.0), vec2<f32>(1.0));
    let distortedSample = textureSampleLevel(readTexture, u_sampler, distUV, 0.0);
    let voidStatic = vec3<f32>(staticNoise * staticAmt);
    let inverted = vec3<f32>(1.0) - distortedSample.rgb;
    let voidColor = mix(inverted, voidStatic, 0.5);

    // Border region (burning edge with per-sector treble flicker)
    let borderFactor = clamp((dist - currentRadius) / max(borderWidth, 0.0001), 0.0, 1.0);
    // ── Idea: ash on the outer lip. The orange burn stays; the outer half pales.
    let burnCore = vec3<f32>(1.0, 0.4, 0.1) * (2.0 + treble * 1.5) * (0.6 + sectorTreble * 0.9);
    let burnColor = mix(burnCore, vec3<f32>(0.80, 0.76, 0.68), smoothstep(0.62, 1.0, borderFactor) * 0.8);
    let borderColor = mix(burnColor, baseRGB, borderFactor);

    let inVoid = dist < currentRadius;
    let inBorder = (dist < currentRadius + borderWidth) && !inVoid;

    var finalRGB = baseRGB;
    finalRGB = select(finalRGB, borderColor, inBorder);
    finalRGB = select(finalRGB, voidColor, inVoid);

    // ── Click rifts ───────────────────────────────────────────────────
    // Each live ripple opens a small secondary tear at its click point:
    // the same void/border/select pipeline evaluated against a radius
    // that grows then collapses over ~1.5s (max ~0.15). Composition
    // with the main tear is fully branchless.
    var riftVoidMask = 0.0;
    var riftBorderMask = 0.0;
    var riftEdgeProx = 0.0;
    var riftBorderColor = vec3<f32>(0.0);
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let rp = u.ripples[i];
        let age = time - rp.z;
        if (age <= 0.0 || age > 1.5) { continue; }
        let life = age / 1.5;
        // Sine profile: grows to 0.15 at mid-life, collapses back to 0.
        let riftRadius = 0.15 * sin(life * PI);
        let rift_c = vec2<f32>(rp.x * aspectRatio, rp.y);
        let riftDist = distance(uv_c, rift_c);
        let riftInVoid = riftDist < riftRadius;
        let riftInBorder = (riftDist < riftRadius + borderWidth) && !riftInVoid;
        let riftBorderFactor = clamp((riftDist - riftRadius) / max(borderWidth, 0.0001), 0.0, 1.0);
        let riftBurn = mix(burnColor, baseRGB, riftBorderFactor);
        riftBorderColor = select(riftBorderColor, riftBurn, riftInBorder);
        riftVoidMask = max(riftVoidMask, select(0.0, 1.0, riftInVoid));
        riftBorderMask = max(riftBorderMask, select(0.0, 1.0, riftInBorder));
        riftEdgeProx = max(riftEdgeProx, 1.0 - smoothstep(0.0, borderWidth * 2.0, abs(riftDist - riftRadius)));
    }
    // Branchless composition: rift border under rift void, over main tear.
    finalRGB = select(finalRGB, riftBorderColor, riftBorderMask > 0.5);
    finalRGB = select(finalRGB, voidColor, riftVoidMask > 0.5);

    // ── Idea: fiber bridges. Bins that still hold draw a strand of the photo
    // across the hole, stretched thin toward the middle.
    let strandFreq = 5.0 + jaggedness * 3.0;
    let strand = 1.0 - smoothstep(0.06, 0.16, abs(fract((angle + PI) * strandFreq) - 0.5));
    let bridge = fiber * strand * select(0.0, 0.25 + 0.70 * (dist / max(currentRadius, 1e-4)), inVoid) * (1.0 - riftVoidMask);
    finalRGB = mix(finalRGB, baseRGB, clamp(bridge, 0.0, 1.0));

    // ── Idea: charred inner lip. Just inside the hole the paper is blackened.
    let charLip = select(0.0, 1.0, inVoid) * (1.0 - riftVoidMask)
                * (1.0 - smoothstep(0.0, max(borderWidth * 4.0, 0.012), currentRadius - dist));
    finalRGB = mix(finalRGB, finalRGB * vec3<f32>(0.08, 0.03, 0.02), charLip * 0.9);

    // Meaningful alpha: encodes whether pixel is torn, plus base alpha
    let edgeProx = max(1.0 - smoothstep(0.0, borderWidth * 2.0, abs(dist - currentRadius)), riftEdgeProx);
    let voidMask = max(select(0.0, 1.0, inVoid), riftVoidMask);
    let borderMask = max(select(0.0, 1.0, inBorder), riftBorderMask);
    let alpha = clamp(baseA * 0.4 + voidMask * 0.4 + borderMask * 0.6 + edgeProx * 0.3 + bass * 0.1 + bridge * 0.25 + charLip * 0.15, 0.0, 1.0);

    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    var display = aces(finalRGB);

    // ── Idea 6: ember wake. The burning border is hot paper: its coverage is held in A and cools in real time, so
    // where the tear has moved on (pointer, writhing rim, click rifts) the paper it left keeps glowing and cools from
    // the burn's own orange to dark red. Only the deficit (held − now) is drawn, after ACES, outside the hole: a
    // still rim draws nothing. History counts only if C carries this shader's tag and a clock ≤ 0.5 s old.
    // Held from a soft band a little wider than the burn border, so a fast pointer still leaves a continuous wake.
    let rimNear = abs(dist - currentRadius);
    let heatNow = clamp(max(borderMask, 1.0 - smoothstep(0.0, borderWidth * 2.0 + 0.02, rimNear)) * (1.0 - voidMask), 0.0, 1.0);
    let prevC = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(resolution) - vec2<i32>(1)), 0);
    let clockNow = time - floor(time / CLOCK_P) * CLOCK_P;
    let dtW = fract((clockNow - prevC.g) / CLOCK_P) * CLOCK_P;
    let validW = abs(prevC.a - WAKE_TAG) <= 0.5 && dtW > 0.0 && dtW <= 0.5;
    let heat = max(heatNow, select(0.0, clamp(prevC.r, 0.0, 1.0) * exp(-dtW / EMBER_TAU), validW));
    let ember = (heat - heatNow) * (1.0 - voidMask);
    // ── Idea 7: scorch trail. A slower held scorch browns the photo where the burn edge passed, then fades fully.
    let scorchNow = (1.0 - smoothstep(0.0, borderWidth * 3.0 + 0.035, rimNear)) * (1.0 - voidMask) * 0.8;
    let scorch = max(scorchNow, select(0.0, clamp(prevC.b, 0.0, 1.0) * exp(-dtW / SCORCH_TAU), validW));
    let scorchMark = (scorch - scorchNow) * (1.0 - voidMask) * (1.0 - borderMask);
    display = mix(display, display * vec3<f32>(0.45, 0.33, 0.22), clamp(scorchMark, 0.0, 1.0) * 0.4);
    let emberCol = mix(vec3<f32>(0.45, 0.05, 0.01), vec3<f32>(1.0, 0.55, 0.15), ember * ember) * (0.8 + sectorTreble * 0.4);
    display = clamp(display + emberCol * ember * (1.0 - display), vec3<f32>(0.0), vec3<f32>(1.0));

    textureStore(writeTexture, coord, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(heat, clockNow, scorch, WAKE_TAG));
}
