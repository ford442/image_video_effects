// ═══════════════════════════════════════════════════════════════════
//  Encaustic Wax Blackbody
//  Category: advanced-hybrid
//  Features: encaustic-wax, blackbody-radiation, HDR, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: cooling skin on waxDetail; iron/brush ridges along height tangent; fused layer terraces with lit step risers; melt-front meniscus rim that glows by blackbody; wax bloom; gravity drips; residual-heat melt wake (dataTextureC); re-solidification crust front
//  A packing: STATE (not colour) — r = held melt heat 0..1, g = frame clock (time mod 8 s),
//             b = 0, a = validity tag in (-107,-106]; read back from dataTextureC per texel
// ═══════════════════════════════════════════════════════════════════
//  Combines physical encaustic wax simulation with blackbody thermal
//  radiation coloring. Wax thickness maps to temperature — thick
//  pooled wax glows like cooling magma, thin glaze shows underlying
//  image through amber-tinted translucency. Mouse melts wax creating
//  localized hotspots that radiate physically-correct color.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn noise(p: vec2<f32>) -> f32 {
    var i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i + vec2<f32>(0.0, 0.0)), hash(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash(i + vec2<f32>(0.0, 1.0)), hash(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}

fn fbm(p: vec2<f32>) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var shift = vec2<f32>(100.0);
    let rot = mat2x2<f32>(cos(0.5), sin(0.5), -sin(0.5), cos(0.5));
    var pp = p;
    for (var i = 0; i < 5; i++) {
        v += a * noise(pp);
        pp = rot * pp * 2.0 + shift;
        a *= 0.5;
    }
    return v;
}

fn blackbodyColor(temperatureK: f32) -> vec3<f32> {
    let t = clamp(temperatureK / 1000.0, 0.5, 30.0);
    var r: f32;
    var g: f32;
    var b: f32;
    if (t <= 6.5) {
        r = 1.0;
        g = clamp(0.39 * log(t) - 0.63, 0.0, 1.0);
        b = select(0.0, clamp(0.54 * log(max(t - 1.0, 0.05)) - 1.0, 0.0, 1.0), t > 1.05);
    } else {
        r = clamp(1.29 * pow(t - 0.6, -0.133), 0.0, 1.0);
        g = clamp(1.29 * pow(t - 0.6, -0.076), 0.0, 1.0);
        b = 1.0;
    }
    let radiance = pow(t / 6.5, 4.0);
    return vec3<f32>(r, g, b) * radiance;
}

