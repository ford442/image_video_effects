// ═══════════════════════════════════════════════════════════════════
//  Radiant Chrono-Glass Nautilus
//  Category: generative
//  Features: mouse-driven, audio-reactive, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-10-10, 2026-11-08, 2026-11-29, 2026-12-07
//  Ideas: logarithmic chamber septa; birefringent growth lamellae; siphuncle plasma conduit; chamber-sequential plasma tide; septal suture scallops; nacre growth striae; clockwork escapement ticking; chrono-glass shatter; escapement recoil ring-down; ratchet-toothed septa advancing one tooth per tick; cameral liquid level with meniscus; septal neck; body chamber; plasma recombination afterglow (C read: the ionised chamber plasma left behind by each escapement drop recombines over ~0.12 s as a violet ghost, real-time); pallet-drop plasma surge (the chamber plasma surges for ~80 ms after each escapement landing)
//  A packing: A = state, not colour: (held plasma glow G 0..1, frame clock = time mod 8 s, 0, tag -60.5); C reads it back.
//             writeTexture = ACES display RGBA (alpha = glass coverage), unchanged semantics; depth unchanged
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=Spiral Tightness, y=Plasma Bloom, z=Glass Refraction, w=Audio Reactivity

const PI: f32 = 3.14159265359;

fn rotate2D(angle: f32) -> mat2x2<f32> {
    let c = cos(angle);
    let s = sin(angle);
    return mat2x2<f32>(vec2<f32>(c, -s), vec2<f32>(s, c));
}

fn rotate3D(axis: vec3<f32>, angle: f32) -> mat3x3<f32> {
    let a = normalize(axis);
    let s = sin(angle);
    let c = cos(angle);
    let oc = 1.0 - c;
    return mat3x3<f32>(
        oc * a.x * a.x + c,           oc * a.x * a.y - a.z * s,  oc * a.z * a.x + a.y * s,
        oc * a.x * a.y + a.z * s,  oc * a.y * a.y + c,           oc * a.y * a.z - a.x * s,
        oc * a.z * a.x - a.y * s,  oc * a.y * a.z + a.x * s,  oc * a.z * a.z + c
    );
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * (1.0 / 4.0);
}

var<private> g_chamber: f32;

// Idea 4: plasma tide — brightness wave stepping chamber to chamber.
fn chamberTide(chamber: f32) -> f32 {
    let tideSpeed = 1.2 + plasmaBuffer[0].x * u.zoom_params.w * 2.0;
    let w = 0.5 + 0.5 * sin(chamber * 0.9 - u.config.x * tideSpeed);
    return 0.3 + 0.7 * w * w * w;
}

// ── Idea 9: cameral liquid level ───────────────────────────────────────────
// Nautilus chambers are part liquid, part gas (buoyancy). Each chamber strip has its own flat, horizontal free
// surface (world +y is up): the liquid glows with the plasma, the gas above it is dim glass, and a thin bright
// meniscus sits on the interface. The level breathes slowly.
fn cameralLevel(chId: f32) -> f32 {
    let hsh = fract(sin(chId * 12.9898 + 4.1) * 43758.5453);
    return mix(-1.6, 1.6, hsh) + 0.25 * sin(u.config.x * 0.35 + chId * 1.7);
}
fn cameralWet(chId: f32, y: f32) -> f32 {
    let lv = cameralLevel(chId);
    return smoothstep(lv + 0.06, lv - 0.06, y);
}

