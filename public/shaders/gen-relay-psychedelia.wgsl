// ═══════════════════════════════════════════════════════════════════════════════
//  Relay Psychedelia — multi-agent generative shader relay
//  Category: generative
//  Relay doc: docs/agents/RELAY_PROTOCOL.md
//  Hop 0 (spine): baseline warped field + palette + feedback-ready composite
//  Upgraded: 2026-10-18, 2026-11-30
//  Ideas: second curl octave; directional trail smear; complementary seam fringe;
//         liquid-light-show oil cells (immiscible oil level-set drifting slower
//         than the dye, complementary dye inside, dark meniscus + bright lens rim,
//         bass = projector-lamp convection); marbled drag striations (fine
//         ink-comb lines whose density follows the domain-warp displacement,
//         so dragged regions thin into marbled-paper combing); satellite bead
//         lace (round daughter droplets strung just outside each oil meniscus,
//         dark ring + lamp pinpoint, on a dish lattice that turns with the fold
//         so the warp cannot smear them); drop-dome lamp optics (one
//         tap of the oil field toward the lamp: caustic crescent on the far
//         side of every cell, shaded crescent on the lamp side)
//  Rescue 2026-11-30: audio/LFO speed multipliers on absolute time re-phased
//         the whole picture and grew with run time (now bounded offsets); hue
//         drift no longer wraps with a flash near the slider ends; held pointer
//         is no longer mirrored vertically, and the fold origin stays under it
//  A packing: ACES display RGBA
// ═══════════════════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=warp, y=saturation, z=hue-shift, w=feedback

const PI: f32 = 3.14159265359;
const TAU: f32 = 6.28318530718;

// ─── FROZEN UTILITIES (relay agents: do not modify) ─────────────────────────

fn hash21(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(127.1, 311.7))) * 43758.5453123);
}

fn valueNoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = fract(p);
    let u = f * f * (3.0 - 2.0 * f);
    return mix(
        mix(hash21(i), hash21(i + vec2<f32>(1.0, 0.0)), u.x),
        mix(hash21(i + vec2<f32>(0.0, 1.0)), hash21(i + vec2<f32>(1.0, 1.0)), u.x),
        u.y
    );
}

