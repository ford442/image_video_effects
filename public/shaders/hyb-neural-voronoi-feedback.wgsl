// ═══════════════════════════════════════════════════════════════════
//  hyb-neural-voronoi-feedback
//  Category: hybrid
//  Features: voronoi, fbm-noise, feedback-decay, neural-dust,
//            alpha-passthrough, depth-passthrough, audio-reactive, upgraded-rgba
//  Upgraded: 2026-11-10, 2026-12-28
//  Ideas: honest C echo along the FBM drift; F2 synapse glow; action-potential
//         pulses along synapse seams; soma firing flash per cell
//  Ideas (2026-12-28): dendritic arbor from every soma; vesicle release across the seam after a cell fires; Hebbian
//         seams that warm and thicken when both cells fire together
//  Rescued (2026-12-28): no white wedges where two sites nearly meet or none is near; audio no longer scales absolute time; dust
//         grains hold a place instead of re-rolling every frame
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    let a = hash12(i + vec2<f32>(0.0, 0.0));
    let b = hash12(i + vec2<f32>(1.0, 0.0));
    let c = hash12(i + vec2<f32>(0.0, 1.0));
    let d = hash12(i + vec2<f32>(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

fn fbm2(p: vec2<f32>, octaves: i32) -> f32 {
    var value = 0.0;
    var amplitude = 0.5;
    var frequency = 1.0;
    for (var i: i32 = 0; i < octaves; i = i + 1) {
        value = value + amplitude * valueNoise(p * frequency);
        amplitude = amplitude * 0.5;
        frequency = frequency * 2.0;
    }
    return value;
}

struct VoronoiResult {
    dist: f32,
    dist2: f32,
    point: vec2<f32>,
    cell: vec2<f32>,
    point2: vec2<f32>,
    cell2: vec2<f32>,
};

fn voronoi2D(st: vec2<f32>, time: f32, chaos: f32) -> VoronoiResult {
    let i_st = floor(st);
    let f_st = fract(st);
    var result = VoronoiResult(8.0, 8.0, vec2<f32>(0.0), vec2<f32>(0.0), vec2<f32>(0.0), vec2<f32>(0.0));
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            var point = hash22(i_st + neighbor);
            point = 0.5 + 0.5 * sin(time * chaos + 6.2831 * point);
            let d = length(neighbor + point - f_st);
            if (d < result.dist) {
                result.dist2 = result.dist;
                result.point2 = result.point;
                result.cell2 = result.cell;
                result.dist = d;
                result.point = point;
                result.cell = i_st + neighbor;
            } else if (d < result.dist2) {
                result.dist2 = d;
                result.point2 = point;
                result.cell2 = i_st + neighbor;
            }
        }
    }
    return result;
}

fn glow(dist: f32, radius: f32, intensity: f32) -> f32 {
    return exp(-dist * dist / max(radius * radius, 1e-6)) * intensity;
}

fn iridescence(theta: f32, shift: f32) -> vec3<f32> {
    let t = theta * 4.0 + shift;
    return 0.5 + 0.5 * cos(vec3<f32>(t, t + 2.094, t + 4.189));
}

// Firing clock of a cell: x = phase in 0..1 since the last spike, y = which spike it was. Same period as the soma flash.
fn firing(cell: vec2<f32>, time: f32) -> vec2<f32> {
    let beat = time / mix(2.5, 6.0, hash12(cell + 3.1)) + hash12(cell);
    return vec2<f32>(fract(beat), floor(beat) % 64.0);
}

// Vesicles of one firing cell. `across` runs from its own side (negative) over the seam at 0 to the neighbour's side.
fn vesicles(across: f32, along: f32, clock: vec2<f32>, pairSeed: f32, px: f32) -> f32 {
    let pitch = 0.17;
    let k = floor(along / pitch);
    let h = hash22(vec2<f32>(k + clock.y * 3.0, pairSeed));
    let t = (clock.x - 0.02 - h.x * 0.10) / 0.30;
    if (t <= 0.0 || t >= 1.0) { return 0.0; }
    let centre = vec2<f32>(mix(-0.17, 0.17, t * t * (3.0 - 2.0 * t)), (k + 0.3 + 0.8 * h.y) * pitch);
    let r = length(vec2<f32>(across, along) - centre);
    return (1.0 - smoothstep(0.03, 0.03 + max(0.035, 1.5 * px), r)) * sin(t * 3.14159265) * step(h.y, 0.5);
}

