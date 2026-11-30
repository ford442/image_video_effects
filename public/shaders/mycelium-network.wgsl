// ═══════════════════════════════════════════════════════════════════
//  Mycelium Network
//  Category: generative
//  Features: generative, audio-reactive, branching-network, pulsing-nutrients,
//            upgraded-rgba, branchless, anti-moire, click-pulse-packets,
//            growth-tropism, bass-heartbeat, worley-thickness,
//            anastomosis-bridges, fruiting-primordia, mouse-driven
//  Complexity: High
//  Created: 2026-05-31
//  Upgraded: 2026-06-07, interactivist upgrade 2026-07-22, 2026-11-19, 2026-11-29
//  Ideas: anastomosis bridges fuse tips across cells; fruiting primordia knots swell on bass; click packets from the ripple queue;
//         apical growth — side hyphae extend from fixed nodes, mature and autolyse, each extending tip carrying a
//         Spitzenkoerper bead (§12.2F soft inverse-square); foxfire — colony patches (Worley field) bioluminesce
//  Rescued 2026-11-29: branches started at the per-pixel closest trunk point (rasterised as flat slats); tips left their
//         cell and were clipped (bridges ended in nothing); pointer/click were mirrored in generative present;
//         resolution-dependent LOD dimmed every strand; spore puffs re-rolled every frame
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ── Constants ─────────────────────────────────────────────────────
const TRUNK_WIDTH: f32 = 0.015;
const TIP_BOX: f32 = 0.43;   // tips stay this far inside their cell (units: cells)
const HALO_R: f32 = 0.065;   // compact halo radius; < 0.5 - TIP_BOX, so no cell seams

// ── Hash helpers ──────────────────────────────────────────────────
fn hash21(p: vec2<f32>) -> f32 {
    let h = dot(p, vec2<f32>(127.1, 311.7));
    return fract(sin(h) * 43758.5453123);
}

fn hash22(p: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(hash21(p), hash21(p + vec2<f32>(1.0, 0.0)));
}

// ── Worley (cellular) noise: per-region hyphal thickness variation ─
fn worley(p: vec2<f32>) -> f32 {
    let id = floor(p);
    let f = fract(p);
    var d = 8.0;
    for (var oy = -1; oy <= 1; oy = oy + 1) {
        // hash22(c) is (hash21(c), hash21(c + x)): walk the row and reuse it.
        var h = hash21(id + vec2<f32>(-1.0, f32(oy)));
        for (var ox = -1; ox <= 1; ox = ox + 1) {
            let g = vec2<f32>(f32(ox), f32(oy));
            let next = hash21(id + g + vec2<f32>(1.0, 0.0));
            d = min(d, length(g + vec2<f32>(h, next) - f));
            h = next;
        }
    }
    return d;
}

// ── Fast math ─────────────────────────────────────────────────────
fn fast_atan2(y: f32, x: f32) -> f32 {
    let ax = abs(x);
    let ay = abs(y);
    let a = min(ax, ay) / (max(ax, ay) + 1e-6);
    let s = a * a;
    var r = ((-0.0464964749 * s + 0.15931422) * s - 0.327622764) * s * a + a;
    if (ay > ax) { r = 1.5707963 - r; }
    if (x < 0.0) { r = 3.1415927 - r; }
    if (y < 0.0) { r = -r; }
    return r;
}

// Sample-to-segment distance (anastomosis bridges).
fn segDist(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let ab = b - a;
    let t = clamp(dot(p - a, ab) / max(dot(ab, ab), 1e-6), 0.0, 1.0);
    return vec2<f32>(length(p - a - ab * t), t);
}

// Length available from `o` along unit direction `d` before leaving the tip box.
fn rayRoom(o: vec2<f32>, d: vec2<f32>) -> f32 {
    let room = (vec2<f32>(TIP_BOX) - o * sign(d)) / max(abs(d), vec2<f32>(1e-4));
    return max(min(room.x, room.y), 0.0);
}

