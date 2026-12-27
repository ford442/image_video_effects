// ═══════════════════════════════════════════════════════════════════
//  Physarum (Slime Mold) Sacred Geometry
//  Category: generative
//  Features: audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-19, 2026-12-14, 2026-12-27
//  Ideas: Flower-of-Life compass; Tero tube reinforcement; shuttle streaming; five-fold dislocation scar;
//         isotropic 9-point Laplacian diffusion + vein cross-section (sol core / gel wall) from −∇²₉ (§12.2D);
//         plasmodial sheet filling the vesica petals bounded by live arcs (§12.1 t2);
//         sporangia fruiting on well-fed compass junctions (domain-native);
//         glossy tube relief, a wet highlight on the vein flank from the trail gradient (domain-native);
//         anastomosis: where 3+ tubes cross a small ring the walls dissolve into a web of sol (music, bass);
//         dry cracks on trails that faded below their remembered thickness (music);
//         dyed flake: a held oat flake bleeds blue dye that travels only inside the tubes (hold);
//         spore burst: the click circle runs on and splits the ripe heads it reaches (click)
//  Default look: the 2026-12-27 ideas wait for sound, a hold or a click; at rest the picture is unchanged
//  A packing: A.a = pheromone trail density in [0,1], fed back from C.a as the Physarum trail field
//             (saturating deposit keeps it off the clamp); A.g = dye 0..1; A.b = remembered trail
//             thickness 0..1; A.r = display red except texel (0,0) = play (slewed loudness 0..1) and the
//             corner texel = TRAIL_SENTINEL (C without it = another shader's data → all state starts
//             empty); writeTexture alpha = 0.88 + 0.12·trail (display only)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

// A.r of the corner texel: marks C as this shader's own trail (f16-exact, never a display value).
const TRAIL_SENTINEL: f32 = -0.6875;
var<private> trailOwned: f32 = 0.0;
// zoom_params: x=Intensity, y=Speed, z=Scale, w=Mouse Influence

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn applyGenerativePrimaryControls(color: vec4<f32>) -> vec4<f32> {
  let primaryIntensity = mix(0.55, 1.45, clamp(u.zoom_params.x, 0.0, 1.0));
  // Rate fixed at the old default (2.625 rad/s); Speed shifts the phase instead of
  // multiplying absolute time, which made the whole frame jump while the slider moved.
  let speedPulse = 0.92 + 0.16 * (0.5 + 0.5 * sin(u.config.x * 2.625 + clamp(u.zoom_params.y, 0.0, 1.0) * 6.28318));
  let detailContrast = mix(0.75, 1.6, clamp(u.zoom_params.z, 0.0, 1.0));
  let mouseDistance = length(u.zoom_config.yz - vec2<f32>(0.5));
  let mouseInfluence = mix(0.95, 1.15, clamp(u.zoom_params.w * mouseDistance * 2.0, 0.0, 1.0));
  let controlled = pow(max(color.rgb * primaryIntensity * speedPulse * mouseInfluence, vec3<f32>(0.0)), vec3<f32>(1.0 / detailContrast));
  return vec4<f32>(controlled, color.a);
}

// Hashing primitives
fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}
fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
               mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x), u.y);
}
fn fbm(p: vec2<f32>, oct: i32) -> f32 {
    var s = 0.0;
    var a = 0.5;
    var f = 1.0;
    for (var i = 0; i < oct; i = i + 1) {
        s += a * valueNoise(p * f);
        f *= 2.0;
        a *= 0.5;
    }
    return s;
}
fn domainWarp(p: vec2<f32>, t: f32) -> vec2<f32> {
    let q = vec2<f32>(fbm(p + vec2<f32>(0.0, t), 3), fbm(p + vec2<f32>(5.2, 1.3), 3));
    return p + 0.25 * q;
}

// Curl noise steers agents along the FBM gradient
fn curlNoise(p: vec2<f32>, t: f32) -> vec2<f32> {
    let e = 0.5;
    let n0 = fbm(p + vec2<f32>(e, 0.0) + t, 4);
    let n1 = fbm(p - vec2<f32>(e, 0.0) + t, 4);
    let n2 = fbm(p + vec2<f32>(0.0, e) + t, 4);
    let n3 = fbm(p - vec2<f32>(0.0, e) + t, 4);
    return vec2<f32>(n3 - n2, n0 - n1) / (2.0 * e);
}

