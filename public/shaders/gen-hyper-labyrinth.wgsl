// ═══════════════════════════════════════════════════════════════
// Hyper Labyrinth - 4D Maze Visualization
// Category: generative
// Features: 4D geometry, raymarching, neon aesthetics
// Upgraded: 2026-10-17, 2026-11-08, 2026-12-13, 2026-12-27
// Ideas: maze midline; W-slice tint; cul-de-sac chambers; floor treads; W-modulated wall thickness; corridor step-count AO (§12.2E); vein-cell neon rims; wall advance/recede sheen
// Ideas (2026-12-27): polished treads mirroring the neon rims (mids); dead-end dust motes (treble); corridor pulse
//         that floods only one of the maze's two corridor systems (click). All three are off in silence without a click
// Rescue 2026-11-08: noclip start (camera sat inside a wall for much of the orbit); right-side-up, un-mirrored camera basis
// Rescue 2026-12-13: click-front pow() took a negative base inside the ring (undefined in WGSL); click centre and held warp were mirrored in y under the generative flip
// A packing: persisted neon RGB + alpha
// ═══════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
#include "_gen_pointer.wgsl"

// Corridor pulse (2026-12-27): where the newest clicks landed in the maze, traced once per 16x16 tile.
const PULSE_MAX: u32 = 3u;
const PULSE_LIFE: f32 = 4.5;
var<workgroup> wgPulse: array<vec4<f32>, 3>;      // xyz = start point in the corridor, w = click age (-1 = unused)
var<workgroup> wgPulseSide: array<f32, 3>;        // gyroid value at that point now: its sign names the corridor system

// ── Color science helpers ───────────────────────────────────────
// ACES filmic approximation (HDR in, display-ready out)
fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51; let b = 0.03; let c = 2.43; let d = 0.59; let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

// Dynamic key-light temperature: ember amber <-> hot arc-white,
// drifting slowly and pushed warm by bass energy.
fn keyTemperature(t: f32, bass: f32) -> vec3<f32> {
    let k = 0.5 + 0.5 * sin(t * 0.23 + bass * 1.7);
    return mix(vec3<f32>(1.30, 0.82, 0.55), vec3<f32>(1.05, 1.08, 1.15), k);
}

// 4D Rotation in XW plane
fn rotate4D(p: vec4<f32>, angle: f32) -> vec4<f32> {
    let c = cos(angle);
    let s = sin(angle);
    return vec4<f32>(
        p.x * c - p.w * s,
        p.y,
        p.z,
        p.x * s + p.w * c
    );
}

// World point -> gyroid coordinate of the turning 4D slice at a given time.
fn mazeCoord(pos3: vec3<f32>, atTime: f32) -> vec4<f32> {
    // Transform 3D pos to 4D (small w for "thickness")
    var p4 = vec4<f32>(pos3, 1.0);

    // 4D rotation driven by time/params
    let speed = mix(0.1, 2.0, u.zoom_params.y); // morph speed
    let time = atTime * speed;
    p4 = rotate4D(p4, time);

    // Extra YZ rotation for nice 3D orbiting feel (from main)
    let rotYZ = atTime * 0.1;
    let cy = cos(rotYZ);
    let sy = sin(rotYZ);
    let tempY = p4.y * cy - p4.z * sy;
    let tempZ = p4.y * sy + p4.z * cy;
    p4.y = tempY;
    p4.z = tempZ;

    // Gyroid-based 4D maze
    return p4 * mix(1.0, 5.0, u.zoom_params.x);
}

fn gyroid4(q: vec4<f32>) -> f32 {
    return sin(q.x) * cos(q.y) + sin(q.y) * cos(q.z) + sin(q.z) * cos(q.w) + sin(q.w) * cos(q.x);
}

