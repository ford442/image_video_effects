// ═══════════════════════════════════════════════════════════════════
//  Fractal Tree Growth
//  Category: generative
//  Features: fractal, audio-reactive, upgraded-rgba
//  Complexity: Medium
//  Upgraded: 2026-10-10, 2026-10-25, 2026-12-14, 2026-12-27
//  Ideas: idle sway (per-level phase-lagged sine bend so the tree breathes without the pointer); sap pulses (bright bands rising along each segment's h, phase offset per level); kept: bark rings from segment h; apical meristem glow on growing tips; reaction wood; lenticels;
//         phototropism (the hovering pointer is the light; shoots lean toward it, more at the tips, domain-native);
//         leaf abscission (each terminal leaf ripens amber, lets go, tumbles down to the ground and regrows, domain-native);
//         bud scales (a tip whose leaf has let go closes in a small bud of overlapping scales: music, treble);
//         root flare (buttresses and surface roots spread from the foot and draw sap in: music, bass);
//         shared wind (one slow gust leans all outer branches together: music, pointer sweeps)
//  Default look: the 2026-12-27 ideas wait for sound or a moving pointer; at rest the picture is unchanged
//  A packing: A.rgb = raw HDR display colour (ACES on writeTexture); A.a = alpha, except row 0
//             texels 0..4 = play (slewed loudness 0..1), wind -1..1, wind speed, last pointer x,
//             GATE_SENTINEL. C.a is read only from those five texels
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
// zoom_params: x=Branch Depth, y=Branch Spread, z=Growth Phase, w=Leaf Glow

fn sdSegment2(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> vec2<f32> {
    let pa = p - a;
    let ba = b - a;
    let h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.000001), 0.0, 1.0);
    return vec2<f32>(length(pa - ba * h), h);
}

fn rotateVector(v: vec2<f32>, angle: f32) -> vec2<f32> {
    let c = cos(angle); let s = sin(angle);
    return vec2<f32>(c * v.x - s * v.y, s * v.x + c * v.y);
}