fn historyCoord(uv: vec2<f32>, dimsI: vec2<i32>) -> vec2<i32> {
    return clamp(vec2<i32>(uv * vec2<f32>(dimsI)), vec2<i32>(0), dimsI - vec2<i32>(1));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = u.config.zw;
    let coord = vec2<i32>(gid.xy);
    if (gid.x >= u32(dims.x) || gid.y >= u32(dims.y)) {
        return;
    }
    let dimsI = vec2<i32>(dims);

    let uv = (vec2<f32>(coord) + 0.5) / dims;
    let src = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;
    let cellDensity = mix(4.0, 40.0, clamp(u.zoom_params.x, 0.0, 1.0));
    let drift = mix(0.0, 0.08, clamp(u.zoom_params.y, 0.0, 1.0));
    let dustAmt = mix(0.0, 1.0, clamp(u.zoom_params.z, 0.0, 1.0));
    let effectMix = mix(0.0, 1.0, clamp(u.zoom_params.w, 0.0, 1.0));

    let noiseBase = uv * 8.0 + vec2<f32>(time * 0.12);
    let driftNoiseA = fbm2(noiseBase, 4);
    let driftNoiseB = fbm2(noiseBase + vec2<f32>(5.3, 2.7), 4);
    let driftOffset = (vec2<f32>(driftNoiseA, driftNoiseB) - 0.5) * drift * 2.0;
    let fbUV = clamp(uv + driftOffset, vec2<f32>(0.0), vec2<f32>(1.0));
    let prev = textureLoad(dataTextureC, historyCoord(fbUV, dimsI), 0);
    let decay = mix(0.3, 0.7, clamp(u.zoom_params.y, 0.0, 1.0));
    let echoRGB = mix(src.rgb, prev.rgb, decay);

    let voro = voronoi2D(uv * cellDensity, time, 0.7);
    let cellPhase = voro.dist * 6.28318 + time * 0.6 + voro.cell.x * 0.3;
    let cellEdge = 1.0 - smoothstep(0.0, 0.55, voro.dist);
    let cellCol = iridescence(sin(cellPhase) * 0.5 + 0.5, time * 0.4) * cellEdge;
    let cellGlow = glow(voro.dist, 0.22, 0.5) * cellEdge;
    // Seam frame. `toSeam` is the true distance to the wall between the two nearest sites. F2 - F1 alone goes to zero over a
    // whole area when two sites nearly meet, and drew it as a solid white wedge; ordinary seams keep their F2 - F1 width.
    let site1 = voro.cell + voro.point;
    let site2 = voro.cell2 + voro.point2;
    let axis = site2 - site1;
    let axisLen = max(length(axis), 1e-3);
    let toSeam = (voro.dist2 * voro.dist2 - voro.dist * voro.dist) / (2.0 * axisLen);
    let synapse = 1.0 - smoothstep(0.0, 0.07 + treble * 0.03, max(voro.dist2 - voro.dist, toSeam));

    // Idea 3 — action-potential pulses: packets slide along each seam.
    let cellHash = hash12(voro.cell);
    let rel = uv * cellDensity - (voro.cell + voro.point);
    let along = dot(rel, vec2<f32>(-sin(cellHash * 6.2831), cos(cellHash * 6.2831)));
    let pulseT = fract(along * 1.5 - time * 0.6 - mids * 0.5 + cellHash * 7.0);
    let ap = synapse * smoothstep(0.82, 0.97, pulseT) * (1.0 - smoothstep(0.97, 1.0, pulseT));

    // Idea 4 — soma firing flash: each cell fires on its own period, then refracts.
    let clock1 = firing(voro.cell, time);
    let firePh = clock1.x;
    let fire = exp(-firePh * 9.0) * (1.0 + bass * 0.8) * (1.0 - smoothstep(0.0, 0.35, voro.dist));
    let somaRGB = iridescence(cellHash, time * 0.4) * fire * 0.6;

    // ── Idea (2026-12-28): dendritic arbor ──
    // Arms are counted in whole numbers per turn and their index wraps, so the atan2 cut never shows. |angle to the arm|
    // minus a spread that opens on the way out turns each arm into a fork. `reach` is 0 at the soma, 1 at the membrane.
    let px = cellDensity / dims.y;
    let reach = clamp(2.0 * voro.dist / max(voro.dist + voro.dist2, 1e-4), 0.0, 1.0);
    let arms = 3.0 + floor(hash12(voro.cell + 9.7) * 3.0);
    let turn = atan2(rel.y, rel.x) * arms / 6.2831853 + cellHash * 5.0;
    let armIdx = floor(turn);
    let armSeed = hash12(voro.cell + vec2<f32>(armIdx - arms * floor(armIdx / arms), 21.0));
    let waver = (armSeed - 0.5) * 0.7 * sin(voro.dist * 5.0 + armSeed * 6.0) + 0.08 * sin(time * 0.5 + armSeed * 17.0);
    let toArm = abs((fract(turn) - 0.5) * 6.2831853 / arms + waver);
    let fork = (0.12 + 0.22 * armSeed) * smoothstep(0.40, 0.95, reach);
    let armDist = abs(toArm - fork) * voro.dist;
    let armWidth = max(mix(0.045, 0.012, reach), 0.45 * px);
    let arbor = (1.0 - smoothstep(armWidth, armWidth + max(0.03, 1.2 * px), armDist))
        * smoothstep(0.10, 0.22, voro.dist) * (1.0 - smoothstep(0.86, 1.0, reach));
    let spikeAt = (reach - firePh * 6.0) * 3.5;
    let spikeOut = exp(-spikeAt * spikeAt);
    let arborRGB = (vec3<f32>(0.62, 0.70, 1.0) * 0.16 + iridescence(cellHash, time * 0.4) * spikeOut * (0.7 + bass * 0.5)) * arbor;

    // Both cells must see the same droplets, so the tangent and the seed are built from the unordered pair.
    let first = select(0.0, 1.0, voro.cell.x + voro.cell.y * 97.0 < voro.cell2.x + voro.cell2.y * 97.0);
    let tangent = vec2<f32>(-axis.y, axis.x) / axisLen * (first * 2.0 - 1.0);
    let alongSeam = dot(uv * cellDensity - 0.5 * (site1 + site2), tangent);
    let pairSeed = cellHash + hash12(voro.cell2);
    let clock2 = firing(voro.cell2, time);

    // ── Idea (2026-12-28): vesicle release ──
    let ves = max(vesicles(-toSeam, alongSeam, clock1, pairSeed, px), vesicles(toSeam, alongSeam, clock2, pairSeed, px));
    let vesRGB = vec3<f32>(0.45, 1.0, 0.85) * ves * 0.9;

    // ── Idea (2026-12-28): Hebbian seams ──
    let trace1 = smoothstep(0.0, 0.05, clock1.x) * exp(-clock1.x * 3.0);
    let trace2 = smoothstep(0.0, 0.05, clock2.x) * exp(-clock2.x * 3.0);
    let bond = smoothstep(0.22, 0.62, trace1 * trace2);
    let bondRGB = vec3<f32>(1.0, 0.48, 0.16) * bond * (1.0 - smoothstep(0.02, 0.12, toSeam))
        * (1.0 - smoothstep(0.10, 0.50, abs(alongSeam))) * 0.85;

    let dustScale = mix(32.0, 96.0, clamp(u.zoom_params.z, 0.0, 1.0));
    let dustUV = uv * dustScale;
    let dId = floor(dustUV);
    let dClock = time * 0.45 + hash12(dId + 5.5);
    let dEpoch = floor(dClock) % 64.0;
    let dRndX = hash12(dId + vec2<f32>(dEpoch * 7.0));
    let dRndY = hash12(dId + vec2<f32>(dEpoch * 7.0 + 17.0));
    let dFade = sin(fract(dClock) * 3.14159265);
    let dCenter = fract(dustUV) - vec2<f32>(dRndX, dRndY);
    let dDist = length(dCenter);
    let dMask = smoothstep(0.1, 0.0, dDist) * dFade * dFade * dustAmt;
    let dCol = iridescence(dRndX + time * 0.25, dRndY * 6.28318);
    let dustRGB = dCol * dMask * 2.0;

    let layerRGB = echoRGB + cellCol * 0.25 + cellGlow + dustRGB
        + vec3<f32>(0.9, 0.7, 1.0) * synapse * (0.22 + bass * 0.25 + mids * 0.1)
        + vec3<f32>(1.0, 0.95, 0.8) * ap * 1.2 + somaRGB
        + arborRGB + vesRGB + bondRGB;
    let outRGB = mix(src.rgb, layerRGB, effectMix);
    let alpha = clamp(src.a + synapse * 0.2 + ap * 0.2 + fire * 0.15 + dMask * 0.15 + arbor * 0.08 + ves * 0.2 + bond * 0.1, 0.0, 1.0);
    let outColor = vec4<f32>(acesToneMap(outRGB), alpha);

    textureStore(writeTexture, coord, outColor);
    textureStore(dataTextureA, coord, outColor);
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(depth + synapse * 0.04, 0.0, 1.0), 0.0, 0.0, 0.0));
}