fn gyroidGrad4(q: vec4<f32>) -> vec4<f32> {
    return vec4<f32>(
        cos(q.x) * cos(q.y) - sin(q.w) * sin(q.x),
        -sin(q.x) * sin(q.y) + cos(q.y) * cos(q.z),
        -sin(q.y) * sin(q.z) + cos(q.z) * cos(q.w),
        -sin(q.z) * sin(q.w) + cos(q.w) * cos(q.x)
    );
}

// Map function (SDF) - merged best of both
fn mapAt(pos3: vec3<f32>, atTime: f32) -> vec2<f32> {
    let scale = mix(1.0, 5.0, u.zoom_params.x);
    let q = mazeCoord(pos3, atTime);
    let val = gyroid4(q);

    // Wall thickness
    // ── Idea 5: W-modulated wall thickness — the slider sets the mean, the 4th
    // coordinate swells and thins the walls as the XW rotation sweeps through,
    // so the maze reads as a 4D slice, not a static 3D gyroid.
    let wSwell = 1.0 + 0.3 * sin(q.w * 0.5 + 1.3);
    let thickness = mix(0.1, 1.2, u.zoom_params.w) * wSwell;
    let d = (abs(val) - thickness * 0.5) / scale; // proper scale-corrected distance

    return vec2<f32>(d * 0.5, 1.0); // material ID = 1.0 for walls
}

fn map(pos3: vec3<f32>) -> vec2<f32> {
    return mapAt(pos3, u.config.x);
}

// Orbit camera position for a pointer (canvas uv) at a given time.
fn orbitEye(mouse: vec2<f32>, atTime: f32) -> vec3<f32> {
    let angleX = (mouse.x - 0.5) * 6.2832;
    let angleY = (mouse.y - 0.5) * 3.1416;  // y=0 top -> mouse up = look up
    let camDist = 8.0;
    let ro = vec3<f32>(
        camDist * cos(angleY) * sin(angleX),
        camDist * sin(angleY),
        camDist * cos(angleY) * cos(angleX)
    );
    // Gentle camera drift for more life
    let drift = vec3<f32>(sin(atTime * 0.1), cos(atTime * 0.15), sin(atTime * 0.07)) * 0.6;
    return ro + drift;
}

// ── Idea (2026-12-27): polished treads, light part ──────────────
// What a floor mirrors: the vein cells and their hot rims at the mirrored wall point.
fn mirroredVeins(p: vec3<f32>) -> vec3<f32> {
    let q = mazeCoord(p, u.config.x) * 2.0;
    let pattern = sin(q.x) * sin(q.y) * sin(q.z) * sin(q.w);
    let veinCol = select(vec3<f32>(0.0, 0.85, 1.0), vec3<f32>(1.0, 0.25, 0.9), pattern > 0.0);
    let rimR = (abs(pattern) - 0.35) * 16.0;
    return mix(veinCol, vec3<f32>(1.0), 0.45) * exp(-rimR * rimR) + veinCol * smoothstep(0.35, 0.55, abs(pattern)) * 0.5;
}

