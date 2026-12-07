// ═══════════════════════════════════════════════════════════════════
//  Symbiotic Bismuth-Crystal Dragon-Core
//  Category: generative
//  Features: audio-reactive, mouse-driven, raymarched, temporal, upgraded-rgba
//  Complexity: High
//  Upgraded: 2026-09-27, 2026-11-21, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: ichor seep along the symbiotic crystal/sinew seam; peristaltic
//         lub-dub heart-bolus travelling down the sinew artery; furnace
//         underlight + heat haze from the artery through the labyrinth;
//         fold-count oxide terraces (fold count as material, 12.2E);
//         Schlick conductor Fresnel silver rim on grazing terrace walls (12.2F);
//         semilunar heart valve on the artery mouth that parts on each lub-dub;
//         the beating artery mirrored in the polished bismuth faces;
//         hanging ichor beads on the underside of the seam;
//         overlapping scale keels around the sinew; cooling ichor (warm
//         glow cools with a blackbody per-channel lag after each pulse, C read,
//         12.9 I); temper colours (oxide film thickens near the furnace)
//  A packing: ACES display RGBA (alpha = surface coverage x fog
//             transmission + core haze); C read back as display colour (Idea 10)
//  Fix: camera sat inside the infinite sinew cylinder (every ray hit at
//       step 0 -> flat gold wash); artery is now capped at world z=-2.5
//       and bores a lumen through the crystal. Audio was extraBuffer[0].
//  Fix (2026-11-21): HEAD pasted Uniforms as config, zoom_params,
//       zoom_config (engine order is config, zoom_config, zoom_params), so
//       all four sliders read time/mouse and the mouse read sliders 2/3.
//       Bindings + struct now come from _prelude.wgsl. Rays that ran out of
//       steps without landing were shaded as hits (speckle); only a real
//       landing counts now.
//  Fix (2026-11-28): the crystal box distance was unsigned (0 everywhere
//       inside), so most crystal hits had a zero gradient and normalize(0)
//       drove the shading. Signed box, finer normal step, guarded normalise.
//       Pointer well overshot the screen (+-5 folded units); now matched to
//       the view. Its y sign is unchanged: the generative blit flips Y.
// ═══════════════════════════════════════════════════════════════════
#include "_prelude.wgsl"

const MAX_STEPS = 100;
const MAX_DIST = 100.0;
const SURF_DIST = 0.001;
const ARTERY_MOUTH_Z = -2.5;   // world-space cap of the sinew artery (camera is at z=-4)
const LUMEN_RADIUS = 0.6;      // channel the artery bores through the labyrinth (folded space)

// Per-evaluation side channels written by map() (read after the march / at the hit).
var<private> g_seam: f32;      // [IDEA 1] smin blend weight 4h(1-h): 1 on the crystal/sinew seam
var<private> g_gap: f32;       // [IDEA 1] sinew-minus-crystal distance (folded units)
var<private> g_bolus: f32;     // [IDEA 2] heart-bolus bump at this point of the artery
var<private> g_sinew: f32;     // [IDEA 3] signed distance to the artery (world units)
var<private> g_fold: f32;      // [IDEA 4] reflections (abs folds that flipped a sign) this point took in the KIFS loop
var<private> g_axis: vec2<f32>; // [IDEA 6] artery cross-section coordinates (rotated, warped)
var<private> g_rim: f32;       // [IDEA 6] visible mouth radius at this angle
var<private> g_cap: f32;       // [IDEA 6] > 0 on the flat mouth face, < 0 on the side wall

