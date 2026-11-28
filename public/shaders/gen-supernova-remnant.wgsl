// ═══════════════════════════════════════════════════════════════════
//  Supernova Remnant
//  Category: generative
//  Features: expanding-shell, audio-shockwaves, gravitational-lensing, mouse-disturbance, chromatic-gas, mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Chunks From: previous supernova work + audio season patterns
//  Created: 2026-03-22
//  Updated: 2026-05-31
//  Upgraded: 2026-09-27, 2026-10-27, 2026-11-28
//  Ideas: radial ejecta fingers; shock-compressed shell knots; recombination afterglow (C advected outward, cooling to O III teal); pulsar lighthouse beams lighting only where there is gas
//  A packing: ACES display RGBA (premultiplied), read back as the afterglow
//  By: Grok (audio-driven shockwave evolution + mouse as gravitational perturber)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Explosion Energy, y=Shell Density, z=Chaos, w=Gas Opacity

// Noise functions
fn hash31(p: vec3<f32>) -> f32 {
    var p3 = fract(p * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn hash21(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn noise(p: vec3<f32>) -> f32 {
    let i = floor(p);
    var f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    
    let n = i.x + i.y * 157.0 + 113.0 * i.z;
    return mix(
        mix(
            mix(hash31(vec3<f32>(n + 0.0)), hash31(vec3<f32>(n + 1.0)), f.x),
            mix(hash31(vec3<f32>(n + 157.0)), hash31(vec3<f32>(n + 158.0)), f.x),
            f.y
        ),
        mix(
            mix(hash31(vec3<f32>(n + 113.0)), hash31(vec3<f32>(n + 114.0)), f.x),
            mix(hash31(vec3<f32>(n + 270.0)), hash31(vec3<f32>(n + 271.0)), f.x),
            f.y
        ),
        f.z
    );
}

// FBM for turbulence
fn fbm(p: vec3<f32>, octaves: i32) -> f32 {
    var v = 0.0;
    var a = 0.5;
    var pp = p;
    for (var i: i32 = 0; i < octaves; i++) {
        v += a * noise(pp);
        pp = pp * 2.0 + vec3<f32>(100.0);
        a *= 0.5;
    }
    return v;
}

// Turbulence displacement
fn turbulence(uv: vec2<f32>, t: f32, chaos: f32) -> vec2<f32> {
    let scale = 5.0;
    let n1 = fbm(vec3<f32>(uv * scale, t * 0.3), 4);
    let n2 = fbm(vec3<f32>(uv * scale + 100.0, t * 0.3), 4);
    return vec2<f32>(n1, n2) * chaos;
}

// Shell density at radius
fn shellDensity(r: f32, shellRadius: f32, thickness: f32) -> f32 {
    let d = abs(r - shellRadius);
    return smoothstep(thickness, 0.0, d);
}

// Temperature to color (blackbody approximation)
fn temperatureColor(temp: f32) -> vec3<f32> {
    // temp 0-1 maps from white-hot to cool red/purple
    if (temp > 0.8) {
        return mix(vec3<f32>(1.0, 1.0, 0.8), vec3<f32>(1.0, 1.0, 1.0), (temp - 0.8) / 0.2);
    } else if (temp > 0.6) {
        return mix(vec3<f32>(1.0, 0.8, 0.3), vec3<f32>(1.0, 1.0, 0.8), (temp - 0.6) / 0.2);
    } else if (temp > 0.4) {
        return mix(vec3<f32>(0.9, 0.4, 0.1), vec3<f32>(1.0, 0.8, 0.3), (temp - 0.4) / 0.2);
    } else if (temp > 0.2) {
        return mix(vec3<f32>(0.6, 0.2, 0.3), vec3<f32>(0.9, 0.4, 0.1), (temp - 0.2) / 0.2);
    } else {
        return mix(vec3<f32>(0.2, 0.1, 0.3), vec3<f32>(0.6, 0.2, 0.3), temp / 0.2);
    }
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Rayleigh-Taylor instability pattern
fn rayleighTaylor(uv: vec2<f32>, t: f32) -> f32 {
    let n1 = fbm(vec3<f32>(uv * 8.0, t * 0.2), 3);
    let n2 = fbm(vec3<f32>(uv * 16.0 + n1, t * 0.3), 3);
    return n1 * n2;
}

// Previous frame's display colour, bilinear (the outward drift is a fraction of a pixel to a few pixels)
fn afterglowAt(uvIn: vec2<f32>, size: vec2<i32>) -> vec4<f32> {
    let q = clamp(uvIn * vec2<f32>(size), vec2<f32>(0.0), vec2<f32>(size) - 1.001);
    let i = vec2<i32>(floor(q));
    let f = fract(q);
    let a = textureLoad(dataTextureC, i, 0);
    let b = textureLoad(dataTextureC, i + vec2<i32>(1, 0), 0);
    let c = textureLoad(dataTextureC, i + vec2<i32>(0, 1), 0);
    let d = textureLoad(dataTextureC, i + vec2<i32>(1, 1), 0);
    return clamp(mix(mix(a, b, f.x), mix(c, d, f.x), f.y), vec4<f32>(0.0), vec4<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    let pixel = vec2<i32>(global_id.xy);
    let uv = vec2<f32>(global_id.xy) / resolution;
    let t = u.config.x;
    
    // Grok upgrade: Audio seasons + mouse as gravitational perturber
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let explosionEnergy = mix(0.3, 1.5, u.zoom_params.x) * (1.0 + bass * 0.4);
    let shellDensityParam = mix(3.0, 12.0, u.zoom_params.y);
    let chaos = mix(0.1, 0.8, u.zoom_params.z) * (1.0 + mids * 0.6);  // Mids increase turbulence
    let gasOpacity = u.zoom_params.w;

    // Aspect correction
    let aspect = resolution.x / resolution.y;
    let p = (uv - 0.5) * vec2<f32>(aspect, 1.0);

    // Mouse as external gravitational mass (pulls/pushes the expanding shells)
    let mousePos = (u.zoom_config.yz - 0.5) * 2.0;
    let mouseInfluence = u.zoom_config.w;
    let gravPull = (p - vec2<f32>(mousePos.x, mousePos.y)) * mouseInfluence * 0.25;
    
    // Apply turbulence displacement + gravitational mouse perturbation
    let turb = turbulence(p + 0.5, t, chaos);
    let pTurb = p + turb * 0.1 + gravPull;
    
    // Polar coordinates
    let r = length(pTurb);
    let angle = atan2(pTurb.y, pTurb.x);
    
    // Generate multiple expanding shells
    var col = vec3<f32>(0.0);
    var totalDensity = 0.0;
    
    let numShells = i32(shellDensityParam);
    for (var i: i32 = 0; i < numShells; i++) {
        let fi = f32(i);
        
        // Each shell has different speed (inner shells faster)
        let speed = explosionEnergy * (1.0 + 0.2 * fi);
        let shellAge = fract(t * 0.05 * speed + fi * 0.1);
        // Idea 1 — Sedov-Taylor slowdown. Outer shells bunch as radius grows with age^(2/5).
        let shellRadius = pow(max(shellAge, 0.001), 0.4) * 0.8;
        
        // Shell thickness varies with age
        let thickness = 0.03 + 0.02 * shellAge;
        
        // Rayleigh-Taylor fingers at shell edge
        let fingers = rayleighTaylor(vec2<f32>(r, angle * 2.0), t + fi);
        let fingerMod = 1.0 + fingers * chaos;
        
        // Density with modulation
        let d = shellDensity(r * fingerMod, shellRadius, thickness);
        
        // Temperature decreases with age
        let temp = (1.0 - shellAge) * 0.9 + 0.1;
        
        // Add turbulence detail
        let detail = fbm(vec3<f32>(pTurb * 20.0, t * 0.5 + fi), 3);
        let knotPhase = angle * (12.0 + fi * 2.0) + fi * 1.7 + t * 0.08;
        let knots = pow(0.5 + 0.5 * cos(knotPhase + detail * 3.0), 5.0);
        let turbDensity = d * (0.7 + 0.3 * detail + 0.35 * knots);
        
        // Color with temperature
        let shellCol = temperatureColor(clamp(temp, 0.0, 1.0));
        
        // Accumulate with alpha blending
        col = col + shellCol * turbDensity * (1.0 - totalDensity);
        totalDensity = min(totalDensity + turbDensity, 1.0);
        // Idea 2 — reverse-shock rim on the inner edge, hotter than the shell body.
        let innerR = max(shellRadius - thickness * 1.6, 0.0);
        let reverse = smoothstep(thickness * 0.55, 0.0, abs(r * fingerMod - innerR));
        let reverseCol = temperatureColor(clamp(temp + 0.28, 0.0, 1.0));
        col = col + reverseCol * reverse * 0.55;
        let fingerPhase = angle * (9.0 + fi) + fi * 2.0 + fingers * 4.0;
        let fingerRidges = pow(0.5 + 0.5 * cos(fingerPhase), 12.0);
        let fingerEnvelope = smoothstep(innerR - thickness * 3.0, innerR, r) *
            (1.0 - smoothstep(shellRadius, shellRadius + thickness, r));
        let ejecta = fingerRidges * fingerEnvelope * chaos * 0.35;
        col += shellCol * ejecta;
        totalDensity = min(totalDensity + ejecta + reverse * 0.25, 1.0);
    }
    
    // Central star/core
    let coreRadius = 0.03 * explosionEnergy;
    let coreGlow = exp(-r / coreRadius);
    let coreCol = vec3<f32>(1.0, 0.95, 0.8) * coreGlow;
    col = col + coreCol * (1.0 - totalDensity);
    
    // Nebula background
    let nebula = fbm(vec3<f32>(p * 3.0, t * 0.1), 4);
    let nebulaCol = vec3<f32>(0.1, 0.05, 0.2) * nebula * 0.5;
    col = col + nebulaCol;
    
    // Shockwave front (rarefaction) — stronger and more colorful with treble
    let shockRadius = 0.6 + 0.1 * sin(t * 0.2);
    let shockWidth = 0.02;
    let shockDist = abs(r - shockRadius);
    let shock = smoothstep(shockWidth, 0.0, shockDist);
    let shockColor = mix(vec3<f32>(0.3, 0.5, 0.9), vec3<f32>(0.6, 0.8, 1.0), treble);
    col = col + shockColor * shock * (0.3 + treble * 0.4);
    
    // ── Idea 4: pulsar lighthouse. The neutron star left at the centre sweeps two synchrotron
    // beams; they are only visible where there is gas to light, so they flicker across the shells.
    let spin = t * 0.9;
    let along = abs(cos(angle - spin));
    let beam = pow(along, 90.0) + 0.3 * pow(along, 14.0);
    let gas = 0.35 * exp(-r * 7.0) + totalDensity * exp(-r * 2.4);
    let lit = beam * gas;
    // synchrotron light is its own emission: added after the gas premultiply so thin gas still glows
    let beamLight = vec3<f32>(0.3, 0.62, 1.0) * lit * (0.9 + 0.8 * treble);

    // Vignette
    let vignette = max(1.0 - r * 0.8, 0.0);
    col *= vignette;
    
    // Density-based alpha so outer gas is wispy (improved for compositing)
    let alpha = clamp(totalDensity * gasOpacity * (0.7 + explosionEnergy * 0.2), 0.0, 1.0);

    // Small chromatic tint on very hot/energetic areas
    let hot = smoothstep(0.7, 1.0, explosionEnergy);
    col = mix(col, col * vec3<f32>(1.0, 0.95, 0.9), hot * 0.2);
    col = acesToneMap(col * 1.15);

    let a = clamp(alpha, 0.0, 1.0);
    var outColor = vec4<f32>(min(col * a + beamLight, vec3<f32>(1.0)), max(a, min(lit, 1.0)));

    // ── Idea 3: recombination afterglow. Gas keeps shining after the shell has passed and coasts
    // outward with it: look 1 % closer to the centre in the last frame, then let red die first so
    // the wake cools to O III teal. max() keeps the live shells exactly as drawn and cannot run away.
    let centre = vec2<f32>(0.5);
    let drift = centre + (uv + 0.5 / resolution - centre) * 0.99;
    let old = afterglowAt(drift, vec2<i32>(textureDimensions(dataTextureC)));
    let trail = old * vec4<f32>(0.80, 0.915, 0.93, 0.915);
    outColor = max(outColor, trail);
    textureStore(writeTexture, pixel, outColor);
    textureStore(dataTextureA, pixel, outColor);
    textureStore(writeDepthTexture, pixel, vec4<f32>(1.0 - r * 0.5, 0.0, 0.0, 0.0));
}