// ── Idea (2026-12-27): dead-end dust ────────────────────────────
// Walk the ray through a 3D lattice, one mote per cell. A mote is lit only in the air pocket where
// the gyroid gradient vanishes (the same test as the cul-de-sac chambers), so corridors stay clear.
fn deadEndDust(ro: vec3<f32>, rd: vec3<f32>, tNear: f32, tFar: f32, pixelAngle: f32) -> vec3<f32> {
    let cell = 0.34;
    let start = ro + rd * tNear;
    var id = floor(start / cell);
    let dir = select(vec3<f32>(-1.0), vec3<f32>(1.0), rd >= vec3<f32>(0.0));
    let inv = 1.0 / max(abs(rd), vec3<f32>(1e-5));
    let toWall = select(start / cell - id, id + 1.0 - start / cell, rd >= vec3<f32>(0.0));
    var side = toWall * cell * inv;
    let span = cell * inv;
    var sum = vec3<f32>(0.0);
    for (var i = 0; i < 30; i = i + 1) {
        var h = fract(id * vec3<f32>(0.1031, 0.1030, 0.0973));
        h += dot(h, h.yxz + 33.33);
        h = fract((h.xxy + h.yxx) * h.zyx);
        let float3 = sin(vec3<f32>(0.31, 0.23, 0.27) * u.config.x + h * 40.0) * 0.12;   // almost still air
        let mote = (id + 0.32 + 0.36 * h + float3) * cell;
        let along = dot(mote - ro, rd);
        if (along > tFar) { break; }
        if (along > tNear) {
            let off = length(mote - ro - rd * along);
            let radius = max(0.009 + 0.012 * h.x, along * pixelAngle);
            let disc = exp(-off * off / (radius * radius));
            if (disc > 0.01) {
                let q = mazeCoord(mote, u.config.x);
                let g = gyroidGrad4(q);
                let pocket = exp(-dot(g, g) * 0.9) * smoothstep(0.5, 1.1, abs(gyroid4(q)));
                let glint = 0.6 + 0.4 * sin(u.config.x * 0.9 + h.y * 50.0);
                let warm = mix(vec3<f32>(0.85, 0.95, 1.10), vec3<f32>(1.35, 0.80, 0.28), pocket);
                sum += warm * disc * pocket * glint * exp(-along * 0.10);
            }
        }
        if (side.x < side.y && side.x < side.z) { side.x += span.x; id.x += dir.x; }
        else if (side.y < side.z) { side.y += span.y; id.y += dir.y; }
        else { side.z += span.z; id.z += dir.z; }
    }
    return sum;
}

// ── Idea (2026-12-27): corridor pulse ───────────────────────────
// Start point: halfway down the corridor the click looked into, traced through the maze as it stood then.
fn traceClick(canvasUv: vec2<f32>, storageUv: vec2<f32>, at: f32, aspect: f32) -> vec3<f32> {
    let eye = orbitEye(canvasUv, at);
    let fwd = normalize(-eye);
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    let c = (storageUv - 0.5) * vec2<f32>(aspect, 1.0);
    let rd = normalize(fwd + right * c.x - up * c.y);
    var t0 = 0.9;
    for (var k = 0; k < 24; k = k + 1) {
        let d = mapAt(eye + rd * t0, at).x;
        if (d > 0.01) { break; }
        t0 += max(-d, 0.02);
    }
    var t1 = t0;
    for (var k = 0; k < 48; k = k + 1) {
        let d = mapAt(eye + rd * t1, at).x;
        if (d < 0.004 || t1 - t0 > 3.0) { break; }
        t1 += d;
    }
    return eye + rd * mix(t0, t1, 0.6);
}

// The wall between two corridors is the level set 0, so the sign of the gyroid value says which of the two
// systems a wall face belongs to. Returns (pulse, share of the point that is in the other system).
fn corridorPulse(p: vec3<f32>, faceSide: f32) -> vec2<f32> {
    var lit = 0.0;
    var other = 0.0;
    for (var i = 0u; i < PULSE_MAX; i = i + 1u) {
        let o = wgPulse[i];
        if (o.w < 0.0) { continue; }
        // As the 4D turn drags a wall across the start point its side goes through 0: the pulse fades, no jump.
        let same = wgPulseSide[i] * faceSide;
        let along = p - o.xyz;
        // Late round corners: where the straight way is walled off, the front has further to go.
        var blocked = 0.0;
        for (var k = 1; k <= 5; k = k + 1) {
            let v = gyroid4(mazeCoord(o.xyz + along * f32(k) / 6.0, u.config.x)) * sign(wgPulseSide[i]);
            blocked += 1.0 - smoothstep(-0.1, 0.5, v);
        }
        let path = length(along) * (1.0 + 0.18 * blocked);
        let behind = o.w * 2.6 - path;                 // > 0 once the front has passed
        let front = exp(-behind * behind * 14.0);
        let wake = select(0.0, exp(-behind * 1.3) * 0.45, behind > 0.0);
        let fade = exp(-o.w * 0.45) * (1.0 - smoothstep(PULSE_LIFE - 1.5, PULSE_LIFE, o.w));
        lit += (front + wake) * fade * smoothstep(0.05, 0.4, same);
        other = max(other, smoothstep(-0.6, 0.2, behind) * fade * smoothstep(0.05, 0.4, -same));
    }
    return vec2<f32>(min(lit, 1.6), other);
}