// Trunk tip of cell `c`, in that cell's centred local frame (used for the
// pixel's own trunk and for its neighbours, so bridges meet real tips).
// Cell axes run along uv axes, so the lean direction needs no aspect factor.
fn trunkTip(c: vec2<f32>, mouseUV: vec2<f32>, density: f32, leanRate: f32) -> vec2<f32> {
    let h = hash22(c);
    let dir = h - 0.5;
    let len = 0.3 + h.y * 0.4;   // h.y is hash21(c + x)
    let toM = normalize(mouseUV - (c + vec2<f32>(0.5)) / density + vec2<f32>(1e-6));
    let g = normalize(mix(normalize(dir + vec2<f32>(1e-6)), toM, leanRate) + vec2<f32>(1e-6));
    // From the cell centre the room is just the box over the dominant axis.
    return g * min(len, TIP_BOX / max(max(abs(g.x), abs(g.y)), 1e-4));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (gid.x >= u32(res.x) || gid.y >= u32(res.y)) { return; }

    let uv = (vec2<f32>(gid.xy) + 0.5) / res;
    let coord = vec2<i32>(gid.xy);
    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // ── Uniform params ────────────────────────────────────────────
    let networkDensity = u.zoom_params.x * 12.0 + 4.0;
    let branchAngle = u.zoom_params.y * 1.5;
    let pulseSpeed = u.zoom_params.z * 3.0;
    let glowIntensity = u.zoom_params.w;

    // ── Click state: newest entry of the engine ripple queue ──────
    // (HEAD kept click state in extraBuffer[133..136], which the host
    // re-uploads every frame, so the packet never launched.)
    // Generative present shows storage row 0 at the screen bottom: flip pointer y.
    let mouseUV = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);
    let rippleCount = min(u32(u.config.y), 50u);
    let lastRipple = u.ripples[max(rippleCount, 1u) - 1u];
    let clickTime = select(-1e3, lastRipple.z, rippleCount > 0u);
    let clickPos = vec2<f32>(lastRipple.x, 1.0 - lastRipple.y);

    // Expanding pulse packet traveling outward from the click point.
    // Speed scales with the Pulse Speed slider; decays with age.
    let aspect = vec2<f32>(res.x / res.y, 1.0);
    let pulseAge = max(time - clickTime, 0.0);
    let packetRadius = pulseAge * (0.2 + pulseSpeed * 0.25);
    let clickDist = length((uv - clickPos) * aspect);
    let packet = exp(-abs(clickDist - packetRadius) * 16.0) * exp(-pulseAge * 0.9);

    // ── Bass heartbeat: network-wide gentle throb ─────────────────
    let heartbeat = pow(0.5 + 0.5 * sin(time * (2.0 + bass * 5.0)), 3.0) * (0.25 + bass * 0.75);

    // ── Anti-moire LOD: attenuate strands only when cells get small
    //    in pixels (HEAD's log2(density·300/res) dimmed 1080p to 41 %).
    let minRes = min(res.x, res.y);
    let lodFade = mix(0.45, 1.0, smoothstep(10.0, 60.0, minRes / networkDensity));

    let p = uv * networkDensity;
    let cellId = floor(p);
    let cellUV = fract(p) - 0.5;

    var color = vec3<f32>(0.03, 0.02, 0.04);
    var glow = 0.0;
    var hypha = 0.0;   // accumulated hypha mask for packet lighting

    // ── Cell seeding ──────────────────────────────────────────────
    let seed = cellId;
    let trunkLen = 0.3 + hash21(seed + vec2<f32>(1.0, 0.0)) * 0.4;
    let branchCount = 2 + i32(hash21(seed + vec2<f32>(2.0, 0.0)) * 3.0);

    // ── Growth tropism: colony leans toward the cursor ────────────
    // Pulse Speed slider doubles as the lean rate (0 = wild growth,
    // 1 = strongly phototropic). Branch angles inherit the lean
    // because trunkAngle is derived from the grown trunk direction.
    let leanRate = u.zoom_params.z * 0.7;

    // ── Worley thickness: strands vary in width, heartbeat swells ─
    let colony = worley(p * 0.5);
    let thickVar = 0.6 + colony * 0.8;
    // Pixel floor: at thumbnail / small working sizes the 0.015-cell
    // strands were sub-pixel and the network vanished (HEAD meanL 0.009).
    let pxCell = networkDensity / minRes;
    let trunkWidth = max(TRUNK_WIDTH * thickVar, pxCell * 1.1) * (1.0 + heartbeat * 0.2);

    let trunkEnd = trunkTip(cellId, mouseUV, networkDensity, leanRate);
    let trunkN = normalize(trunkEnd + vec2<f32>(1e-6));
    let trunkReach = length(trunkEnd);
    let trunkProj = clamp(dot(cellUV, trunkN), 0.0, trunkReach);
    let trunkClosest = trunkN * trunkProj;
    let trunkDist = length(cellUV - trunkClosest);
    let trunk = smoothstep(trunkWidth, 0.0, trunkDist) * lodFade;

    // Nutrient pulse
    let pulsePos = fract(time * pulseSpeed * 0.1 + hash21(seed + vec2<f32>(3.0, 0.0)));
    let pulseDist = abs(trunkProj / max(trunkReach, 0.001) - pulsePos);
    let pulse = smoothstep(0.1, 0.0, pulseDist) * (1.0 + bass * 2.0);

    color = color + vec3<f32>(0.4, 0.8, 0.5) * trunk * (0.3 + mids * 0.3);
    color = color + vec3<f32>(1.0, 0.9, 0.6) * pulse * trunk;
    // HEAD added `pulse` unmasked: it depends only on trunk projection, so
    // alpha/depth carried whole rectangular slabs across each cell.
    glow = glow + trunk * (1.0 + pulse * 2.0);
    hypha = hypha + trunk;

    // ── Idea 1: anastomosis bridges ───────────────────────────────
    // Real mycelium fuses neighbouring hyphae into a net. Every cell's
    // trunk tip may fuse with each 4-neighbour's tip; the fuse hash is
    // keyed on the unordered pair, so both cells draw the same link and
    // it stays continuous across the cell border.
    let myTip = trunkEnd;
    var bridge = 0.0;
    var bridgeT = 0.0;
    var strandDist = trunkDist;   // nearest hypha, for the foxfire halo
    for (var k = 0; k < 4; k = k + 1) {
        let ax = select(vec2<f32>(0.0, 1.0), vec2<f32>(1.0, 0.0), (k & 1) == 0);
        let d = select(ax, -ax, k >= 2);
        let pairKey = cellId + min(d, vec2<f32>(0.0));
        let fuse = step(0.45, hash21(pairKey + ax * 7.3 + vec2<f32>(11.0, 5.0)));
        if (fuse > 0.5) {   // unfused pairs contribute nothing: skip their tip
            let b = trunkTip(cellId + d, mouseUV, networkDensity, leanRate) + d;
            let sd = segDist(cellUV, myTip, b);
            let m = smoothstep(trunkWidth * 0.55, 0.0, sd.x);
            // Both cells measure the link from the lower cell, so the shuttle
            // crosses the border instead of appearing twice.
            bridgeT = select(bridgeT, select(sd.y, 1.0 - sd.y, k >= 2), m > bridge);
            strandDist = min(strandDist, sd.x);
            bridge = max(bridge, m);
        }
    }
    bridge = bridge * lodFade;
    // Nutrients shuttle across fused links in a slow back-and-forth.
    let shuttle = smoothstep(0.12, 0.0, abs(bridgeT - (0.5 + 0.5 * sin(time * (0.5 + pulseSpeed)))));
    color = color + vec3<f32>(0.35, 0.65, 0.45) * bridge * (0.35 + mids * 0.3);
    color = color + vec3<f32>(1.0, 0.85, 0.55) * shuttle * bridge * (0.6 + bass);
    glow = glow + bridge * (0.6 + shuttle);
    hypha = hypha + bridge;

    // ── Idea 2: fruiting primordia ────────────────────────────────
    // ~30% of trunk tips carry a pinhead knot that swells with bass:
    // cream cap, darker rim, so the colony reads as about to fruit.
    let hasKnot = step(0.7, hash21(seed + vec2<f32>(9.0, 3.0)));
    let knotRoom = (0.5 - max(abs(myTip.x), abs(myTip.y))) / 1.25;
    let knotR = min(trunkWidth * (1.6 + bass * 1.4 + heartbeat * 0.4), knotRoom);
    let knotD = length(cellUV - myTip);
    let knot = smoothstep(knotR, knotR * 0.6, knotD) * hasKnot;
    let rim = smoothstep(knotR * 1.25, knotR, knotD) * (1.0 - smoothstep(knotR, knotR * 0.7, knotD)) * hasKnot;
    color = color + vec3<f32>(0.95, 0.88, 0.7) * knot * (0.5 + glowIntensity * 0.6);
    color = color * (1.0 - rim * 0.5);
    glow = glow + knot * 1.2;

    // ── Branches (2–4 per cell; only the active ones are walked) ──
    let trunkAngle = fast_atan2(trunkEnd.y, trunkEnd.x);
    let growRate = 0.045 + pulseSpeed * 0.035;      // growth cycles per second
    let beadR = max(0.016, pxCell * 0.9);
    // Scale the long cell axis so beads are round on screen, not cell-shaped.
    let cellShape = vec2<f32>(max(res.x / res.y, 1.0), max(res.y / res.x, 1.0));
    var tipBead = 0.0;
    for (var bi = 0; bi < branchCount; bi = bi + 1) {
        let bf = f32(bi);
        let bAngle = trunkAngle + (bf - 1.0) * branchAngle;
        let bDir = vec2<f32>(cos(bAngle), sin(bAngle));
        let bHash = hash21(seed + vec2<f32>(bf + 4.0, 0.0));
        // Fixed node on the trunk; the central leader (bi = 1) sits high.
        let nodeBase = select(select(0.9 - bf * 0.2, 0.72, bi == 0), 0.9, bi == 1);
        let node = trunkN * trunkReach * clamp(nodeBase + (fract(bHash * 7.31) - 0.5) * 0.16, 0.0, 1.0);
        // ── Idea 4: apical growth ───────────────────────────────
        // Staggered cycle: the hypha extends from its node at the tip,
        // stands mature, then autolyses and a new one sets out.
        let phase = fract(time * growRate + fract(bHash * 13.7));
        let grow = smoothstep(0.0, 0.62, phase);
        let alive = min(clamp(phase * 20.0, 0.0, 1.0), clamp((1.0 - phase) * 6.25, 0.0, 1.0));
        let bLen = min(trunkLen * (0.4 + bHash * 0.4), rayRoom(node, bDir)) * grow;
        let bProj = clamp(dot(cellUV - node, bDir), 0.0, bLen);
        let bClosest = node + bDir * bProj;
        let bDist = length(cellUV - bClosest);
        let bWidth = trunkWidth * 0.6;
        let branch = smoothstep(bWidth, 0.0, bDist) * lodFade * alive;
        strandDist = min(strandDist, bDist + (1.0 - alive) * HALO_R);
        // Spitzenkoerper: a vesicle body rides the tip while it extends —
        // a soft inverse-square glow, windowed to zero inside the cell.
        let toTip = (cellUV - (node + bDir * bLen)) * cellShape;
        let tipD2 = dot(toTip, toTip);
        let window = max(1.0 - tipD2 / (HALO_R * HALO_R), 0.0);
        let extending = 4.0 * grow * (1.0 - grow);      // brightest while elongating fastest
        tipBead = max(tipBead, beadR * beadR / (tipD2 + beadR * beadR) * window * extending);

        let tipDist = abs(bProj - bLen);
        let tipGlow = smoothstep(0.05, 0.0, tipDist) * (1.0 + treble);

        let bPulsePos = fract(time * pulseSpeed * 0.15 + bf * 0.3);
        let bPulseDist = abs(bProj / max(bLen, 0.001) - bPulsePos);
        let bPulse = smoothstep(0.08, 0.0, bPulseDist) * (1.0 + bass);

        color = color + vec3<f32>(0.3, 0.7, 0.4) * branch * 0.5;
        color = color + vec3<f32>(0.8, 1.0, 0.7) * tipGlow * branch * glowIntensity;
        color = color + vec3<f32>(1.0, 0.95, 0.7) * bPulse * branch;
        glow = glow + branch * (1.0 + tipGlow * 0.5 + bPulse);
        hypha = hypha + branch;
    }

    tipBead = tipBead * lodFade;
    color = color + vec3<f32>(0.7, 1.0, 0.76) * tipBead * (0.4 + glowIntensity * 0.7 + treble * 0.4);
    glow = glow + tipBead * 0.8;

    // ── Click pulse packet: brightens hyphae as the wavefront passes ─
    let hyphaMask = clamp(hypha, 0.0, 1.0);
    let packetLight = packet * hyphaMask * (0.5 + glowIntensity);
    color = color + vec3<f32>(1.0, 0.85, 0.45) * packetLight * 1.5;
    glow = glow + packetLight * 2.0;

    // ── Idea 5: foxfire ───────────────────────────────────────────
    // Some mycelia (Armillaria) glow. The patches are the colony cores
    // of the same Worley field that thickens the strands; the light sits
    // in the hyphae and bleeds a short way into the soil, slowly breathing.
    let foxPatch = smoothstep(0.57, 0.22, colony);
    let breath = 0.36 + 0.64 * abs(2.0 * fract(time * 0.13 + p.x * 0.14 + p.y * 0.1) - 1.0);
    let halo = max(1.0 - strandDist / HALO_R, 0.0);
    // (hyphaMask already carries the LOD fade; only the halo needs it.)
    let fox = foxPatch * breath * (hyphaMask * 0.7 + halo * halo * 0.4 * lodFade);
    color = color + vec3<f32>(0.16, 0.86, 0.42) * fox * (0.35 + glowIntensity * 0.7 + mids * 0.3);
    glow = glow + fox * 0.6;

    // ── Heartbeat swell: gentle warm rise across the whole network ─
    color = color + vec3<f32>(0.2, 0.35, 0.25) * heartbeat * hyphaMask * 0.5;

    // ── Spore clouds ──────────────────────────────────────────────
    // One roll per cell per ~2 s, eased in and out (HEAD re-rolled every frame).
    let sporeClock = time * 0.45 + trunkLen * 17.0;      // per-cell offset from an existing hash
    let sporeEpoch = floor(sporeClock) % 289.0;
    let spore = hash21(cellId + vec2<f32>(sporeEpoch * 1.37, sporeEpoch * 0.71));
    let puffT = fract(sporeClock);
    let puff = 4.0 * puffT * (1.0 - puffT);
    let sporeMask = smoothstep(0.97, 1.0, spore) * smoothstep(0.3, 0.0, length(cellUV)) * puff * puff;
    color = color + vec3<f32>(0.6, 0.9, 0.7) * sporeMask * glowIntensity;
    glow = glow + sporeMask;

    // ── Temporal feedback ─────────────────────────────────────────
    let prev = textureLoad(dataTextureC, coord, 0);
    color = mix(color, prev.rgb * 0.92, 0.05 + bass * 0.01);

    // ── Subtle chromatic aberration ───────────────────────────────
    let caStr = 0.003 * (1.0 + bass) + glow * 0.001;
    color = vec3<f32>(color.r + caStr, color.g, color.b - caStr * 0.5);

    // ── Post-process ready output ─────────────────────────────────
    let alpha = clamp(glow * 0.4 + 0.1 + bass * 0.05, 0.0, 1.0);
    color = acesToneMap(max(color, vec3<f32>(0.0)) * 1.1);

    // Straight (non-premultiplied) display RGB: HEAD multiplied by alpha
    // here as well, darkening the picture twice under compositing.
    let outRGBA = vec4<f32>(color, alpha);

    textureStore(writeTexture, coord, outRGBA);
    textureStore(dataTextureA, coord, vec4<f32>(color, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(glow * 0.3, 0.0, 0.0, 0.0));
}
