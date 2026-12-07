// ═══════════════════════════════════════════════════════════════
//  Nebulous Dream - Volumetric Alpha Upgrade
//  Category: artistic
//  Features: volumetric, depth-aware, temporal-feedback, mouse-driven, upgraded-rgba
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: smooth value-noise fbm; dust-lane extinction (per-channel Beer-Lambert reddening from the warp field); ionisation-front rim (fbm gradient at density edges); embedded stars dimmed by dust; pointer stirs the existing warp; Strömgren HII spheres (bass-swollen H-alpha ionisation fronts around hot stars); reflection-nebula blue scatter from the dust column; treble-deepened star scintillation; elephant-trunk pillars; Herbig-Haro jets; Bok globules in the dust lane; proplyd tadpoles inside the HII sphere
//  A packing: linear pre-ACES colour + alpha history; ACES on writeTexture only
//  A swirling vortex of rainbow candy clouds with physically-based
//  volumetric density and optical depth rendering.
//  
//  Scientific Implementation:
//  - FBM-generated density field with optical depth accumulation
//  - Beer-Lambert extinction for realistic cloud edges
//  - Flow-field warping with volumetric blending
//  - Temporal accumulation with density-based trails
// ═══════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

// Volumetric constants for nebula clouds
const SIGMA_T_NEBULA: f32 = 1.5;        // Nebula extinction
const SIGMA_S_NEBULA: f32 = 1.3;        // Scattering albedo
const STEP_SIZE: f32 = 0.02;            // Ray step through cloud

// ═══════════════════════════════════════════════════════════════
//  Noise & Color Utilities
// ═══════════════════════════════════════════════════════════════
fn hash21(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
    p3 = p3 + (dot(p3, p3 + vec3<f32>(33.33)));
    return fract((p3.x + p3.y) * p3.z);
}

fn hsv2rgb(h: f32, s: f32, v: f32) -> vec3<f32> {
    let c = v * s;
    let h6 = h * 6.0;
    let x = c * (1.0 - abs(fract(h6) * 2.0 - 1.0));
    var rgb = vec3<f32>(0.0);
    if (h6 < 1.0)      { rgb = vec3<f32>(c, x, 0.0); }
    else if (h6 < 2.0) { rgb = vec3<f32>(x, c, 0.0); }
    else if (h6 < 3.0) { rgb = vec3<f32>(0.0, c, x); }
    else if (h6 < 4.0) { rgb = vec3<f32>(0.0, x, c); }
    else if (h6 < 5.0) { rgb = vec3<f32>(x, 0.0, c); }
    else               { rgb = vec3<f32>(c, 0.0, x); }
    return rgb + vec3<f32>(v - c);
}

// Fractal Brownian Motion (FBM) for cloud noise
// Idea 1: smooth value noise. HEAD summed raw hash21 samples, i.e. per-pixel
// static instead of billowing cloud.
fn vnoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), w.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), w.x), w.y);
}

fn fbm(p: vec2<f32>) -> f32 {
    var value = 0.0;
    var amplitude = 0.5;
    var frequency = 2.0;
    for (var i: i32 = 0; i < 5; i = i + 1) {
        value = value + amplitude * (vnoise(p * frequency) - 0.5);
        frequency = frequency * 2.1;
        amplitude = amplitude * 0.5;
    }
    return value;
}