fn toneMapACES(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3(0.0), vec3(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) { return; }

    let coord = vec2<i32>(global_id.xy);
    var uv = vec2<f32>(global_id.xy) / resolution;
    let aspect = resolution.x / max(resolution.y, 1.0);
    var mouse = u.zoom_config.yz;
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let waxThickness = u.zoom_params.x * 10.0;
    let textureStrength = u.zoom_params.y;
    let meltRadius = u.zoom_params.z;
    let thermalIntensity = mix(0.5, 3.0, u.zoom_params.w);

    let dist = distance(uv * vec2<f32>(aspect, 1.0), mouse * vec2<f32>(aspect, 1.0));
    var meltFactor = smoothstep(meltRadius + 0.1, meltRadius, dist) * (1.0 + bass * 0.15);
    // ── Idea: gravity drips ──
    // Hot wax runs downward (+v on an image) in a few lobes and uses the pool's own heat path.
    let below = uv.y - mouse.y;
    let xOff = abs((uv.x - mouse.x) * aspect);
    let dripSeed = noise(vec2<f32>(uv.x * 26.0 + mouse.x * 5.0, time * 0.12));
    let hang = smoothstep(0.58, 0.86, dripSeed) * exp(-max(below, 0.0) * 6.0) * exp(-xOff * 10.0) * step(0.004, below);
    meltFactor = max(meltFactor, hang * 0.82);

    let currentBlur = waxThickness + meltFactor * 10.0;
    let currentTexture = textureStrength * (1.0 - meltFactor * 0.5);

    let waxHeight = fbm(uv * 10.0);
    let waxDetail = fbm(uv * 25.0 + 100.0) * 0.5;
    let totalWaxHeight = waxHeight + waxDetail * 0.3;

    let distortUV = uv + vec2<f32>(waxHeight - 0.5) * 0.01 * currentTexture;

    var colorSum = vec3<f32>(0.0);
    var totalWeight = 0.0;
    let texel = 1.0 / resolution;

    for (var x = -2.0; x <= 2.0; x += 1.0) {
        for (var y = -2.0; y <= 2.0; y += 1.0) {
            let offset = vec2<f32>(x, y) * currentBlur * texel;
            let weight = 1.0 / (1.0 + length(vec2<f32>(x, y)));
            colorSum += textureSampleLevel(readTexture, u_sampler, distortUV + offset, 0.0).rgb * weight;
            totalWeight += weight;
        }
    }

    var finalColor = colorSum / totalWeight;

    let h1 = fbm((uv + vec2<f32>(texel.x, 0.0)) * 10.0);
    let h2 = fbm((uv + vec2<f32>(0.0, texel.y)) * 10.0);
    let normal = normalize(vec3<f32>(h1 - waxHeight, h2 - waxHeight, 0.1));
    let lightDir = normalize(vec3<f32>(mouse.x - uv.x, mouse.y - uv.y, 0.5));
    let spec = pow(max(dot(normal, lightDir), 0.0), 10.0) * currentTexture * 0.5;
    finalColor += spec;

    // Idea 2 — iron / brush ridges along height-field tangent
    let g2 = vec2<f32>(h1 - waxHeight, h2 - waxHeight);
    let tdir = normalize(vec2<f32>(g2.y, -g2.x) + vec2<f32>(1.0e-5, 0.0));
    let ridge = pow(abs(sin(dot(uv * resolution, tdir) * 0.22 + totalWaxHeight * 6.0)), 8.0);
    finalColor += vec3<f32>(1.04, 0.96, 0.82) * ridge * currentTexture * (0.18 + treble * 0.08);

    // Idea 3 — fused layer terraces: wax laid in four passes; each riser catches the light
    let layerF = totalWaxHeight * 4.0;
    let layerFrac = fract(layerF);
    let riser = smoothstep(0.86, 1.0, layerFrac) + (1.0 - smoothstep(0.0, 0.08, layerFrac));
    let riserLit = clamp(riser, 0.0, 1.0) * max(dot(normalize(vec2<f32>(lightDir.x, lightDir.y) + vec2<f32>(1.0e-4, 0.0)), -g2 * 40.0), 0.0);
    finalColor += vec3<f32>(1.05, 0.95, 0.78) * riserLit * currentTexture * 0.35;
    finalColor *= 1.0 - clamp(riser, 0.0, 1.0) * currentTexture * 0.06;
    // Idea 4 — melt-front meniscus: a bead of liquid wax rims the heated pool
    let meniscus = clamp(meltFactor * (1.0 - meltFactor) * 4.0, 0.0, 1.0);

    let base_thickness = 0.3 + totalWaxHeight * 0.7;
    let melt_thickness = base_thickness + meltFactor * 0.4;
    var wax_alpha = mix(0.35, 0.92, melt_thickness * (0.5 + textureStrength * 0.5));
    let surface_relief = smoothstep(0.3, 0.7, waxHeight);
    wax_alpha *= mix(0.9, 1.0, surface_relief);
    let valley_depth = 1.0 - waxDetail;
    let translucency = mix(0.6, 1.0, valley_depth);
    wax_alpha *= translucency;
    let edge_mask = smoothstep(0.0, 0.15, melt_thickness);
    wax_alpha *= edge_mask;

    let luma = dot(finalColor, vec3<f32>(0.299, 0.587, 0.114));
    let tempRangeLow = 800.0;
    let tempRangeHigh = 6000.0;
    var temperature = mix(tempRangeLow, tempRangeHigh, melt_thickness * 0.7 + luma * 0.3);

    // Idea 1 — cooling skin: high-frequency waxDetail is cooler than valleys
    let skin = clamp(waxDetail * 2.0, 0.0, 1.0);
    temperature *= mix(1.12, 0.78, skin);

    let isMouseDown = u.zoom_config.w > 0.5;
    if (isMouseDown) {
        let mouseDist = length(uv - mouse);
        let mouseHeat = exp(-mouseDist * mouseDist * 400.0);
        temperature += mouseHeat * tempRangeHigh * 0.5;
    }
    temperature = clamp(temperature, 800.0, 12000.0);

    temperature += meniscus * 1400.0 * (0.6 + 0.4 * waxDetail);
    temperature = clamp(temperature, 800.0, 12000.0);

    let thermalColor = blackbodyColor(temperature) * thermalIntensity;
    let thermalBlend = smoothstep(0.4, 0.8, melt_thickness) * 0.6;
    finalColor = mix(finalColor, toneMapACES(thermalColor), thermalBlend);

    finalColor += vec3<f32>(1.0, 0.82, 0.55) * meniscus * pow(max(dot(normal, lightDir), 0.0), 6.0) * 0.3;

    // ── Idea: wax bloom ──
    // Cooled, unmelted skin grows a pale fatty veil. The pool stays clear of it.
    let bloomWax = clamp(skin * (1.0 - meltFactor) * (0.3 + 0.5 * textureStrength), 0.0, 1.0);
    finalColor = mix(finalColor, vec3<f32>(0.94, 0.92, 0.86), bloomWax * 0.22);

    let wax_tint = vec3<f32>(1.02, 0.98, 0.92);
    finalColor *= mix(vec3<f32>(1.0), wax_tint, melt_thickness * 0.5);
    let depth_darken = mix(1.0, 0.85, melt_thickness * textureStrength);
    finalColor *= depth_darken;

    wax_alpha = clamp(wax_alpha + ridge * 0.08 + riser * 0.04 + meniscus * 0.1 + mids * 0.03, 0.0, 1.0);

    // ── Idea 7: residual-heat melt wake (the dataTextureC read) ──
    // Wax the pool (or a drip) has just left does not freeze at once: it stays molten and
    // cools in real time. A holds the melt heat per texel; this frame's heat is
    // max(now, held·exp(-dt/τ)), τ = 0.45 s. Only the deficit (held − now) — wax still
    // hot behind the moving pool — glows, by blackbody, after ACES and on writeTexture only.
    let prevS = textureLoad(dataTextureC, coord, 0);
    let clock = time - floor(time / 8.0) * 8.0;
    let dtHeat = fract((clock - prevS.g) / 8.0) * 8.0;
    let heatValid = prevS.a > -107.0 && prevS.a <= -106.0 && dtHeat <= 0.5;
    let heatNow = clamp(meltFactor, 0.0, 1.0);
    let heldHeat = select(heatNow, max(heatNow, clamp(prevS.r, 0.0, 1.0) * exp(-dtHeat / 0.45)), heatValid);
    let residual = max(heldHeat - heatNow, 0.0);
    let emberT = 1200.0 + residual * 4800.0;
    let ember = toneMapACES(blackbodyColor(emberT) * thermalIntensity * 2.5);
    var shown = clamp(finalColor + ember * residual, vec3<f32>(0.0), vec3<f32>(1.0));
    // ── Idea 8: re-solidification crust front ──
    // As the wake cools through the freezing band its surface skins over: a thin pale
    // matte line that walks inward behind the pool as the wax sets.
    let crust = smoothstep(0.06, 0.12, residual) * (1.0 - smoothstep(0.12, 0.2, residual));
    shown = mix(shown, vec3<f32>(0.92, 0.88, 0.8), crust * 0.3);

    textureStore(writeTexture, global_id.xy, vec4<f32>(shown, wax_alpha));
    textureStore(dataTextureA, global_id.xy, vec4<f32>(heldHeat, clock, 0.0, -106.5));

    let depth = textureLoad(readDepthTexture, coord, 0).r;
    textureStore(writeDepthTexture, global_id.xy, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