// Hexagonal SDF sacred-geometry mask
fn hexDist(p: vec2<f32>) -> f32 {
    let s = vec2<f32>(1.0, 1.7320508);
    let h = s * 0.5;
    let a = abs(p - s * floor((p + h) / s)) - h;
    return max(a.x, a.y);
}
fn sacredMask(uv: vec2<f32>, t: f32) -> f32 {
    let h1 = smoothstep(0.06, 0.0, hexDist(uv * 12.0));
    let h2 = smoothstep(0.04, 0.0, hexDist(uv * 24.0 + vec2<f32>(t * 0.1)));
    return clamp(h1 + h2 * 0.5, 0.0, 1.0);
}

// Dried slime: distance between the two nearest cell points (0 on a crack line).
fn crackEdge(p: vec2<f32>) -> f32 {
    let cell = floor(p);
    let f = fract(p);
    var f1 = 9.0;
    var f2 = 9.0;
    for (var j = -1; j <= 1; j = j + 1) {
        for (var i = -1; i <= 1; i = i + 1) {
            let g = vec2<f32>(f32(i), f32(j));
            let id = cell + g;
            let o = vec2<f32>(hash21(id + vec2<f32>(3.1, 17.7)), hash21(id + vec2<f32>(23.9, 5.3)));
            let d = length(g + o - f);
            f2 = min(f2, max(d, f1));
            f1 = min(f1, d);
        }
    }
    return f2 - f1;
}

