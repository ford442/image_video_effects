// ═══════════════════════════════════════════════════════════════════
//  Drop Hit Kit
//  Category: generative
//  Features: hybrid, mouse-driven, audio-reactive, temporal, upgraded-rgba
//  Created: 2026-12-13
//  Upgraded: 2026-12-13, 2026-12-21
//  Ideas: impact flash; shock ring; laser shard burst; bass slam; amber afterglow — one drop envelope;
//         shock refraction (the plate bends through the ring on a Friedlander blast profile, positive phase
//         then rarefaction, with a +/-18 % per-channel split); chromatic anamorphic streak sweep (a thin
//         horizontal streak whose head sweeps out of the epicentre, R/G/B split in y, gain rides bass
//         onset and treble); pre-drop tension vignette (an iris closes with the countdown and snaps clean
//         on the hit)
//  A packing: state, not colour. A(0,0) = (bass, hitTime or -1, segment phase, tag -81.5);
//             A(1,0) = (hit canvas uv, mouse-down, tag -81.5). Other texels store the tag only.
//             writeTexture = ACES display RGBA. The envelope is not in extraBuffer.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"
#include "_wof.wgsl"

// zoom_params: .x = Hit Decay, .y = Clip Length, .z = Kit Focus, .w = Impact
// The one-shots call dropEnvelope / segmentPhase / dropLastHit from _wof.wgsl.
// _wof's tail is exp(-3 * t / decay); the * 3 below keeps the decays this kit was tuned with.

const TAU: f32 = 6.28318530718;
const DROP_TAG: f32 = -81.5;
const DROP_HIT_PHASE: f32 = 0.62;

fn bassOnset(bass: f32, prev_bass: f32) -> f32 {
    return max(bass - prev_bass, 0.0);
}

