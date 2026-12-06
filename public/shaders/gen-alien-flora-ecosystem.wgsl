// ═══════════════════════════════════════════════════════════════════
//  Alien Flora Ecosystem
//  Category: generative
//  Features: multi-species-flora, audio-seasons, mouse-pollinator, depth-canopy, symbiotic, upgraded-rgba
//  Complexity: Very High
//  Chunks From: gen-alien-flora.wgsl, alpha-multi-state-ecosystem.wgsl
//  Created: 2026-04-18
//  Updated: 2026-05-31
//  Upgraded: 2026-10-18, 2026-11-28, 2026-11-30, 2026-12-06
//  Ideas: species-1 cap vs species-2 stem; toxin allelopathy ring in the soil; hygrophanous cap drying front (bass dries, mids re-wets); caespitose primordia flush around each stem base (resource + mids); guttation at the wet cap margin; mycorrhizal spokes in the soil; foxfire gill light (luminous lamellae pooling on the soil and stem below each cap); pellucid-striate margin (gills show through the water-soaked rim); luminous spore fall under each cap (treble thickens it); luciferin afterglow (foxfire light lingers and decays, read from C)
//  Fix (2026-11-30): the scene was upside down in Generative mode (HEAD flipped uv.y;
//       the generative present already shows storage row 0 at the bottom); rays ended
//       inside the caps and shaded a bright underside half-moon on every cap; caps were
//       sliced / skipped across cell borders at high Vegetation Density.
//  A packing: pre-ACES display RGBA (C read back as the same HDR colour); ACES on writeTexture
//  By: Grok (audio-driven symbiosis + mouse as pollinator/disturber)
// ═══════════════════════════════════════════════════════════════════
//  Procedural alien flora terrain where each plant cell hosts a
//  multi-species ecosystem. Bass = harsh season (dormancy), mids = bloom,
//  treble = volatile pollination. Mouse acts as pollinator or disturbance.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

const TISSUE_DENSITY: f32 = 2.5;
const SCATTERING_COEFF: f32 = 1.8;
const ABSORPTION_BASE: f32 = 0.3;

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

fn hash(p: vec2<f32>) -> f32 {
    return fract(sin(dot(p, vec2<f32>(12.9898, 78.233))) * 43758.5453);
}

fn hash31(p: vec3<f32>) -> f32 {
    var p3 = fract(p * 0.1031);
    p3 += dot(p3, p3.yzx + vec3<f32>(33.33));
    return fract((p3.x + p3.y) * p3.z);
}

fn sdSphere(p: vec3<f32>, s: f32) -> f32 {
    return length(p) - s;
}