fn sq(x: f32) -> f32 { return x * x; }
fn palette(t: f32) -> vec3<f32> {
    return vec3<f32>(0.5) + vec3<f32>(0.5) * cos(6.28318 * (vec3<f32>(t) + vec3<f32>(0.08, 0.33, 0.58)));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// A.a of texel (4,0): marks C as this shader's own (f16-exact, never an alpha value).
const GATE_SENTINEL: f32 = -0.6875;

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = vec2<u32>(u32(u.config.z), u32(u.config.w));
    if (gid.x >= dims.x || gid.y >= dims.y) { return; }
    let coord = vec2<i32>(gid.xy);
    let res = vec2<f32>(dims);
    let uv = (vec2<f32>(gid.xy) + vec2<f32>(0.5)) / res;
    let aspect = res.x / max(res.y, 1.0);
    // Rescue: the tree is written y-down (root at +0.86), but generative input
    // shows storage row 0 at the bottom, so it hung upside down from the top of
    // the screen. Build p in screen space; pointer and ripples are already y-down.
    let uvS = vec2<f32>(uv.x, 1.0 - uv.y);
    let p = (uvS * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
    let time = u.config.x;
    let audio = plasmaBuffer[0].xyz;

    let maxDepth = i32(3.0 + clamp(u.zoom_params.x, 0.0, 1.0) * 3.0);
    let spread = mix(0.22, 0.78, clamp(u.zoom_params.y, 0.0, 1.0));
    let growth = clamp(0.28 + u.zoom_params.z * 0.72 + sin(time * 0.22) * 0.05 + audio.x * 0.08, 0.0, 1.0);
    let leafGlow = mix(0.25, 2.8, clamp(u.zoom_params.w, 0.0, 1.0));
    let mouse = (u.zoom_config.yz * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
    let held = clamp(u.zoom_config.w, 0.0, 1.0);
    let wind = mouse.x * held * (0.16 + audio.y * 0.08);

    // Gate and wind state (row 0, alpha channel).
    let stateOwned = abs(textureLoad(dataTextureC, vec2<i32>(4, 0), 0).a - GATE_SENTINEL) < 1e-3;
    let playPrev = select(0.0, textureLoad(dataTextureC, vec2<i32>(0, 0), 0).a, stateOwned);
    let windPrev = select(0.0, textureLoad(dataTextureC, vec2<i32>(1, 0), 0).a, stateOwned);
    let gustPrev = select(0.0, textureLoad(dataTextureC, vec2<i32>(2, 0), 0).a, stateOwned);
    let lastX = select(u.zoom_config.y, textureLoad(dataTextureC, vec2<i32>(3, 0), 0).a, stateOwned);
    // Music gate: loudness slewed across frames (up in ~0.6 s, down in ~3 s, back to exactly 0).
    let loud = clamp((audio.x + audio.y + audio.z) * 1.2, 0.0, 1.0);
    let play = clamp(playPrev + clamp(loud - playPrev, -0.006, 0.03), 0.0, 1.0);
    // The gust: a heavily damped spring. Music gives it a slow swell, a pointer sweep pushes it.
    let sweepRaw = u.zoom_config.y - lastX;
    let sweep = select(0.0, clamp(sweepRaw, -0.08, 0.08), abs(sweepRaw) > 0.001);
    let swell = play * (0.62 * sin(time * 0.43) + 0.38 * sin(time * 0.71 + 1.3));
    var gust = (gustPrev + (swell - windPrev) * 0.0035 + sweep * 0.22) * 0.93;
    var breeze = clamp(windPrev + gust, -1.0, 1.0);
    if (play == 0.0 && sweep == 0.0 && abs(breeze) < 0.004 && abs(gust) < 0.001) { gust = 0.0; breeze = 0.0; }

    var budNear = 0.0025;             // only pixels within 0.05 of a bud look further
    var budTip = vec2<f32>(0.0);
    var budDir = vec2<f32>(0.0, -1.0);
    var budPath = -1;
    var budMask = 0.0;
    var budColor = vec3<f32>(0.0);
    var branchField = 0.0;
    var leafField = 0.0;
    var barkRings = 0.0;
    var sapAcc = 0.0;
    var lenticelAcc = 0.0;
    var heightDepth = 0.0;
    var hueMoment = 0.0;
    var fallLeaf = 0.0;
    for (var leafPath = 0; leafPath < 32; leafPath++) {
        var origin = vec2<f32>(0.0, 0.86);
        var direction = vec2<f32>(0.0, -1.0);
        var segmentLength = 0.44;
        for (var level = 0; level < 6; level++) {
            if (level >= maxDepth) { break; }
            let levelGrowth = clamp(growth * f32(maxDepth + 1) - f32(level), 0.0, 1.0);
            if (levelGrowth <= 0.0) { break; }
            let bit = (u32(leafPath) >> u32(level)) & 1u;
            let side = select(-1.0, 1.0, bit == 1u);
            // Idea 1 - idle sway: each level lags the previous one, amplitude grows toward the tips
            let sway = sin(time * 0.8 - f32(level) * 0.9) * 0.035 * (f32(level) + 1.0);
            // Idea 3 - phototropism: the hovering pointer is the light. Each shoot
            // turns toward it by the signed angle to the light, more at the tips.
            let toLight = normalize(mouse - origin + vec2<f32>(0.0, 1e-4));
            let lean = clamp(direction.x * toLight.y - direction.y * toLight.x, -1.0, 1.0);
            let tropism = lean * 0.05 * (f32(level) + 1.0) * (1.0 - held);
            let bend = side * spread * (0.72 + f32(level) * 0.08) + wind * (f32(level) + 1.0) + sway + tropism
                // Idea 7 - shared wind: the same sign for every outer branch; the main limbs hold still
                + breeze * 0.045 * f32(level);
            direction = normalize(rotateVector(direction, bend));
            let tip = origin + direction * segmentLength * levelGrowth;
            // ── Idea: reaction wood ──
            // The compressed side of the bend (opposite the signed cross of the segment) grows thicker.
            let lateral = direction.x * (p.y - origin.y) - direction.y * (p.x - origin.x);
            let reaction = smoothstep(0.0, 0.03, -lateral * bend);
            let thickness = mix(0.026, 0.006, f32(level) / 5.0) * (1.0 + audio.x * 0.2) * (1.0 + reaction * 0.55);
            let sh = sdSegment2(p, origin, tip);
            let d = sh.x;
            let h = sh.y;
            let branch = exp(-d * d / max(thickness * thickness, 0.000001));
            let rings = branch * exp(-abs(fract(h * 6.5 + f32(level) * 0.17) - 0.5) * 16.0);
            // ── Idea: lenticels ──
            // Sparse bark pores between the continuous rings, placed along the same segment h.
            let poreSeed = fract(sin(h * 91.7 + f32(level) * 17.3 + f32(leafPath) * 0.17) * 43758.5453);
            let lenticel = branch * step(0.84, poreSeed) * exp(-abs(fract(h * 8.0) - 0.5) * 10.0);
            lenticelAcc += lenticel / 32.0;
            // Idea 2 - sap pulse rising along the segment (h runs origin -> tip)
            let sap = branch * exp(-sq((fract(h * 1.0 - time * 0.45 + f32(level) * 0.37) - 0.5) * 6.0));
            sapAcc += sap / 32.0 * levelGrowth;
            branchField += branch / 32.0;
            barkRings += rings / 32.0;
            heightDepth = max(heightDepth, branch * (0.35 + f32(level) * 0.11));
            hueMoment += branch * f32(level);
            let growing = levelGrowth * (1.0 - levelGrowth) * 4.0;
            let bud = exp(-dot(p - tip, p - tip) / (0.0007 + audio.z * 0.0003)) * growing;
            leafField += bud / 10.0;
            origin = tip;
            segmentLength *= 0.69;
            if (level == maxDepth - 1 && levelGrowth > 0.75) {
                // Idea 4 - leaf abscission: on its own ~11 s cycle each leaf lets go,
                // tumbles down with a side-to-side drift, fades at the ground (y 0.86)
                // and regrows on the tip.
                let leafSeed = fract(sin(f32(leafPath) * 12.9898 + 4.1) * 43758.5453);
                let cycle = fract(time * 0.09 + leafSeed);
                let falling = step(0.6, cycle);
                let fall = clamp((cycle - 0.6) / 0.4, 0.0, 1.0);
                let drop = fall * fall * (0.92 - tip.y);
                let fallPos = tip + vec2<f32>(sin(fall * 8.0 + leafSeed * 6.28) * 0.07 * fall + breeze * 0.22 * fall, drop);
                let tumble = fall * 11.0 + leafSeed * 6.28;
                let lq = rotateVector(p - fallPos, tumble) * vec2<f32>(1.0, 2.2);
                fallLeaf += falling * exp(-dot(lq, lq) / 0.0011) * (1.0 - smoothstep(0.8, 1.0, fall)) / 5.0;
                let leafDistance = length(p - tip);
                let leaf = exp(-leafDistance * leafDistance / (0.0012 + audio.z * 0.0005)) * (1.0 - falling) * smoothstep(0.0, 0.12, cycle);
                leafField += leaf / 5.0;
                // Idea 5 - bud scales: remember the nearest bare tip; its bud is drawn after the loop
                if (play > 0.0 && leafPath < (1 << u32(maxDepth)) && (falling > 0.5 || cycle < 0.1)) {
                    let toMiddle = p - tip - direction * 0.022;
                    let budDist = dot(toMiddle, toMiddle);
                    if (budDist < budNear) { budNear = budDist; budTip = tip; budDir = direction; budPath = leafPath; }
                }
                heightDepth = max(heightDepth, leaf);
                hueMoment += leaf * 6.0;
            }
        }
    }

    // Idea 5 - bud scales: a bare tip is dormant until its leaf comes back
    if (budPath >= 0) {
        // At low Branch Depth several leaves share one tip: all of them must be gone.
        var closed = play;
        for (var twin = budPath; twin < 32; twin += 1 << u32(maxDepth)) {
            let twinSeed = fract(sin(f32(twin) * 12.9898 + 4.1) * 43758.5453);
            let twinCycle = fract(time * 0.09 + twinSeed);
            closed = min(closed, play * select(1.0 - smoothstep(0.0, 0.1, twinCycle),
                                               smoothstep(0.608, 0.656, twinCycle), twinCycle >= 0.6));
        }
        let toBud = p - budTip;
        let alongBud = dot(toBud, budDir) / 0.058 + 0.12;
        if (alongBud > 0.0 && alongBud < 1.0) {
            // Fat below the middle, drawn to a point.
            let halfWidth = 0.0175 * pow(max(sin(3.14159265 * pow(alongBud, 0.72)), 0.0), 0.85) + 0.0008;
            let edgeBud = (budDir.x * toBud.y - budDir.y * toBud.x) / halfWidth;
            budMask = (1.0 - smoothstep(0.8, 1.05, abs(edgeBud))) * closed;
            // Scales overlap like roof tiles, left and right rows half a step apart.
            let row = alongBud * 4.2 - edgeBud * edgeBud * 0.9 + select(0.0, 0.5, edgeBud > 0.0);
            let lip = smoothstep(0.68, 0.94, fract(row));
            let round = sqrt(max(1.0 - edgeBud * edgeBud, 0.0));
            budColor = mix(vec3<f32>(0.24, 0.085, 0.03), vec3<f32>(0.5, 0.24, 0.09), round) * (0.55 + 0.45 * fract(row))
                     + vec3<f32>(0.95, 0.68, 0.38) * lip * (0.35 + 0.65 * round) * (0.6 + audio.z * 0.7);
        }
    }

    // Idea 6 - root flare: six tapering roots run out from the foot of the trunk. They reach
    // further as the music comes up, and each beat draws a pulse of sap in toward the trunk.
    var rootField = 0.0;
    var rootRings = 0.0;
    var rootSap = 0.0;
    if (play > 0.0 && p.y > 0.7 && abs(p.x) < 0.62) {
        for (var ri = 0; ri < 6; ri++) {
            let sideR = select(-1.0, 1.0, (ri & 1) == 1);
            let rank = f32(ri / 2);
            let seedR = fract(sin(f32(ri) * 37.7 + 2.3) * 43758.5453);
            let reachR = 0.17 + rank * 0.15 + seedR * 0.06;
            let along = max(p.x * sideR, 0.0) / reachR;
            let endY = 0.965 - rank * 0.022 + seedR * 0.012;
            let startY = 0.79 + (2.0 - rank) * 0.012;
            // Steep out of the trunk, then flat along the ground, with a little wander.
            let settle = 1.0 - exp(-along * 5.5);
            let rootY = mix(startY, endY, settle) + sin(along * 9.0 + seedR * 6.28) * 0.009 * settle;
            let slope = (endY - startY) * 5.5 * exp(-along * 5.5) / reachR;
            let backOff = max(-p.x * sideR, 0.0);
            let dRoot = length(vec2<f32>((p.y - rootY) / sqrt(1.0 + slope * slope), backOff));
            let thickR = mix(0.027, 0.0035, pow(clamp(along, 0.0, 1.0), 0.55)) * (1.0 + audio.x * 0.15);
            let grown = play * 1.05;
            let bodyR = exp(-dRoot * dRoot / (thickR * thickR)) * (1.0 - smoothstep(grown - 0.22, grown, along));
            rootField = max(rootField, bodyR);
            rootRings = max(rootRings, bodyR * exp(-abs(fract(along * (6.0 + rank * 2.0) + seedR) - 0.5) * 14.0));
            // Phase runs toward smaller "along": in from the root tips.
            rootSap = max(rootSap, bodyR * exp(-sq((fract(along + time * 0.45 + seedR) - 0.5) * 6.0)));
        }
        rootField *= smoothstep(0.0, 0.35, play);
        rootRings *= play;
        rootSap *= play * (0.25 + audio.x * 0.75);
    }

    var clickGrowth = 0.0;
    let rippleCount = min(u32(max(u.config.y, 0.0)), 50u);
    for (var ri = 0u; ri < rippleCount; ri++) {
        let ripple = u.ripples[ri];
        let age = time - ripple.z;
        if (age > 0.0 && age < 3.4) {
            let center = (ripple.xy * 2.0 - 1.0) * vec2<f32>(aspect, 1.0);
            clickGrowth += exp(-abs(distance(p, center) - age * 0.2) * 72.0) * exp(-age * 1.35);
        }
    }

    let hue = hueMoment / max(branchField + leafField, 0.001) * 0.07 + time * 0.015 + audio.y * 0.12;
    let bark = mix(vec3<f32>(0.18, 0.055, 0.018), vec3<f32>(0.58, 0.24, 0.045), audio.x);
    let foliage = palette(hue) * (0.55 + leafGlow + audio.z * 0.6);
    var hdrColor = vec3<f32>(0.006, 0.012, 0.012) + bark * branchField * (1.1 + audio.x * 0.5);
    hdrColor += vec3<f32>(0.42, 0.22, 0.08) * barkRings * 1.35;
    hdrColor *= 1.0 - clamp(lenticelAcc * 14.0, 0.0, 0.42);
    hdrColor += vec3<f32>(0.55, 1.0, 0.45) * sapAcc * (1.4 + audio.y * 0.8);
    hdrColor += foliage * leafField * leafGlow;
    hdrColor += vec3<f32>(1.0, 0.48, 0.1) * fallLeaf * (0.6 + leafGlow * 0.6);
    if (play > 0.0) {
        // The roots join the trunk where it is already lit instead of adding to it.
        let joinR = 1.0 - clamp(branchField * 1.2, 0.0, 1.0);
        hdrColor += (bark * rootField * 1.0 + vec3<f32>(0.42, 0.22, 0.08) * rootRings * 0.8
                   + vec3<f32>(0.55, 1.0, 0.45) * rootSap * 0.7) * joinR;
        hdrColor = mix(hdrColor, budColor, budMask);
    }
    hdrColor += vec3<f32>(0.3 + audio.x * 0.25, 0.9 + audio.y * 0.35, 0.45 + audio.z * 0.45) * clickGrowth * 0.34;
    let history = textureLoad(dataTextureC, coord, 0);
    hdrColor = clamp(mix(hdrColor, history.rgb, 0.045 + audio.x * 0.06), vec3<f32>(0.0), vec3<f32>(7.0));
    let mapped = acesToneMap(hdrColor * 1.08);
    var alpha = clamp(branchField * 0.62 + barkRings * 0.12 + sapAcc * 0.1 + leafField * 0.32 + fallLeaf * 0.3 + clickGrowth * 0.1, 0.02, 0.98);
    var depth = clamp(heightDepth, 0.0, 1.0);
    if (play > 0.0) {
        alpha = clamp(max(alpha, max(rootField * 0.62, budMask * 0.8)), 0.02, 0.98);
        depth = max(depth, max(rootField * 0.4, budMask * 0.9));
    }
    var storedA = alpha;
    if (coord.y == 0 && coord.x < 5) {
        storedA = array<f32, 5>(play, breeze, gust, u.zoom_config.y, GATE_SENTINEL)[coord.x];
    }

    textureStore(writeTexture, coord, vec4<f32>(mapped, alpha));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(hdrColor, storedA));
}