fn rot(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// Bismuth iridescence palette
fn palette(t: f32) -> vec3<f32> {
    let a = vec3<f32>(0.5, 0.5, 0.5);
    let b = vec3<f32>(0.5, 0.5, 0.5);
    let c = vec3<f32>(1.0, 1.0, 1.0);
    let d = vec3<f32>(0.0, 0.33, 0.67);
    return a + b * cos(6.28318 * (c * t + d));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// [IDEA 2] Lub-dub cardiac pulse train along the artery axis. Phase advances with time so a fixed
// phase moves toward -z, i.e. each bolus rushes down the artery toward the viewer.
fn heartBolus(z: f32, t: f32, rate: f32) -> f32 {
    let f = fract(z * 0.4 + t * rate);
    let a = (f - 0.50) / 0.07; // squared by hand: pow() of a negative base is NaN in WGSL
    let b = (f - 0.68) / 0.05;
    let lub = exp(-a * a);
    let dub = exp(-b * b) * 0.6;
    return lub + dub;
}

// ── Idea 6: semilunar valve. q = mouth-face coordinates in rim radii. Three cusps
// close along a Y seam at rest; each bolus pushes their free edges apart and the
// throat shows the next pulses rising up the artery.
fn semilunarValve(q: vec2<f32>, zMouth: f32, t: f32, rate: f32, bass: f32) -> vec3<f32> {
    let sector = 2.0943951;                       // 2*pi/3
    let rn = max(length(q), 1e-4);
    let er = q / rn;
    let angle = atan2(q.y, q.x + 1e-6);
    let phi = (fract((angle + 1.5707963) / sector) - 0.5) * sector;
    let k = abs(phi) / 1.0471976;                 // 0 cusp belly, 1 commissure
    let beat = heartBolus(zMouth, t, rate);
    let open = 0.14 + 0.82 * smoothstep(0.05, 0.85, beat);
    let free = open * mix(0.36, 0.84, k * k);     // concave triangular orifice

    // Throat: radius reads as depth, so fixed-phase pulses travel outward (up the artery).
    let depth = clamp(free / max(rn, 0.04) - 1.0, 0.0, 6.0);
    let ring = heartBolus(zMouth + depth * 0.55, t, rate);
    let core = exp(-1.6 * rn / free);
    let throat = mix(vec3<f32>(0.5, 0.07, 0.01), vec3<f32>(1.35, 0.85, 0.35), core)
        * (0.55 + 0.9 * ring + 0.35 * bass);

    // Cusp membrane: a domed pocket between the free edge (w = 0) and the annulus (w = 1).
    let span = max(0.88 - free, 0.08);
    let w = clamp((rn - free) / span, 0.0, 1.0);
    let flat_k = 1.0 - k * k;
    let belly = sin(w * 2.7) * flat_k;
    let slope = clamp(cos(w * 2.7) * 2.7 * flat_k * 0.22 / span, -1.2, 1.2);
    let nrm = normalize(vec3<f32>(-er * slope, -1.0));
    let lit = max(dot(nrm, normalize(vec3<f32>(-0.5, -0.62, -0.6))), 0.0);
    let thin = (1.0 - w) * (1.0 - w);             // furnace shows through the thin free margin
    var leaf = mix(vec3<f32>(0.30, 0.035, 0.02), vec3<f32>(0.62, 0.19, 0.06), belly) * (0.25 + 1.0 * lit);
    leaf += vec3<f32>(0.9, 0.30, 0.04) * thin * (0.2 + 0.7 * min(beat, 1.0));
    leaf *= 0.84 + 0.16 * cos(w * 31.0 + k * k * 5.0);            // circumferential collagen
    leaf *= 1.0 - 0.75 * smoothstep(0.82, 1.0, k);                // commissure crease
    let lip = 1.0 - smoothstep(0.0, 0.05, abs(rn - free - 0.015));
    leaf = mix(leaf, vec3<f32>(1.15, 0.68, 0.26), lip * (1.0 - 0.5 * k));
    // Nodule of Arantius: the bead at the middle of each free edge.
    let nodule = 1.0 - smoothstep(0.03, 0.065, length(vec2<f32>(rn - open * 0.36 - 0.04, phi * rn)));
    leaf = mix(leaf, vec3<f32>(1.3, 0.92, 0.5), nodule);

    var out_col = mix(leaf, throat, 1.0 - smoothstep(free - 0.015, free + 0.012, rn));
    // Fibrous annulus anchoring the three cusps.
    let ann = smoothstep(0.85, 0.9, rn);
    let glint = pow(max(dot(er, vec2<f32>(-0.6, -0.8)), 0.0), 6.0);
    let collar = vec3<f32>(0.62, 0.33, 0.07) * (0.7 + 0.5 * smoothstep(0.9, 0.98, rn))
        * (0.85 + 0.15 * cos(angle * 36.0)) + vec3<f32>(1.0, 0.8, 0.45) * glint * 0.7;
    return mix(out_col, collar, ann);
}

fn map(p_in: vec3<f32>) -> vec2<f32> {
    var p = p_in;

    // Sliders
    let zoom_level = u.zoom_params.x; // default 1.0
    let complexity = u.zoom_params.y; // default 3.0
    let breathing_speed = u.zoom_params.z; // default 0.5
    let iridescence_shift = u.zoom_params.w; // default 0.0

    // Time and breathing
    let t = u.config.x;
    let audio_bass = plasmaBuffer[0].x * 0.5;
    let breathe = sin(t * breathing_speed + audio_bass) * 0.1 + 1.0;

    p /= zoom_level * breathe;

    // Mouse interaction - volumetric gravity well
    let mouse_uv = u.zoom_config.yz;
    if (mouse_uv.x > 0.0 && mouse_uv.y > 0.0) {
        // The generative present flips Y (storage row 0 is the screen bottom) while
        // zoom_config.z is 0 at the screen top, so y stays negated here.
        let aspect = u.config.z / max(u.config.w, 1.0);
        let mouse_pos = vec3<f32>((mouse_uv.x - 0.5) * aspect * 1.8, -(mouse_uv.y - 0.5) * 1.8, -2.0);
        let d2m = length(p - mouse_pos);
        if (d2m < 2.0) {
             let pull = 1.0 - smoothstep(0.0, 2.0, d2m);
             p += (mouse_pos - p) * pull * 0.5;
        }
    }

    var res = vec2<f32>(MAX_DIST, -1.0);

    // 1. Rigid Crystalline Bismuth structures (fractal folds)
    var bp = p;
    var scale = 1.0;

    // Modulo space repetition
    let repeat = 4.0;
    bp = fract(bp/repeat + 0.5) * repeat - repeat/2.0;

    let iters = i32(complexity);
    var folds = 0.0;
    for (var i = 0; i < 8; i++) {
        if (i >= iters) { break; }

        // ── Idea 4: fold count as material (12.2E). Every abs() below reflects the point; how many
        // reflections a terrace took is the oxide-film thickness proxy shade() reads via g_fold.
        folds += dot(select(vec3<f32>(0.0), vec3<f32>(1.0), bp < vec3<f32>(0.0)), vec3<f32>(1.0));
        bp = abs(bp) - 0.5;

        let r1 = rot(t * 0.1 + f32(i) * 0.2);
        let bpxz = r1 * vec2<f32>(bp.x, bp.z);
        bp = vec3<f32>(bpxz.x, bp.y, bpxz.y);

        let r2 = rot(t * 0.15 + f32(i) * 0.3);
        let bpyz = r2 * vec2<f32>(bp.y, bp.z);
        bp = vec3<f32>(bp.x, bpyz.x, bpyz.y);

        // stepped domain modulation for bismuth
        bp = floor(bp * 5.0) / 5.0 + fract(bp * 5.0) * 0.2 / 5.0;

        bp *= 1.5;
        scale *= 1.5;
    }

    // 2. Fluid liquid-gold organic sinews
    var sp = p;
    let r3 = rot(t * 0.2);
    let spxy = r3 * vec2<f32>(sp.x, sp.y);
    sp = vec3<f32>(spxy.x, spxy.y, sp.z);
    let sp_r = length(sp.xy);

    // Box SDF for crystal
    // Fix: signed distance, so a hit inside the solid still has a surface gradient.
    let q_box = abs(bp) - vec3<f32>(0.5);
    let d_box = (length(max(q_box, vec3<f32>(0.0))) + min(max(q_box.x, max(q_box.y, q_box.z)), 0.0)) / scale;
    // Fix: the artery bores a lumen through the labyrinth so it is seen running down a channel.
    let crystal_dist = max(d_box, LUMEN_RADIUS - sp_r) * zoom_level * breathe;

    // [IDEA 2] Peristaltic heart-bolus: the artery wall bulges as each lub-dub pulse passes.
    let heart_rate = 0.05 + breathing_speed * 0.6;
    let bolus = heartBolus(sp.z, t, heart_rate);
    let bulge = 1.0 + (0.22 + plasmaBuffer[0].x * 0.2) * bolus;

    // volumetric noise / capsules
    // Fix: HEAD's infinite z-cylinder swallowed the camera; cap it at a world-space mouth.
    let mouth_cap = (ARTERY_MOUTH_Z - p_in.z) / (zoom_level * breathe);
    let sinew_base = max(sp_r - 0.3 * bulge, mouth_cap);
    let noise = sin(sp.x*5.0) * sin(sp.y*5.0) * sin(sp.z*5.0) * 0.1;
    let sinew_dist = (sinew_base + noise) * zoom_level * breathe;

    // [IDEA 1] symbiotic seam weight = the smin blend region between the two bodies.
    let seam_h = clamp(0.5 + 0.5 * (sinew_dist - crystal_dist) / (0.2 * zoom_level), 0.0, 1.0);
    g_seam = 4.0 * seam_h * (1.0 - seam_h);
    g_gap = max(sinew_dist - crystal_dist, 0.0) / (zoom_level * breathe);
    g_bolus = bolus;
    g_sinew = sinew_dist;
    g_fold = folds;
    g_axis = sp.xy;
    g_rim = max(0.3 * bulge - noise, 0.12);
    g_cap = mouth_cap - (sp_r - 0.3 * bulge);


    // Combine
    if (crystal_dist < sinew_dist) {
        res = vec2<f32>(crystal_dist, 0.0); // 0 = crystal
    } else {
        res = vec2<f32>(sinew_dist, 1.0); // 1 = sinew
    }

    // Smooth blend between them
    let blended_dist = smin(crystal_dist, sinew_dist, 0.2 * zoom_level);

    // Determine material based on which one is closer, but use blended dist
    if (crystal_dist - 0.1 < sinew_dist) {
        res = vec2<f32>(blended_dist, 0.0);
    } else {
         res = vec2<f32>(blended_dist, 1.0);
    }

    return res;
}

fn getNormal(p: vec3<f32>, rd: vec3<f32>) -> vec3<f32> {
    let d = map(p).x;
    // Short step: a longer one straddles the floor() stair jumps and speckles the faces.
    let e = vec2<f32>(0.0003, 0.0);
    let n = d - vec3<f32>(
        map(p - e.xyy).x,
        map(p - e.yxy).x,
        map(p - e.yyx).x
    );
    let len = length(n);
    return select(-rd, n / max(len, 1e-12), len > 1e-9);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let res = u.config.zw;
    if (f32(gid.x) >= res.x || f32(gid.y) >= res.y) {
        return;
    }
    let pixel = vec2<i32>(gid.xy);
    let bass = plasmaBuffer[0].x;

    let base_uv = vec2<f32>(f32(gid.x), f32(gid.y)) / res.xy;
    let uv = (base_uv - 0.5) * vec2<f32>(res.x / res.y, 1.0);

    let ro = vec3<f32>(0.0, 0.0, -4.0);
    let rd = normalize(vec3<f32>(uv, 1.0));

    var p = ro;
    var t_dist = 0.0;
    var mat_id = -1.0;
    var ao = 1.0;
    var steps = 0.0;
    var haze = 0.0;
    var landed = false;   // only a real landing (d < SURF_DIST) is a hit; running out of steps is a miss

    for (var i = 0; i < MAX_STEPS; i++) {
        let res_map = map(p);
        let d = res_map.x;
        mat_id = res_map.y;

        // [IDEA 3] heat haze: rays grazing the artery soak up its glow (brighter as a bolus passes).
        haze += exp(-abs(g_sinew) * 6.0) * (0.25 + g_bolus) * min(max(d, 0.0), 0.3) * 0.5;

        if (d < SURF_DIST) {
            ao = 1.0 - f32(i) / f32(MAX_STEPS);
            landed = true;
            break;
        }
        if (t_dist > MAX_DIST) {
            mat_id = -1.0;
            break;
        }

        t_dist += d;
        p = ro + rd * t_dist;
        steps += 1.0;
    }

    var col = vec3<f32>(0.05, 0.05, 0.1); // Background
    var fog_amt = 1.0;
    let hit = landed;

    if (hit) {
        let n = getNormal(p, rd);
        let hit_info = map(p); // refresh g_* side channels at the hit (getNormal overwrote them)
        let v = -rd;
        let ndotv = max(dot(n, v), 0.0);
        let light = normalize(vec3<f32>(1.0, 1.0, -1.0));
        let dif = max(dot(n, light), 0.0);
        let zoom_level = u.zoom_params.x;
        let breathe = sin(u.config.x * u.zoom_params.z + bass * 0.5) * 0.1 + 1.0;

        if (hit_info.y < 0.5) {
            // Crystal (Bismuth)
            let iridescence_shift = u.zoom_params.w;
            // ── Idea 4: oxide terraces (fold count as material, 12.2E). Each terrace carries a different
            // oxide-film thickness (= how many reflections it took); it offsets the iridescence phase,
            // iridescence_shift stays the global phase.
            // ── Idea 11: temper colours. Heat thickens the oxide film, so terraces near the
            // furnace run further through the temper sequence, and further again as a bolus passes.
            let rrT = length(p.xy) / (zoom_level * breathe);
            let temper = exp(-max(rrT - 0.3, 0.0) * 3.0) * (0.3 + 0.6 * g_bolus);
            let oxide = g_fold * 0.11 + temper;
            let iri = palette(ndotv * 2.0 + u.config.x * 0.1 + iridescence_shift + oxide);
            let spec = pow(ndotv, 16.0);
            col = iri * (dif * 0.5 + 0.5) + spec * 0.5;

            // ── Idea 5: conductor Fresnel rim (Schlick, 12.2F). Where the oxide film is worn through, bismuth
            // is a bright silver metal: terrace walls seen at grazing angles reflect it (F -> 1), faces looking
            // straight at the camera keep their oxide colour (F ~ 0.04).
            let rim = pow(clamp(1.0 - ndotv, 0.0, 1.0), 9.0);
            let F = 0.04 + 0.5 * rim;
            let silver = mix(vec3<f32>(0.86, 0.9, 0.98), iri, 0.22) * (0.45 + 0.55 * dif) + spec * 0.8;
            col = mix(col, silver, F);

            // [IDEA 1] Ichor seep: molten gold wicks out of the seam into the bismuth, fingering
            // along capillaries; the seam line itself glows, pumped by the heart-bolus.
            let finger = 0.5 + 0.5 * sin(p.x * 9.0 + sin(p.y * 7.0 + u.config.x * 0.3) * 2.0 + p.z * 5.0);
            let wick = exp(-g_gap * 3.5) * (0.6 + 0.6 * finger);
            let stain = smoothstep(0.35, 0.85, wick);
            let gold = vec3<f32>(1.0, 0.7, 0.2);
            col = mix(col, gold * (0.35 + 0.65 * dif) + spec * 0.6, stain * 0.75);
            col += vec3<f32>(1.0, 0.38, 0.06) * g_seam * (0.5 + 1.1 * g_bolus);
            // ── Idea (2026-11-30): hanging ichor beads. On faces that look
            // down, the seep pinches into beads. They brighten as the bolus passes.
            let hang = smoothstep(0.15, -0.45, n.y) * exp(-g_gap * 2.2) * smoothstep(0.25, 0.7, g_seam);
            let bead = pow(max(0.5 + 0.5 * sin(p.x * 5.0 + p.z * 4.0), 0.0), 8.0);
            col += vec3<f32>(1.0, 0.62, 0.12) * hang * bead * (0.35 + g_bolus * 0.8);

            // [IDEA 3] Furnace underlight: facets facing the artery axis catch its heat, swelling
            // as each bolus passes this depth.
            let radial = vec3<f32>(p.x, p.y, 0.0);
            let to_axis = -radial / max(length(radial), 1e-4);
            let facing = max(dot(n, to_axis), 0.0);
            let rr = length(p.xy) / (zoom_level * breathe);
            let core_light = exp(-max(rr - 0.3, 0.0) * 2.2) * facing * (0.3 + 0.9 * g_bolus);
            col += vec3<f32>(1.0, 0.42, 0.1) * core_light;

            // ── Idea 7: the heart in the mirror. Bismuth is a polished metal, so a face reflects the
            // artery wherever its mirror ray strikes the vessel (closest approach to the z axis,
            // analytic): a corrugated molten-gold image with the travelling bolus in it.
            let mr = reflect(rd, n);
            let along = max(-dot(p.xy, mr.xy) / max(dot(mr.xy, mr.xy), 1e-4), 0.0);
            let miss = length(p.xy + mr.xy * along) / (zoom_level * breathe);
            let seen_z = p.z + mr.z * along;
            let vessel = (1.0 - smoothstep(0.2, 0.36, miss)) * smoothstep(-0.15, 0.15, seen_z - ARTERY_MOUTH_Z);
            if (vessel > 0.0) {
                let pulse_seen = heartBolus(seen_z / (zoom_level * breathe), u.config.x,
                                            0.05 + u.zoom_params.z * 0.6);
                let ribs = 0.65 + 0.35 * sin(seen_z * 11.0 + miss * 9.0);
                let gloss = 0.45 + 0.55 * pow(clamp(1.0 - ndotv, 0.0, 1.0), 3.0);
                let image = mix(vec3<f32>(0.85, 0.22, 0.02), vec3<f32>(1.35, 0.9, 0.35),
                                clamp(pulse_seen + (1.0 - miss / 0.36) * 0.35, 0.0, 1.0))
                    * ribs * (0.55 + 0.8 * pulse_seen + 0.35 * bass);
                col = mix(col, image, vessel * gloss * exp(-along * 0.2));
            }
        } else {
            // Sinew (Liquid Gold)
            let gold = vec3<f32>(1.0, 0.7, 0.2);
            let spec = pow(ndotv, 32.0);
            let emission = vec3<f32>(0.8, 0.2, 0.0) * (1.0 - ndotv) * 0.5;
            col = gold * dif + spec + emission;

            // [IDEA 2] bolus heat: the swollen wall runs white-hot; the artery mouth flares
            // when a pulse arrives there.
            let mouth = smoothstep(0.35, 0.0, p.z - ARTERY_MOUTH_Z);
            col += vec3<f32>(1.0, 0.45, 0.08) * g_bolus * (0.6 + bass) * (1.0 + 1.5 * mouth);

            // ── Idea 6: the mouth face is a three-cusp valve (side wall keeps the molten gold).
            let on_cap = smoothstep(-0.015, 0.025, g_cap);
            if (on_cap > 0.0) {
                let valve = semilunarValve(g_axis / g_rim, ARTERY_MOUTH_Z / (zoom_level * breathe),
                                           u.config.x, 0.05 + u.zoom_params.z * 0.6, bass);
                col = mix(col, valve, on_cap);
            }
            // ── Idea (2026-11-30): scale keels. Overlapping rows around the
            // artery, dark in the overlap, a bright keel on the trailing edge.
            let ang = atan2(g_axis.y, g_axis.x);
            let row = fract(p.z * 1.6 + ang * 0.12);
            let scaleDark = smoothstep(0.5, 0.92, row);
            col = mix(col, col * vec3<f32>(0.62, 0.4, 0.12), scaleDark * 0.7);
            let keelD = (row - 0.5) * 10.0;
            col += vec3<f32>(1.15, 0.82, 0.35) * exp(-keelD * keelD) * (0.22 + dif);
        }

        // Ambient Occlusion
        col *= ao * ao;

        // Fog
        fog_amt = 1.0 - exp(-0.02 * t_dist * t_dist);
        col = mix(col, vec3<f32>(0.05, 0.05, 0.1), fog_amt);
    }

    // [IDEA 3] core heat haze glows through the labyrinth gaps
    col += vec3<f32>(1.0, 0.5, 0.15) * haze;

    // Audio reaction flash
    col += vec3<f32>(0.1, 0.05, 0.2) * bass * 0.8 * (1.0 - min(t_dist/10.0, 1.0));

    col = acesToneMap(col);

    // ── Idea 10: cooling ichor (§12.9 I per-channel lag). Molten gold and furnace-lit faces do
    // not go dark the instant a lub-dub passes: last frame's display colour (C = A, ACES display
    // RGB) cools with a blackbody lag -- blue first, red last -- so a fading pulse slides
    // white -> orange -> deep red. Only warm history (red over blue) is kept; max() leaves a
    // steady picture unchanged, every gain is < 1, and zero C is a no-op.
    let prev = clamp(textureLoad(dataTextureC, pixel, 0).rgb, vec3<f32>(0.0), vec3<f32>(1.0));
    let warm = smoothstep(0.12, 0.4, prev.r - prev.b) * smoothstep(0.25, 0.55, prev.r);
    col = max(col, prev * vec3<f32>(0.93, 0.84, 0.62) * warm);
    let coverage = select(0.0, 1.0 - fog_amt, hit);
    let alpha = clamp(0.1 + coverage * 0.9 + haze, 0.0, 1.0); // semantic alpha: surface x fog + haze
    let depth = select(0.0, clamp(1.0 - t_dist / 20.0, 0.0, 1.0), hit);

    textureStore(writeTexture, pixel, vec4<f32>(col, alpha));
    textureStore(writeDepthTexture, pixel, vec4<f32>(depth, 0.0, 0.0, 0.0));
    textureStore(dataTextureA, pixel, vec4<f32>(col, alpha));
}