// Normal calculation
fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    let d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

// ── Idea 6: corridor step-count AO (§12.2E) ─────────────────────
// 5 taps along the normal; wall mass converging on a crevice eats the
// ambient/rim light there. map() returns d*0.5, so x2 restores world distance.
fn corridorAO(p: vec3<f32>, n: vec3<f32>) -> f32 {
    var occ = 0.0;
    var sca = 1.0;
    for (var i = 1; i <= 5; i = i + 1) {
        let h = 0.04 + 0.26 * f32(i) / 5.0;
        occ += max(h - map(p + n * h).x * 2.0, 0.0) * sca;
        sca *= 0.6;
    }
    return clamp(1.0 - 2.2 * occ, 0.0, 1.0);
}

// Raymarch with material support + bounded volumetric proximity glow.
// Returns (t, material, glowAccum). Glow accumulates near walls along the
// whole ray, approximating volumetric neon haze / god-ray bleed.
fn raymarch(ro: vec3<f32>, rd: vec3<f32>, tStart: f32) -> vec3<f32> {
    var t = tStart;
    var m = 0.0; // 0 = miss
    var glow = 0.0;
    for (var i = 0; i < 100; i++) {
        let p = ro + rd * t;
        let res = map(p);
        let d = res.x;
        // Proximity inscatter, bounded: exp(-|d|*k) <= 1, 100 steps -> <= 2.0
        glow += exp(-abs(d) * 9.0) * 0.02;
        if (d < 0.001 || t > 50.0) {
            if (d < 0.001) { m = res.y; }
            break;
        }
        t += d;
    }
    return vec3<f32>(t, m, glow);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>, @builtin(local_invocation_index) lid: u32) {
    let resolution = u.config.zw;

    // Corridor pulse: one invocation per tile traces the newest clicks for the whole tile.
    let rippleCount = min(u32(u.config.y), 50u);
    if (rippleCount > 0u) {
        if (lid == 0u) {
            for (var i = 0u; i < PULSE_MAX; i = i + 1u) {
                var o = vec4<f32>(0.0, 0.0, 0.0, -1.0);
                var side = 0.0;
                if (i < rippleCount) {
                    let ri = rippleCount - 1u - i;
                    let age = u.config.x - u.ripples[ri].z;
                    if (age >= 0.0 && age < PULSE_LIFE) {
                        let start = traceClick(u.ripples[ri].xy, genRippleUv(ri), u.ripples[ri].z, resolution.x / max(resolution.y, 1.0));
                        o = vec4<f32>(start, age);
                        side = gyroid4(mazeCoord(start, u.config.x));
                    }
                }
                wgPulse[i] = o;
                wgPulseSide[i] = side;
            }
        }
        workgroupBarrier();
    }

    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }
    let px = vec2<i32>(global_id.xy);

    let uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;

    // === AUDIO (canonical plasma bands only) ===
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    // === CAMERA (best of both: main's clean spherical + feature's organic drift) ===
    let mouse = u.zoom_config.yz;
    let time = u.config.x;
    let ro = orbitEye(mouse, time);

    let target_pos = vec3<f32>(0.0);
    let fwd = normalize(target_pos - ro);
    // Rescue: true right-handed basis (+x right, +y up for the camera on +z) and
    // pixel-space uv.y runs DOWN, so it is subtracted from the up vector.
    let right = normalize(cross(fwd, vec3<f32>(0.0, 1.0, 0.0)));
    let up = cross(right, fwd);
    var rd = normalize(fwd + right * uv.x - up * uv.y);

    // Hover aims the orbit; held input twists rays around the pointer.
    // Rescue: generative input presents storage row 0 at the screen bottom while the pointer's
    // y runs from the screen top, so the pointer sits at shader row 1 - y (as do click centres below).
    let mouseP = (vec2<f32>(mouse.x, 1.0 - mouse.y) - 0.5) * vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
    let pointerDelta = uv - mouseP;
    let pointerDist = length(pointerDelta);
    if (u.zoom_config.w > 0.5) {
        let swirl = vec2<f32>(-pointerDelta.y, pointerDelta.x) / max(pointerDist, 1e-4);
        let heldWarp = exp(-pointerDist * pointerDist * 4.5) * 0.28;
        rd = normalize(rd + right * swirl.x * heldWarp - up * swirl.y * heldWarp);
    }

    // Clicks emit finite wall fronts with angular vein pulses.
    var wallPulse = 0.0;
    var veinPulse = 0.0;
    for (var ri = 0u; ri < rippleCount; ri = ri + 1u) {
        let ripple = u.ripples[ri];
        let age = time - ripple.z;
        if (age < 0.0 || age > 3.5) { continue; }
        let center = (vec2<f32>(ripple.x, 1.0 - ripple.y) - 0.5) * vec2<f32>(resolution.x / max(resolution.y, 1.0), 1.0);
        let delta = uv - center;
        let radius = age * mix(0.12, 0.48, u.zoom_params.y);
        let frontR = (length(delta) - radius) * 28.0;   // pow(negative, 2.0) is undefined: square it directly
        let front = exp(-frontR * frontR) * exp(-age * 0.72);
        wallPulse += front;
        veinPulse += front * (0.5 + 0.5 * cos(atan2(delta.y, delta.x) * mix(6.0, 18.0, u.zoom_params.x)));
    }

    // Rescue: noclip start. Gyroid walls fill space and the corridors are only
    // ~0.5 wide, so the orbiting camera sits inside a wall ~20% of the loop and
    // within 0.15 of one ~50% of it; a ray that starts in solid hits at t~0 and
    // paints one flat dark-metal colour. (1) a soft near plane that only opens
    // when the camera is cramped, (2) march out through any wall the ray starts
    // in (|d| steps), so the picture is always the maze beyond.
    let clearance = map(ro).x * 2.0;
    var tStart = 0.9 * (1.0 - smoothstep(0.1, 0.6, clearance));
    for (var k = 0; k < 24; k = k + 1) {
        let dIn = map(ro + rd * tStart).x;
        if (dIn > 0.01) { break; }
        tStart += max(-dIn, 0.02);
    }

    // Raymarch (+ volumetric proximity glow)
    let res = raymarch(ro, rd, tStart);
    let t = res.x;
    let mat = res.y;
    let volGlow = res.z;

    var color = vec3<f32>(0.0);
    var neon = vec3<f32>(0.0); // HDR emissive, persisted across frames
    var mirror = vec3<f32>(0.0);   // display-only floor reflection, never stored in A
    var pulseTint = vec3<f32>(1.0);
    var neonShown = 1.0;           // how much of the stored neon this pixel shows
    let mirrorGate = mids / (mids + 0.15);
    let dustGate = treble / (treble + 0.12);
    var alpha = clamp(0.08 + volGlow * 0.55, 0.0, 0.85); // void: semi-transparent haze

    if (mat > 0.0) {
        let p = ro + rd * t;
        let n = calcNormal(p);

        // === 3-POINT LIGHTING (two different temperatures + rim) ===
        let keyDir = normalize(vec3<f32>(0.5, 0.8, -0.5));
        let keyCol = keyTemperature(time, bass);           // dynamic warm<->white
        let keyDiff = max(dot(n, keyDir), 0.0);
        let fillDir = normalize(vec3<f32>(-0.65, -0.25, 0.55));
        let fillCol = vec3<f32>(0.22, 0.42, 0.85);         // cool cyan-blue fill
        let fillDiff = max(dot(n, fillDir), 0.0);
        let amb = vec3<f32>(0.10, 0.09, 0.14);             // violet ambient

        // Blinn-style key specular (HDR sparkle on metallic walls)
        let halfV = normalize(keyDir - rd);
        let spec = pow(max(dot(n, halfV), 0.0), 32.0) * keyCol * 0.7;

        // Dark metallic base lit by the rig
        let baseCol = vec3<f32>(0.06, 0.05, 0.09);
        var surfCol = baseCol * (keyCol * keyDiff * 1.15 + fillCol * fillDiff * 0.55 + amb) + spec * keyDiff;

        // === NEON GLOW / VEINS (feature's beautiful pattern + main's consistency) ===
        let glowIntensity = mix(0.6, 3.5, u.zoom_params.z);

        let speed = mix(0.1, 2.0, u.zoom_params.y);
        let time4d = u.config.x * speed;

        var p4 = vec4<f32>(p, 1.0);
        p4 = rotate4D(p4, time4d);

        // Match the map's extra rotation
        let rotYZ = u.config.x * 0.1;
        let cy = cos(rotYZ);
        let sy = sin(rotYZ);
        let tempY = p4.y * cy - p4.z * sy;
        let tempZ = p4.y * sy + p4.z * cy;
        p4.y = tempY;
        p4.z = tempZ;

        let scale = mix(1.0, 5.0, u.zoom_params.x);
        let q = p4 * scale * 2.0;
        let pattern = sin(q.x) * sin(q.y) * sin(q.z) * sin(q.w);

        // Bass-driven pulse: veins breathe with the low end
        let pulse = (0.5 + 0.5 * sin(time * 2.2 + p.x * 1.3 + p.z * 0.7)) * (0.75 + bass * 0.6);

        var glowCol = vec3<f32>(0.0, 0.85, 1.0); // cyan
        if (pattern > 0.0) {
            glowCol = vec3<f32>(1.0, 0.25, 0.9); // magenta
        }

        let patternFactor = smoothstep(0.35, 0.55, abs(pattern));
        // HDR raw emissive veins; mids modulate topology brightness.
        neon = glowCol * patternFactor * glowIntensity * pulse * (1.0 + mids * 0.45);
        // Idea 7 — vein-cell neon rims. The soft vein discs get a hot, thin outline at the very
        // threshold where a cell begins (|pattern| = 0.35), like glass tubing bent around each cell;
        // the persisted neon trails it as the cells drift. Extends the vein field, adds no new motif.
        let rimR = (abs(pattern) - 0.35) * 22.0;
        let veinRim = exp(-rimR * rimR);
        neon += mix(glowCol, vec3<f32>(1.0), 0.55) * veinRim * glowIntensity * 0.5 * pulse;
        neon += mix(vec3<f32>(0.15, 0.9, 1.4), vec3<f32>(1.4, 0.2, 0.85), veinPulse) * veinPulse * (0.8 + glowIntensity * 0.35);
        // Idea 1 — gyroid zero ridge (maze midline)
        let gyroidVal = sin(q.x * 0.5) * cos(q.y * 0.5) + sin(q.y * 0.5) * cos(q.z * 0.5)
                      + sin(q.z * 0.5) * cos(q.w * 0.5) + sin(q.w * 0.5) * cos(q.x * 0.5);
        let zeroRidge = exp(-abs(gyroidVal) * 10.0);
        neon += glowCol * zeroRidge * glowIntensity * 0.28;
        // Idea 2 — W-slice hue from the rotated 4th coordinate
        let wHue = 0.5 + 0.5 * sin(p4.w * 2.4);
        neon = mix(neon, neon.bgr * vec3<f32>(0.85 + wHue * 0.4, 1.0, 1.25 - wHue * 0.35), 0.22);
        // Idea 3 — cul-de-sac chambers where the gyroid gradient vanishes on the wall
        let hx = q.x * 0.5;
        let hy = q.y * 0.5;
        let hz = q.z * 0.5;
        let hw = q.w * 0.5;
        let gx = cos(hx) * cos(hy) - sin(hw) * sin(hx);
        let gy = -sin(hx) * sin(hy) + cos(hy) * cos(hz);
        let gz = -sin(hy) * sin(hz) + cos(hz) * cos(hw);
        let gw = -sin(hz) * sin(hw) + cos(hw) * cos(hx);
        let gradMag = length(vec4<f32>(gx, gy, gz, gw));
        let culDeSac = exp(-gradMag * gradMag * 2.4) * zeroRidge;
        neon += vec3<f32>(1.05, 0.72, 0.32) * culDeSac * glowIntensity * 0.5;
        // Idea 8 — wall advance/recede sheen. The XW (and slow YZ) rotation drags this surface point
        // through the gyroid field. d|val|/dt says whether the wall is closing over it (advancing,
        // amber) or opening away from it (receding, ice): the 4D motion read off the 3D slice.
        // Uses the gradient and q that idea 3 built; the rate is normalised by Cauchy-Schwarz so
        // it lies in (-1, 1) at any scale.
        let sweep = mix(0.1, 2.0, u.zoom_params.y);
        let dValDt = sweep * (gw * hx - gx * hw) + 0.1 * (gz * hy - gy * hz);
        let closing = -sign(gyroidVal) * dValDt;
        let qSpeed = sqrt(sweep * sweep * (hx * hx + hw * hw) + 0.01 * (hy * hy + hz * hz));
        let wallRate = closing / (gradMag * qSpeed + 0.25);
        let sheen = smoothstep(0.55, 0.95, abs(wallRate)) * smoothstep(0.1, 0.8, sweep);
        let leading = 0.35 + 0.65 * pow(1.0 - max(dot(n, -rd), 0.0), 2.0);
        let sheenCol = mix(vec3<f32>(0.25, 0.75, 1.30), vec3<f32>(1.35, 0.62, 0.16), smoothstep(-0.12, 0.12, wallRate));
        neon += sheenCol * sheen * leading * glowIntensity * 0.22;
        // Idea 4 — floor treads: world-up faces darken into worn walkways
        let floorFace = pow(max(n.y, 0.0), 5.0);
        let tread = floorFace * (0.45 + 0.55 * sin(dot(p.xz, vec2<f32>(7.5, 5.2))));
        surfCol = surfCol * (1.0 - tread * 0.38);

        // ── Idea (2026-12-27): polished treads. The worn stripes between the treads mirror the neon rims of
        // the walls above them, found by one short reflected march; the raised treads break the image up.
        if (mirrorGate > 0.0 && floorFace > 0.03) {
            let polish = smoothstep(0.03, 0.35, floorFace)
                       * (0.25 + 0.75 * smoothstep(-0.35, 0.35, -sin(dot(p.xz, vec2<f32>(7.5, 5.2)))));
            let mirrorDir = reflect(rd, n);
            let mirrorFrom = p + n * 0.03;
            var mt = 0.05;
            var seen = 0.0;
            for (var k = 0; k < 36; k = k + 1) {
                let d = map(mirrorFrom + mirrorDir * mt).x;
                if (d < 0.004) { seen = 1.0; break; }
                mt += max(d, 0.01);
                if (mt > 6.0) { break; }
            }
            let strength = polish * mirrorGate;
            mirror = mirroredVeins(mirrorFrom + mirrorDir * mt) * seen * exp(-mt * 0.28) * strength * glowIntensity * 0.55;
            mirror = min(mirror, vec3<f32>(3.0));
            neonShown = 1.0 - 0.72 * strength;
            surfCol = surfCol * (1.0 - 0.5 * strength);
        }

        // ── Idea (2026-12-27): corridor pulse. Neon, so it leaves the usual afterglow in A.
        if (rippleCount > 0u) {
            let pulse2 = corridorPulse(p, sign(gyroidVal));
            // It takes over the hue of the veins it runs across, or it would drown in the pale haze.
            let sodium = vec3<f32>(1.45, 0.62, 0.06);
            let flood = clamp(pulse2.x, 0.0, 1.0);
            neon = mix(neon, min(sodium * (0.35 + dot(neon, vec3<f32>(0.4))), vec3<f32>(4.0)), flood * 0.9);
            pulseTint = mix(vec3<f32>(1.0), vec3<f32>(1.0, 0.62, 0.22), flood * 0.8);
            neonShown = neonShown * (1.0 - 0.65 * pulse2.y);
        }

        // Cyber Fresnel rim, treble-reactive, cool electric tint
        let fresnel = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        let rim = vec3<f32>(0.35, 0.60, 1.30) * fresnel * (2.2 + treble * 1.5);

        // ── Idea 6: crevice AO on the lit base + rim (neon stays emissive)
        let corridorOcc = corridorAO(p, n);
        color = (surfCol + rim) * mix(0.35, 1.0, corridorOcc);
        alpha = clamp(0.68 + patternFactor * 0.22 + wallPulse * 0.2 + fresnel * 0.08, 0.0, 0.98);
    } else {
        // Deep void background, tinted by nearby neon haze
        color = vec3<f32>(0.0, 0.0, 0.045) + volGlow * vec3<f32>(0.04, 0.10, 0.20);
    }

    neon += vec3<f32>(0.35 + treble * 0.25, 0.65, 1.35) * wallPulse * mix(0.5, 2.0, u.zoom_params.z);
    alpha = clamp(max(alpha, wallPulse * 0.65 + veinPulse * 0.25), 0.02, 0.98);

    // === EMISSIVE PERSISTENCE (dataTextureA = neon history) ===
    // Previous frame's veins decay 10%/frame and are re-excited by the
    // current frame -> afterglow smear while orbiting the labyrinth.
    let prevNeon = textureLoad(dataTextureC, px, 0).rgb;
    let persistedNeon = max(neon, prevNeon * 0.90);
    color += persistedNeon * neonShown + mirror;
    color *= pulseTint;

    // === ATMOSPHERE: depth fog + neon inscatter (volumetric haze) ===
    let fogAmount = 1.0 - exp(-t * 0.065);
    let scatterCol = vec3<f32>(0.010, 0.014, 0.035)
                   + persistedNeon * 0.05
                   + volGlow * vec3<f32>(0.05, 0.12, 0.22);
    color = mix(color, scatterCol, fogAmount);

    // ── Idea (2026-12-27): dead-end dust, in front of the haze and behind any nearer wall.
    if (dustGate > 0.0) {
        let motes = deadEndDust(ro, rd, tStart + 0.25, min(t, tStart + 9.0), 1.0 / resolution.y);
        let moteLight = min(motes * dustGate * (1.2 + mix(0.6, 3.5, u.zoom_params.z) * 0.6), vec3<f32>(4.0));
        color += moteLight;
        alpha = min(alpha + dot(moteLight, vec3<f32>(0.05)), 0.98);
    }

    // === GRADE: ACES tone map, mids-driven exposure ===
    color = acesToneMap(color * (0.85 + mids * 0.25));

    // Near-is-one hit depth (miss ray t=50 -> ~0.0025, effectively far plane)
    let depth = exp(-t * 0.12);

    textureStore(dataTextureA, px, vec4<f32>(persistedNeon, alpha));
    textureStore(writeTexture, px, vec4<f32>(color, alpha));
    textureStore(writeDepthTexture, px, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
