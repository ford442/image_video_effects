// ═══════════════════════════════════════════════════════════════════
//  Adaptive Mosaic
//  Category: geometric
//  Features: mouse-driven, depth-aware, audio-reactive, temporal, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-09-09, 2026-11-15, 2026-12-28
//  Ideas: local-variance subdivision; mortar mix from neighbor tesserae; directional grout lip; per-tessera glaze
//  Ideas (2026-12-28): nipped tesserae on strong edges; andamento tilt along the form; smalti glint per tile
//  A packing: display RGBA (C is color history)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

fn hash2f(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453);
}
fn hash22(p: vec2<f32>) -> vec2<f32> {
    let q = vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)));
    return fract(sin(q) * 43758.5453);
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn voronoi(p: vec2<f32>) -> vec2<f32> {
    let i = floor(p);
    let f = fract(p);
    var minDist = 8.0;
    var cellId  = 0.0;
    for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
            let nb     = vec2<f32>(f32(dx), f32(dy));
            let jitter = hash22(i + nb);
            let pt     = nb + jitter - f;
            let d      = length(pt);
            if (d < minDist) { minDist = d; cellId = hash2f(i + nb); }
        }
    }
    return vec2<f32>(minDist, cellId);
}

// Photo colour at a point of the aspect-corrected tile plane.
fn tileTap(p: vec2<f32>, aspectV: vec2<f32>) -> vec3<f32> {
    return textureSampleLevel(readTexture, u_sampler, clamp(p / aspectV, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
}

fn clickPulseAt(uv: vec2<f32>, time: f32) -> f32 {
    var pulse = 0.0;
    let rippleCount = min(u32(u.config.y), 50u);
    for (var i = 0u; i < rippleCount; i = i + 1u) {
        let ripple = u.ripples[i];
        let age = time - ripple.z;
        if (age >= 0.0 && age < 2.0) {
            let rd = length(uv - ripple.xy);
            pulse += exp(-rd * rd * 500.0) * (1.0 - age * 0.5);
        }
    }
    return pulse;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let resolution = u.config.zw;
    if (gid.x >= u32(resolution.x) || gid.y >= u32(resolution.y)) { return; }
    let uv    = vec2<f32>(gid.xy) / resolution;
    let time = u.config.x;
    let aspect = resolution.x / resolution.y;
    let held = step(0.5, u.zoom_config.w);

    let tileSize  = mix(0.01, 0.12, u.zoom_params.x);
    let depthBlend = u.zoom_params.y;
    let bevelW     = u.zoom_params.z * 0.12 + 0.01;
    let audioSens  = u.zoom_params.w;
    let bass = plasmaBuffer[0].x * audioSens;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let depth      = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;

    // Rescue (2026-12-28): tile size used to be a continuous per-pixel value, which sheared the
    // lattice into curved slivers. The same drivers now decide, once per tile, how often a fixed
    // base tile is halved; the joints of the last halving fade in, so nothing pops.
    let lum3 = vec3<f32>(0.299, 0.587, 0.114);
    let aspectV = vec2<f32>(aspect, 1.0);
    let mouse = u.zoom_config.yz;
    let focusRadius = mix(0.35, 0.55, held);
    let aUV = uv * aspectV;
    let base = max(tileSize, 0.01);
    var fs = base;
    var parentColor = vec3<f32>(0.0);
    var fade = 1.0;
    for (var level = 0; level < 3; level = level + 1) {
        if (fs * 0.5 < 0.004) { break; }
        let c = (floor(aUV / fs) + 0.5) * fs;
        let cUV = clamp(c / aspectV, vec2<f32>(0.0), vec2<f32>(1.0));
        let cDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, cUV, 0.0).r;
        var want = tileSize * mix(1.0, 0.3, cDepth * depthBlend) * (1.0 + bass * 0.25) * (1.0 - min(clickPulseAt(cUV, time), 1.5) * 0.35);
        want *= mix(0.2, 1.0, smoothstep(0.0, focusRadius, length(c - mouse * aspectV)));
        // Idea 1: local-variance subdivision — high-contrast cells go finer.
        let o = fs * 0.28;
        let l0 = dot(tileTap(c, aspectV), lum3);
        let l1 = dot(tileTap(c + vec2<f32>(o, 0.0), aspectV), lum3);
        let l2 = dot(tileTap(c - vec2<f32>(o, 0.0), aspectV), lum3);
        let l3 = dot(tileTap(c + vec2<f32>(0.0, o), aspectV), lum3);
        let l4 = dot(tileTap(c - vec2<f32>(0.0, o), aspectV), lum3);
        let lMean = (l0 + l1 + l2 + l3 + l4) * 0.2;
        let dl = vec4<f32>(l1, l2, l3, l4) - vec4<f32>(lMean);
        let lVar = (dot(dl, dl) + (l0 - lMean) * (l0 - lMean)) * 0.2;
        want *= mix(1.0, 0.5, smoothstep(0.008, 0.06, lVar));
        // Halvings still owed at this level; the split starts at 0.35 and is complete at 0.65.
        let owed = log2(fs / max(want, 0.003));
        let t = smoothstep(0.35, 0.65, owed);
        if (t <= 0.0) { break; }
        parentColor = tileTap(c, aspectV);
        fs = fs * 0.5;
        fade = t;
        if (t < 1.0) { break; }
    }

    let tileCoord = aUV / fs;
    let tileId    = floor(tileCoord);
    let inCell    = fract(tileCoord);

    let centerScaled = (tileId + 0.5) * fs;
    let sampleUV     = clamp(centerScaled / aspectV, vec2<f32>(0.0), vec2<f32>(1.0));
    var color = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).rgb;

    // Slope of the picture across this tile, shared by the two tile-setting ideas below.
    let gStep = fs * 0.42;
    let gA = tileTap(centerScaled + vec2<f32>(gStep, 0.0), aspectV);
    let gB = tileTap(centerScaled - vec2<f32>(gStep, 0.0), aspectV);
    let gC = tileTap(centerScaled + vec2<f32>(0.0, gStep), aspectV);
    let gD = tileTap(centerScaled - vec2<f32>(0.0, gStep), aspectV);
    let slope = vec2<f32>(dot(gA - gB, lum3), dot(gC - gD, lum3));
    let slopeLen = length(slope);
    let slopeDir = select(vec2<f32>(1.0, 0.0), slope / max(slopeLen, 0.0001), slopeLen > 0.0001);

    // ── Idea (2026-12-28): nipped tesserae ─────────────────────────
    // A tile that straddles a strong edge is cut in two along that edge. Each piece takes its
    // own colour from its own side, and the cut is grouted like any other joint.
    let nip = smoothstep(0.16, 0.30, slopeLen) * smoothstep(4.0, 8.0, fs * resolution.y);
    let side = dot(inCell - 0.5, slopeDir);
    let pieceColor = tileTap(centerScaled + slopeDir * fs * 0.36 * select(-1.0, 1.0, side >= 0.0), aspectV);
    color = mix(color, pieceColor, nip);
    color = mix(parentColor, color, fade);

    // ── Idea 2: per-tessera glaze ──────────────────────────────────
    // Same centre sample. The firing varies from tile to tile.
    let glaze = hash2f(tileId);
    let glazeG = hash2f(tileId + vec2<f32>(19.0, 3.0));
    let glazeB = hash2f(tileId + vec2<f32>(4.0, 11.0));
    color *= vec3<f32>(0.90 + glaze * 0.18, 0.93 + glazeG * 0.12, 0.88 + glazeB * 0.16);

    // ── Idea (2026-12-28): andamento ───────────────────────────────
    // Tiles are laid in courses that follow the form: near one, a tile turns by up to ~11 degrees
    // toward the nearest axis of the edge and shrinks to fit, and mortar fills the wedges.
    // sin(4 * angle) is the turn's sign and is smooth, so no tile flips.
    let cs2 = vec2<f32>(slopeDir.x * slopeDir.x - slopeDir.y * slopeDir.y, 2.0 * slopeDir.x * slopeDir.y);
    let turn = 2.0 * cs2.x * cs2.y * 0.19 * smoothstep(0.03, 0.14, slopeLen) * fade;
    let ct = cos(turn);
    let st = sin(turn);
    let q0 = inCell - 0.5;
    let q = vec2<f32>(q0.x * ct + q0.y * st, q0.y * ct - q0.x * st) * (abs(ct) + abs(st));
    // Joints made by a halving that is still fading in lie on odd tile borders.
    let odd = tileId - 2.0 * floor(tileId * 0.5);
    let innerSide = select(vec2<f32>(-1.0), vec2<f32>(1.0), odd < vec2<f32>(0.5));
    let open = (1.0 - fade) * 0.5 * step(vec2<f32>(0.0), q * innerSide);
    let dX       = clamp(0.5 - abs(q.x) + open.x, 0.0, 0.5);
    let dY       = clamp(0.5 - abs(q.y) + open.y, 0.0, 0.5);
    let cutSDF   = mix(0.5, min(abs(side), 0.5), nip * fade);
    let edgeSDF  = min(min(dX, dY), cutSDF);
    // Rescue (2026-12-28): a bevel wider than half the tile left no face at all, so small tiles
    // showed only mortar and the slider saturated early. It now closes in on the centre softly.
    let bevelRaw = bevelW / fs;
    let bevelPx  = bevelRaw / (1.0 + bevelRaw / 0.45);
    let bevel    = smoothstep(0.0, bevelPx, edgeSDF);
    // ── Idea 1: directional grout lip ──────────────────────────────
    // Upper-left light on the face the existing bevel SDF already names.
    let nearestIsX = f32(dX <= dY);
    let face = vec2<f32>(
        select(0.0, sign(inCell.x - 0.5), nearestIsX > 0.5),
        select(sign(inCell.y - 0.5), 0.0, nearestIsX > 0.5)
    );
    let lit = clamp(dot(face, vec2<f32>(-0.65, -0.85)) * 0.5 + 0.5, 0.0, 1.0);
    let lipLight = smoothstep(bevelPx, bevelPx * 2.5, edgeSDF) * mix(0.02, 0.22, lit);
    let groutDark = (1.0 - bevel) * mix(0.22, 0.0, lit);

    let groutRunner = pow(max(0.0, sin(edgeSDF * fs * 80.0 - time * 12.0 - bass * 3.0)), 12.0);
    let groutConveyor = pow(max(0.0, sin(dot(tileCoord, vec2<f32>(1.0, 0.7)) * 6.0 - time * 10.0)), 14.0);

    // Idea 2: mortar mix from 4-neighbor tesserae.
    let nL = textureSampleLevel(readTexture, u_sampler, clamp(((tileId + vec2<f32>(-0.5, 0.5)) * fs) / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let nR = textureSampleLevel(readTexture, u_sampler, clamp(((tileId + vec2<f32>(1.5, 0.5)) * fs) / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let nU = textureSampleLevel(readTexture, u_sampler, clamp(((tileId + vec2<f32>(0.5, -0.5)) * fs) / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let nD = textureSampleLevel(readTexture, u_sampler, clamp(((tileId + vec2<f32>(0.5, 1.5)) * fs) / vec2<f32>(aspect, 1.0), vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let mortar = (nL + nR + nU + nD) * 0.25 * (0.55 + mids * 0.15);
    color = mix(mortar, color, bevel) * (1.0 - groutDark) + lipLight + vec3<f32>(0.04) * groutRunner * groutConveyor;

    let voroFlicker = pow(max(0.0, sin(time * 8.0 + treble * 2.5)), 10.0);
    let voro     = voronoi(aUV / base * 0.5);
    let voroEdge = smoothstep(0.0, 0.1, voro.x);
    color = mix(color, color * voroEdge, u.zoom_params.x * 0.2 * (0.7 + voroFlicker * 0.3));

    // ── Idea (2026-12-28): smalti glint ────────────────────────────
    // Glass tesserae are pressed in at slightly different tilts. The pointer is a lamp held above
    // the wall: a tile flashes only when its own tilt sends that lamp to the viewer.
    let tilt = (hash22(tileId + vec2<f32>(7.0, 31.0)) - 0.5) * 0.75;
    let toLamp = mouse * aspectV - centerScaled;
    let half3 = normalize(normalize(vec3<f32>(toLamp, 0.45)) + vec3<f32>(0.0, 0.0, 1.0));
    let tileN = normalize(vec3<f32>(tilt + q0 * 0.10, 1.0));
    let glint = pow(max(dot(tileN, half3), 0.0), 220.0) * bevel * fade;
    color += (color * 0.9 + vec3<f32>(0.20, 0.18, 0.13)) * glint * (1.0 + treble * 0.3);

    let histDim = textureDimensions(dataTextureC);
    let histCoord = clamp(vec2<i32>(gid.xy), vec2<i32>(0), vec2<i32>(histDim) - vec2<i32>(1));
    let prev  = textureLoad(dataTextureC, histCoord, 0).rgb;
    let decay = 0.12 + bass * 0.05;

    let luma  = dot(color, vec3<f32>(0.299, 0.587, 0.114));
    let srcA = textureSampleLevel(readTexture, u_sampler, sampleUV, 0.0).a;
    let alpha = clamp(luma * 0.5 + 0.5 + depth * 0.15 + srcA * 0.1, 0.0, 1.0);
    // C holds display colour, so it is blended after ACES.
    let mapped = mix(acesToneMap(max(color, vec3<f32>(0.0))), prev, decay);
    let outCol = vec4<f32>(mapped, alpha);

    textureStore(dataTextureA, vec2<i32>(gid.xy), outCol);
    textureStore(writeTexture, vec2<i32>(gid.xy), outCol);
    textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(depth, 0.0, 0.0, 1.0));
}
