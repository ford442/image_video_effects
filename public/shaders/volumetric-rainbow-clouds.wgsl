// ═══════════════════════════════════════════════════════════════
//  Volumetric Rainbow Clouds - PASS 1 of 2 with Scientific Alpha
//  Category: generative
//  Features: volumetric, depth-aware, mouse-driven, audio-reactive, upgraded-rgba
//  Upgraded: 2026-11-01, 2026-11-22, 2026-12-07
//  Ideas: trilinear value-noise density; light-march self-shadow toward the mouse light (Beer-Lambert, 12.2F); Henyey-Greenstein silver lining on thin edges (12.2F); scattering-angle corona fringe (cloud iridescence); wind shear (each slab drifts at its own speed and heading); in-cloud lightning (bass-gated flash cell lights the cloud where it is dense); evaporation hysteresis (C read: cloud condenses at once but evaporates in real time, so a thinning patch lingers as a pale wisp); cloud glory (coloured backscatter rings around the antisolar point on thin cloud)
//  A packing: A = state, not colour: (held column density D 0..1, frame clock = time mod 8 s, 0, tag -71.5); C reads it back.
//             writeTexture = ACES display RGBA (alpha = 1 - exp(-tau)) and depth are unchanged.
//  Rescue 2026-11-22: HEAD's view vector had no z component (viewPos.z = 0), so the specular term was exactly 0 everywhere
//          and normalize(0) was undefined at the centre pixel; the camera now sits in front of the slab.
//  Generates 3D noise clouds with volumetric density, lighting, and 
//  depth-aware rainbow coloring for prismatic effects.
//  
//  Volumetric Implementation:
//  - Layered 3D density sampling for optical depth
//  - Beer-Lambert extinction for each cloud layer
//  - Accumulated alpha from multiple scattering layers
//  
//  Outputs:
//    - writeTexture: Rainbow-colored clouds with RGBA
//    - writeDepthTexture: Cloud optical depth and depth information
//  
//  Next Pass: prismatic-3d-compositor.wgsl
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ACES filmic (Narkowicz) — display RGB only; stored A/sim fields stay linear.
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let v = max(x, vec3<f32>(0.0));
    return clamp((v * (2.51 * v + 0.03)) / (v * (2.43 * v + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Volumetric constants for rainbow clouds
const SIGMA_T_CLOUD: f32 = 1.8;         // Cloud extinction
const SIGMA_S_CLOUD: f32 = 1.6;         // High scattering albedo
const LAYER_THICKNESS: f32 = 0.5;       // Thickness of each cloud layer

fn hash3d(p: vec3<f32>) -> f32 {
    var p3 = fract(p * 0.1031);
    p3 = p3 + dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

// Idea 1: trilinear value noise. HEAD sampled hash3d raw, so the "clouds" were
// per-pixel static; smooth lattice interpolation gives real billows.
fn vnoise3d(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    let x00 = mix(hash3d(i), hash3d(i + vec3<f32>(1.0, 0.0, 0.0)), w.x);
    let x10 = mix(hash3d(i + vec3<f32>(0.0, 1.0, 0.0)), hash3d(i + vec3<f32>(1.0, 1.0, 0.0)), w.x);
    let x01 = mix(hash3d(i + vec3<f32>(0.0, 0.0, 1.0)), hash3d(i + vec3<f32>(1.0, 0.0, 1.0)), w.x);
    let x11 = mix(hash3d(i + vec3<f32>(0.0, 1.0, 1.0)), hash3d(i + vec3<f32>(1.0, 1.0, 1.0)), w.x);
    return mix(mix(x00, x10, w.y), mix(x01, x11, w.y), w.z);
}

fn fbm3d(p: vec3<f32>) -> f32 {
    var value = 0.0;
    var amplitude = 0.5;
    var frequency = 1.0;
    for (var i: i32 = 0; i < 6; i = i + 1) {
        value = value + amplitude * (vnoise3d(p * frequency) - 0.5);
        frequency = frequency * 2.1;
        amplitude = amplitude * 0.5;
    }
    return value;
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

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = vec2<f32>(u.config.z, u.config.w);
    if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) { return; }
    var uv = vec2<f32>(gid.xy) / dims;
    let time = u.config.x;
    // Mouse arrives as 0..1 canvas uv (HEAD divided it by pixel dims, parking the light at the corner)
    let mousePos = u.zoom_config.yz;

    let scale = max(0.001, u.zoom_params.x) * 5.0;
    let flowSpeed = u.zoom_params.y;
    let densityParam = u.zoom_params.z;
    let lightIntensity = u.zoom_params.w;
    let cameraZ = u.zoom_config.w;

    // Perspective transform
    var center = vec2<f32>(0.5, 0.5);
    let delta = uv - center;
    let perspective = 1.0 + cameraZ;
    let perspUV = center + delta / perspective;

    // ═══════════════════════════════════════════════════════════════
    //  Volumetric Cloud Layer Sampling
    //  Sample multiple depth layers and accumulate optical depth
    // ═══════════════════════════════════════════════════════════════
    
    // ── Idea 6: in-cloud lightning. Bass over a gate fires a flash cell inside the cloud at a position hashed from
    // the strike slot (2.5 strikes/s), decaying fast; it lights only where there is cloud (see the layer loop).
    // No bass -> flash = 0 -> HEAD's picture.
    let strikeClock = time * 2.5;
    let strikeSlot = floor(strikeClock);
    let strikePos = vec2<f32>(hash3d(vec3<f32>(strikeSlot, 1.7, 0.3)), hash3d(vec3<f32>(strikeSlot, 9.1, 4.2)));
    let strikeD = (perspUV - strikePos) * vec2<f32>(dims.x / dims.y, 1.0);
    let flash = smoothstep(0.25, 0.6, plasmaBuffer[0].x) * exp(-fract(strikeClock) * 7.0) * exp(-dot(strikeD, strikeD) * 10.0);

    // Light direction toward the mouse light (hoisted so each layer can march toward it)
    let lightPos = vec3<f32>(mousePos - vec2<f32>(0.5, 0.5), 1.0);
    let viewPos = vec3<f32>(perspUV - vec2<f32>(0.5, 0.5), 0.0);
    let lightDir = normalize(lightPos - viewPos);

    var totalOpticalDepth = 0.0;
    var accumulatedColor = vec3<f32>(0.0);
    var transmittance = 1.0;
    var normal = vec3<f32>(0.0, 0.0, 1.0);

    // Sample multiple depth layers to approximate 3D volumetric integration
    let numLayers = 3;
    for (var layer: i32 = 0; layer < numLayers; layer = layer + 1) {
        let layerZ = f32(layer) * LAYER_THICKNESS + time * flowSpeed * 0.1;
        // ── Idea 5: wind shear. Each slab slides at its own speed (0.06 / 0.14 / 0.26 noise-units/s) and a heading
        // sheared 0.4 per layer (toward +x, so the pattern is sampled upwind), scaled by Flow Speed. HEAD only
        // boiled the noise through z, so the slabs never slid past each other. Same position feeds the shadow march
        // and normal taps below.
        let windSpeed = 0.06 + 0.06 * f32(layer) + 0.02 * f32(layer * layer);
        let windVec = vec2<f32>(1.0, 0.4 * f32(layer)) * windSpeed * flowSpeed * time;
        let noisePos = vec3<f32>(perspUV * scale - windVec, layerZ);
        let noise = fbm3d(noisePos);
        
        // Layer density with falloff
        let layerWeight = 1.0 - f32(layer) * 0.3;
        let layerDensity = abs(noise) * layerWeight * densityParam * 3.5;
        
        // Calculate optical depth for this layer
        let layerOpticalDepth = layerDensity * LAYER_THICKNESS * SIGMA_T_CLOUD;
        totalOpticalDepth += layerOpticalDepth;
        
        // Transmittance through this layer
        let layerTransmittance = exp(-layerOpticalDepth);
        
        // Rainbow color for this layer based on position and time
        let hue = fract(atan2(noisePos.y, noisePos.x) / (2.0 * 3.14159) + time * 0.1 + f32(layer) * 0.1);
        let layerColor = hsv2rgb(fract(hue), 0.9, 1.0) * layerDensity * SIGMA_S_CLOUD;
        
        // ── Idea 1: light-march self-shadow (Beer-Lambert, 12.2F). One extra tap
        // toward the mouse light through the same fbm: cloud between this
        // layer and the light darkens it.
        let shadowNoise = fbm3d(noisePos + vec3<f32>(lightDir.xy * 0.35, lightDir.z * LAYER_THICKNESS));
        let shadowTau = abs(shadowNoise) * layerWeight * densityParam * 2.0 * LAYER_THICKNESS * SIGMA_T_CLOUD * 2.0;
        let lightShade = mix(0.3, 1.0, exp(-shadowTau));

        // Accumulate in-scattered light
        accumulatedColor += transmittance * layerColor * lightShade * (1.0 - layerTransmittance);
        // Idea 6: the flash lights this slab in proportion to its own opacity; cold white tinted 40 % by its hue.
        accumulatedColor += transmittance * (1.0 - layerTransmittance) * mix(vec3<f32>(0.8, 0.88, 1.0), hsv2rgb(fract(hue), 0.9, 1.0), 0.4) * flash * 6.0;
        
        // Update transmittance
        transmittance *= layerTransmittance;

        // Normal calculation for lighting
        let eps = 0.01;
        let dx = fbm3d(noisePos + vec3<f32>(eps, 0.0, 0.0)) - noise;
        let dy = fbm3d(noisePos + vec3<f32>(0.0, eps, 0.0)) - noise;
        normal = normal + normalize(vec3<f32>(dx, dy, eps * 2.0)) * layerWeight;
    }

    // Final cloud density from accumulated optical depth
    let cloudDensity = 1.0 - exp(-totalOpticalDepth);
    normal = normalize(normal);

    // Lighting from mouse as light source
    let diffuse = max(dot(normal, lightDir), 0.0);
    let reflectDir = reflect(-lightDir, normal);
    // Rescue: HEAD used normalize(-viewPos) with viewPos.z = 0, so viewDir had no z and specular was 0 everywhere.
    let viewDir = normalize(vec3<f32>(-viewPos.xy, 1.0));
    let specular = pow(max(dot(viewDir, reflectDir), 0.0), 32.0) * lightIntensity;

    // Rainbow color based on normal orientation and time
    let hue = (atan2(normal.y, normal.x) + time * 0.5) / (2.0 * 3.14159);
    let rainbow = hsv2rgb(fract(hue), 0.9, 1.0);

    // Combine lighting with volumetric color
    let litColor = rainbow * (diffuse + 0.3) + vec3<f32>(1.0,1.0,1.0) * specular;
    
    // Blend volumetric accumulated color with lit color
    var finalColor = mix(accumulatedColor, litColor * cloudDensity, 0.5);

    // ── Idea 2: Henyey-Greenstein silver lining (12.2F). Thin cloud near the
    // light line forward-scatters strongly; thick cores stay dark.
    let cosT = clamp(lightDir.z, -1.0, 1.0);
    let hgG = 0.6;
    let hgPhase = (1.0 - hgG * hgG) / pow(1.0 + hgG * hgG - 2.0 * hgG * cosT, 1.5);   // base >= (1-g)^2 > 0
    let thin = cloudDensity * (1.0 - cloudDensity) * 4.0;
    finalColor += vec3<f32>(1.0, 0.97, 0.9) * hgPhase * 0.06 * thin * lightIntensity;

    // ── Idea 3: scattering-angle corona fringe (cloud iridescence). Hue is
    // driven by the angle to the light and only appears on thin edges.
    let scatterAng = acos(cosT);
    let corona = hsv2rgb(fract(scatterAng * 2.2 + time * 0.05), 0.75, 1.0);
    finalColor += corona * thin * exp(-scatterAng * 1.6) * 0.15 * lightIntensity;

    // ── Idea 8: cloud glory. With the light behind the viewer, droplets backscatter into concentric coloured rings
    // around the antisolar point (the mouse light mirrored through the frame centre). Only thin cloud shows it
    // (a thick core scatters the rings away), scaled by Light Intensity.
    let antiPt = vec2<f32>(1.0) - mousePos;
    let gd = length((perspUV - antiPt) * vec2<f32>(dims.x / dims.y, 1.0));
    let gloryRing = 0.5 + 0.5 * cos(6.28318 * gd * 11.0);
    let glory = hsv2rgb(fract(0.62 - gd * 5.5), 0.7, 1.0) * gloryRing * exp(-gd * gd * 22.0);
    finalColor += glory * thin * 0.22 * lightIntensity;

    // Depth-based fog parameters
    let fogStart = 0.5;
    let fogEnd = 2.0;
    let depth = length(viewPos) + cloudDensity;
    let fogFactor = smoothstep(fogStart, fogEnd, depth);
    let fogColor = vec3<f32>(0.1, 0.0, 0.2);
    let fogged = mix(finalColor, fogColor, fogFactor);
    // ACES on display colour (clamped: the catalog fit maps negatives to bright)
    let hdr = max(fogged, vec3<f32>(0.0)) * 1.0;
    let finalWithFog = clamp((hdr * (2.51 * hdr + 0.03)) / (hdr * (2.43 * hdr + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));

    // ═══════════════════════════════════════════════════════════════
    //  Volumetric Alpha Output
    // ═══════════════════════════════════════════════════════════════
    
    // Alpha from total optical depth (Beer-Lambert)
    let finalAlpha = 1.0 - exp(-totalOpticalDepth);
    
    // Output RGBA
    // ── Idea 7: evaporation hysteresis (THE READ). Cloud condenses at once but evaporates slowly: where the column
    // density falls (the slabs shear past each other, the noise boils) the cloud lingers as a thinning wisp. The held
    // density D lives in A (state, not colour; the clouds are screen-anchored and drift a few px/s, so the same texel):
    // D = max(D_now, D_prev * exp(-dt / 1.2 s)) in real time (dt from the frame clock in A.y). Only the deficit
    // D - D_now is drawn, a soft mix toward a pale haze after the tone map (never brighter than the haze) on writeTexture only. Zero C, another effect's C (tag outside
    // (-72,-71]) or a stale clock hold nothing: frame 1 is HEAD. Gain < 1, clamped: bounded.
    let prevD = textureLoad(dataTextureC, vec2<i32>(gid.xy), 0);
    let clockNow = time - 8.0 * floor(time / 8.0);
    let dtEvap = fract((time - prevD.y) / 8.0) * 8.0;
    let evapOk = prevD.w <= -71.0 && prevD.w > -72.0 && dtEvap <= 0.5;
    let dHeld = max(cloudDensity, select(0.0, clamp(prevD.x, 0.0, 1.0), evapOk) * exp(-dtEvap / 1.2));
    let wisp = 1.0 - exp(-(dHeld - cloudDensity) / 0.04);
    let shown = mix(acesToneMap(finalWithFog), vec3<f32>(0.80, 0.77, 0.88), wisp * 0.3);
    textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(shown, finalAlpha));
    textureStore(dataTextureA, vec2<i32>(gid.xy), vec4<f32>(dHeld, clockNow, 0.0, -71.5));
    textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depth, totalOpticalDepth, 0.0, finalAlpha));
}
