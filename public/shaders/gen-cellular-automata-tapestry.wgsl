// ═══════════════════════════════════════════════════════════════════
//  Cellular Automata Tapestry
//  Category: generative
//  Features: multi-state-ca, evolving-rules, audio-mutation, mouse-nutrient, tapestry-weave, depth-pattern, temporal-texture, organic-evolution, semantic-alpha, temporal, chromatic, depth-aware, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-12-27
//  Ideas: kill-rate contour banding on the growth front; slow-rotating diffusion-anisotropy striping; spot nucleus; substrate halo; weft threads; apoptosis pits; replenishment wash; stoichiometric rim; mitotic furrow between nuclei; mordant grains in the hot reaction; dye bleed at thread crossings; selvedge on the long edges; abrash (slow mordant darkening by yarn lot)
//  A packing: raw sim (nextA, nextB, mordant depth 0..1, 1)
//  By: Grok (deep visual/audio flourish — seasonal plasma color climate, stronger mouse nutrient injector, semantic alpha from chemical energy + glow, richer final glaze)
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=diffA, y=diffB, z=feed, w=kill

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn threadHash(p: vec2<f32>) -> f32 {
  return fract(sin(dot(p, vec2<f32>(41.3, 289.1))) * 43758.5453);
}

// Yarn lots: horizontal bands of uneven height with a wavering edge. Returns how much
// mordant the lot takes, 0.25..1, softened across the boundary between two lots.
fn yarnLot(uv: vec2<f32>) -> f32 {
  let y = uv.y * 9.0 + 0.35 * sin(uv.y * 23.0) + 0.10 * sin(uv.x * 7.0 + uv.y * 5.0);
  let row = floor(y);
  let into = smoothstep(0.88, 1.0, fract(y));
  let lot = mix(threadHash(vec2<f32>(row, 3.0)), threadHash(vec2<f32>(row + 1.0, 3.0)), into);
  return 0.25 + 0.75 * lot;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let coord = vec2<i32>(global_id.xy);
    let res = vec2<i32>(i32(u.config.z), i32(u.config.w));
    if (coord.x >= res.x || coord.y >= res.y) {
        return;
    }

    let uv = vec2<f32>(f32(coord.x) / f32(res.x), f32(coord.y) / f32(res.y));

    var sumA = 0.0;
    var sumB = 0.0;
    var heatNear = 0.0; // mean A*B*B over the 3x3, for the mordant only
    let weightCenter = -1.0;
    let weightAdjacent = 0.2;
    let weightDiagonal = 0.05;

    let currentCenter = textureLoad(dataTextureC, coord, 0).xy;

    // Convolution 3x3 — exact loads: C is rgba32float history, never filtered.
    for(var i = -1; i <= 1; i++) {
        for(var j = -1; j <= 1; j++) {
            let offsetCoord = coord + vec2<i32>(i, j);
            // periodic boundary or clamp, let's clamp
            let clampedCoord = clamp(offsetCoord, vec2<i32>(0), res - vec2<i32>(1));
            let val = textureLoad(dataTextureC, clampedCoord, 0).xy;

            var weight = 0.0;
            if (i == 0 && j == 0) { weight = weightCenter; }
            else if (abs(i) == 1 && abs(j) == 1) { weight = weightDiagonal; }
            else { weight = weightAdjacent; }

            sumA += val.x * weight;
            sumB += val.y * weight;
            heatNear += val.x * val.y * val.y / 9.0;
        }
    }

    // Idea 2 — diffusion-anisotropy warp: a slow-rotating directional bias on
    // the axis taps grows oriented Turing stripes. Weights still sum to 1.0,
    // so the solver stays stable while the pattern gains a grain direction.
    let anisoPh = u.config.x * 0.12;
    let wAx = 0.25 + 0.12 * cos(anisoPh);
    let wAy = 0.25 - 0.12 * cos(anisoPh);
    let eC = textureLoad(dataTextureC, clamp(coord + vec2<i32>(1, 0), vec2<i32>(0), res - vec2<i32>(1)), 0).xy;
    let wC = textureLoad(dataTextureC, clamp(coord + vec2<i32>(-1, 0), vec2<i32>(0), res - vec2<i32>(1)), 0).xy;
    let nC = textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, 1), vec2<i32>(0), res - vec2<i32>(1)), 0).xy;
    let sC = textureLoad(dataTextureC, clamp(coord + vec2<i32>(0, -1), vec2<i32>(0), res - vec2<i32>(1)), 0).xy;
    sumA += (eC.x + wC.x) * (wAx - weightAdjacent) + (nC.x + sC.x) * (wAy - weightAdjacent);
    sumB += (eC.y + wC.y) * (wAx - weightAdjacent) + (nC.y + sC.y) * (wAy - weightAdjacent);

    var diffA = u.zoom_params.x;
    var diffB = u.zoom_params.y;
    var feed = u.zoom_params.z;
    var kill = u.zoom_params.w;

    // Modulate feed/kill based on video luminance
    let audio = clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(1.0));
    let bass = audio.x; let mids = audio.y; let treble = audio.z;

    // ═══ Chromatic dispersion on video input ═══
    let chromStrength = 0.005 + bass * 0.01;
    let vidR = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(chromStrength, 0.0), 0.0).r;
    let vidG = textureSampleLevel(readTexture, u_sampler, uv + vec2<f32>(0.0, chromStrength), 0.0).g;
    let vidB = textureSampleLevel(readTexture, u_sampler, uv - vec2<f32>(chromStrength * 0.5, chromStrength * 0.5), 0.0).b;
    let vidColor = vec3<f32>(vidR, vidG, vidB);

    let luminance = dot(vidColor, vec3<f32>(0.299, 0.587, 0.114));
    feed += (luminance * 0.02 - 0.01);
    kill -= (luminance * 0.01);

    // Timestep is a solver constant. u.config.y is the ripple count, not dt.
    let dt = 1.0;

    let A = currentCenter.x;
    let B = currentCenter.y;
    let reaction = A * B * B;

    var nextA = A + (diffA * sumA - reaction + feed * (1.0 - A)) * dt;
    var nextB = B + (diffB * sumB + reaction - (kill + feed) * B) * dt;

    // Mouse interaction — nutrient injector gated on press (zoom_config.w),
    // preserving the injector intent without flooding B whenever the cursor
    // merely rests near the canvas.
    let mouseDown = u.zoom_config.w > 0.5;
    let mouseDist = distance(uv, genPointerUv());
    if (mouseDist < 0.02 && mouseDown) {
        nextB = 1.0; // Inject chemical B at mouse
    }


    // Seed when this texel has never held chemistry. A time window (frame < 5)
    // misses every proof frame, and misses a shader opened after startup.
    let histEmpty = step(currentCenter.x + currentCenter.y, 1.0e-4);
    if (histEmpty > 0.5) {
        nextA = 1.0;
        nextB = select(0.0, 1.0, fract(sin(dot(uv, vec2<f32>(12.9898, 78.233))) * 43758.5453) > 0.99);
    }

    nextA = clamp(nextA, 0.0, 1.0);
    nextB = clamp(nextB, 0.0, 1.0);

    // Write back ping pong
    // ── Idea: abrash, the slow mordant darkening ──
    // Where the cloth has been reacting it takes iron, over tens of seconds, up to what its
    // yarn lot will hold. It leaves three times slower. The pointer lays fresh cloth.
    let mordOld = clamp(textureLoad(dataTextureC, coord, 0).z, 0.0, 1.0);
    let mordGoal = smoothstep(0.004, 0.025, heatNear) * yarnLot(uv);
    let mordRate = select(0.0006, 0.002, mordGoal > mordOld);
    var mordDepth = mordOld + (mordGoal - mordOld) * mordRate;
    if (mouseDist < 0.02 && mouseDown) { mordDepth *= 0.8; }
    if (histEmpty > 0.5) { mordDepth = 0.0; }
    mordDepth = clamp(mordDepth, 0.0, 1.0);
    textureStore(dataTextureA, coord, vec4<f32>(nextA, nextB, mordDepth, 1.0));

    // ═══ Deep seasonal plasma + semantic alpha (visual/audio flourish) ═══
    let season = fract(u.config.x * 0.018 + bass * 0.6); // slow evolving climate

    // Chemical stain from A/B. Audio is plasmaBuffer[0] only — not a 256-bin LUT.
    let stain = vec3<f32>(
        0.08 + nextB * 0.75,
        0.12 + nextB * 0.28 + (1.0 - nextA) * 0.22,
        0.22 + (1.0 - nextA) * 0.5
    );
    let seasonTint = vec3<f32>(0.6 + season * 0.5, 0.7 - season * 0.3, 0.9 - mids * 0.2);
    var mappedColor = mix(stain, stain * seasonTint, 0.35 + treble * 0.25);

    // Composite with audio-reactive weight
    let energy = nextB * (0.9 + bass * 0.4 + treble * 0.25);
    var outColor = mix(vidColor, mappedColor, energy * 1.35);
    outColor = acesToneMap(outColor);

    // Idea 1 — kill-rate contour banding: isochrone bands of B concentration
    // over the growth front, so band spacing reads local wave speed — a native
    // reaction-diffusion visualization, not a palette overlay.
    let bandF = fract(nextB * 6.0 + mids * 0.2);
    let bandEdge = smoothstep(0.0, 0.10, bandF) * smoothstep(1.0, 0.90, bandF);
    outColor = outColor + vec3<f32>(0.10, 0.14, 0.20) * (1.0 - bandEdge) * energy;

    // Idea: spot nucleus — local B maximum (negative laplacian), not an isochrone.
    let nucleus = smoothstep(0.42, 0.82, nextB) * smoothstep(-0.01, -0.09, sumB);
    outColor = outColor + vec3<f32>(0.95, 0.82, 0.45) * nucleus * 0.55;

    // Idea: substrate halo — depleted A ringing each colony, outside the core.
    let halo = smoothstep(0.9, 0.55, nextA) * smoothstep(0.12, 0.48, nextB) * (1.0 - smoothstep(0.62, 0.9, nextB));
    outColor = mix(outColor, vec3<f32>(0.55, 0.28, 0.08), halo * 0.5);

    // Idea: weft — threads across the anisotropy grain the solver already has.
    let weftAxis = vec2<f32>(-sin(anisoPh), cos(anisoPh));
    let weft = sin(dot(uv * vec2<f32>(f32(res.x), f32(res.y)), weftAxis) * 0.35);
    let weftLine = smoothstep(0.86, 0.97, abs(weft));
    outColor = outColor + vec3<f32>(0.55, 0.42, 0.28) * weftLine * energy * 0.4;

    // Idea: apoptosis pit — B falling while A recovers, a dark hole in the colony.
    let dying = smoothstep(0.0, 0.08, B - nextB) * smoothstep(0.0, 0.06, nextA - A);
    outColor = mix(outColor, vec3<f32>(0.02, 0.01, 0.03), dying * 0.7);

    // ── Idea: replenishment wash — feed rebuilding substrate the colony left ──
    let replen = feed * (1.0 - A);
    let wash = smoothstep(0.008, 0.04, replen) * smoothstep(0.55, 0.12, nextB);
    outColor = mix(outColor, vec3<f32>(0.72, 0.78, 0.66), wash * 0.4);

    // ── Idea: stoichiometric rim — the reaction peaks off the nucleus ──
    let stoich = smoothstep(0.004, 0.03, reaction) * (1.0 - nucleus);
    outColor = outColor + vec3<f32>(1.0, 0.50, 0.22) * stoich * 0.45;

    // Mitotic furrow: B is a local minimum between two nuclei.
    let furrow = smoothstep(0.015, 0.07, sumB) * smoothstep(0.2, 0.55, nextB) * (1.0 - nucleus);
    outColor = mix(outColor, outColor * 0.2, clamp(furrow, 0.0, 1.0));
    // Mordant grains: stable specks, only where the reaction is hot.
    let grain = fract(sin(dot(floor(vec2<f32>(coord) * 0.5), vec2<f32>(127.1, 311.7))) * 43758.5453);
    let mordant = smoothstep(0.42, 0.7, grain) * stoich;
    outColor = outColor + vec3<f32>(0.95, 0.97, 1.0) * mordant * 0.85;

    // ── Idea: dye bleed at a crossing ──
    // Warp runs along the weft's normal. Where one passes the other the dye wicks along the
    // weft, so the crossing shows the mean of the yarn on both sides, colony or not.
    let px = uv * vec2<f32>(f32(res.x), f32(res.y));
    let warpAxis = vec2<f32>(weftAxis.y, -weftAxis.x); // unit, along the weft thread
    let warpPh = dot(px, warpAxis) * 0.35;
    let weftPh = dot(px, weftAxis) * 0.35;
    let crossing = smoothstep(0.55, 0.95, abs(sin(warpPh))) * smoothstep(0.55, 0.95, abs(weft));
    let knotId = vec2<f32>(floor(warpPh / 3.14159265), floor(weftPh / 3.14159265));
    let absorb = 0.35 + 0.65 * threadHash(knotId);
    var yarn = vec2<f32>(nextA, nextB);
    for (var k = 1; k <= 2; k++) {
        let step_ = vec2<i32>(round(warpAxis * f32(k) * 3.0));
        yarn += textureLoad(dataTextureC, clamp(coord + step_, vec2<i32>(0), res - vec2<i32>(1)), 0).xy;
        yarn += textureLoad(dataTextureC, clamp(coord - step_, vec2<i32>(0), res - vec2<i32>(1)), 0).xy;
    }
    yarn /= 5.0;
    let wicked = vec3<f32>(
        0.10 + yarn.y * 0.62,
        0.06 + yarn.y * 0.20 + (1.0 - yarn.x) * 0.10,
        0.10 + (1.0 - yarn.x) * 0.34
    ) * mix(vec3<f32>(1.0), seasonTint, 0.5);
    let bleed = crossing * absorb * smoothstep(0.04, 0.3, yarn.y) * (0.40 + bass * 0.20);
    outColor = mix(outColor, acesToneMap(min(wicked, vec3<f32>(4.0))), clamp(bleed, 0.0, 0.8));

    // Abrash, as seen: iron brown over the dye, and a faint rust ghost where a colony was.
    outColor *= mix(vec3<f32>(1.0), vec3<f32>(0.72, 0.66, 0.65), mordDepth);
    outColor += vec3<f32>(0.050, 0.022, 0.012) * mordDepth * (1.0 - clamp(energy, 0.0, 1.0));

    // ── Idea: selvedge ──
    // The left and right edges are where the weft turns back: packed ribs, over and under,
    // with an indigo guard stripe and a shadow where the open cloth begins.
    let selvW = max(6.0, 0.016 * f32(min(res.x, res.y)));
    let selvX = min(f32(coord.x), f32(res.x - 1 - coord.x)) + 0.5;
    let selv = 1.0 - smoothstep(selvW - 0.75, selvW + 0.75, selvX);
    let selvU = selvX / selvW;
    let ply = floor(selvU * 3.0);
    let rib = 0.5 + 0.5 * cos(f32(coord.y) * 1.2566371 + ply * 3.14159265);
    let guard = smoothstep(0.30, 0.36, selvU) * smoothstep(0.70, 0.64, selvU);
    var selvCol = mix(vec3<f32>(0.50, 0.43, 0.32), vec3<f32>(0.07, 0.10, 0.26) + vec3<f32>(0.30, 0.19, 0.03) * mids, guard);
    selvCol = mix(selvCol, selvCol * mappedColor * 1.6, 0.25) * (0.45 + 0.55 * rib);
    selvCol = acesToneMap(clamp(selvCol, vec3<f32>(0.0), vec3<f32>(4.0)));
    let selvShade = smoothstep(selvW * 1.6, selvW, selvX) * (1.0 - selv);
    outColor = mix(outColor * (1.0 - 0.45 * selvShade), selvCol, selv);

    // Semantic alpha: chemical concentration + audio "glow" gives transparent background areas
    let semantic_alpha = max(clamp(0.35 + energy * 0.7 + mids * 0.15, 0.25, 1.0), max(selv, bleed));

    textureStore(writeTexture, coord, vec4<f32>(outColor, semantic_alpha));

    // Depth write (was unbound despite binding — enables depth-aware stacking)
    let ca_depth = 0.2 + nextB * 0.6 + (1.0 - energy) * 0.2;
    textureStore(writeDepthTexture, coord, vec4<f32>(ca_depth, 0.0, 0.0, 0.0));
}