// ═══════════════════════════════════════════════════════════════
//  Main Compute
// ═══════════════════════════════════════════════════════════════
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = u.config.zw;
    if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) { return; }

    var uv = vec2<f32>(gid.xy) / dims;
    let time = u.config.x;

    // ═══════════════════════════════════════════════════════════════
    //  Parameters. HEAD declared its own struct with zoom_params/zoom_config
    //  swapped, so the sliders were mis-routed (cloud scale was driven by
    //  time, flow/colour/persistence by the mouse). Roles now follow the
    //  saved JSON names; the four formerly-slider constants are fixed.
    // ═══════════════════════════════════════════════════════════════
    let cloudScale = u.zoom_params.x * 9.0 + 1.0;           // 1 - 10
    let flowSpeed = u.zoom_params.y * 0.4;                   // 0 - 0.4
    let colorSpeed = u.zoom_params.z * 0.2;                  // 0 - 0.2
    let persistence = u.zoom_params.w * 0.95;                // 0 - 0.95
    let cloudSharpness = 0.08;
    let satBoost = 1.0;
    let depthInf = 0.5;
    let blendStrength = 0.55;
    let mouse = u.zoom_config.yz;
    let mouseDown = u.zoom_config.w;

    // Sample depth for depth-aware effects
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // ═══════════════════════════════════════════════════════════════
    //  Create a swirling flow field
    // ═══════════════════════════════════════════════════════════════
    let flow_uv = uv * cloudScale * 0.3;
    // Rescue: Flow Speed used to multiply absolute time. The four rates are the
    // JSON-default ones (flowSpeed 0.2). The slider adds a bounded phase, and
    // each layer takes a different slice of it so the warp still shears.
    let flowPhase = (flowSpeed - 0.2) * 3.0;
    let q = vec2<f32>(
        fbm(flow_uv + time * 0.02 + flowPhase),
        fbm(flow_uv + vec2<f32>(5.2, 1.3) + time * 0.03 + flowPhase * 1.4)
    );
    
    // Use another FBM layer to stir the first one
    let r_uv = uv * cloudScale * 1.2 + q * 2.5;
    let r = vec2<f32>(
        fbm(r_uv + time * 0.04 + flowPhase * 1.8),
        fbm(r_uv + vec2<f32>(8.3, 2.8) + time * 0.05 + flowPhase * 2.2)
    );
    
    // Depth influences distortion amount
    let depthDistort = 1.0 + (1.0 - depth) * depthInf * 0.5;
    
    // Final distorted UV for sampling the clouds
    // Pointer stirs the existing warp: a gentle vortex around the cursor
    let dm = uv - mouse;
    let stir = vec2<f32>(-dm.y, dm.x) * exp(-dot(dm, dm) * 14.0) * (0.04 + 0.46 * mouseDown);
    let distortedUV = uv + q * 0.2 * depthDistort + r * 0.1 * depthDistort + stir;
    
    // ═══════════════════════════════════════════════════════════════
    //  Generate the Cloud Density with Volumetric Properties
    // ═══════════════════════════════════════════════════════════════
    let cloudNoise = fbm(distortedUV * cloudScale);
    
    // Reshape the noise to create billowy cloud shapes
    let rawDensity = smoothstep(0.0, cloudSharpness + 0.1, abs(cloudNoise) * 3.0);
    
    // ═══════════════════════════════════════════════════════════════
    //  Volumetric Light Transport
    // ═══════════════════════════════════════════════════════════════
    
    // Calculate optical depth
    let opticalDepth = rawDensity * STEP_SIZE * SIGMA_T_NEBULA;
    
    // Transmittance (Beer-Lambert): T = exp(-τ)
    let transmittance = exp(-opticalDepth);
    
    // Volumetric alpha: α = 1 - T
    let alpha = 1.0 - transmittance;
    
    // Effective density for rendering (0-1 range)
    let cloudDensity = rawDensity;

    // ═══════════════════════════════════════════════════════════════
    //  Generate Rainbow Candy Colors (In-scattered Light)
    // ═══════════════════════════════════════════════════════════════
    // Rescue: Color Speed multiplied absolute time. Default rate is 0.1.
    let baseHue = fract(distortedUV.x + distortedUV.y * 0.5 + time * 0.1 + (colorSpeed - 0.1) * 1.5);
    
    // Read the source video to influence the colors
    let srcColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0).rgb;
    let luminance = dot(srcColor, vec3<f32>(0.299, 0.587, 0.114));
    
    // In bright areas, make clouds more saturated and brighter
    let saturation = mix(0.7, satBoost, luminance);
    var value = mix(0.5, 1.0, luminance);
    
    // In-scattered light color (rainbow cloud)
    let cloudColor = hsv2rgb(baseHue, saturation, value);

    // ═══════════════════════════════════════════════════════════════
    //  Blend Clouds with Source Video
    // ═══════════════════════════════════════════════════════════════
    // Blend based on cloud density (alpha) and luminance
    let blendFactor = cloudDensity * smoothstep(0.1, 0.5, luminance) * blendStrength;
    
    // In-scattered light from cloud
    let inScattered = cloudColor * blendFactor * SIGMA_S_NEBULA;
    
    // ── Idea 2: dust-lane extinction. The warp magnitude |q| already computed
    // for the flow is reused as a dust column; per-channel Beer-Lambert
    // absorbs blue most, reddening the light behind a lane.
    let dust = smoothstep(0.08, 0.32, length(q)) * (1.0 - 0.5 * rawDensity);
    let dustT = exp(-dust * vec3<f32>(0.45, 0.85, 1.4));

    // ── Idea 9: Bok globules. Opaque knots in the dust lane, with a thin rim.
    // Not the trunks: those are radial and sit outside a Strömgren sphere.
    let bokP = distortedUV * cloudScale * 3.0;
    let bokId = floor(bokP);
    let bokH = hash21(bokId + 4.2);
    let bokC = vec2<f32>(hash21(bokId + 1.7), hash21(bokId + 8.9)) * 0.5 + 0.25;
    let bokD = length(fract(bokP) - bokC);
    let bokGate = step(0.78, bokH) * smoothstep(0.02, 0.12, dust);
    let bok = bokGate * exp(-bokD * bokD * 9.0);
    let bokRim = bokGate * exp(-(bokD - 0.32) * (bokD - 0.32) * 55.0);

    // ── Idea 3: ionisation-front rim. Gradient of the same fbm field: the
    // bright rim where hot gas meets the dust-bounded edge of a cloud.
    let np = distortedUV * cloudScale;
    let gx = fbm(np + vec2<f32>(0.02, 0.0)) - cloudNoise;
    let gy = fbm(np + vec2<f32>(0.0, 0.02)) - cloudNoise;
    let rim = clamp(length(vec2<f32>(gx, gy)) * 14.0, 0.0, 1.0) * cloudDensity;
    let rimColor = hsv2rgb(fract(baseHue + 0.45), 0.55, 1.0);

    // ── Idea 4: embedded stars, dimmed by the dust column and the cloud
    let sp = uv * vec2<f32>(dims.x / dims.y, 1.0) * 80.0;
    let cellId = floor(sp);
    let starH = hash21(cellId);
    let starPos = vec2<f32>(hash21(cellId + 7.1), hash21(cellId + 3.3)) * 0.6 + 0.2;
    let starD = length(fract(sp) - starPos);
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let twinkle = 1.0 - (0.25 + 0.35 * audio.z) * (0.5 - 0.5 * sin(time * 3.0 + starH * 40.0));
    let stars = step(0.975, starH) * exp(-starD * starD * 90.0) * twinkle;

    // ── Idea 5: Strömgren HII spheres. Sparse hot O-stars on a coarse grid ionise
    // a sharply bounded sphere of gas: H-alpha emission only where cloud density
    // exists, brightest at the ionisation front. Bass swells radius and emission.
    // ── Idea 6: reflection-nebula scatter. Outside the sphere the same starlight is
    // scattered by the dust column (Idea 2) toward blue.
    let hp = uv * vec2<f32>(dims.x / dims.y, 1.0) * 5.0;
    let hc = floor(hp - 0.5); // 2x2 nearest cells

    var hii = vec3<f32>(0.0);
    var refl = 0.0;
    var pillarAcc = 0.0;
    var jetCol = vec3<f32>(0.0);
    var proplydCol = vec3<f32>(0.0);
    for (var oy: i32 = 0; oy <= 1; oy = oy + 1) {
        for (var ox: i32 = 0; ox <= 1; ox = ox + 1) {
            let cid = hc + vec2<f32>(f32(ox), f32(oy));
            let ch = hash21(cid + 19.7);
            if (ch < 0.72) { continue; }
            let cpos = cid + fract(ch * vec2<f32>(37.13, 91.71)) * 0.3 + 0.35; // offsets from the same hash
            let d0 = length(hp - cpos);
            let d = length(hp - cpos + (q + r) * 0.35);
            let R = (0.26 + 0.14 * ch) * (1.0 + 0.25 * audio.x);
            let inside = 1.0 - smoothstep(R * 0.9, R, d);
            let fd = (d - R * 0.92) / (0.06 * R);
            let front = exp(-fd * fd);
            hii += vec3<f32>(1.0, 0.18, 0.28) * (inside * 0.3 + front * 0.8) * (0.1 + 0.9 * cloudDensity);
            refl += exp(-max(d - R, 0.0) * 5.0) * (1.0 - inside) * (1.0 - smoothstep(0.15, 0.3, d0 - R));
            hii += vec3<f32>(0.75, 0.85, 1.0) * exp(-d0 * d0 * 900.0) * 2.0;

            // ── Idea 7: elephant trunks. Three dust columns outside the sphere,
            // radial from this star. The disc interior (d < R) stays the HII colour.
            let ang = atan2(hp.y - cpos.y, hp.x - cpos.x);
            // cos(3θ) is continuous across the atan2 cut (3·2π is a full turn).
            let spoke = 0.5 - 0.5 * cos(ang * 3.0 + ch * 4.0);
            let pillar = exp(-spoke * spoke * 28.0) * smoothstep(R, R * 1.25, d) * exp(-max(d - R, 0.0) * 1.6);
            pillarAcc = pillarAcc + pillar;
            // ── Idea 8: Herbig-Haro jet. One bipolar axis per star, lit where it
            // still crosses cloud, starting at the ionisation front.
            let jetPerp = abs(sin(ang - ch * 6.2831853));
            let jet = exp(-jetPerp * jetPerp * 48.0) * smoothstep(R * 0.55, R * 1.05, d) * exp(-max(d - R, 0.0) * 1.1);
            jetCol = jetCol + vec3<f32>(0.35, 0.62, 1.0) * jet * (0.2 + 0.8 * cloudDensity);
            // ── Idea 10: proplyd tadpole. One warm knot inside the sphere,
            // pointing away from this star. The jet stays bipolar and exterior.
            let tailAng = abs(sin(ang - ch * 3.14159265));
            let along = d / max(R, 0.04);
            let tadpole = exp(-tailAng * tailAng * 14.0) * inside * exp(-(along - 0.45) * (along - 0.45) * 8.0);
            proplydCol = proplydCol + vec3<f32>(1.0, 0.48, 0.16) * tadpole * (0.45 + 0.55 * cloudDensity);
        }
    }
    hii *= (1.0 + 0.6 * audio.x);
    let reflCol = vec3<f32>(0.25, 0.45, 1.0) * refl * dust * 0.8;

    // Trunks shadow the gas and the photo behind them. They are outside the sphere.
    let trunk = clamp(pillarAcc, 0.0, 1.0);
    let trunkShade = 1.0 - 0.72 * trunk;
    let globuleShade = 1.0 - 0.85 * clamp(bok, 0.0, 1.0);

    // Transmitted source color (dust-reddened, trunk-shadowed, globule-blocked)
    let transmitted = srcColor * transmittance * dustT * trunkShade * globuleShade;

    // Volumetric blend
    let blendedColor = inScattered * mix(vec3<f32>(1.0), dustT, 0.5) * trunkShade * globuleShade + transmitted
                     + rimColor * rim * 0.35 * blendStrength * trunkShade
                     + vec3<f32>(1.0, 0.92, 0.85) * stars * dustT.g * (1.0 - 0.7 * cloudDensity)
                     + (hii * mix(vec3<f32>(1.0), dustT, 0.6) + reflCol) * blendStrength * trunkShade
                     + jetCol * 0.55 * blendStrength
                     + proplydCol * 1.35 * blendStrength
                     + vec3<f32>(1.0, 0.78, 0.45) * bokRim * 1.15;
    
    // ═══════════════════════════════════════════════════════════════
    //  Feedback Loop for Smoky Trails
    // ═══════════════════════════════════════════════════════════════
    let prev = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
    let prevFrame = prev.rgb;
    let prevAlpha = prev.a;
    
    // Blend the current frame with the dimmed previous frame
    let temporalBlend = 0.7 + persistence * 0.25;
    let finalColor = mix(blendedColor, prevFrame, persistence);
    let finalAlpha = mix(alpha, prevAlpha, persistence * 0.5);
    
    // Store this frame's result for the next frame
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(finalColor, finalAlpha));

    // ═══════════════════════════════════════════════════════════════
    //  Output with Volumetric Alpha
    // ═══════════════════════════════════════════════════════════════
    let hdr = max(finalColor, vec3<f32>(0.0));
    let display = clamp((hdr * (2.51 * hdr + 0.03)) / (hdr * (2.43 * hdr + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
    textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(display, finalAlpha));
    textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depth, opticalDepth, 0.0, finalAlpha));
}