fn segmentHitCrossed(prev_phase: f32, phase: f32) -> bool {
    return prev_phase < DROP_HIT_PHASE && phase >= DROP_HIT_PHASE;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let c = max(x, vec3<f32>(0.0));
    return clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn tagOk(a: f32) -> bool {
    return a <= -81.0 && a > -82.0;
}

// Canvas uv (y = 0 at the top) → y = 1 at screen top.
fn canvasToUp(uv: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(uv.x, 1.0 - uv.y);
}

// Kit Focus 0 keeps every one-shot. Above that, a window walks flash → ring → shards → slam → afterglow.
fn kitWeight(kit: f32, slot: f32) -> f32 {
    let solo = smoothstep(0.02, 0.12, kit);
    let bump = smoothstep(0.22, 0.04, abs(kit - slot));
    return mix(1.0, bump, solo);
}

// Night porch for Generative input (no picture bound). p.y > 0 is screen-up.
fn porchPlate(p: vec2<f32>, t: f32) -> vec3<f32> {
    var col = mix(vec3<f32>(0.012, 0.018, 0.055), vec3<f32>(0.07, 0.04, 0.09), smoothstep(0.55, -0.25, p.y));
    let ground = smoothstep(-0.02, -0.1, p.y);
    col = mix(col, vec3<f32>(0.028, 0.022, 0.018), ground);
    let slat = abs(fract(p.x * 5.5 + 0.5) - 0.5);
    let fence = smoothstep(0.07, 0.02, slat) * smoothstep(-0.42, -0.32, p.y) * smoothstep(0.02, -0.05, p.y);
    col = mix(col, vec3<f32>(0.09, 0.055, 0.035), fence);
    let wx = abs(p.x + 0.02);
    let wy = abs(p.y + 0.16);
    let win = smoothstep(0.15, 0.125, wx) * smoothstep(0.2, 0.175, wy);
    let warm = vec3<f32>(1.45, 0.62, 0.2);
    let flick = 0.94 + 0.06 * sin(t * 1.7);
    col = mix(col, warm * flick, win);
    col += warm * 0.28 * exp(-length(p - vec2<f32>(-0.02, -0.16)) * 7.5);
    let rail = exp(-abs(p.y + 0.02) * 70.0) * smoothstep(0.62, 0.15, abs(p.x));
    col += vec3<f32>(0.2, 0.9, 1.05) * rail * 0.7;
    return col;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims = textureDimensions(writeTexture);
    let coords = vec2<i32>(gid.xy);
    let dimsI = vec2<i32>(dims);
    if (any(coords >= dimsI)) {
        return;
    }

    let resolution = vec2<f32>(dims);
    let suv = (vec2<f32>(coords) + 0.5) / resolution;
    let aspect = resolution.x / max(resolution.y, 1.0);
    let time = u.config.x;

    let decaySlider = u.zoom_params.x;
    let clipSlider = u.zoom_params.y;
    let kitSlider = u.zoom_params.z;
    let impactSlider = u.zoom_params.w;
    let decay = mix(0.12, 1.4, clamp(decaySlider, 0.0, 1.0));
    let seconds = mix(SEGMENT_6S, SEGMENT_15S, clamp(clipSlider, 0.0, 1.0));
    let impact = clamp(impactSlider, 0.0, 1.0);

    var srcSum = 0.0;
    for (var s = 0; s < 5; s = s + 1) {
        let o = vec2<f32>(0.2 + 0.15 * f32(s), 0.3 + 0.1 * f32(s));
        srcSum += dot(textureSampleLevel(readTexture, u_sampler, o, 0.0).rgb, vec3<f32>(1.0));
    }
    let hasSource = srcSum > 0.02;
    // y = 1 at screen top in both the generator stage and an effect slot.
    let up = vec2<f32>(suv.x, select(suv.y, 1.0 - suv.y, hasSource));
    let p = (up - 0.5) * vec2<f32>(aspect, 1.0);

    let audio = plasmaBuffer[0].xyz;
    let bass = audio.x;
    let treble = audio.z;
    let phase = segmentPhase(time, seconds, 0.0);

    let st = textureLoad(dataTextureC, vec2<i32>(0, 0), 0);
    let org = textureLoad(dataTextureC, vec2<i32>(1, 0), 0);
    let known = tagOk(st.a);
    let prevBass = select(bass, st.r, known);
    let prevPhase = select(phase, st.b, known);
    var hitTime = select(-1.0, st.g, known);
    var hitUv = select(vec2<f32>(0.5, 0.5), org.xy, known && tagOk(org.a));
    let wasDown = select(0.0, org.z, known && tagOk(org.a));
    let agePrev = select(-1.0, time - hitTime, hitTime >= 0.0);
    let refractory = agePrev < 0.0 || agePrev > 0.22;

    let onset = bassOnset(bass, prevBass);
    let audioHit = onset > 0.2 && bass > 0.25 && refractory;
    hitTime = select(hitTime, time, audioHit);
    hitUv = select(hitUv, vec2<f32>(0.5, 0.5), audioHit);

    let crossed = segmentHitCrossed(prevPhase, phase);
    hitTime = select(hitTime, time, crossed);
    hitUv = select(hitUv, vec2<f32>(0.5, 0.5), crossed);

    let down = u.zoom_config.w > 0.5;
    let pressed = down && wasDown < 0.5;
    hitTime = select(hitTime, time, pressed);
    hitUv = select(hitUv, u.zoom_config.yz, pressed);

    let rip = dropLastHit();
    let ripNew = rip.z > hitTime;
    hitTime = select(hitTime, rip.z, ripNew);
    hitUv = select(hitUv, rip.xy, ripNew);

    let age = select(-1.0, time - hitTime, hitTime >= 0.0);
    let hitUp = canvasToUp(hitUv);
    let hitP = (hitUp - 0.5) * vec2<f32>(aspect, 1.0);
    let q = p - hitP;

    let wFlash = kitWeight(kitSlider, 0.12);
    let wRing = kitWeight(kitSlider, 0.34);
    let wShard = kitWeight(kitSlider, 0.56);
    let wSlam = kitWeight(kitSlider, 0.78);
    let wGlow = kitWeight(kitSlider, 1.0);

    let flash = dropEnvelope(age, 0.012, 0.165) * impact * wFlash;
    let ringEnv = dropEnvelope(age, 0.018, decay * 3.0) * impact * wRing;
    let shardEnv = dropEnvelope(age, 0.028, decay * 4.05) * impact * wShard;
    let slamEnv = dropEnvelope(age, 0.01, 0.54) * impact * wSlam;
    let glowEnv = dropEnvelope(age, 0.05, decay * 7.8) * impact * wGlow;

    // The shock front: used by the ring below and by the refraction of the plate.
    let ringRadius = 0.02 + max(age, 0.0) * 0.95;

    // ── Idea 1: shock refraction (Friedlander blast profile) ────────────────
    // A blast front compresses the air behind it (positive phase) and then
    // rarefies it (negative phase), and the density gradient bends the light:
    // the picture behind the ring is pushed outward at the front and pulled
    // back in behind it. xw > 0 is behind the front, in units of the positive
    // phase length, which grows as the front expands and weakens with age.
    let qLen = length(q);
    let qDir = q / max(qLen, 1e-4);
    let phaseLen = 0.05 + 0.12 * max(age, 0.0);
    let xw = max((ringRadius - qLen) / phaseLen, 0.0);
    let blast = (1.0 - xw) * exp(-xw) * smoothstep(0.0, 0.3, xw);
    let refr = qDir * blast * ringEnv * 0.11 / (1.0 + 3.0 * max(age, 0.0));
    let refrUp = refr / vec2<f32>(aspect, 1.0);

    // Plate. The slam pinches vertically toward the hit, then we sample. The
    // refraction displaces each channel a little differently (R 1.18, B 0.82).
    let pinched = hitUp + (up - hitUp) * vec2<f32>(1.0 - slamEnv * 0.05, 1.0 - slamEnv * 0.26);
    let sampleR = clamp(
        vec2<f32>(pinched.x - refrUp.x * 1.18, select(pinched.y - refrUp.y * 1.18, 1.0 - (pinched.y - refrUp.y * 1.18), hasSource)),
        vec2<f32>(0.0),
        vec2<f32>(1.0)
    );
    let sampleSuv = clamp(
        vec2<f32>(pinched.x - refrUp.x, select(pinched.y - refrUp.y, 1.0 - (pinched.y - refrUp.y), hasSource)),
        vec2<f32>(0.0),
        vec2<f32>(1.0)
    );
    let sampleB = clamp(
        vec2<f32>(pinched.x - refrUp.x * 0.82, select(pinched.y - refrUp.y * 0.82, 1.0 - (pinched.y - refrUp.y * 0.82), hasSource)),
        vec2<f32>(0.0),
        vec2<f32>(1.0)
    );
    let src = textureSampleLevel(readTexture, u_sampler, sampleSuv, 0.0);
    let srcRB = vec2<f32>(
        textureSampleLevel(readTexture, u_sampler, sampleR, 0.0).r,
        textureSampleLevel(readTexture, u_sampler, sampleB, 0.0).b
    );
    let plateSrc = vec3<f32>(srcRB.x, src.g, srcRB.y);
    let plateHome = vec3<f32>(
        porchPlate(p - refr * 1.18, time).r,
        porchPlate(p - refr, time).g,
        porchPlate(p - refr * 0.82, time).b
    );
    var col = select(plateHome, plateSrc, hasSource);
    let tension = smoothstep(0.66, 0.08, phase);
    col = mix(col, col * vec3<f32>(0.72, 0.84, 1.08), tension * 0.4 * (1.0 - clamp(flash + ringEnv, 0.0, 1.0)));

    // Build: twelve ticks fill in, and a ring tightens, until the drop.
    let rad = length(p);
    let ang = atan2(p.y, p.x);
    let tickFrac = fract(ang / TAU + 0.5);
    let tickId = floor(tickFrac * 12.0);
    let tickLit = tickId < floor(clamp(phase / DROP_HIT_PHASE, 0.0, 0.999) * 12.0);
    let tickLine = smoothstep(0.06, 0.0, abs(fract(tickFrac * 12.0) - 0.5) - 0.4);
    let tickBand = smoothstep(0.5, 0.44, rad) * smoothstep(0.32, 0.38, rad);
    // Gone by the downbeat, so the one-shots are what you see when the drop hits.
    let build = smoothstep(0.58, 0.40, phase);
    let ticks = tickLine * tickBand * select(0.0, 1.0, tickLit) * build;
    let ringR = mix(0.46, 0.1, clamp(phase / DROP_HIT_PHASE, 0.0, 1.0));
    let countRing = exp(-abs(rad - ringR) * resolution.y * 0.12) * build;
    col += vec3<f32>(0.65, 0.8, 1.0) * (ticks * 0.55 + countRing * 0.4);

    // ── Idea 3: pre-drop tension vignette ───────────────────────────────────
    // An iris of darkness closes from the corners as the countdown ring tightens
    // and is gone the instant a hit lands: the segment downbeat ends the build
    // (phase >= the hit phase), and any other hit holds it off for a beat and
    // then lets it ease back in.
    let buildT = smoothstep(0.18, 0.6, phase);
    let beforeHit = 1.0 - step(DROP_HIT_PHASE, phase);
    let afterHit = select(1.0, smoothstep(0.35, 0.9, age), age >= 0.0);
    let tense = buildT * beforeHit * afterHit;
    let irisIn = mix(0.9, 0.3, tense);
    let vig = tense * smoothstep(irisIn, irisIn + 0.55, length(p));
    col = col * (1.0 - 0.62 * vig) + vec3<f32>(0.04, 0.09, 0.2) * vig * 0.3;

    // 1. Impact flash. Tight, so the ring is still readable on the same frame.
    col += vec3<f32>(1.2, 1.12, 1.0) * flash * exp(-dot(q, q) * 36.0);

    // ── Idea 2: chromatic anamorphic streak sweep ───────────────────────────
    // An anamorphic lens stretches a hot point into a long, thin horizontal
    // streak whose colour fringes split across it. The bright head sweeps out
    // of the epicentre with the envelope; bass onset and treble (plasmaBuffer
    // transients) lengthen and brighten it. Thin and coloured, so it is not
    // the wide white bass-slam shock line below.
    let streakEnv = dropEnvelope(age, 0.012, 0.42) * impact * wFlash;
    let transient = 1.0 + 2.5 * clamp(onset, 0.0, 0.6) + 0.8 * clamp(treble, 0.0, 1.0);
    let streakReach = (0.12 + max(age, 0.0) * 2.6) * (1.0 + 0.5 * clamp(treble, 0.0, 1.0));
    let sx = abs(q.x);
    let headOff = sx - streakReach;
    let streakAlong = exp(-headOff * headOff / 0.004) + 0.55 * (1.0 - smoothstep(streakReach * 0.15, streakReach, sx));
    let ypx = q.y * resolution.y;
    let streakY = vec3<f32>(
        exp(-abs(ypx - 1.6) * 0.9),
        exp(-abs(ypx) * 0.9),
        exp(-abs(ypx + 1.6) * 0.9)
    );
    col += vec3<f32>(0.5, 0.75, 1.3) * streakY * streakAlong * streakEnv * transient * 0.85;

    // 2. Shock ring. Width is in pixels so it survives a small proof render.
    let ringWidth = (2.6 + bass * 1.4) / resolution.y;
    let ring = exp(-abs(length(q) - ringRadius) / max(ringWidth, 1e-4)) * ringEnv;
    col += vec3<f32>(0.45, 0.95, 1.2) * ring * 1.35;

    // 3. Eight laser shards. Spin rate is constant; treble is a bounded angle offset.
    let spin = time * 0.12 + treble * 0.2;
    var shard = 0.0;
    var shardCol = vec3<f32>(0.0);
    for (var i = 0; i < 8; i = i + 1) {
        let a = f32(i) * TAU / 8.0 + spin;
        let dir = vec2<f32>(cos(a), sin(a));
        let along = dot(q, dir);
        let lat = abs(dot(q, vec2<f32>(-dir.y, dir.x)));
        let reach = 0.04 + max(age, 0.0) * 1.35;
        let on = smoothstep(0.0, 0.02, along) * smoothstep(reach, reach - 0.12, along);
        let core = exp(-lat * resolution.y * 0.85) * on;
        let magenta = (i & 1) == 1;
        let tint = select(vec3<f32>(0.25, 0.85, 1.05), vec3<f32>(1.05, 0.2, 0.6), magenta);
        shard = max(shard, core);
        shardCol += tint * core;
    }
    col += shardCol * shardEnv * (1.15 + treble * 0.35);

    // 4. Bass slam — horizontal shock through the hit, plus letterbox.
    let shock = exp(-abs(q.y) * resolution.y * 0.07) * exp(-abs(q.x) * 1.6) * slamEnv;
    col += vec3<f32>(1.0, 0.94, 0.88) * shock * 0.75;
    let edge = min(up.y, 1.0 - up.y);
    let barH = slamEnv * 0.1;
    let bar = 1.0 - smoothstep(barH - 0.02, barH, edge);
    col *= 1.0 - bar * 0.82;

    // 5. Afterglow, pooled just under the hit.
    // Below the porch window, so the ember doesn't sit on the gold glass.
    let poolQ = q - vec2<f32>(0.0, -0.34);
    let pool = exp(-dot(poolQ, poolQ) * 18.0) * glowEnv;
    col += vec3<f32>(1.35, 0.12, 0.42) * pool * 0.95;

    col = min(max(col, vec3<f32>(0.0)), vec3<f32>(6.0));
    let display = acesToneMap(col);

    let srcA = select(1.0, src.a, hasSource);
    let plate = 0.55 + 0.28 * (1.0 - smoothstep(0.08, 0.95, length(p)));
    let hitCover = clamp(flash * 0.8 + ring * 0.5 + shard * 0.45 + shock * 0.35 + pool * 0.4, 0.0, 1.0);
    let alpha = clamp(srcA * plate + hitCover * 0.35, 0.0, 1.0);

    let srcDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, suv, 0.0).r;
    let depth = clamp(max(srcDepth * 0.5, 0.22 + flash * 0.45 + ring * 0.2 + glowEnv * 0.1), 0.0, 1.0);

    textureStore(writeTexture, coords, vec4<f32>(display, alpha));
    textureStore(writeDepthTexture, coords, vec4<f32>(depth, 0.0, 0.0, 0.0));

    var stored = vec4<f32>(0.0, 0.0, 0.0, DROP_TAG);
    if (coords.x == 0 && coords.y == 0) {
        stored = vec4<f32>(bass, hitTime, phase, DROP_TAG);
    } else if (coords.x == 1 && coords.y == 0) {
        stored = vec4<f32>(hitUv.x, hitUv.y, select(0.0, 1.0, down), DROP_TAG);
    }
    textureStore(dataTextureA, coords, stored);
}
