// ═══════════════════════════════════════════════════════════════════
//  Bismuth Hyper-Crystals
//  Category: generative
//  Features: raymarch, audio-reactive, mouse-driven, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-19, 2026-12-13, 2026-12-27
//  Ideas: twinning-seam terraces from folded-axis coincidence lines; Bragg scintillation bursts phase-locked to fold-lineage families; stepped oxide-film thickness per hopper terrace; molten growth-front shell sweeping outward with the growth cycle; stepped hopper pits sinking each face centre with growth; faceted mirror specular with film-tinted flashes and Fresnel sheen; warm glints on terrace lips;
//         contraction cracks across old terraces (music); starved hopper floor (music);
//         seam flash (click); torch temper (hold)
//  Default look: the 2026-12-27 ideas wait for sound, a held pointer or a click; at rest the picture is unchanged
//  Rescue 2026-12-27: the nucleation seed took the pointer without the generative y flip
//  A packing: HDR linear RGB (pre-ACES) + semantic alpha; C read back as HDR for a light temporal blend.
//             Alpha of texels (0..1, 0) = play and torch heat while non-zero, as -(value + 2)
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"
// zoom_params: x=Complexity, y=ColorShift, z=GrowthSpeed, w=Specular

const MAX_STEPS: i32 = 100;
const SURF_DIST: f32 = 0.001;
const MAX_DIST: f32 = 100.0;
const NUCLEATION: f32 = 0.3;   // how far the fold offset tightens at the seed

// Per-invocation scene state, set once in main() (same for every map() call of a pixel).
var<private> gFolds: f32;      // fractional fold count (Idea 2)
var<private> gRot: mat2x2<f32>;
var<private> gSeed: vec3<f32>; // nucleation seed in world space (Idea 1)
var<private> gSeedR: f32;      // nucleation radius
var<private> gHopper: f32;     // hopper pit depth in box units (Idea 8)

// Idea 8 bound: the stepped pit adds at most HOPPER_LIP * gHopper to the SDF's slope, so
// the march divides its step by (1 + HOPPER_LIP * gHopper) to stay conservative.
const HOPPER_LIP: f32 = 5.0;

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// State texels: a value lives in the alpha of a row-0 texel of A as -(value + 2), only while it is
// non-zero. An alpha is never negative, so a plain alpha (or another shader's) reads back as 0.
fn stateAt(x: i32) -> f32 {
    let a = textureLoad(dataTextureC, vec2<i32>(x, 0), 0).a;
    return select(0.0, -a - 2.0, a < -0.5);
}

fn hash11(n: f32) -> f32 {
    return fract(sin(n * 127.1 + 11.7) * 43758.5453);
}