fn sdCappedCylinder(p: vec3<f32>, h: f32, r: f32) -> f32 {
    let d = abs(vec2<f32>(length(p.xz), p.y)) - vec2<f32>(r, h);
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn rotate2D(p: vec2<f32>, angle: f32) -> vec2<f32> {
    let s = sin(angle);
    let c = cos(angle);
    return vec2<f32>(p.x * c - p.y * s, p.x * s + p.y * c);
}

// ═══ CHUNK: ecosystem state per cell (from alpha-multi-state-ecosystem.wgsl) ═══
fn ecosystemState(cellId: vec2<f32>, time: f32, growthRate1: f32, growthRate2: f32) -> vec4<f32> {
    // Procedural ecosystem: R=s1, G=s2, B=resourceLevel, A=toxin
    let n1 = hash(cellId + vec2<f32>(1.0, 2.0));
    let n2 = hash(cellId + vec2<f32>(3.0, 4.0));
    let n3 = hash(cellId + vec2<f32>(5.0, 6.0));
    
    var s1 = n1 * 0.6 + 0.1 * sin(time * growthRate1 * 2.0 + cellId.x);
    var s2 = n2 * 0.5 + 0.1 * cos(time * growthRate2 * 2.0 + cellId.y);
    var resourceLevel = 0.4 + 0.3 * n3;
    var toxin = 0.05 * (s1 + s2);
    
    // Competition damping
    s1 = clamp(s1 * (1.0 - s2 * 0.3), 0.0, 1.0);
    s2 = clamp(s2 * (1.0 - s1 * 0.3), 0.0, 1.0);
    
    return vec4<f32>(s1, s2, resourceLevel, toxin);
}

fn calculateThickness(d: f32, normal: vec3<f32>, p: vec3<f32>) -> f32 {
    let inner_d = map(p - normal * 0.1).x;
    return max(0.05, min(1.0, abs(inner_d - d) * 5.0));
}

// Cap radius, held inside its cell: only bites above ~0.8 Vegetation Density,
// where the unclamped cap crossed the cell border and was sliced.
fn capRadiusOf(rand: f32) -> f32 {
    return min(1.0 + rand * 1.5, 0.4 * mix(16.0, 4.0, u.zoom_params.x));
}

// Lamellae of one cap in cap-local xz: 1 on a gill, 0 between. Alternate short
// gills (lamellulae) fill the outer half. Integer count, so no atan2 seam; fades
// to its mean once a gill period shrinks under a few pixels (`footprint`).
fn lamellae(q: vec2<f32>, capR: f32, rand: f32, footprint: f32) -> f32 {
    let count = floor(18.0 + rand * 10.0);
    let r = length(q);
    let phase = atan2(q.y, q.x) / 6.2831853 * count;
    let main_g = 1.0 - smoothstep(0.12, 0.34, abs(fract(phase + 0.5) - 0.5));
    let short_g = (1.0 - smoothstep(0.08, 0.26, abs(fract(phase) - 0.5))) * smoothstep(0.55, 0.72, r / capR);
    let pxPerGill = 6.2831853 * r / count / max(footprint, 1e-4);
    return mix(0.45, max(main_g, short_g * 0.8), smoothstep(2.0, 4.5, pxPerGill));
}

// View factor from a surface element to a parallel disc of radius R, a distance h
// above it and d off its axis: how much of the glowing gill disc the point sees.
fn discViewFactor(d: f32, h: f32, R: f32) -> f32 {
    let s = h * h + d * d + R * R;
    let root = sqrt(max(s * s - 4.0 * R * R * d * d, 1e-4));
    return clamp(0.5 * (1.0 - (s - 2.0 * R * R) / root), 0.0, 1.0);
}

// Plant-local frame: swayed cell coordinates (xyz) and the cell's hash (w).
fn plantFrame(p: vec3<f32>) -> vec4<f32> {
    let density = mix(16.0, 4.0, u.zoom_params.x);
    let cell_size = density;
    let id = floor(p.xz / cell_size);
    let q_xz = (fract(p.xz / cell_size) - 0.5) * cell_size;
    let rand = hash(id);
    let cell_center = (id + 0.5) * cell_size;
    let ground_y = sin(cell_center.x * 0.2) * sin(cell_center.y * 0.2) * 2.0 + sin(cell_center.x * 0.5 + cell_center.y * 0.3) * 0.5;
    var q = vec3<f32>(q_xz.x, p.y - ground_y, q_xz.y);

    var time = u.config.x;
    let swaySpeed = u.zoom_params.y;
    let swayAmount = 0.5 * (q.y * 0.1) * (q.y * 0.1);
    let sway = vec3<f32>(
        sin(time * swaySpeed + id.x) * swayAmount,
        0.0,
        cos(time * swaySpeed * 0.8 + id.y) * swayAmount
    );
    q.x -= sway.x;
    q.z -= sway.z;
    return vec4<f32>(q, rand);
}

fn map(p: vec3<f32>) -> vec2<f32> {
    let terrainHeight = sin(p.x * 0.2) * sin(p.z * 0.2) * 2.0 + sin(p.x * 0.5 + p.z * 0.3) * 0.5;
    let d_terrain = p.y - terrainHeight;

    let frame = plantFrame(p);
    let q = frame.xyz;
    let rand = frame.w;

    let stemHeight = 2.0 + rand * 3.0;
    let stemRadius = 0.2 + rand * 0.1;
    let p_stem = q - vec3<f32>(0.0, stemHeight * 0.5, 0.0);
    let stem = sdCappedCylinder(p_stem, stemHeight * 0.5, stemRadius);

    let capRadius = capRadiusOf(rand);
    let p_cap = q - vec3<f32>(0.0, stemHeight, 0.0);
    // Ellipsoid distance (radii R, R/2, R). The former length(p * (1,2,1)) - R
    // overestimated up to 2x, so rays ended inside the cap.
    let capRadii = vec3<f32>(capRadius, capRadius * 0.5, capRadius);
    let k0 = length(p_cap / capRadii);
    let k1 = length(p_cap / (capRadii * capRadii));
    let d_cap_sphere = k0 * (k0 - 1.0) / max(k1, 1e-5);
    let d_cap_cut = max(d_cap_sphere, -p_cap.y);
    let cap = d_cap_cut;

    let d_plant = smin(stem, cap, 0.3);

    // Idea: caespitose flush — a ring of pinhead primordia fruits around the
    // stem base; their size follows the cell's resource level and the mids bloom.
    let density = mix(16.0, 4.0, u.zoom_params.x);
    let cellRes = 0.4 + 0.3 * hash(floor(p.xz / density) + vec2<f32>(5.0, 6.0));
    let flush = clamp((cellRes - 0.4) * 2.3 + plasmaBuffer[0].y * 0.5, 0.15, 1.0);
    let pinScale = 0.35 + 0.65 * flush;
    let sector = 6.2831853 / 5.0;
    let an = atan2(q.z, q.x) + rand * 6.2831853;
    let a = an - sector * round(an / sector);
    let pr = length(q.xz);
    let ringR = stemRadius + 0.45 + rand * 0.35;
    // Height above the local soil (not the cell-centre ground) so pins sit on slopes.
    let pq = vec3<f32>(pr * cos(a) - ringR, d_terrain, pr * sin(a));
    let pinH = 0.45 * pinScale;
    let pinStem = sdCappedCylinder(pq - vec3<f32>(0.0, pinH * 0.5, 0.0), pinH * 0.5, 0.06 * pinScale + 0.02);
    let pinCap = (length((pq - vec3<f32>(0.0, pinH, 0.0)) * vec3<f32>(1.0, 1.6, 1.0)) - (0.2 * pinScale + 0.04)) / 1.6;
    let d_pin = smin(pinStem, pinCap, 0.08);

    var d = d_terrain;
    var mat = 1.0;

    if (d_plant < d) {
        d = d_plant;
        // 2 = stem (species 2), 3 = cap (species 1). The blend still uses smin.
        mat = select(3.0, 2.0, stem < cap);
    }
    if (d_pin < d) {
        d = d_pin;
        mat = 4.0; // primordia: young species-1 buttons
    }
    // Only this cell's plant is evaluated. `clear` is how far a neighbour's widest
    // swayed cap stays outside this cell: cap the step so a ray cannot land in it.
    let off = abs(fract(p.xz / density) - 0.5) * density;
    let clear = max(0.5 * density - min(2.5, 0.4 * density) - 0.15, 0.08 * density);
    d = min(d, 0.5 * density - max(off.x, off.y) + clear);

    return vec2<f32>(d, mat);
}

fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = 0.001;
    var d = map(p).x;
    return normalize(vec3<f32>(
        map(p + vec3<f32>(e, 0.0, 0.0)).x - d,
        map(p + vec3<f32>(0.0, e, 0.0)).x - d,
        map(p + vec3<f32>(0.0, 0.0, e)).x - d
    ));
}