fn fbm(p: vec2<f32>, octaves: i32) -> f32 {
    var sum = 0.0;
    var amp = 0.5;
    var freq = 1.0;
    for (var i = 0; i < octaves; i++) {
        sum += amp * valueNoise(p * freq);
        freq *= 2.0;
        amp *= 0.5;
    }
    return sum;
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn psychedelicPalette(t: f32) -> vec3<f32> {
    let hue = fract(t);
    let saturation = clamp(0.72 + 0.28 * sin(TAU * (t * 0.137 + 0.19)), 0.45, 1.0);
    let value = 1.0 + 0.18 * sin(TAU * (t * 0.071 + 0.43));
    let rgb = clamp(abs(fract(vec3<f32>(hue) + vec3<f32>(0.0, 0.6666667, 0.3333333)) * 6.0 - vec3<f32>(3.0)) - vec3<f32>(1.0), vec3<f32>(0.0), vec3<f32>(1.0));
    let smoothRgb = rgb * rgb * (vec3<f32>(3.0) - 2.0 * rgb);
    return mix(vec3<f32>(value), smoothRgb * value, saturation);
}

fn organicDrift(uv: vec2<f32>, time: f32, scale: f32) -> vec2<f32> {
    let safeScale = max(scale, 0.001);
    let p = uv * safeScale;
    let slow = vec2<f32>(time * 0.11, -time * 0.08);
    let q = vec2<f32>(
        fbm(p + slow, 3),
        fbm(p * 1.37 + vec2<f32>(5.2, 1.3) - slow.yx, 3)
    );
    let r = vec2<f32>(
        fbm(p * 0.73 + q * 2.0 + vec2<f32>(1.7, 9.2), 2),
        fbm(p * 0.91 - q.yx * 2.0 + vec2<f32>(8.1, 2.8), 2)
    );
    return ((q + r * 0.5) * 2.0 - vec2<f32>(1.5)) / safeScale;
}

fn aspectUv(coord: vec2<i32>, res: vec2<f32>) -> vec2<f32> {
    var uv = (vec2<f32>(coord) + 0.5) / res;
    uv = uv * 2.0 - 1.0;
    let aspect = res.x / max(res.y, 1.0);
    uv.x *= aspect;
    return uv;
}

// ─── FROZEN COMPOSITE (only mix weights may change between hops) ─────────────

fn finalComposite(color: vec3<f32>, exposure: f32) -> vec3<f32> {
    return acesToneMap(clamp(color, vec3<f32>(0.0), vec3<f32>(8.0)) * exposure);
}

// ═══ CHUNK: motion-modulation (OWNER: hop-5) ═════════════════════════════════

struct MotionState {
    warpStrength: f32,
    timeOffset: f32,
    pulse: f32,
    saturationBoost: f32,
    hueDrift: f32,
}

fn motionModulate(time: f32, bass: f32, mids: f32) -> MotionState {
    // OWNER: cursor-hop-5 2026-07-19
    // Multi-LFO audio stack — pushes warp + palette timing past legibility on peaks.
    let treble = plasmaBuffer[0].z;
    let safeBass = clamp(bass, 0.0, 2.0);
    let safeMids = clamp(mids, 0.0, 2.0);
    let safeTreble = clamp(treble, 0.0, 2.0);

    // Incommensurate LFOs avoid short-loop repetition.
    let lfoSlow = sin(time * 0.37) * 0.5 + 0.5;
    let lfoMid = sin(time * 1.13 + safeBass * 0.9) * 0.5 + 0.5;
    let lfoFast = sin(time * 2.71 + safeMids * 1.1) * 0.5 + 0.5;
    let lfoSpark = sin(time * 5.17 + safeTreble * 1.8) * 0.5 + 0.5;

    // Bass surges warp depth; stacked LFOs add breathing chaos.
    let warpLfo = mix(0.62, 1.55, lfoMid * lfoFast);
    let warpBase = mix(0.12, 0.52, clamp(u.zoom_params.x, 0.0, 1.0));
    let bassSurge = 1.0 + safeBass * 0.38;
    let warpStrength = warpBase * warpLfo * bassSurge * (0.86 + 0.28 * lfoSlow);

    // Mids/treble accelerate palette phase; slow LFO adds crawl/sprint swings.
    // Bounded push in seconds. A speed multiplier on absolute time re-phased the
    // whole field on every audio change, and its LFO swing grew with run time.
    // The first term is the integral of that swing, (lfoSlow - 0.5) * 0.26.
    let timeOffset = 0.351 * (1.0 - cos(time * 0.37))
        + safeMids * 1.2 * lfoFast
        + safeTreble * 0.25 * sin(time * 3.9);

    // Exposure thump + treble sparkle on composite.
    let pulse = 0.76
        + 0.24 * lfoMid
        + safeBass * 0.14 * sin(time * 2.2 + safeBass * 1.2)
        + safeTreble * 0.07 * lfoSpark;

    // Palette LFOs: saturation pump + hue wobble (wired in main).
    let saturationBoost = clamp(
        0.72 + 0.36 * lfoFast + safeMids * 0.18 * lfoSpark,
        0.55,
        1.45,
    );
    let hueDrift = (lfoMid - 0.5) * 0.22
        + safeTreble * 0.06 * sin(time * 4.3)
        + safeBass * 0.04 * sin(time * 0.85);

    return MotionState(
        warpStrength,
        timeOffset,
        clamp(pulse, 0.70, 1.42),
        saturationBoost,
        hueDrift,
    );
}

// ═══ CHUNK: domain-warp (OWNER: hop-1) ═══════════════════════════════════════

// Pointer in aspectUv space. Generative present shows storage row 0 at the
// screen bottom, so the top of the screen (mouse y = 0) is p.y = +1.
fn cursorP() -> vec2<f32> {
    let aspect = u.config.z / max(u.config.w, 1.0);
    return vec2<f32>((u.zoom_config.y * 2.0 - 1.0) * aspect, 1.0 - u.zoom_config.z * 2.0);
}

fn applyDomainWarp(p: vec2<f32>, time: f32, strength: f32) -> vec2<f32> {
    // OWNER: claude-hop-1 2026-07-19
    // Recursive IQ-style domain warp: three chained fbm displacement levels
    // (q -> r -> s), organicDrift kept as a slow pre-warp layer.
    var pp = p + organicDrift(p, time, 6.0) * strength * 0.5;

    // Optional mouse bias: pull the warp domain toward the cursor while held.
    if (u.zoom_config.w > 0.5) {
        pp += (cursorP() - pp) * 0.18 * strength;
    }

    let flow = vec2<f32>(time * 0.05, -time * 0.04);

    let q = vec2<f32>(
        fbm(pp * 1.6 + flow, 4),
        fbm(pp * 1.6 + vec2<f32>(5.2, 1.3) - flow, 4)
    ) - vec2<f32>(0.5);

    let r = vec2<f32>(
        fbm(pp * 1.9 + q * 2.3 + vec2<f32>(1.7, 9.2) + flow * 1.4, 4),
        fbm(pp * 1.9 + q * 2.3 + vec2<f32>(8.3, 2.8) - flow * 1.1, 4)
    ) - vec2<f32>(0.5);

    let s = vec2<f32>(
        fbm(pp * 1.4 + r * 2.7 + vec2<f32>(6.9, 4.1) + flow * 0.7, 3),
        fbm(pp * 1.4 + r * 2.7 + vec2<f32>(3.4, 7.7) - flow * 0.9, 3)
    ) - vec2<f32>(0.5);

    // Second curl octave on the same warp. Strength is Warp Depth (passed in).
    let curl = vec2<f32>(
        fbm(pp * 3.1 + vec2<f32>(2.2, 0.4) + flow * 2.0, 3) - 0.5,
        fbm(pp * 3.1 + vec2<f32>(0.4, 2.2) - flow * 2.0, 3) - 0.5
    );
    let curl90 = vec2<f32>(-curl.y, curl.x);

    // Bounded: |q|,|r|,|s| <~ 0.5 each, curl <~ 0.5, so total offset stays finite.
    return pp + strength * (q * 0.7 + r * 1.2 + s * 1.6 + curl90 * 0.45);
}

// ═══ CHUNK: symmetry-fold (OWNER: hop-2) ═════════════════════════════════════

fn applySymmetry(p: vec2<f32>) -> vec2<f32> {
    // OWNER: cursor-hop-2 2026-07-19
    // Polar kaleidoscope fold: fixed 6-fold mandala, slow time spin, mouse-centers when held.
    var q = p;

    // Pull fold origin toward cursor while mouse is held (no zoom_params steal).
    // Offset before the spin, so the origin stays under the hand.
    if (u.zoom_config.w > 0.5) {
        q -= cursorP() * 0.35;
    }

    // Slow pre-rotation so the fold breathes instead of locking static.
    let spin = u.config.x * 0.04;
    let cs = cos(spin);
    let sn = sin(spin);
    q = vec2<f32>(cs * q.x - sn * q.y, sn * q.x + cs * q.y);

    let segments: f32 = 6.0;
    let angle = atan2(q.y, q.x);
    let radius = length(q);
    let segmentAngle = TAU / segments;
    let mirroredAngle = abs(fract(angle / segmentAngle + 0.5) - 0.5) * segmentAngle;
    return vec2<f32>(cos(mirroredAngle), sin(mirroredAngle)) * radius;
}

// ═══ CHUNK: palette (OWNER: hop-3) — sole RGB assignment site ══════════════

fn sampleField(p: vec2<f32>, time: f32) -> vec2<f32> {
    // OWNER: kimi-hop-3 2026-07-19
    // Base fbm layer + finer ridged layer so the kaleidoscope folds pick up vein detail.
    // .y is kaleido-seam tightness for applyPalette (no new hue source here).
    let drift = vec2<f32>(sin(time * 0.07), cos(time * 0.05)) * 0.3;
    let base = fbm(p * 2.4 + drift, 4);
    let ridge = 1.0 - abs(2.0 * fbm(p * 4.8 - drift * 1.6, 3) - 1.0);
    let field = clamp(mix(base, ridge, 0.3), 0.0, 1.0);
    let ang = abs(atan2(p.y, p.x));
    let segmentAngle = TAU / 6.0;
    let seamDist = min(ang, abs(segmentAngle - ang));
    let seam = 1.0 - smoothstep(0.0, 0.06, seamDist);
    return vec2<f32>(field, seam);
}

// Chunk-local IQ cosine palette helper (hop 3).
fn iqPalette(t: f32, a: vec3<f32>, b: vec3<f32>, c: vec3<f32>, d: vec3<f32>) -> vec3<f32> {
    return a + b * cos(TAU * (c * t + d));
}

// Signed oil level set: > 0 inside a cell, 0 on the interface. Bass heat pushes
// the convection forward by a bounded amount.
fn oilEdge(p: vec2<f32>, time: f32, heat: f32) -> f32 {
    let convect = vec2<f32>(0.021, -0.017) * (time + heat * 8.0);
    return fbm(p * 1.25 + convect + vec2<f32>(3.7, 8.1), 3) - 0.52;
}

// Liquid light show: oil and water don't mix, so the projector dish shows
// sharp-edged oil cells drifting slower than the water dye. .x = inside-oil
// coverage, .y = meniscus line, .z = lens rim just inside the oil edge,
// .w = the signed level set itself.
fn oilCells(p: vec2<f32>, time: f32, heat: f32) -> vec4<f32> {
    let edge = oilEdge(p, time, heat);
    let inside = smoothstep(-0.006, 0.006, edge);
    let meniscus = 1.0 - smoothstep(0.0, 0.016, abs(edge));
    let rim = smoothstep(0.004, 0.02, edge) * (1.0 - smoothstep(0.02, 0.05, edge));
    return vec4<f32>(inside, meniscus, rim, edge);
}

// ── Idea 6: satellite bead lace — surface tension pinches daughter droplets off
// the parent cell, so small round beads string along the water just outside every
// meniscus. The lattice lives on the dish (screen space), so a bead stays round
// however hard the warp folds the dye; only its CENTRE is sent through the warp
// to ask whether it sits in the shed band, and it swells or shrinks as the
// meniscus passes. One jittered cell per pixel (radius + jitter stays inside it
// at display sizes).
// .x = fill, .y = dark ring, .z = lamp pinpoint.
fn beadLace(screen: vec2<f32>, time: f32, heat: f32, strength: f32, edge: f32) -> vec3<f32> {
    // Cost gate: only pixels near a meniscus can be covered by a shed bead, so
    // only those pay for a second trip through the warp.
    if (edge > 0.03 || edge < -0.108) {
        return vec3<f32>(0.0);
    }
    let pitch = 0.068;
    // The lattice turns with the fold, so the beads ride the dish.
    let spin = u.config.x * 0.04;
    let turn = mat2x2<f32>(cos(spin), sin(spin), -sin(spin), cos(spin));
    var g = turn * screen / pitch;
    g.x += 0.5 * (floor(g.y) % 2.0);
    let id = floor(g);
    let h = vec3<f32>(hash21(id + vec2<f32>(11.3, 4.7)), hash21(id + vec2<f32>(47.9, 23.1)), hash21(id + vec2<f32>(83.1, 61.7)));
    let centre = vec2<f32>(0.34) + 0.32 * h.xy;
    let size = 0.22 + 0.1 * fract(h.z * 7.31);
    let px = 2.0 / max(u.config.w, 1.0) / pitch;
    let rel = fract(g) - centre;
    let d = length(rel);
    if (h.z > 0.78 || d >= size + px * 0.5) {
        return vec3<f32>(0.0);
    }
    var lattice = id + centre;
    lattice.x -= 0.5 * (id.y % 2.0);
    let home = applySymmetry(applyDomainWarp(transpose(turn) * (lattice * pitch), time, strength));
    let e = oilEdge(home, time, heat);
    let shed = smoothstep(-0.058, -0.042, e) * (1.0 - smoothstep(-0.024, -0.012, e));
    if (shed <= 0.0) {
        return vec3<f32>(0.0);
    }
    // Fattest just off the parent, dwindling as they drift out.
    let radius = size * mix(0.62, 1.0, smoothstep(-0.058, -0.024, e));
    let fill = 1.0 - smoothstep(radius - px * 0.5, radius + px * 0.5, d);
    let ring = fill * smoothstep(radius * 0.35, radius, d);
    let lampDir = turn * vec2<f32>(-0.32, 0.38);
    let glint = 1.0 - smoothstep(0.0, radius * 0.55, length(rel - lampDir * radius));
    return vec3<f32>(fill, ring, glint * fill) * smoothstep(0.0, 0.5, shed);
}

// ── Idea 7: drop-dome lamp optics — each oil cell is a thick lens, not a flat
// sticker. A second tap of the level set toward the lamp gives the dome's slope:
// where lamp-ward is deeper into the drop we are on its far side (the lens
// focuses a caustic crescent there); the lamp side falls into shade.
// .x = caustic, .y = shade.
fn dropDome(p: vec2<f32>, time: f32, heat: f32, edge: f32) -> vec2<f32> {
    let band = smoothstep(0.008, 0.028, edge) * (1.0 - smoothstep(0.055, 0.13, edge));
    if (band <= 0.0) {
        return vec2<f32>(0.0);
    }
    let lamp = vec2<f32>(-0.55, 0.835);
    let slope = (oilEdge(p + lamp * 0.03, time, heat) - edge) / 0.03;
    return band * vec2<f32>(smoothstep(0.0, 0.4, slope), smoothstep(0.0, 0.4, -slope));
}

fn applyPalette(field: f32, time: f32, saturation: f32, hueShift: f32, seam: f32, oil: vec4<f32>, drag: f32, bead: vec3<f32>, dome: vec2<f32>) -> vec3<f32> {
    // OWNER: kimi-hop-3 2026-07-19
    // Hybrid: psychedelicPalette base + IQ cosine interference bands at a slower phase.
    let t = field + time * 0.06 + hueShift * TAU;
    let base = psychedelicPalette(t);
    let bands = iqPalette(
        t * 0.5 + field * 0.7,
        vec3<f32>(0.5, 0.5, 0.5),
        vec3<f32>(0.5, 0.5, 0.5),
        vec3<f32>(1.0, 1.0, 1.0),
        vec3<f32>(0.0, 0.33, 0.67)
    );
    var color = mix(base, bands, 0.45);
    // Oil cells carry their own dye: the complementary palette phase, a touch denser.
    let oilDye = mix(psychedelicPalette(t + 0.5), bands.zxy, 0.35) * 0.92;
    color = mix(color, oilDye, oil.x * 0.6);
    // Idea 7: the dome's shaded flank deepens its own dye; the far flank focuses it.
    color *= 1.0 - dome.y * 0.42;
    color += (oilDye * 0.5 + vec3<f32>(0.5)) * dome.x * 0.42;
    color *= 1.0 - oil.y * 0.55;
    color += vec3<f32>(oil.z * 0.22);
    // Idea 6: daughter beads carry the parent cell's dye.
    color = mix(color, oilDye * 1.08, bead.x * 0.9);
    color *= 1.0 - bead.y * 0.52;
    color += vec3<f32>(bead.z * 0.45);
    // Marbled drag striations: where the warp dragged the domain far, the dye
    // thins into fine comb lines whose spacing tightens with the drag.
    let comb = 0.5 + 0.5 * sin(TAU * (field * 7.0 + drag * 16.0));
    color *= 1.0 - smoothstep(0.06, 0.3, drag) * comb * comb * 0.3;
    let sat = clamp(saturation, 0.0, 1.0);
    let gray = vec3<f32>(dot(color, vec3<f32>(0.2126, 0.7152, 0.0722)));
    color = mix(gray, color, sat);
    // Complementary fringe on tight kaleido seams. Saturation still owns chroma.
    let comp = vec3<f32>(1.0) - clamp(color, vec3<f32>(0.0), vec3<f32>(1.0));
    color = mix(color, comp, clamp(seam, 0.0, 1.0) * 0.38 * sat);
    return clamp(color, vec3<f32>(0.0), vec3<f32>(1.2));
}

// ═══ CHUNK: temporal-feedback (OWNER: hop-4) ═════════════════════════════════

fn applyTemporalFeedback(
    color: vec3<f32>,
    coord: vec2<i32>,
    res: vec2<f32>,
    strength: f32,
    bass: f32,
    time: f32,
) -> vec3<f32> {
    // OWNER: cursor-hop-4 2026-07-19
    // Self-advecting echo trails: organic UV warp on history + stable decay blend.
    let uv01 = (vec2<f32>(coord) + 0.5) / res;

    // Directional smear along the warp flow. Trail Echo (strength) sets the reach.
    let drift = organicDrift(uv01, time, 5.0);
    let reach = clamp(strength * 14.0, 1.0, 10.0);
    let off = vec2<i32>(
        i32(drift.x * res.x * reach * 0.08),
        i32(drift.y * res.y * reach * 0.08)
    );
    let maxC = vec2<i32>(i32(res.x) - 1, i32(res.y) - 1);
    let prevA = textureLoad(dataTextureC, clamp(coord + off, vec2<i32>(0), maxC), 0).rgb;
    let prevB = textureLoad(dataTextureC, clamp(coord - off, vec2<i32>(0), maxC), 0).rgb;
    let prev = (prevA + prevB) * 0.5;

    // Trail Echo slider drives mix; bass nudges persistence.
    let fbMix = clamp(strength * 0.82 + bass * 0.04, 0.0, 0.85);

    // Decay stays < 1.0 so feedback remains stable after long runs.
    let decay = clamp(0.86 + strength * 0.10 + bass * 0.02, 0.0, 0.97);
    let decayed = prev * decay;

    // Luminance-weighted echo: bright trails linger slightly longer.
    let prevLuma = dot(decayed, vec3<f32>(0.2126, 0.7152, 0.0722));
    let echoWeight = fbMix * (0.75 + 0.25 * prevLuma);

    return mix(color, decayed, echoWeight);
}

// ─── ENTRY ───────────────────────────────────────────────────────────────────

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let coord = vec2<i32>(global_id.xy);
    let res = u.config.zw;
    if (coord.x >= i32(res.x) || coord.y >= i32(res.y)) {
        return;
    }

    let time = u.config.x;
    let bass = plasmaBuffer[0].x;
    let mids = plasmaBuffer[0].y;
    let motion = motionModulate(time, bass, mids);
    let animTime = time + motion.timeOffset;

    var p = aspectUv(coord, res);
    let pRest = p;
    p = applyDomainWarp(p, animTime, motion.warpStrength);
    let drag = length(p - pRest);
    p = applySymmetry(p);

    let fieldPack = sampleField(p, animTime);
    let field = fieldPack.x;
    let paletteSat = clamp(mix(0.55, 1.0, u.zoom_params.y) * motion.saturationBoost, 0.0, 1.0);
    // Unwrapped: the palette is continuous in t, and a fract() here flashed the frame.
    let paletteHue = u.zoom_params.z + motion.hueDrift;
    let heat = clamp(bass, 0.0, 2.0) * 0.6;
    let oil = oilCells(p, animTime, heat);
    let bead = beadLace(pRest, animTime, heat, motion.warpStrength, oil.w);
    let dome = dropDome(p, animTime, heat, oil.w);
    var color = applyPalette(field, animTime, paletteSat, paletteHue, fieldPack.y, oil, drag, bead, dome);

    color = applyTemporalFeedback(color, coord, res, u.zoom_params.w * 0.35, bass, animTime);

    color = finalComposite(color, 1.05 * motion.pulse);

    let alpha = clamp(0.35 + dot(color, vec3<f32>(0.299, 0.587, 0.114)) * 0.65, 0.0, 1.0);
    let outColor = vec4<f32>(color, alpha);

    textureStore(writeTexture, coord, outColor);
    textureStore(dataTextureA, coord, outColor);

    let uv01 = (vec2<f32>(coord) + 0.5) / res;
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv01, 0.0).r;
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