// Logarithmic spiral SDF
fn map(p_in: vec3<f32>) -> vec2<f32> {
    var p = p_in;
    let t = u.config.x;
    // Audio drives chamber breathing (bass) scaled by the Audio Reactivity param
    let audio = plasmaBuffer[0].x * u.zoom_params.w;

    // Gravity well interaction
    let mouse = u.zoom_config.yz;
    // world +y is up (rescue R2), the pointer's y runs down the texture
    let mouseDist = length(p.xy - vec2<f32>(mouse.x * 2.0 - 1.0, 1.0 - mouse.y * 2.0) * 2.0);
    p = rotate3D(vec3<f32>(0.0, 0.0, 1.0), mouseDist * 0.5) * p;

    // Spiral domain
    let a = atan2(p.y, p.x);
    let r = max(length(p.xy), 0.001);
    let z = p.z;

    let tightness = u.zoom_params.x; // 0.1 to 1.0
    // Idea 1: clockwork escapement ticking
    let beatF = fract(t * 4.0);
    var ticking = floor(t * 4.0) * 0.25 + smoothstep(0.8, 1.0, beatF) * 0.25;
    // ── Idea 7: escapement recoil ring-down ────────────────────────────────
    // A real anchor does not land cleanly: after the drop the wheel overshoots, recoils and rings down.
    // beatF restarts at 0 on the beat, so the ring-down is measured from the landing.
    ticking += 0.05 * exp(-9.0 * beatF) * sin(32.0 * beatF);
    // Rescue R1: the winding term must be periodic in the atan2 angle or the spiral tears along the negative
    // x axis. 1.5*tightness*TAU "arms" is rounded to a whole number (default 0.5 -> 5 arms).
    let arms = max(round(tightness * 1.5 * 2.0 * PI), 1.0);
    let spiral_a = a * arms / (1.5 * 2.0 * PI) + log(r) * 2.0 + ticking * 0.5;

    // Create nautilus chambers
    let chamberPhase = fract(spiral_a * 1.5);
    let shell = length(vec2<f32>(chamberPhase - 0.5, z * 2.0)) - 0.2 - audio * 0.1;
    let interior = length(vec2<f32>(fract(spiral_a * 1.5 + 0.5) - 0.5, z * 2.0)) - 0.15 + audio * 0.2;

    // Logarithmic chamber septa: walls at chamber-phase boundaries, thickening with radius
    let wallPhase = min(chamberPhase, 1.0 - chamberPhase);
    // ── Idea 8: ratchet-toothed septa ─────────────────────────────────────
    // The septa carry escapement-wheel teeth: a saw tooth along the angle (36 per turn, seam-safe) that
    // advances exactly one tooth per beat (ticking steps by 0.25 per beat) so the pallet "engages" on the tick.
    let toothSaw = fract(a * 36.0 / (2.0 * PI) - ticking * 4.0);
    let septumThick = (0.014 + clamp(r, 0.0, 4.0) * 0.010) * (1.0 + 3.5 * toothSaw);
    // Idea 5: septal suture scallops at chamber joins.
    let scallop = 0.008 * sin(spiral_a * 8.0 + z * 18.0 + t * 0.7);
    let septum = length(vec2<f32>(wallPhase * 1.8, z * 2.2)) - (septumThick + scallop);
    // ── Idea 1: septal neck ─────────────────────────────────────────
    // The wall thickens into a collar where the siphuncle pierces it.
    let neck = exp(-abs(z * 2.0 + 0.19) * 12.0) * exp(-wallPhase * 20.0);
    let septumNecked = septum - neck * 0.05;
    // ── Idea 2: body chamber ────────────────────────────────────────
    // The outermost whorl is the living chamber: the septum opens.
    let bodyChamber = smoothstep(1.2, 2.2, r);
    let septumOpen = mix(septumNecked, 0.45, bodyChamber);

    // Idea 3: siphuncle — a thin tube running along the ventral side of the
    // plasma interior, threading every chamber.
    let siphuncle = length(vec2<f32>(fract(spiral_a * 1.5 + 0.5) - 0.5, z * 2.0 + 0.19)) - 0.04;
    g_chamber = floor(spiral_a * 1.5);

    // Smoothly combine chambers + septa
    var dist = smin(shell, interior, 0.2);
    dist = smin(dist, septumOpen, 0.06);
    dist = smin(dist, siphuncle, 0.03);

    // ID mapping
    var id = 1.0;
    if (shell > interior) { id = 2.0; } // 1.0 = shell, 2.0 = interior
    if (septumOpen < min(shell, interior)) { id = 3.0; } // 3.0 = septum
    if (siphuncle < min(min(shell, interior), septumOpen)) { id = 4.0; } // 4.0 = siphuncle
    return vec2<f32>(dist * 0.5, id);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).x - map(p - e.xyy).x,
        map(p + e.yxy).x - map(p - e.yxy).x,
        map(p + e.yyx).x - map(p - e.yyx).x
    ));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
  let a = 2.51;
  let b = 0.03;
  let c = 2.43;
  let d = 0.59;
  let e = 0.14;
  return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = vec2<f32>(u.config.z, u.config.w);
    let coord = vec2<i32>(global_id.xy);
    if (coord.x >= i32(resolution.x) || coord.y >= i32(resolution.y)) { return; }
    let fragCoord = vec2<f32>(f32(global_id.x), f32(global_id.y));
    var uv = (fragCoord * 2.0 - resolution) / min(resolution.x, resolution.y);
    uv.y = -uv.y;   // Rescue R2: texture row 0 is the TOP; world +y must point up the image

    // Audio reactivity: mids tint the glass shimmer, treble sparkles the bloom
    let mids = plasmaBuffer[0].y;
    let treble = plasmaBuffer[0].z;

    let ro = vec3<f32>(0.0, 0.0, -3.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    var t = 0.0;
    var d = 0.0;
    var id = 0.0;
    var glow = 0.0;
    // ── Idea 11: pallet-drop plasma surge ──────────────────────────────────
    // The escapement drop is a mechanical shock through the shell: it jolts the cameral gas and the plasma
    // discharge surges for ~80 ms after each landing (beatF restarts at 0 on the beat), then relaxes. The
    // surge is what the recombination afterglow (Idea 10) then lets fade, so every tick reads as a breath.
    let surge = 1.0 + 0.6 * exp(-12.0 * fract(u.config.x * 4.0));

    for (var i = 0; i < 100; i++) {
        let p = ro + rd * t;
        let res = map(p);
        d = res.x;
        id = res.y;
        if (d < 0.001 || t > 10.0) { break; }
        t += d;
        if (id == 2.0) {
            let body = smoothstep(1.2, 2.2, length(p.xy));
            glow += 0.01 / (0.01 + d * d) * surge * u.zoom_params.y * chamberTide(g_chamber) * (0.25 + 0.75 * cameralWet(g_chamber, p.y)) * (1.0 - 0.8 * body); // Plasma Bloom (liquid-filled part only: Idea 9). Body chamber stays dim.
        }
    }

    var col = vec3<f32>(0.0);
    let hit = t < 10.0;
    var fresnel = 0.0;
    if (hit) {
        let p = ro + rd * t;
        let n = calcNormal(p);

        let refraction = u.zoom_params.z;
        let f = pow(1.0 - max(dot(n, -rd), 0.0), refraction); // Fresnel
        fresnel = f;

        let shell = vec3<f32>(0.1, 0.8, 0.9) * f + vec3<f32>(0.9, 0.1, 0.5) * (1.0 - f);
        let interior = vec3<f32>(0.2, 0.0, 0.8) + vec3<f32>(0.0, 0.8, 1.0) * glow;
        col = select(interior, shell, id == 1.0);
        if (id == 3.0) {
            col = vec3<f32>(0.85, 0.92, 1.0) * (0.35 + f);
            let neckC = exp(-abs(p.z * 2.0 + 0.19) * 12.0);
            col = mix(col, vec3<f32>(1.0, 0.72, 0.42), neckC * 0.7);
        }
        // Chamber the hit belongs to (map() sets g_chamber).
        let hitMap = map(p);
        if (id == 2.0) {
            let body = smoothstep(1.2, 2.2, length(p.xy));
            col *= mix(0.55 + 0.45 * chamberTide(g_chamber), 0.28, body);
            // ── Idea 9 (surface): liquid / gas split + meniscus ─────────────
            let wet = cameralWet(g_chamber, p.y);
            let meniscus = exp(-abs(p.y - cameralLevel(g_chamber)) * 55.0);
            col = col * (0.2 + 0.8 * wet) + vec3<f32>(0.6, 0.9, 1.0) * meniscus * 0.45;
        }
        if (hitMap.y == 4.0) {
            // Plasma pulses travel outward along log r through the siphuncle.
            let logR = log(max(length(p.xy), 0.001));
            let pulse = pow(max(sin(logR * 9.0 - u.config.x * 3.0), 0.0), 8.0);
            col = vec3<f32>(0.25, 0.1, 0.55) + vec3<f32>(0.4, 0.95, 1.0) * (0.3 + pulse * u.zoom_params.y * 0.8) * chamberTide(g_chamber);
        }
        // Birefringent growth lamellae: paired spectral lobes from spiral phase + n·v
        let spiralPhase = atan2(p.y, p.x);
        // Idea 6: nacre growth striae swept along shell arcs.
        let logR = log(max(length(p.xy), 0.001));
        let striae = pow(0.5 + 0.5 * sin(logR * 38.0 + spiralPhase * 5.0 - u.config.x * 0.8), 6.0);
        let nDotV = max(dot(n, -rd), 0.0);
        let opticalSep = refraction * 4.0;
        let lobeA = 0.5 + 0.5 * sin(spiralPhase * 6.0 + nDotV * opticalSep);
        let lobeB = 0.5 + 0.5 * sin(spiralPhase * 6.0 - nDotV * opticalSep + 1.2);
        col += vec3<f32>(lobeA, 0.18 * (lobeA + lobeB), lobeB) * f * 0.22;
        col += vec3<f32>(0.95, 0.92, 0.82) * striae * f * 0.12;
        // Mid-frequency chromatic shimmer across the glass
        col += vec3<f32>(0.2, 0.05, 0.3) * f * mids;
        
        // Idea 2: chrono-glass shatter (fracture highlights)
        let shatter = fract(sin(dot(floor(p * 15.0), vec3<f32>(12.9898, 78.233, 37.719))) * 43758.5453);
        let shardEdge = smoothstep(0.48, 0.5, abs(fract(p.x * 10.0 + shatter) - 0.5));
        col += vec3<f32>(0.8, 0.9, 1.0) * shardEdge * f * 0.5;
    }

    col += vec3<f32>(0.0, 0.5, 1.0) * glow * 0.1;
    col += vec3<f32>(1.0, 0.9, 0.7) * glow * treble * 0.05; // treble sparkle

    // Alpha: glass coverage from fresnel + plasma bloom energy, never flat 1.0
    let alpha = clamp(select(0.0, 0.3, hit) + fresnel * 0.5 + glow * 0.15, 0.0, 1.0);
    let out = vec4<f32>(acesToneMap(col * 1.1), alpha);

    // ── Idea 10: plasma recombination afterglow (THE READ) ──────────────────
    // The chamber plasma is an ionised gas: when the escapement drop throws its chamber onward, the gas left
    // behind does not go dark at once, it recombines over a fraction of a second. A holds the plasma glow
    // (a subject quantity, not colour) per pixel with a frame clock, so the fade runs in REAL time
    // (exp(-dt / 0.12 s)) at any frame rate. Only the deficit (held - now) is drawn, as a violet-blue ghost
    // added in display space after ACES, on writeTexture only. Zero C / another effect's C (tag outside
    // (-61,-60]) / a stale clock hold nothing: frame 1 is the HEAD picture. Gain < 1, bounded.
    let gNow = 1.0 - exp(-glow * 0.12);
    let prevG = textureLoad(dataTextureC, coord, 0);
    let clockNow = u.config.x - 8.0 * floor(u.config.x / 8.0);
    let dtG = fract((u.config.x - prevG.g) / 8.0) * 8.0;
    let gOk = prevG.a <= -60.0 && prevG.a > -61.0 && dtG <= 0.5;
    let gHeld = max(gNow, select(0.0, clamp(prevG.r, 0.0, 1.0), gOk) * exp(-dtG / 0.12));
    let recomb = gHeld - gNow;
    let shown = min(out.rgb + vec3<f32>(0.45, 0.35, 1.0) * recomb * 0.6, vec3<f32>(1.0));

    // Depth: ray-march hit distance (near = closer)
    let depth = select(0.0, clamp(1.0 - t / 10.0, 0.0, 1.0), hit);
    textureStore(writeTexture, coord, vec4<f32>(shown, out.a));
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, coord, vec4<f32>(gHeld, clockNow, 0.0, -60.5));
}