fn raymarch(ro: vec3<f32>, rd: vec3<f32>) -> vec2<f32> {
    var t = 0.1;
    var mat = 0.0;
    for(var i=0; i<128; i++) {
        var p = ro + rd * t;
        var res = map(p);
        var d = res.x;
        mat = res.y;
        // Hit radius grows with distance (still far below one pixel).
        if(d < 0.001 + t * 0.0003 || t > 100.0) { break; }
        t += d;
    }
    return vec2<f32>(t, mat);
}

fn subsurfaceScattering(n: vec3<f32>, l: vec3<f32>, v: vec3<f32>, thickness: f32, baseColor: vec3<f32>) -> vec3<f32> {
    let backDot = max(0.0, dot(n, -l));
    let scattering = pow(backDot, 3.0) * SCATTERING_COEFF;
    let absorption = exp(-vec3<f32>(thickness * ABSORPTION_BASE * 0.8, 
                                     thickness * ABSORPTION_BASE * 1.2, 
                                     thickness * ABSORPTION_BASE * 1.5));
    return baseColor * scattering * absorption * 2.0;
}

fn calculateOrganicAlpha(mat: f32, thickness: f32, n: vec3<f32>, l: vec3<f32>) -> f32 {
    if (mat == 1.0) {
        return 0.95;
    }
    let baseAlpha = min(0.95, 0.4 + thickness * TISSUE_DENSITY);
    let backlitFactor = max(0.0, dot(n, -l));
    let translucency = backlitFactor * 0.35;
    return mix(baseAlpha, baseAlpha * 0.65, translucency);
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) {
        return;
    }

    // Generative present shows storage row 0 at the screen bottom, so +row is world up.
    let uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;
    var mouse = u.zoom_config.yz;
    var time = u.config.x * 0.1;
    let yaw = (mouse.x - 0.5) * 10.0 + time;
    let pitch = ((mouse.y - 0.5)) * 2.0 + 0.5;
    let dist = 8.0;
    // Orbit the plant column (cells are centred at half a cell; x = 0 is a cell
    // boundary, so HEAD framed bare soil between columns) at cap-underside height.
    let cellSize = mix(16.0, 4.0, u.zoom_params.x);
    let target_pos = vec3<f32>(0.5 * cellSize, 3.0, time * 10.0);
    let ro = vec3<f32>(
        target_pos.x + sin(yaw) * dist,
        target_pos.y + pitch * 5.0 + 2.5, // idle eye y = 8: above all but the tallest caps on the highest ground
        target_pos.z + cos(yaw) * dist
    );
    let forward = normalize(target_pos - ro);
    let right = normalize(cross(vec3<f32>(0.0, 1.0, 0.0), forward));
    let up = cross(forward, right);
    let rd = normalize(forward + right * uv.x + up * uv.y);

    var res = raymarch(ro, rd);
    var t = res.x;
    var mat = res.y;

    var color = vec3<f32>(0.0);
    var alpha = 1.0;
    var lifeForceOut = 0.0;
    var capWet = 1.0;
    var isPlant = false;
    var foxEmit = vec3<f32>(0.0); // light from the luminous gills (ideas below)
    let fogColor = vec3<f32>(0.02, 0.05, 0.1);
    let lightDir = normalize(vec3<f32>(0.5, 0.8, -0.5));

    let growthRate1 = mix(0.02, 0.08, u.zoom_params.x);
    let growthRate2 = mix(0.015, 0.06, u.zoom_params.y);

    if (t < 100.0) {
        var p = ro + rd * t;
        let n = calcNormal(p);
        let thickness = calculateThickness(map(p).x, n, p);
        let diff = max(dot(n, lightDir), 0.0);
        var baseColor = vec3<f32>(0.1, 0.3, 0.1);

        // Ecosystem cell lookup
        let density = mix(16.0, 4.0, u.zoom_params.x);
        let cellId = floor(p.xz / density);
        let eco = ecosystemState(cellId, u.config.x, growthRate1, growthRate2);

        // Mouse nurturing: add resourceLevel near mouse world position
        let mouseWorldX = (u.zoom_config.y - 0.5) * 40.0;
        let mouseWorldZ = (u.zoom_config.z - 0.5) * 40.0 + time * 10.0;
        let mouseWorld = vec2<f32>(mouseWorldX, mouseWorldZ);
        let mouseDist = length(p.xz - mouseWorld);
        let mouseNurture = exp(-mouseDist * 0.3) * select(0.0, 1.0, u.zoom_config.w > 0.5);

        // Grok upgrade: Audio seasons
        let bass = plasmaBuffer[0].x;
        let mids = plasmaBuffer[0].y;
        let treble = plasmaBuffer[0].z;
        let seasonBloom = mids * 0.8;           // Mids = explosive growth
        let seasonHarsh = bass * 0.6;           // Bass = dormancy / stress
        let seasonVolatile = treble * 0.9;      // Treble = chaotic pollination / mutation

        var s1 = eco.r + mouseNurture * 0.3;
        var s2 = eco.g + mouseNurture * 0.2;
        var resourceLevel = eco.b + mouseNurture * 0.2;

        // Seasonal modulation
        s1 *= (1.0 - seasonHarsh * 0.3);
        s2 *= (1.0 - seasonHarsh * 0.25);
        resourceLevel += seasonBloom * 0.4;
        s1 += seasonVolatile * 0.15;  // Treble causes more chaotic species mixing

        s1 = clamp(s1, 0.0, 1.0);
        s2 = clamp(s2, 0.0, 1.0);

        // Foxfire: blue-green hymenium light, scaled by Glow, lifted by the mids bloom.
        let foxfire = vec3<f32>(0.12, 0.95, 0.72) * u.zoom_params.z * (1.7 + mids * 1.8);
        // World size of one pixel on this surface (for the gill anti-alias).
        let footprint = t / resolution.y / max(dot(n, -rd), 0.25);

        if (mat > 1.5) {
            // Plant bioluminescent colors modulated by ecosystem species
            let shift = u.zoom_params.w;
            let hue = fract(p.x * 0.1 + p.z * 0.1 + shift);
            let k = vec3<f32>(1.0, 2.0/3.0, 1.0/3.0);
            let p_col = abs(fract(vec3<f32>(hue) + k) * 6.0 - 3.0);
            let hueColor = clamp(p_col - 1.0, vec3<f32>(0.0), vec3<f32>(1.0));
            baseColor = mix(vec3<f32>(0.2, 0.8, 0.9), hueColor, 0.5);

            // Idea: cap takes species 1 (cyan), stem takes species 2 (magenta).
            if (mat > 3.5) {
                // Primordia: species-1 tint, paler and fresher than the mature caps.
                baseColor = mix(baseColor, vec3<f32>(0.55, 0.95, 1.0), 0.35 + s1 * 0.4);
            } else if (mat > 2.5) {
                baseColor = mix(baseColor, vec3<f32>(0.0, 0.8, 1.0), s1 * 0.7);

                // Idea: hygrophanous drying front — the cap dries from the centre
                // outward (pale, chalky, opaque) while the margin stays water-soaked
                // (dark, saturated, translucent). Bass dries, mids re-wets.
                let frame = plantFrame(p);
                let stemH = 2.0 + frame.w * 3.0;
                let capR = capRadiusOf(frame.w);
                let capRel = length((frame.xyz - vec3<f32>(0.0, stemH, 0.0)).xz) / capR;
                let front = clamp(0.45 + bass * 0.45 - mids * 0.35 + 0.25 * sin(u.config.x * 0.15 + frame.w * 6.2831853), 0.08, 0.95);
                capWet = smoothstep(front - 0.07, front + 0.07, capRel);
                let dryTone = mix(vec3<f32>(dot(baseColor, vec3<f32>(0.299, 0.587, 0.114))), baseColor, 0.35) * 0.75 + vec3<f32>(0.22, 0.24, 0.22);
                let wetTone = baseColor * vec3<f32>(0.55, 0.75, 0.85);
                baseColor = mix(dryTone, wetTone, capWet);
                // Water-soaked line right at the front.
                let fx = (capRel - front) * 22.0;
                baseColor *= 1.0 - 0.45 * exp(-fx * fx);
                // ── Idea: guttation. Droplets bead on the wet side of the
                // drying front, at the cap margin. Bass/mids already move that front.
                let beadAng = atan2(frame.z, frame.x);
                let marginD = (capRel - 0.92) * 14.0;
                let margin = exp(-marginD * marginD);
                let bead = margin * pow(0.5 + 0.5 * sin(beadAng * 11.0 + frame.w * 20.0), 16.0);
                baseColor += vec3<f32>(0.72, 0.95, 1.0) * bead * capWet * (0.55 + mids * 0.35);
                let gill = lamellae(frame.xz, capR, frame.w, footprint);
                if (n.y < -0.4) {
                    // ── Idea: foxfire gill light (the luminous underside itself).
                    baseColor = mix(baseColor, vec3<f32>(0.03, 0.09, 0.08), 0.75);
                    foxEmit = foxfire * (0.03 + 0.55 * gill) * smoothstep(1.0, 0.85, capRel);
                } else {
                    // ── Idea: pellucid-striate margin. Water-soaked flesh turns
                    // translucent: the gills read through the thin rim as dark lines
                    // with foxfire seeping between them. They go as the cap dries.
                    let striate = capWet * smoothstep(0.55, 0.85, capRel);
                    baseColor *= 1.0 - 0.6 * striate * gill;
                    foxEmit = foxfire * striate * (1.0 - gill) * 0.18;
                }
            } else {
                baseColor = mix(baseColor, vec3<f32>(1.0, 0.2, 0.6), s2 * 0.7);
            }

            let glow = u.zoom_params.z;
            baseColor = baseColor * glow;
            if (mat < 2.5 || mat > 3.5) {
                // ── Idea: foxfire gill light on the stem (brightest just under the
                // cap) and on the primordia at its foot.
                let frame = plantFrame(p);
                let below = max(2.0 + frame.w * 3.0 - frame.y, 0.15);
                let seen = discViewFactor(length(frame.xz), below, capRadiusOf(frame.w));
                foxEmit = foxfire * seen * select(0.3, 0.55, mat < 2.5);
            }
        } else if (mat == 1.0) {
            // Terrain tinted by resourceLevel level
            baseColor = mix(vec3<f32>(0.08, 0.15, 0.08), vec3<f32>(0.15, 0.35, 0.15), resourceLevel);
            // Toxin purple tint
            baseColor = mix(baseColor, vec3<f32>(0.3, 0.0, 0.4), eco.a * 0.3);
            // Idea: allelopathy ring — dead soil at the cell edge where toxin is high.
            let cellFract = fract(p.xz / density);
            let edge = min(min(cellFract.x, 1.0 - cellFract.x), min(cellFract.y, 1.0 - cellFract.y));
            let ring = smoothstep(0.18, 0.02, edge) * clamp(eco.a * 8.0, 0.0, 1.0);
            baseColor = mix(baseColor, vec3<f32>(0.10, 0.02, 0.06), ring);
            // ── Idea: mycorrhizal spokes. Threads run from the stem base across
            // the cell. resourceLevel, already the soil's fertility, feeds them.
            let fromStem = cellFract - 0.5;
            let spokeAng = atan2(fromStem.y, fromStem.x);
            let spoke = pow(0.5 + 0.5 * sin(spokeAng * 7.0 + hash(cellId) * 6.2831853), 18.0);
            let reach = smoothstep(0.48, 0.05, length(fromStem));
            baseColor += vec3<f32>(0.25, 0.55, 0.32) * spoke * reach * resourceLevel * 0.55;
            // ── Idea: foxfire gill light pooling on the soil under the cap,
            // faded out before the cell edge (each cell is lit by its own cap).
            let frame = plantFrame(p);
            let above = max(2.0 + frame.w * 3.0 - frame.y, 0.2);
            let seen = discViewFactor(length(frame.xz), above, capRadiusOf(frame.w));
            let own = smoothstep(0.5, 0.28, max(abs(cellFract.x - 0.5), abs(cellFract.y - 0.5)));
            foxEmit = foxfire * seen * own * (0.35 + baseColor.g * 2.0);
        }

        if (mat > 1.5) {
            // Wet tissue transmits more light than dried, air-filled tissue.
            let isCap = mat > 2.5 && mat < 3.5;
            let sss = subsurfaceScattering(n, lightDir, -rd, thickness, baseColor) * select(1.0, mix(0.35, 1.4, capWet), isCap);
            baseColor += sss;
            isPlant = true;
        }

        let ambient = vec3<f32>(0.05, 0.1, 0.1);
        color = baseColor * (diff * 0.5 + 0.5);
        let rim = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
        // Bioluminescent rim belongs to the flora; on the grazing soil it washed the frame pale.
        color += vec3<f32>(0.5, 0.8, 1.0) * rim * select(0.12, 0.5, isPlant);
        color += foxEmit;
        let fogAmount = 1.0 - exp(-t * 0.05);
        color = mix(color, fogColor, fogAmount);
        alpha = calculateOrganicAlpha(mat, thickness, n, lightDir) * (1.0 - 0.12 * capWet * f32(mat > 2.5 && mat < 3.5));
        lifeForceOut = (s1 + s2) * 0.4 + seasonBloom * 0.3;
        if (mat > 1.5 && u.zoom_params.z > 0.7) {
            alpha = mix(alpha, 0.75, 0.3);
        }
    } else {
        color = fogColor;
        color = mix(fogColor, vec3<f32>(0.0, 0.0, 0.05), rd.y * 0.5 + 0.5);
    }

    // ── Idea: luminous spore fall (ballistospory). Glowing basidiospores drop
    // from under every cap and drift down through the air, inside the column
    // the cap shades. Three ray slices in front of the hit, a spore lattice
    // falling in each cell's frame; treble (pollination) thickens the fall.
    {
        let tEnd = min(t, 40.0);
        let sporeFox = vec3<f32>(0.12, 0.95, 0.72) * u.zoom_params.z;
        let trebleS = plasmaBuffer[0].z;
        for (var si = 0; si < 3; si++) {
            let ts = tEnd * (0.3 + 0.22 * f32(si));
            let sp = ro + rd * ts;
            let fr = plantFrame(sp);
            let capR = capRadiusOf(fr.w);
            let stemH = 2.0 + fr.w * 3.0;
            let under = smoothstep(capR, capR * 0.6, length(fr.xz)) * smoothstep(stemH, stemH - 0.4, fr.y)
                      * smoothstep(-0.2, 0.6, fr.y);
            if (under > 0.0) {
                // 0.35-unit spore lattice falling at 0.35/s with a lateral drift.
                let g = vec3<f32>(fr.x + 0.15 * sin(u.config.x * 0.7 + fr.y * 2.0), fr.y + u.config.x * 0.35, fr.z) / 0.35;
                let gc = floor(g);
                let h = hash31(gc + vec3<f32>(fr.w * 17.0));
                let off = vec3<f32>(hash31(gc + 3.1), hash31(gc + 7.7), hash31(gc + 11.3)) * 0.6 + 0.2;
                let dd = length(g - gc - off);
                let present = step(1.0 - (0.4 + trebleS * 0.35), h);
                let mote = exp(-dd * dd * 16.0) * present;
                color += sporeFox * mote * under * 2.4 * exp(-ts * 0.04);
            }
        }
    }

    // ── Idea: luciferin afterglow (reads C). Fungal light fades slowly: where
    // last frame (pre-ACES HDR, same space as A) held foxfire-hued light brighter
    // than now, the excess lingers and decays. Only green-dominant light, so the
    // dollying scene itself is not smeared. Empty C: no-op.
    let prevC = textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0).rgb;
    let foxHue = smoothstep(0.06, 0.3, prevC.g - max(prevC.r, prevC.b * 0.85));
    let lingering = clamp(prevC * 0.86, vec3<f32>(0.0), vec3<f32>(8.0));
    color = mix(color, max(color, lingering), foxHue);

    // Grok upgrade: Better alpha for compositing + seasonal life force
    let lifeForce = lifeForceOut;
    // Misses are fog-filled sky, i.e. full coverage of the scene (0.8 composited the page white).
    // Hits keep translucent tissue readable but never drop below 0.85 coverage.
    let finalAlpha = select(1.0, select(clamp(alpha * (0.8 + lifeForce), 0.85, 1.0), 1.0, mat == 1.0), t < 100.0); // soil is opaque
    let a = clamp(finalAlpha, 0.0, 1.0);
    let coord = vec2<i32>(global_id.xy);
    textureStore(dataTextureA, coord, vec4<f32>(color, a));
    textureStore(writeTexture, coord, vec4<f32>(acesToneMap(max(color, vec3<f32>(0.0))), a));
    textureStore(writeDepthTexture, coord, vec4<f32>(t / 100.0, 0.0, 0.0, 0.0));
}
