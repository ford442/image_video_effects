// ═══════════════════════════════════════════════════════════════════
//  Aurora Rift – Pass 1: Volumetric Raymarch
//  Category: lighting-effects
//  Features: multi-pass-1, volumetric, curl-flow, audio-reactive, depth-aware
//  Upgraded: 2026-10-18, 2026-12-06
//  Ideas: Birkeland vertical curtain folds, discrete atmospheric spectral emission, diffusion-rate temporal drift, rayed beads, dark gap, sharp lower border, pulsating aurora patches
//  A packing: volumetric data [RGB=aurora color, A=density] for Pass 2 compositor (raw field; no ACES by
//  design: pass 2 always runs after this in the same slot, overwrites writeTexture and applies ACES).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash2(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

fn hash4(p: vec4<f32>) -> f32 {
    let dot4 = dot(p, vec4<f32>(1.0, 57.0, 113.0, 157.0));
    return fract(sin(dot4) * 43758.5453123);
}

fn noise4d(p: vec4<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let uu = f * f * (3.0 - 2.0 * f);
    
    var sum = 0.0;
    for (var w: i32 = 0; w <= 1; w = w + 1) {
        for (var z: i32 = 0; z <= 1; z = z + 1) {
            for (var y: i32 = 0; y <= 1; y = y + 1) {
                for (var x: i32 = 0; x <= 1; x = x + 1) {
                    let corner = i + vec4<f32>(f32(x), f32(y), f32(z), f32(w));
                    let wx = select(1.0 - uu.x, uu.x, x == 1);
                    let wy = select(1.0 - uu.y, uu.y, y == 1);
                    let wz = select(1.0 - uu.z, uu.z, z == 1);
                    let ww = select(1.0 - uu.w, uu.w, w == 1);
                    sum = sum + wx * wy * wz * ww * hash4(corner);
                }
            }
        }
    }
    return sum * 2.0 - 1.0;
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let w = f * f * (3.0 - 2.0 * f);
    let a = hash2(i);
    let b = hash2(i + vec2<f32>(1.0, 0.0));
    let c = hash2(i + vec2<f32>(0.0, 1.0));
    let d = hash2(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn fbm(p: vec2<f32>, time: f32, octaves: i32) -> f32 {
    var sum = 0.0;
    var amp = 0.5;
    var freq = 1.0;
    for (var i: i32 = 0; i < octaves; i = i + 1) {
        // Rescue 2026-12-06: was raw hash2 (white noise), so curlNoise's /0.02 finite
        // difference turned the whole field into per-pixel confetti once pass 2 could see it.
        sum = sum + amp * (valueNoise(p * freq + time * 0.1) - 0.5);
        freq = freq * 2.0;
        amp = amp * 0.5;
    }
    return sum;
}

// 2026-12-06 cost trim: 3 octaves (value noise costs 4 hashes per octave).
fn curlNoise(p: vec2<f32>, time: f32) -> vec2<f32> {
    let eps = 0.01;
    let n1 = fbm(p + vec2<f32>(eps, 0.0), time, 3);
    let n2 = fbm(p + vec2<f32>(0.0, eps), time, 3);
    let n3 = fbm(p - vec2<f32>(eps, 0.0), time, 3);
    let n4 = fbm(p - vec2<f32>(0.0, eps), time, 3);
    return vec2<f32>(n2 - n4, n1 - n3) / (2.0 * eps);
}

fn voronoiCell(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    var best = 1e5;
    for (var y: i32 = -1; y <= 1; y = y + 1) {
        for (var x: i32 = -1; x <= 1; x = x + 1) {
            let cellPos = i + vec2<f32>(f32(x), f32(y));
            let seed = vec2<f32>(hash2(cellPos), hash2(cellPos + 13.37));
            let point = cellPos + seed - 0.5;
            let d = length(point - f);
            best = min(best, d);
        }
    }
    return best;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = u.config.zw;
    if (f32(gid.x) >= dims.x || f32(gid.y) >= dims.y) { return; }
    
    let coord = vec2<i32>(gid.xy);
    let uv = (vec2<f32>(gid.xy) + 0.5) / dims;
    let time = u.config.x;
    
    // Sliders
    let scale = u.zoom_params.x * 3.5 + 0.5;
    let flowSpeed = u.zoom_params.y * 2.8 + 0.2;
    let diffRate = u.zoom_params.z;
    let fbmOctaves = i32(u.zoom_params.w * 5.0 + 2.0);
    // Flow Speed keeps the old parallax gain (default 0.5 → 0.4). Emission
    // threshold stays at the old default so Diffusion Rate is the temporal mix.
    let depthParallax = 0.15 + u.zoom_params.y * 0.5;
    let emitThresh = 0.175;
    
    // 3-band audio
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // Sample source depth
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // Distance-based LOD
    let dist = length(uv - 0.5);
    let lodOctaves = i32(mix(f32(fbmOctaves), 2.0, smoothstep(0.3, 0.6, dist)));
    
    // Build the curl-flow field (depth-aware)
    let curl = curlNoise(uv * scale + depth * depthParallax, time * flowSpeed);
    
    // Multi-layer parallax
    var totalWarp = vec2<f32>(0.0);
    var totalWeight = 0.0;
    
    let w0 = 1.0 / (1.0 + abs(depth - 0.0) * 12.0);
    let a0 = curlNoise(uv * scale + curl * 0.3, time * flowSpeed);
    totalWarp += a0 * depthParallax * w0;
    totalWeight += w0;
    
    let w1 = 1.0 / (1.0 + abs(depth - 0.5) * 12.0);
    let a1 = curlNoise(uv * scale + curl * 0.3, time * flowSpeed * 2.0);
    totalWarp += a1 * depthParallax * w1;
    totalWeight += w1;
    
    let w2 = 1.0 / (1.0 + abs(depth - 1.0) * 12.0);
    let a2 = curlNoise(uv * scale + curl * 0.3, time * flowSpeed * 3.0);
    totalWarp += a2 * depthParallax * w2;
    totalWeight += w2;
    
    totalWarp = totalWarp / max(totalWeight, 0.0001);
    
    // Cellular foam & FBM
    let cellDist = voronoiCell(uv * scale * 2.0 + totalWarp);
    let fbmVal = fbm(uv * scale * 4.0 + curl, time, lodOctaves);
    let foamPattern = smoothstep(0.0, 0.12, cellDist) * 0.6 + smoothstep(0.2, 0.4, fbmVal) * 0.4;
    
    // 4-D hyper-noise
    let hyper = noise4d(vec4<f32>(uv * scale * 1.5, time * 0.4, depth * 2.0));
    let hyperMod = (hyper + 1.0) * 0.5;
    
    // Phase-interference wavefronts
    let waveA = sin(length(uv - 0.5) * 28.0 - time * 3.2);
    let waveB = sin(atan2(uv.y - 0.5, uv.x - 0.5) * 22.0 + time * 2.7);
    let waveC = sin(dot(uv - 0.5, vec2<f32>(1.1, 0.9)) * 30.0 - time * 4.1);
    let interference = (waveA * waveB * waveC + 1.0) * 0.5;
    
    // Combined pattern scalar
    var pattern = (foamPattern * 0.4 + hyperMod * 0.3 + interference * 0.3) *
                  (1.0 + (1.0 - depth) * 1.5);
    
    // IDEA 1: Geomagnetic Birkeland current vertical curtain folds
    // Vertical magnetic field striations with altitude-dependent pitch and flutter
    let curtainStriations = pow(0.5 + 0.5 * sin(uv.x * 120.0 + totalWarp.x * 20.0 + sin(uv.y * 30.0 + time * 2.0)), 3.0);
    pattern = mix(pattern, pattern * (0.6 + curtainStriations * 0.8), 0.5 + bass * 0.3);

    // Emissive plasma on cell borders
    let border = smoothstep(emitThresh, 1.0, smoothstep(0.08, 0.12, cellDist) * pattern * length(curl));

    // IDEA 2: Discrete atmospheric spectral emission physics
    // Oxygen 557.7nm green (lower altitude / high depth), Oxygen 630.0nm red (high altitude / low depth), Nitrogen 427.8nm blue fringes
    let oxygenGreen = vec3<f32>(0.1, 0.95, 0.3);
    let oxygenRed   = vec3<f32>(0.95, 0.15, 0.25);
    let nitrogenBlue = vec3<f32>(0.2, 0.4, 1.0);

    let altitude = 1.0 - depth;
    var spectralAurora = mix(oxygenGreen, oxygenRed, smoothstep(0.4, 0.9, altitude));
    spectralAurora = mix(spectralAurora, nitrogenBlue, border * (0.3 + treble * 0.5));

    // Base aurora color combined with spectral emission
    let plasma = mix(spectralAurora, vec3<f32>(1.0, 0.4, 0.9), border * 0.4);
    var auroraColor = mix(spectralAurora, plasma, border * 0.55);

    // Density calculation
    var density = pattern * (1.0 + border * 2.0) * (1.0 + bass * 0.6);

    // Idea: rayed beads — bright knots that climb the curtain folds.
    let beadY = fract(uv.y * 7.0 - time * (0.12 + u.zoom_params.y * 0.08) + totalWarp.x * 0.5);
    let bead = pow(max(1.0 - abs(beadY - 0.5) * 5.0, 0.0), 2.0);
    let beadMask = curtainStriations * bead;
    auroraColor += vec3<f32>(0.72, 1.0, 0.82) * beadMask * (0.22 + treble * 0.3);
    density += beadMask * 0.3;

    // Idea: dark gap — a narrow emission break under the curtains.
    let gapY = 0.64 + 0.03 * sin(time * 0.18 + uv.x * 4.0);
    let gap = exp(-pow((uv.y - gapY) / 0.011, 2.0));
    density *= 1.0 - 0.82 * gap;
    auroraColor *= 1.0 - 0.65 * gap;

    // ── Idea 6: sharp lower border ──────────────────────────────────────
    // Precipitating electrons stop near 100 km, so a curtain ends in a crisp
    // bottom edge and fades slowly upward (uv.y = 0 is the top in image mode).
    let borderY = 0.6 + 0.05 * sin(uv.x * 3.1 + time * 0.21) + totalWarp.x * 0.02;
    let belowEdge = smoothstep(borderY - 0.012, borderY + 0.012, uv.y);
    let upFade = exp(-max(borderY - uv.y, 0.0) * 1.6);
    let edgeLine = exp(-pow((uv.y - borderY) / 0.01, 2.0));
    density *= mix(0.55 + 0.45 * upFade, 0.22, belowEdge) + edgeLine * 0.9;
    auroraColor += vec3<f32>(0.55, 1.0, 0.65) * edgeLine * (0.25 + bass * 0.25);

    // ── Idea 7: pulsating aurora patches ────────────────────────────────
    // Diffuse morning-side patches blink on and off, each on its own 3–9 s
    // period; the rest of the curtain keeps its steady glow.
    let patchCell = floor(uv * vec2<f32>(5.0, 3.0) + totalWarp * 0.4);
    let patchHash = hash2(patchCell + vec2<f32>(3.7, 9.1));
    let patchPeriod = 3.0 + patchHash * 6.0;
    let patchOn = smoothstep(0.2, 0.0, abs(fract(time / patchPeriod + patchHash) - 0.25));
    let patchMask = step(0.45, patchHash);
    density *= mix(1.0, 0.45 + 1.1 * patchOn, patchMask);

    // IDEA 3: Diffusion-rate driven temporal ribbon drift from dataTextureC
    // diffRate actively blurs and blends previous frame auroral state
    let prevHistory = textureLoad(dataTextureC, coord, 0);
    let prevDensity = prevHistory.a;
    let prevColor = prevHistory.rgb;

    let temporalMix = clamp(diffRate * 0.4 + 0.05, 0.0, 0.5);
    density = mix(density, prevDensity, temporalMix);
    auroraColor = mix(auroraColor, prevColor, temporalMix * 0.7);

    // Interleaved Gradient Noise dither to reduce low-density quantization
    let ign = fract(52.9829189 * fract(dot(vec2<f32>(gid.xy), vec2<f32>(0.06711056, 0.00583715))));
    let ditheredColor = auroraColor + (ign - 0.5) * (1.0 / 255.0);

    // Pack volumetric handoff: RGB = color, A = density for Pass 2 compositor
    let volumetric = vec4<f32>(ditheredColor, density);
    textureStore(dataTextureA, coord, volumetric);

    // Pass-through input texture on writeTexture to preserve rendering pipeline chain
    let inputColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    textureStore(writeTexture, coord, inputColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