// Triangle wave, -1..1: straight runs and sharp turns, the way a brittle crack steps.
fn zigzag(x: f32) -> f32 {
    return abs(fract(x) - 0.5) * 4.0 - 1.0;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Idea 8: hopper hollowing — bismuth's edges outgrow its face centres, so each face
// sinks into a two-step pit. `mid` is the in-face extent on the dominant face (0 at
// the face centre, 1 at its rim); the pit is deepest at the centre and stepped.
fn hopperPit(p: vec3<f32>) -> f32 {
    let a = abs(p);
    let mx = max(a.x, max(a.y, a.z));
    let mn = min(a.x, min(a.y, a.z));
    let mid = a.x + a.y + a.z - mx - mn;
    let k = (1.0 - smoothstep(0.15, 0.95, mid)) * 2.0;
    return (floor(k) + smoothstep(0.2, 0.8, fract(k))) * 0.5 * smoothstep(0.55, 0.95, mx);
}

// Hopper crystal base (stepped box) — HEAD box + bismuth staircase. The staircase keeps
// floor(length(p)*10)/10 but its riser is a short smoothstep bevel, so the normal no longer spikes
// to a one-texel line at every terrace lip.
fn steppedBox(p: vec3<f32>) -> f32 {
    let q = abs(p) - vec3<f32>(1.0);
    let d = length(max(q, vec3<f32>(0.0))) + min(max(q.x, max(q.y, q.z)), 0.0);
    let s = length(p) * 10.0;
    let stair = floor(s) + smoothstep(0.3, 0.7, fract(s));

    return d - 0.1 * stair / 10.0 + gHopper * hopperPit(p);
}

// Bounding radius of the folded solid: n abs-folds of offset <= 1 fill a cube of half-size n+1.
fn crystalRadius(folds: f32) -> f32 {
    return (folds + 1.0) * 1.75 + 0.25;
}

// x = distance, y = fold lineage (Idea 3)
fn mapLineage(p_in: vec3<f32>) -> vec2<f32> {
    var p = p_in;

    // Idea 1: nucleation seed — the fold offset (HEAD 1.0) tightens toward the seed, so the
    // terraces are finest where the crystal nucleates and coarsen outward.
    let toSeed = p_in - gSeed;
    let foldOff = 1.0 - NUCLEATION * exp(-dot(toSeed, toSeed) / (gSeedR * gSeedR));

    // Idea 2: fractional fold growth — run n+1 folds, keep the SDF after n, blend by the fraction.
    let nBase = floor(gFolds);
    let grow = gFolds - nBase;
    let n = i32(nBase);

    var dN: f32 = 0.0;
    var lineage: f32 = 0.0;
    var w: f32 = 0.5;

    // Domain repetition and folding
    for (var i = 0; i <= n; i = i + 1) {
        // Idea 3: fold lineage — which abs() planes flipped this generation (3 bits), earlier
        // generations weigh more so sibling blocks of one branch share a hue family.
        let b = step(vec3<f32>(0.0), p);
        let code = (b.x + 2.0 * b.y + 4.0 * b.z) / 8.0;
        lineage = lineage + code * w * select(1.0, grow, i == n);
        w = w * 0.5;

        p = abs(p) - foldOff;

        let pxz = gRot * vec2<f32>(p.x, p.z);
        p.x = pxz.x;
        p.z = pxz.y;

        if (i == n - 1) {
            dN = steppedBox(p);
        }
    }
    let dN1 = steppedBox(p);
    return vec2<f32>(mix(dN, dN1, grow), lineage);
}

// Block space of a surface point: the folds of mapLineage without the SDF, stopped at the fold
// generation that carries the most weight. xyz = position in the block, w = pit depth there.
fn blockSpace(p_in: vec3<f32>) -> vec4<f32> {
    var p = p_in;
    let toSeed = p_in - gSeed;
    let foldOff = 1.0 - NUCLEATION * exp(-dot(toSeed, toSeed) / (gSeedR * gSeedR));
    let n = i32(floor(gFolds + 0.5));
    for (var i = 0; i < n; i = i + 1) {
        p = abs(p) - foldOff;
        let pxz = gRot * vec2<f32>(p.x, p.z);
        p.x = pxz.x;
        p.z = pxz.y;
    }
    return vec4<f32>(p, hopperPit(p));
}

fn map(p: vec3<f32>) -> f32 {
    return mapLineage(p).x;
}

fn getNormal(p: vec3<f32>, eps: f32) -> vec3<f32> {
    let e = vec2<f32>(eps, 0.0);
    let n = vec3<f32>(
        map(p + e.xyy) - map(p - e.xyy),
        map(p + e.yxy) - map(p - e.yxy),
        map(p + e.yyx) - map(p - e.yyx)
    );
    return normalize(n);
}

fn iridescence(thickness: f32, audio_phase: f32) -> vec3<f32> {
    // Thin film interference approximation
    let phase = thickness * 5.0 + u.zoom_params.y * 3.14 + audio_phase;
    return 0.5 + 0.5 * cos(6.28318 * (phase + vec3<f32>(0.0, 0.33, 0.67)));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) id: vec3<u32>) {
    let dimensions = textureDimensions(writeTexture);
    if (id.x >= dimensions.x || id.y >= dimensions.y) {
        return;
    }
    let coord = vec2<i32>(id.xy);

    let uv = (vec2<f32>(id.xy) + 0.5) / vec2<f32>(dimensions);
    let aspect = f32(dimensions.x) / f32(dimensions.y);
    // Screen top = +y (HEAD rendered upside down).
    let p_screen = vec2<f32>((uv.x - 0.5) * 2.0 * aspect, (0.5 - uv.y) * 2.0);

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let bass_mod = bass * 0.1;

    // Music gate: loudness slewed across frames (up in ~0.6 s, down in ~3 s, back to exactly 0).
    let loud = clamp((bass + plasmaBuffer[0].y + plasmaBuffer[0].z) * 1.2, 0.0, 1.0);
    let playPrev = stateAt(0);
    let play = clamp(playPrev + clamp(loud - playPrev, -0.006, 0.03), 0.0, 1.0);
    // Idea 14: the held pointer is a torch that takes a second to heat the metal and longer to cool.
    let heatPrev = stateAt(1);
    let heat = clamp(heatPrev + clamp(clamp(u.zoom_config.w, 0.0, 1.0) - heatPrev, -0.01, 0.018), 0.0, 1.0);
    let pointerUv = genPointerUv();

    // GrowthSpeed keeps its HEAD role (xz rotation rate of every fold) and also paces the growth
    // cycle; both are time * slider, stateless (extraBuffer scratch does not persist).
    let growthPhase = time * u.zoom_params.z * 0.1;
    gRot = rot(growthPhase + bass_mod);
    // Idea 2: Complexity picks the fold count continuously; the growth cycle adds up to one more
    // generation (0 at GrowthSpeed 0, i.e. exactly the HEAD count x*5+3 without the integer pop).
    let growth = 0.5 - 0.5 * cos(growthPhase * 6.0);
    gFolds = u.zoom_params.x * 5.0 + 3.0 + growth;
    // Idea 8: the hopper pits deepen as the growth cycle swells the crystal.
    gHopper = 0.035 + 0.065 * growth;
    let stepScale = 0.9 / (1.0 + HOPPER_LIP * gHopper);
    let R = crystalRadius(gFolds);

    // Camera: HEAD sat at z=-5, inside the solid for Complexity >= 0.2 (every ray hit at step 0,
    // one flat colour). Now a corner view scaled to the crystal so it is always outside.
    let camDist = R * 1.3;
    let fwd = normalize(vec3<f32>(-0.75, -0.7, 1.0));
    let ro = -fwd * camDist;
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), fwd));
    let up = cross(fwd, right);
    let focal = 1.4;
    let rd = normalize(p_screen.x * right + p_screen.y * up + focal * fwd);

    // Idea 1: the pointer ray picks the nucleation seed just under the crystal's near surface.
    let mouseScreen = vec2<f32>((pointerUv.x - 0.5) * 2.0 * aspect, (0.5 - pointerUv.y) * 2.0);
    let mouseRd = normalize(mouseScreen.x * right + mouseScreen.y * up + focal * fwd);
    gSeed = ro + mouseRd * (camDist - 0.55 * R);
    gSeedR = 0.45 * R;

    // Raymarching, starting at the bounding-sphere entry.
    let bq = dot(ro, rd);
    let cq = dot(ro, ro) - R * R;
    let disc = bq * bq - cq;
    var dO: f32 = max(-bq - sqrt(max(disc, 0.0)), 0.0);
    let dFar = camDist + R;
    var hit: bool = false;
    var p: vec3<f32> = ro;
    var steps: i32 = 0;
    var minD: f32 = 1e3;

    if (disc > 0.0) {
        for (var i = 0; i < MAX_STEPS; i = i + 1) {
            steps = i;
            p = ro + rd * dO;
            let dS = map(p);
            minD = min(minD, dS);
            if (dS < SURF_DIST) {
                hit = true;
                break;
            }
            dO = dO + dS * stepScale;
            if (dO > min(dFar, MAX_DIST)) {
                break;
            }
        }
    }

    var col = vec3<f32>(0.0);
    var alpha: f32 = 0.0;
    var depth: f32 = 0.0;

    let bin = u32(abs(p.y) * 10.0) % 100u;
    let fft = extraBuffer[5u + bin];

    if (hit) {
        let n = getNormal(p, max(0.001, dO * 0.0015));
        let lightDir = normalize(vec3<f32>(1.0, 1.0, -1.0));

        // Lighting
        let diff = max(dot(n, lightDir), 0.0);
        let viewDir = normalize(ro - p);
        let halfDir = normalize(lightDir + viewDir);
        // Exponent floored: w=0 was pow(x,0)=1, a white sheet. Default 0.8 stays 80.
        let spec = pow(max(dot(n, halfDir), 0.0), max(u.zoom_params.w * 100.0, 2.0));

        // Idea 3: fold-lineage colour — same palette, phase offset by the fold branch.
        let lin3 = mapLineage(p);
        let lineage = lin3.y;

        // Idea 6: oxide film thickens one quantum per hopper terrace, so each step
        // carries its own interference band instead of a smooth hue sweep.
        let terrace = floor(length(p) * 1.25);
        let oxide = fract(terrace * 0.381) * 0.35;

        // Iridescence based on position and normal
        // Idea 14: torch temper — heat thickens the oxide, so under the held pointer the bands
        // march outward through their interference orders and slide back when it lifts.
        let torchD = (uv - pointerUv) * vec2<f32>(aspect, 1.0);
        let torch = heat * exp(-dot(torchD, torchD) * 26.0);
        let thickness = length(p) * 0.1 + dot(n, viewDir) * 0.5 + lineage * 0.4 + oxide + torch * 0.62;
        let albedo = iridescence(thickness, fft * 0.5);

        col = albedo * (diff * 0.5 + 0.5) + vec3<f32>(spec);

        // Idea 4: twinning seams where folded axes nearly coincide.
        let twinXY = exp(-abs(abs(p.x) - abs(p.y)) * 14.0);
        let twinYZ = exp(-abs(abs(p.y) - abs(p.z)) * 14.0);
        let twin = clamp(twinXY + twinYZ, 0.0, 1.0);
        col += vec3<f32>(0.55, 0.95, 1.2) * twin * (0.16 + fft * 0.14);

        // Idea 5: lineage-coupled Bragg flashes on near-specular glancing angles.
        let braggPhase = 0.5 + 0.5 * sin(lineage * 6.28318 + u.config.x * 1.2);
        let bragg = pow(max(dot(n, halfDir), 0.0), 24.0) * braggPhase;
        col += vec3<f32>(1.25, 1.05, 0.82) * bragg * 0.35;

        // Idea 7: molten growth front — a shell of cooling melt rides outward with the
        // growth cycle, so the terraces crystallise from the core to the rim.
        let frontR = growth * R;
        let front = exp(-abs(length(p) - frontR) * 3.0) * smoothstep(0.02, 0.15, growth);
        col += vec3<f32>(1.3, 0.5, 0.1) * front * (0.28 + bass * 0.35);

        // Idea 9: faceted specular — a wide-epsilon normal averages over the stair risers,
        // leaving one flat mirror normal per terrace face. Its tight lobe (sharpness still
        // from Specular) flashes whole facets, tinted by the film as a metal reflects, and a
        // Schlick sheen in the complementary film phase lights the glancing facets.
        let nF = getNormal(p, max(0.06, dO * 0.004));
        let facetSpec = pow(max(dot(nF, halfDir), 0.0), max(u.zoom_params.w * 400.0, 8.0));
        col += mix(vec3<f32>(1.0), albedo, 0.65) * facetSpec * 1.1;
        let fres = pow(1.0 - clamp(dot(nF, viewDir), 0.0, 1.0), 5.0);
        col += iridescence(thickness + 0.5, fft * 0.5) * fres * 0.3;

        // Idea 10: terrace-lip glints — where the fine normal turns away from the facet
        // normal (stair risers, hopper rims) a thin warm line catches the key light.
        let lip = clamp(length(n - nF) * 1.5, 0.0, 1.0);
        col += vec3<f32>(1.3, 1.1, 0.85) * lip * pow(max(dot(n, halfDir), 0.0), 12.0) * 0.5;

        if (play > 0.0) {
            let block = blockSpace(p);

            // Idea 12: starved hopper floor — the melt drains last from the deepest step, so the
            // oxide there stays thinnest: a cool steel blue under walls that keep their bands.
            let pitFloor = smoothstep(0.72, 0.95, block.w) * play;
            let steel = vec3<f32>(0.03, 0.14, 0.62) * (diff * 0.6 + 0.4) * (0.55 + 0.75 * albedo.b)
                      + vec3<f32>(0.4, 0.7, 1.0) * spec * 0.6;
            col = mix(col, steel, pitFloor * 0.85);

            // Idea 11: contraction cracks — metal behind the growth front has cooled and shrunk.
            // Some blocks carry one jagged hairline, dark inside, with a lip of fresh silver-pink
            // metal that has not oxidised yet. The bass opens it.
            let blockId = floor(lineage * 61.0) + floor(length(p) * 0.5) * 7.0;
            let cooled = 1.0 - smoothstep(frontR - 2.0, frontR - 0.4, length(p));
            let brittle = step(0.62, hash11(blockId)) * cooled * play;
            // Drawn in the plane of the block face, so the line keeps its width at any viewing angle.
            let ab = abs(block.xyz);
            var face = block.xy;
            if (ab.x >= max(ab.y, ab.z)) { face = block.yz; } else if (ab.y >= ab.z) { face = block.xz; }
            let ca = hash11(blockId + 3.3) * 6.28318;
            let across = vec2<f32>(cos(ca), sin(ca));
            let along = dot(face, vec2<f32>(-across.y, across.x));
            let jag = zigzag(along * 1.1 + ca) * 0.12 + zigzag(along * 3.1 + ca * 2.0) * 0.05
                    + zigzag(along * 8.3) * 0.015;
            let gap = dot(face, across) + jag + (hash11(blockId + 9.1) - 0.5) * 0.4;
            let pixel = dO * 2.0 / (focal * f32(dimensions.y));
            let halfW = pixel * 0.55 + 0.003 + bass * 0.007;
            let crack = (1.0 - smoothstep(halfW, halfW + pixel * 1.2, abs(gap))) * brittle;
            let lipBand = smoothstep(halfW, halfW + pixel, gap)
                        * (1.0 - smoothstep(halfW * 3.0, halfW * 3.0 + pixel * 2.0, gap)) * brittle;
            col = mix(col, vec3<f32>(0.95, 0.82, 0.84) * (0.55 + diff * 0.6 + spec), lipBand * 0.85);
            col *= 1.0 - crack * 0.94;
        }

        // Idea 13: seam flash — a click sends a spark out along the twinning seams only. The front
        // is measured on screen from the click; the afterglow trails behind it.
        var flash = 0.0;
        let rippleCount = min(u32(u.config.y), 50u);
        for (var i = 0u; i < rippleCount; i = i + 1u) {
            let age = time - u.ripples[i].z;
            if (age >= 0.0 && age < 1.8) {
                let lag = age * 0.85 - length((uv - genRippleUv(i)) * vec2<f32>(aspect, 1.0));
                flash = max(flash, smoothstep(-0.02, 0.0, lag) * exp(-max(lag, 0.0) * 10.0) * (1.0 - age / 1.8));
            }
        }
        if (flash > 0.0) {
            // The seams of the whole crystal, plus one diagonal twin line in some of its blocks.
            let q = blockSpace(p).xyz;
            let twinned = step(0.45, hash11(floor(lineage * 61.0) + 41.0));
            let blockSeam = exp(-abs(q.x - q.y) * 34.0) * twinned;
            let seam = clamp(pow(twin, 1.4) + blockSeam * 0.8, 0.0, 1.0);
            col += vec3<f32>(1.5, 1.35, 2.4) * seam * flash * 3.0;
        }
        // Idea 14: the hottest spot under the torch also glows a little.
        col += vec3<f32>(1.2, 0.34, 0.07) * torch * torch * 0.4;

        // Fake AO
        // Step count normalised to HEAD's 0.9 step, so the smaller hopper-safe step
        // (Idea 8) does not darken the fake AO.
        let ao = clamp(1.0 - f32(steps) * (stepScale / 0.9) / f32(MAX_STEPS), 0.0, 1.0);
        col = min(col * ao, vec3<f32>(16.0));   // emissive clamp before ACES

        alpha = 1.0;
        depth = clamp(1.0 - (dO - (camDist - R)) / (2.0 * R), 0.0, 1.0);
    } else {
        // Near-miss rim: rays grazing the crystal carry a faint iridescent halo (alpha = glow).
        let rim = exp(-max(minD, 0.0) * 3.0) * select(0.0, 1.0, disc > 0.0);
        col = iridescence(0.5, fft * 0.5) * rim * 0.12;
        alpha = rim * 0.35;
    }

    // Light temporal blend from exact C history (A stores HDR, read back as HDR).
    let prev = textureLoad(dataTextureC, coord, 0);
    let hdr = mix(col, max(prev.rgb, vec3<f32>(0.0)), 0.12);
    let outAlpha = max(alpha, prev.a * 0.12);
    var storedA = outAlpha;
    if (coord.y == 0 && coord.x < 2) {
        let state = array<f32, 2>(play, heat)[coord.x];
        storedA = select(outAlpha, -(state + 2.0), state > 0.0);
    }
    textureStore(dataTextureA, coord, vec4<f32>(hdr, storedA));

    let display = acesToneMap(hdr * 1.25);
    textureStore(writeTexture, coord, vec4<f32>(display, outAlpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