// Mandelbrot orbit trap for fractal color accents
fn mandelbrotTrap(c: vec2<f32>) -> f32 {
    var z = vec2<f32>(0.0);
    var trap = 100.0;
    for (var i = 0; i < 16; i = i + 1) {
        z = vec2<f32>(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + c;
        trap = min(trap, length(z - vec2<f32>(0.3, 0.0)));
        if (dot(z, z) > 4.0) { break; }
    }
    return trap;
}

// Sense trail (C.a) + domain-warped food + geometry aura (branchless bounds)
fn sense(pos: vec2<f32>, angleOffset: f32, sensorDist: f32) -> f32 {
    let angle = angleOffset;
    let dir = vec2<f32>(cos(angle), sin(angle));
    let sensorPos = pos + dir * sensorDist;
    let res = vec2<f32>(u.config.z, u.config.w);
    let inBounds = step(0.0, sensorPos.x) * step(sensorPos.x, res.x - 1.0) *
                   step(0.0, sensorPos.y) * step(sensorPos.y, res.y - 1.0);
    let clampedPos = clamp(sensorPos, vec2<f32>(0.0), res - 1.0);
    let trail = textureLoad(dataTextureC, vec2<i32>(clampedPos), 0).a * trailOwned;
    let uv = sensorPos / res;
    let warp = domainWarp(uv * 4.0, u.config.x * 0.1);
    let foodColor = textureSampleLevel(readTexture, u_sampler, clamp(warp, vec2<f32>(0.0), vec2<f32>(1.0)), 0.0).rgb;
    let food = dot(foodColor, vec3<f32>(0.333));
    let geo = sacredMask(uv, u.config.x);
    return inBounds * (trail * (1.0 + geo * 0.5) + food * 2.0);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let coords = vec2<i32>(global_id.xy);
    let res = vec2<i32>(i32(u.config.z), i32(u.config.w));
    if (coords.x >= res.x || coords.y >= res.y) { return; }

    let fres = vec2<f32>(res);
    let time = u.config.x;
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);

    let intensity = clamp(u.zoom_params.x, 0.0, 1.0);
    let speed = clamp(u.zoom_params.y, 0.0, 1.0);
    let scale = clamp(u.zoom_params.z, 0.0, 1.0);
    let mouseInf = clamp(u.zoom_params.w, 0.0, 1.0);

    // Former per-agent constants, kept at their old defaults via the sliders.
    let sensorAngle = intensity;                          // 0.5 rad at default (was zoom_params.x)
    let turnSpeed = 0.5 + bass * 2.0;
    let pxScale = fres.y / 720.0;
    let moveSpeed = 1.5 * (speed / 0.5) * pxScale;        // px/frame, 1.5 at default (old moveSpeed)
    let S = fres.y * mix(0.04, 0.12, scale);              // Flower-of-Life lattice spacing = circle radius
    let sensorDist = S * 0.18 * (0.5 + speed);
    // Strand width scales with the lattice (1.1 px at 512 px / Scale 0.5, where
    // S ≈ 41 px). A fixed ≥1.1 px floor made strands a fixed pixel width while S
    // shrank with the canvas, so small canvases bled back into blob speckle.
    let sigma = max(0.6, S * 0.0268);
    let maxOff = S * 0.07;
    let p = vec2<f32>(coords) + 0.5;

    // Mouse: hover repels agents (old 120px -> 80px band, scaled by Mouse Influence);
    // held mouse becomes an oat-flake food source that draws orbits in.
    let mousePos = genPointerUv() * fres;
    let repR = 240.0 * mouseInf * pxScale;
    let held = u.zoom_config.w > 0.5;
    let mousePush = S * 0.3;

    // ── Native idea 1: Flower-of-Life compass construction ──────────────
    // Stateless hashed agents ride circles of radius S centred on a triangular
    // lattice. Each frame an agent senses the previous trail (C.a) with the
    // classic three sensors and is bent sideways onto the stronger strand.
    let rowH = S * 0.8660254;
    let reach = S * 0.08 + maxOff + mousePush + 4.0 * sigma;
    let j0 = i32(floor(p.y / rowH + 0.5));
    var deposit = 0.0;
    var cover = 0.0;        // Idea 6: how many compass discs contain this pixel
    var arcTrail = 0.0;     // Idea 6: trail on the arcs that bound this petal
    var nodeD = 1e9;        // Idea 7: distance to the nearest compass centre (a six-arc junction)
    var nodeId = vec2<f32>(0.0);
    var nodeC = vec2<f32>(0.0);
    let maxCoord = res - vec2<i32>(1);
    // C still holds the previous shader's data texture on the first frame after a
    // switch (usually alpha 1). Read as trail, that full field sat above the
    // conductance onset, decayed at 0.985 and was still a ~0.3–0.5 haze 60 frames
    // later. The corner texel of A carries a sentinel; without it, start empty.
    let owned = select(0.0, 1.0, abs(textureLoad(dataTextureC, maxCoord, 0).r - TRAIL_SENTINEL) < 1e-3);
    trailOwned = owned;
    // Music gate: loudness slewed across frames (up in ~0.6 s, down in ~3 s, back to exactly 0).
    let playPrev = textureLoad(dataTextureC, vec2<i32>(0), 0).r * owned;
    let loud = clamp((bass + mids + treble) * 1.2, 0.0, 1.0);
    let play = clamp(playPrev + clamp(loud - playPrev, -0.006, 0.03), 0.0, 1.0);
    for (var dj = -2; dj <= 2; dj = dj + 1) {
        let j = j0 + dj;
        let xOff = select(0.0, S * 0.5, (abs(j) % 2) == 1);
        let i0 = i32(floor((p.x - xOff) / S + 0.5));
        for (var di = -2; di <= 2; di = di + 1) {
            let i = i0 + di;
            let center = vec2<f32>(f32(i) * S + xOff, f32(j) * rowH);
            let cellId = vec2<f32>(f32(i), f32(j));
            let dc = length(p - center);
            if (dc < nodeD) { nodeD = dc; nodeId = cellId; nodeC = center; }
            if (dc < S) {
                cover += 1.0;
                let proj = center + (p - center) / max(dc, 1e-3) * S;
                arcTrail += textureLoad(dataTextureC, clamp(vec2<i32>(proj), vec2<i32>(0), maxCoord), 0).a * owned;
            }
            if (abs(dc - S) > reach) { continue; }
            let orbitDir = select(-1.0, 1.0, hash21(cellId + vec2<f32>(7.1, 3.3)) > 0.5);
            let phase0 = hash21(cellId) * 6.28318;
            let omega = moveSpeed * 60.0 / S;
            for (var k = 0; k < 3; k = k + 1) {
                let phi = phase0 + f32(k) * 2.0943951 + orbitDir * omega * time;
                let radial = vec2<f32>(cos(phi), sin(phi));
                var q = center + radial * S;
                if (length(q - p) > reach) { continue; }

                // Curl-noise steering bias: orbit radius wobble
                let curl = curlNoise(center * 0.02, time * 0.2);
                q += radial * S * clamp(curl.x * 0.3 * (1.0 + mids), -0.08, 0.08);

                // Mouse repulsion / attraction
                let toMouse = q - mousePos;
                let dm = max(length(toMouse), 1e-3);
                let push = smoothstep(repR, repR * 0.667, dm);
                q += (toMouse / dm) * push * mousePush * select(1.0, -1.0, held);

                // Three-sensor chemotaxis (old decision logic, branchless)
                let heading = phi + orbitDir * 1.5707963;
                let wF = sense(q, heading, sensorDist);
                let wL = sense(q, heading + sensorAngle, sensorDist);
                let wR = sense(q, heading - sensorAngle, sensorDist);
                let agentSeed = cellId * 1.618 + vec2<f32>(f32(k) * 11.3, floor(time * 1.5));
                let randomDir = select(-1.0, 1.0, hash21(agentSeed) > 0.5);
                let forwardWins = select(0.0, 1.0, wF >= wL && wF >= wR);
                let pinWheel = select(0.0, 1.0, wF < wL && wF < wR);
                let leftWins = select(0.0, 1.0, wL > wR);
                let rightWins = select(0.0, 1.0, wR > wL);
                let turn = (1.0 - forwardWins) * (
                    pinWheel * randomDir * turnSpeed * sensorAngle +
                    (1.0 - pinWheel) * (leftWins - rightWins) * turnSpeed * sensorAngle
                );
                let leftNormal = vec2<f32>(cos(heading + 1.5707963), sin(heading + 1.5707963));
                q += leftNormal * clamp(turn * 2.0, -1.0, 1.0) * maxOff;

                let dq = p - q;
                deposit += exp(-dot(dq, dq) / (2.0 * sigma * sigma));
            }
        }
    }

    // Click ripples: a compass circle of radius S is drawn out from each click
    // (the next seed circle of the construction), laid straight into the trail.
    let rippleCount = min(u32(u.config.y), 50u);
    for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
        let rp = u.ripples[ri];
        let age = time - rp.z;
        if (age >= 0.0 && age < 2.5) {
            let rr = S * min(age / 0.8, 1.0);
            let dr = length(p - genRippleUv(ri) * fres) - rr;
            let fade = select(1.0, exp(-(age - 0.8) * 3.0), age > 0.8);
            deposit += exp(-dr * dr / (4.5 * sigma * sigma)) * fade * 0.6;
        }
    }

    // ── Native idea 5: isotropic 9-point Laplacian (§12.2D) ─────────────
    // The 3×3 box blur diffused 40%/frame with an axis bias; at 0.985 decay the
    // strands bled into a saturated blob field and the compass circles never
    // read. Diffuse with the isotropic stencil (0.2 edges, 0.05 corners, −1
    // centre; clamped coords = no-flux border) at a rate that keeps strands thin.
    let prevState = textureLoad(dataTextureC, coords, 0) * owned;
    let prevTrail = prevState.a;
    var dyeNear = 0.0;                // dye held by the eight neighbours
    var edgeSum = 0.0;
    var cornerSum = 0.0;
    var trailGrad = vec2<f32>(0.0);   // Idea 8: Sobel gradient of the same nine taps
    for (var i = -1; i <= 1; i = i + 1) {
        for (var j = -1; j <= 1; j = j + 1) {
            let tapState = textureLoad(dataTextureC, clamp(coords + vec2<i32>(i, j), vec2<i32>(0), maxCoord), 0) * owned;
            let tap = tapState.a;
            dyeNear = max(dyeNear, tapState.g);
            let isEdge = select(0.0, 1.0, (i == 0) != (j == 0));
            let isCorner = select(0.0, 1.0, i != 0 && j != 0);
            edgeSum += tap * isEdge;
            cornerSum += tap * isCorner;
            trailGrad += vec2<f32>(f32(i), f32(j)) * tap * (2.0 - f32(abs(i) + abs(j)) * 0.5);
        }
    }
    let lap9 = 0.2 * edgeSum + 0.05 * cornerSum - prevTrail;
    let blurResult = prevTrail + lap9;          // isotropic neighbour mean

    // ── Native idea 2: Tero flux-adaptive tubes ─────────────────────────
    // dD/dt = f(|Q|) - D: strands carrying flux gain conductance (slower decay,
    // stronger deposition); idle strands thin out and are pruned.
    // Reinforcement starts at strand level (0.2), not at 0.06: from 0.06 the
    // faint jitter/diffusion haze also got slower decay + 2.5× deposit, so over
    // minutes the whole field ratcheted up (median trail 0.08 → 0.43).
    let conductance = smoothstep(0.2, 0.7, blurResult);
    let decayRate = mix(0.965, 0.985, conductance);
    // Diffusion spread over a trail lifetime must also scale with S² (0.12 at S ≈ 41 px).
    let diffK = clamp(0.12 * (S / 41.0) * (S / 41.0), 0.005, 0.5);
    let diffused = (prevTrail + diffK * lap9) * decayRate;
    let teroGain = 0.6 + 0.9 * conductance;

    // Pheromone deposition by agents passing this pixel
    let uv = vec2<f32>(coords) / fres;
    let geo = sacredMask(uv, time);
    // An agent crossing a pixel deposits for ~σ√(2π)/v frames; HEAD's flat 0.5
    // per frame summed to ~2.6 and clamped every strand into a 7 px blob. Deposit
    // per unit path length instead, so one pass lays ~0.6 and strands stay thin.
    let pathNorm = clamp(moveSpeed / (sigma * 2.5066), 0.03, 1.0) * 1.2;
    let depositGain = 0.5 * pathNorm * (1.0 + geo) * teroGain * mix(0.55, 1.45, intensity) * (1.0 + bass * 0.4);
    // Saturating deposit: a tube can only thicken into the space it has left
    // (×(1 − trail)), so strands settle at a bounded level instead of piling
    // into the hard clamp at 1; a tiny evaporation floor returns the unvisited
    // background to 0. (×1.5 keeps the early-growth density of the old linear add.)
    let depAmt = clamp(deposit * depositGain * 1.5, 0.0, 1.0);
    let trailDensity = clamp(diffused + depAmt * (1.0 - diffused) - 0.0006, 0.0, 1.0);

    // State for the display ideas below; none of it feeds the trail.
    // Remembered thickness: follows the trail up at once and lets go of it over ~7 s.
    let husk = max(trailDensity, prevState.b - 0.0023);
    // Dye: seeps 1 px/frame from neighbour to neighbour, only where a tube is open, and loses a
    // little with every pixel, so it reaches about three lattice spacings from the flake.
    let tubeOpen = smoothstep(0.12, 0.4, blurResult);
    let flakeStain = select(0.0, smoothstep(S * 0.3, S * 0.12, length(p - mousePos)), held);
    let dye = clamp(max(max(prevState.g - mix(0.03, 0.004, tubeOpen),
                            (dyeNear - 1.0 / (S * 3.0)) * tubeOpen), flakeStain), 0.0, 1.0);

    // Procedural color mapping with geometry + orbit trap accents
    let trap = mandelbrotTrap((uv - 0.5) * 2.5);
    let accent = exp(-trap * 5.0) * (0.5 + treble * 0.5);
    // Display trail: the saturating law leaves short-run peaks ~13% below the
    // old clamp at 1, so the colour terms see trail × 1.15. The palette index also takes
    // half the 3×3 mean: 2 palette cycles per unit trail turned pixel-scale
    // trail noise into rainbow speckle.
    let trailVis = clamp(trailDensity * 1.15, 0.0, 1.0);
    let trailCol = clamp(mix(trailDensity, blurResult, 0.5) * 1.15, 0.0, 1.0);
    let t = trailCol * 2.0 + geo * 0.6 + accent * 0.4;
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.263, 0.416, 0.557);
    var colorVec = a + b * cos(6.28318 * (c * t + d));
    // Thick, high-conductance tubes glow (protoplasmic streaming)
    colorVec += colorVec * smoothstep(0.45, 1.0, trailVis) * conductance * (0.35 + mids * 0.3);
    // Idea: shuttle streaming — brightness pulses along thick, high-conductance tubes.
    // Rate fixed at the old default (3.0); Speed shifts the phase instead of multiplying time.
    let streamPhase = dot(uv, vec2<f32>(14.0, 8.0)) * 10.0 - time * 3.0 - speed * 6.28318;
    let stream = pow(max(0.5 + 0.5 * sin(streamPhase), 0.0), 5.0);
    colorVec += colorVec * stream * conductance * trailVis * (0.28 + mids * 0.2);
    // Idea: five-fold dislocation — one hashed lattice site breaks the hex compass.
    let defectId = floor(p / max(S, 1.0));
    let defect = step(0.975, hash21(defectId + vec2<f32>(2.2, 9.4))) * exp(-length(fract(p / max(S, 1.0)) - 0.5) * 7.0);
    colorVec = mix(colorVec, vec3<f32>(0.95, 0.42, 0.22), defect * 0.55);

    // ── Native idea 5b: tube cross-section from the same −∇²₉ ───────────
    // A Physarum vein is a gel ectoplasm wall around a streaming sol core. The
    // Laplacian is negative on a strand's ridge and positive on its flanks, so
    // the core gets the yellow sol glow and the flanks a darker ochre gel rim.
    let core = max(smoothstep(0.01, 0.08, -lap9) * smoothstep(0.1, 0.5, trailVis),
                   smoothstep(0.7, 1.0, trailVis) * 0.7);
    let wall = smoothstep(0.01, 0.07, lap9) * smoothstep(0.04, 0.3, blurResult);
    colorVec = mix(colorVec, colorVec * 0.4 + vec3<f32>(0.32, 0.2, 0.04), wall * 0.65);
    colorVec += vec3<f32>(1.0, 0.86, 0.32) * core * (0.45 + mids * 0.35) * (0.6 + 0.4 * conductance);

    // ── Native idea 6: plasmodial sheet in the vesica petals ─────────────
    // The compass discs overlap into the Flower-of-Life petal tiling (odd vs even
    // cover count). Real plasmodium fills small meshes enclosed by its veins with
    // a thin protoplasm sheet before pruning them, so each petal fills with a
    // translucent yellow film as strongly as its bounding arcs carry trail.
    let petal = abs(fract(cover * 0.5) * 2.0 - 1.0);      // 1 for odd cover, 0 for even
    let sheet = petal * smoothstep(0.2, 0.6, arcTrail * 1.15 / max(cover, 1.0)) * (1.0 - smoothstep(0.2, 0.7, trailVis));
    let sheetCol = vec3<f32>(0.8, 0.64, 0.16);

    // ── Native idea 8: glossy tube relief ────────────────────────────────
    // A vein is a wet, rounded tube. Treat the trail as height: its Sobel
    // gradient tilts the surface, and a light from the upper left of the screen
    // (storage +y is up) lays a thin wet highlight along one flank of each
    // thick strand. Only conductive tubes get it; the haze stays matte.
    let reliefN = normalize(vec3<f32>(-trailGrad * 2.2, 1.0));
    let reliefH = normalize(vec3<f32>(-0.42, 0.5, 0.76) + vec3<f32>(0.0, 0.0, 1.0));
    let gloss = pow(max(dot(reliefN, reliefH), 0.0), 36.0) * smoothstep(0.25, 0.65, trailVis)
              * (0.5 + 0.5 * conductance) * (1.0 - smoothstep(0.92, 1.0, dot(reliefN, vec3<f32>(0.0, 0.0, 1.0))));
    colorVec += vec3<f32>(1.0, 0.96, 0.82) * gloss * (0.55 + treble * 0.35);

    // ── Native idea 7: sporangia on well-fed junctions ───────────────────
    // A plasmodium that has fed fruits: stalked sporangia rise where its veins
    // meet. Every compass centre is a six-arc junction; on about a third of
    // them, once the trail there is thick, a dark spore head swells (stalk seen
    // end-on), with a lilac iridescent rim, a wet highlight and a gel shadow.
    let nodeTrail = textureLoad(dataTextureC, clamp(vec2<i32>(nodeC), vec2<i32>(0), maxCoord), 0).a * owned;
    let fruits = step(hash21(nodeId + vec2<f32>(4.7, 12.9)), 0.34);
    let ripe = fruits * smoothstep(0.3, 0.75, nodeTrail);
    let headR = S * 0.13 * ripe * (0.85 + 0.3 * hash21(nodeId + vec2<f32>(1.3, 8.1)));
    let rel = (p - nodeC) / max(headR, 0.5);
    let rr2 = dot(rel, rel);
    let head = (1.0 - smoothstep(0.8, 1.0, rr2)) * ripe;
    let rim = smoothstep(0.45, 0.95, rr2) * head;
    let shine = exp(-dot(rel - vec2<f32>(-0.35, 0.4), rel - vec2<f32>(-0.35, 0.4)) * 14.0) * head;

    // ── Native idea 12: spore burst ──────────────────────────────────────
    // The click circle keeps travelling at the speed it was drawn. When it reaches a
    // ripe head the skin splits along five lobes and a puff of spores is let go.
    var burstOpen = 0.0;
    var spores = 0.0;
    if (ripe > 0.01) {
        for (var bi = 0u; bi < rippleCount; bi = bi + 1u) {
            let since = time - u.ripples[bi].z - length(nodeC - genRippleUv(bi) * fres) / (S * 1.25);
            let reachFade = 1.0 - smoothstep(3.0, 4.5, length(nodeC - genRippleUv(bi) * fres) / S);
            if (since <= 0.0 || since >= 2.6 || reachFade <= 0.0) { continue; }
            burstOpen = max(burstOpen, smoothstep(0.0, 0.2, since) * (1.0 - smoothstep(1.8, 2.6, since)) * reachFade);
            let away = (p - nodeC) / (S * 0.52);
            let flung = 1.0 - exp(-since * 2.0);
            let sector = (atan2(away.y, away.x) / 6.2831853 + 0.5) * 13.0;
            var dust = 0.0;
            for (var si = -1; si <= 1; si = si + 1) {
                let k = (floor(sector) + f32(si) + 13.0) % 13.0;
                for (var ring = 0; ring < 3; ring = ring + 1) {
                    let h1 = hash21(nodeId + vec2<f32>(k * 1.7 + 3.0, f32(ring) * 5.3 + 1.0));
                    let h2 = hash21(nodeId + vec2<f32>(k * 2.3 + 11.0, f32(ring) * 3.1 + 7.0));
                    let ang = (k + h1) / 13.0 * 6.2831853 - 3.14159265 + since * (h2 - 0.5) * 0.5;
                    let q = away - vec2<f32>(cos(ang), sin(ang)) * flung * (0.3 + 0.65 * h2);
                    dust = max(dust, exp(-dot(q, q) / 0.0024));
                }
            }
            let cloud = exp(-dot(away, away) / max(flung * flung * 0.3, 1e-3)) * 0.25;
            spores = max(spores, (dust + cloud) * smoothstep(0.02, 0.12, since) * exp(-since * 0.75)
                                 * smoothstep(0.05, 0.35, ripe) * reachFade * (1.0 - smoothstep(0.85, 1.05, length(away))));
        }
    }
    let lobeCut = burstOpen * head * smoothstep(0.1, 0.45, rr2)
                * smoothstep(0.35, 0.85, cos(atan2(rel.y, rel.x) * 5.0 + hash21(nodeId) * 6.28318));

    let halo = exp(-max(rr2 - 1.0, 0.0) * 0.9) * (1.0 - head) * ripe * step(1.0, rr2);

    // Composite with original video
    let vidColor = textureSampleLevel(readTexture, u_sampler, uv, 0.0);
    let coverage = clamp(trailVis + geo * 0.4 + accent * 0.3 + sheet * 0.3 + head, 0.0, 1.0);
    var mixed = mix(vidColor.rgb, colorVec, clamp(trailVis + geo * 0.25, 0.0, 1.0));
    mixed = mix(mixed, sheetCol, sheet * 0.42 * (1.0 + bass * 0.3));

    // ── Native idea 11: dyed flake ──
    // Strong dye is blue; thinned into the yellow sol further out it reads green.
    if (dye > 0.0) {
        let dyeCol = mix(vec3<f32>(0.1, 0.42, 0.08), vec3<f32>(0.01, 0.13, 0.42), smoothstep(0.35, 0.95, dye));
        let lumTube = clamp(dot(mixed, vec3<f32>(0.3, 0.5, 0.2)), 0.0, 1.0);
        mixed = mix(mixed, dyeCol * (0.45 + 0.75 * lumTube), smoothstep(0.0, 0.35, dye) * (0.2 + 0.65 * tubeOpen));
    }

    if (play > 0.0) {
        // ── Native idea 9: anastomosis ───────────────────────────────────
        // Read the skeleton: the number of strands crossing a small ring round this pixel is
        // half the on/off changes along it (2 = a tube, 3 or more = a meeting).
        // Two rings averaged, and only well inside the arms: one ring alone gives a ragged web.
        var changes = 0.0;
        var ringOn = 0.0;
        for (var ar = 0; ar < 2; ar = ar + 1) {
            let ringR = max(S * (0.12 + 0.06 * f32(ar)), 2.5 + f32(ar) * 1.5);
            var firstOn = 0.0;
            var lastOn = 0.0;
            for (var ai = 0; ai < 14; ai = ai + 1) {
                let ra = (f32(ai) + 0.5 * f32(ar)) * 0.44879895;
                let rc = clamp(coords + vec2<i32>(round(vec2<f32>(cos(ra), sin(ra)) * ringR)), vec2<i32>(0), maxCoord);
                let on = smoothstep(0.08, 0.6, textureLoad(dataTextureC, rc, 0).a * owned);
                if (ai == 0) { firstOn = on; } else { changes += abs(on - lastOn); }
                lastOn = on;
                ringOn += on / 28.0;
            }
            changes += abs(firstOn - lastOn);
        }
        let fuse = smoothstep(1.55, 2.35, changes * 0.25) * smoothstep(0.2, 0.36, ringOn) * play;
        // Walls gone, crotches filled: a web of sol, thinner where the arms already are.
        let web = fuse * (1.0 - 0.6 * smoothstep(0.5, 0.95, trailVis)) * (0.7 + 0.3 * bass);
        mixed = mix(mixed, vec3<f32>(0.56, 0.22, 0.012) * (0.85 + 0.45 * bass), clamp(web, 0.0, 0.9));

        // ── Native idea 10: dry cracks ───────────────────────────────────
        // Only where the trail has sunk well below what this spot remembers.
        let dry = smoothstep(0.35, 0.7, husk - trailDensity) * (1.0 - smoothstep(0.22, 0.45, trailDensity))
                * (1.0 - fuse) * play;
        if (dry > 0.005) {
            let edge = crackEdge(p / max(S * 0.12, 3.5));
            let crack = 1.0 - smoothstep(0.05, 0.05 + 0.2 * dry, edge);
            let curl = smoothstep(0.2, 0.32, edge) * (1.0 - smoothstep(0.32, 0.55, edge));
            mixed = mix(mixed, vec3<f32>(0.6, 0.5, 0.35) + vec3<f32>(0.16, 0.14, 0.1) * curl, dry * 0.55);
            mixed = mix(mixed, vec3<f32>(0.09, 0.055, 0.03), crack * dry * 0.85);
        }
    }
    mixed *= 1.0 - halo * 0.6;
    let sporeCol = vec3<f32>(0.07, 0.06, 0.08) + vec3<f32>(0.42, 0.3, 0.62) * rim * (0.6 + mids * 0.4);
    mixed = mix(mixed, sporeCol, head) + vec3<f32>(0.95, 0.92, 1.0) * shine * 0.6;
    mixed = mix(mixed, vec3<f32>(0.86, 0.74, 0.58), lobeCut * 0.85);
    mixed = mix(mixed, vec3<f32>(0.07, 0.035, 0.08), clamp(spores * 1.5, 0.0, 0.85));
    mixed = clamp(mixed, vec3<f32>(0.0), vec3<f32>(6.0));

    // Held mouse: warm oat-flake glow at the food source
    var food = vec3<f32>(0.0);
    if (held) {
        let dmp = length(p - mousePos) / max(S * 0.35, 1.0);
        food = vec3<f32>(1.0, 0.85, 0.45) * exp(-dmp * dmp) * 0.4;
    }

    let controlled = applyGenerativePrimaryControls(vec4<f32>(mixed + food, 1.0));
    let display = acesToneMap(controlled.rgb * (1.0 + bass * 0.1));
    // A.a stays the raw trail (it is the sim state read back from C.a), A.g and A.b carry
    // the dye and the remembered thickness; the display alpha floors at 0.88 so the dark
    // substrate is not a white-page wash.
    var finalColor = vec4<f32>(display.r, dye, husk, trailDensity);
    if (all(coords == vec2<i32>(0))) { finalColor.r = play; }
    if (all(coords == maxCoord)) { finalColor.r = TRAIL_SENTINEL; }
    let displayOut = vec4<f32>(display, clamp(0.88 + trailDensity * 0.12, 0.0, 1.0));

    // Depth-aware output
    let _depth_uv = clamp(uv, vec2<f32>(0.0), vec2<f32>(1.0));
    let _depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, _depth_uv, 0.0).r;
    let outDepth = mix(_depth, 0.2 + trailDensity * 0.6, coverage);

    textureStore(writeTexture, coords, displayOut);
    textureStore(writeDepthTexture, coords, vec4<f32>(outDepth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coords, finalColor);
}
