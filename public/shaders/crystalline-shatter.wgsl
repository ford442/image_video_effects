// ═══════════════════════════════════════════════════════════════════
//  Crystalline Shatter
//  Category: image
//  Features: mouse-driven, audio-reactive, upgraded-rgba, semantic-alpha
//  Complexity: Medium-High
//  Upgraded: 2026-10-05, 2026-11-09, 2026-11-29, 2026-12-07
//  Ideas: facet tilt Fresnel + light flash; conchoidal ribs; stress-line crack branching;
//         wedge-scaled Cauchy dispersion (§12.2F); light-piping crack halo with energy taken from the facet (§12.2F);
//         chamfered shard edges (mirrored interior in a ground bevel, key-lit along the true wall normal);
//         impact star at the pointer (jittered radial cracks + chord rings, each web piece refracting on its own);
//         fractoluminescent afterglow (crack light that just went dark keeps glowing and cools to blue, C read);
//         Hertzian cone crack (bright closed ring around the crushed impact point, the cone plug refracting as one piece)
//  Fix: mouse-proximity shatter zone aspect-corrected (round on wide screens)
//  Fix (2026-11-29): source depth sampled by uv (the depth texture is canvas-sized, textureLoad at working
//       coords read a crop below render scale 1); crack groove now adds depth (0 = near)
//  A packing: ACES display RGBA (C read back as the same display colour, crack band only)
// ═══════════════════════════════════════════════════════════════════
//  Voronoi cell decomposition gives each fragment an independent
//  refraction vector and chromatic offset, making the image look
//  shattered into crystal facets. Bass branches new hairline cracks;
//  the shatter amount is also mouse-proximity-driven.
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"
// zoom_params: x=CellScale, y=Refraction, z=ChromaticAberration, w=EdgeGlow

fn hash2f(p: vec2<f32>) -> vec2<f32> {
    let k = vec2<f32>(0.3183099, 0.3678794);
    let x = p * k + k.yx;
    return fract(16.0 * k * fract(x.x * x.y * (x.x + x.y))) * 2.0 - 1.0;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let a = 2.51;
    let b = 0.03;
    let c = 2.43;
    let d = 0.59;
    let e = 0.14;
    return clamp((x * (a * x + b)) / (x * (c * x + d) + e), vec3<f32>(0.0), vec3<f32>(1.0));
}

struct Vor {
    d1: f32,          // distance to nearest site
    edge: f32,        // d2 - d1 (closeness to cell boundary)
    cell: f32,        // unique hash per cell
    rel: vec2<f32>,   // pixel position relative to the nearest site (cell units)
    wall: f32,        // true distance to the nearest cell wall (cell units)
    wallN: vec2<f32>, // outward unit normal of that wall
};

// (distance from f to the perpendicular bisector of sites a|b, unit normal pointing a → b)
fn bisector(a: vec2<f32>, b: vec2<f32>, f: vec2<f32>) -> vec3<f32> {
    let ab = b - a;
    let n = ab * inverseSqrt(max(dot(ab, ab), 1e-6));
    return vec3<f32>(dot(a + 0.5 * ab - f, n), n);
}

fn closerWall(best: vec3<f32>, a: vec2<f32>, i: vec2<f32>, neighbor: vec2<f32>, f: vec2<f32>) -> vec3<f32> {
    let cand = bisector(a, hash2f(i + neighbor) * 0.5 + neighbor + 0.5, f);
    return select(best, cand, cand.x < best.x);
}

// Voronoi: nearest dist, edge dist, cell-id hash, offset from site
fn voronoi(uv: vec2<f32>) -> Vor {
    let i = floor(uv);
    let f = fract(uv);

    var minDist1 = 8.0;
    var minDist2 = 8.0;
    var nearestPoint = vec2<f32>(0.0);
    var second = vec2<f32>(8.0);

    for (var y = -2; y <= 2; y++) {
        for (var x = -2; x <= 2; x++) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            let point    = hash2f(i + neighbor) * 0.5 + neighbor + 0.5;
            let d        = length(point - f);
            if (d < minDist1) {
                minDist2    = minDist1;
                second      = nearestPoint;
                minDist1    = d;
                nearestPoint = point;
            } else if (d < minDist2) {
                minDist2 = d;
                second   = point;
            }
        }
    }
    // True wall distance + outward normal: the closest perpendicular bisector among the
    // second-nearest site and the three cells on the pixel's side of the winning site (d2 − d1
    // below is not a distance and carries no direction).
    let home = floor(nearestPoint);   // the winning cell (its site lies inside it)
    let cellHash = fract(sin(dot(i + home, vec2<f32>(127.1, 311.7))) * 43758.5453);
    let side = select(vec2<f32>(-1.0), vec2<f32>(1.0), f >= nearestPoint);
    var best = bisector(nearestPoint, second, f);
    best = closerWall(best, nearestPoint, i, home + vec2<f32>(side.x, 0.0), f);
    best = closerWall(best, nearestPoint, i, home + vec2<f32>(0.0, side.y), f);
    best = closerWall(best, nearestPoint, i, home + side, f);
    // edge distance = distance difference between nearest and second nearest
    return Vor(minDist1, minDist2 - minDist1, cellHash, f - nearestPoint, max(best.x, 0.0), best.yz);
}

// Idea 7: impact star. A point load on glass leaves radial cracks plus straight chords that
// bridge neighbouring radials, making polygonal web pieces that each sit at their own tilt.
const IMPACT_ARMS: f32 = 13.0;

struct Impact {
    line: f32,          // crack coverage
    shadow: f32,        // thin shadow beside the crack (the open gap)
    piece: vec2<f32>,   // per-web-piece refraction direction
    zone: f32,          // 1 inside the web, 0 outside
    glint: f32,         // how strongly this stretch of fracture catches light
};

fn armHash(j: f32, salt: f32) -> f32 {
    let w = j - IMPACT_ARMS * floor(j / IMPACT_ARMS);   // wraps across the atan2 seam
    var h = fract(w * 0.1031 + salt * 0.2713 + 0.137);
    h = h * (h + 33.33);
    return fract(h * (h + h));
}

// Angle of radial j in sector units, with a small kinked wander along its length
fn armAngle(j: f32, r: f32) -> f32 {
    let kink = abs(fract(r * (11.0 + 6.0 * armHash(j, 2.0)) + armHash(j, 3.0)) - 0.5) - 0.25;
    return j + (armHash(j, 1.0) - 0.5) * 0.6 + kink * min(0.036 / max(r, 0.012), 0.6);
}

fn impactStar(q: vec2<f32>, px: f32) -> Impact {
    var out = Impact(0.0, 0.0, vec2<f32>(0.0), 0.0, 1.0);
    let r = length(q);
    if (r > 0.31) { return out; }
    let toSector = IMPACT_ARMS / 6.2831853;
    let ang = atan2(q.y, q.x + select(0.0, 1e-6, abs(q.x) < 1e-6));
    let f = ang * toSector;
    let i = floor(f);
    let aPrev = armAngle(i - 1.0, r);
    let aHere = armAngle(i, r);
    let aNext = armAngle(i + 1.0, r);
    var s = i - 1.0;
    var a0 = aPrev;
    var a1 = aHere;
    if (f >= aNext) { s = i + 1.0; a0 = aNext; a1 = armAngle(i + 2.0, r); }
    else if (f >= aHere) { s = i; a0 = aHere; a1 = aNext; }
    // signed arc distance to the two bounding radials (screen units)
    let d0 = (f - a0) * r / toSector;
    let d1 = (a1 - f) * r / toSector;
    let len0 = 0.19 + 0.11 * armHash(s, 4.0);
    let len1 = 0.19 + 0.11 * armHash(s + 1.0, 4.0);
    let w = px * (0.8 + 1.9 * exp(-r * 24.0));
    let rad0 = (1.0 - smoothstep(w * 0.35, w * 1.25, d0)) * (1.0 - smoothstep(len0 * 0.65, len0, r));
    let rad1 = (1.0 - smoothstep(w * 0.35, w * 1.25, d1)) * (1.0 - smoothstep(len1 * 0.65, len1, r));
    var line = max(rad0, rad1);
    var shadow = (1.0 - smoothstep(w, w * 2.6, d0)) * (1.0 - smoothstep(len0 * 0.65, len0, r));
    // chord rings: straight segments from radial s to radial s+1
    let half = 0.5 * (a1 - a0) / toSector;
    let along = r * cos((f - 0.5 * (a0 + a1)) / toSector);
    var ringIdx = 0.0;
    for (var k = 0; k < 3; k++) {
        let fk = f32(k);
        let radius = (0.040 + 0.047 * fk + 0.012 * fk * fk) * (0.78 + 0.44 * armHash(s, 5.0 + fk));
        let cd = along - radius * cos(half);
        let present = step(0.22 + 0.12 * fk, armHash(s, 9.0 + fk));
        ringIdx += step(0.0, cd) * present * (fk + 1.0);   // pieces only change where a chord exists
        line = max(line, (1.0 - smoothstep(px * 0.35, px * 1.2, abs(cd))) * present);
        shadow = max(shadow, (1.0 - smoothstep(px, px * 2.6, abs(cd - px * 1.4))) * present);
    }
    // pieces settle back before the radials fade, so every refraction jump sits under a crack
    let zone = 1.0 - smoothstep(0.09, 0.19, r);
    out.line = line;
    out.shadow = shadow * (1.0 - line);
    out.piece = hash2f(vec2<f32>(armHash(s, 13.0) * 71.0 + ringIdx * 5.3, ringIdx * 11.7 + 3.1));
    out.zone = zone;
    out.glint = 0.72 + 0.34 * sin(r * 53.0 + armHash(s, 17.0) * 6.28 + ringIdx * 2.1);
    return out;
}

// Idea 3 helper: cheap 3x3 Voronoi edge distance for the hairline branch layer
fn voronoiEdge3(uv: vec2<f32>) -> f32 {
    let i = floor(uv);
    let f = fract(uv);
    var m1 = 8.0;
    var m2 = 8.0;
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let nb = vec2<f32>(f32(x), f32(y));
            let p  = hash2f(i + nb + vec2<f32>(17.0, 59.0)) * 0.5 + nb + 0.5;
            let d  = length(p - f);
            if (d < m1) { m2 = m1; m1 = d; } else if (d < m2) { m2 = d; }
        }
    }
    return m2 - m1;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
    let dims  = u.config.zw;
    if (f32(gid.x) >= dims.x || f32(gid.y) >= dims.y) { return; }

    let uv    = vec2<f32>(gid.xy) / dims;
    let coord = vec2<i32>(gid.xy);
    let time  = u.config.x;

    // Audio (plasmaBuffer[0] = bass / mids / treble)
    let audio  = plasmaBuffer[0];
    let bass   = audio.x;
    let mid    = audio.y;
    let treble = audio.z;

    // Params
    let cellScale  = mix(4.0, 25.0, u.zoom_params.x) * (1.0 + bass * 0.5);
    let refraction = mix(0.0, 0.06,  u.zoom_params.y);
    let chromatic  = mix(0.0, 0.012, u.zoom_params.z);
    let edgeGlow   = mix(0.0, 1.0,   u.zoom_params.w);

    // Mouse proximity increases shatter
    let mouse      = u.zoom_config.yz;
    let mouseDist  = length((uv - mouse) * vec2<f32>(dims.x / max(dims.y, 1.0), 1.0));  // aspect-corrected: round zone on wide screens
    let mouseStr   = 1.0 - smoothstep(0.0, 0.5, mouseDist);

    // Idea 7: the impact star lives inside that proximity zone, centred on the pointer
    let aspectV = vec2<f32>(dims.x / max(dims.y, 1.0), 1.0);
    let impact = impactStar((uv - mouse) * aspectV, max(1.0 / dims.y, 0.0011));

    // ── Idea 9: Hertzian cone crack. A point load punches a cone-shaped fracture into the glass; seen
    // face-on it is a closed ring just outside the crushed powder, and the cone plug inside it is one
    // piece that tilts as a whole (its lookup moves together, so the ring is a refraction step too).
    let qc = (uv - mouse) * aspectV;
    let coneR = length(qc);
    let conePx = max(1.0 / dims.y, 0.0011);
    let coneRad = 0.034;
    let coneD = abs(coneR - coneRad);
    let coneLine = 1.0 - smoothstep(conePx * 0.4, conePx * 1.5, coneD);
    let coneHalo = exp(-coneD / (conePx * 4.0)) * 0.45;
    let conePlug = 1.0 - smoothstep(coneRad - conePx, coneRad + conePx, coneR);
    let coneDir = qc / max(coneR, 1e-4);

    let vor = voronoi(uv * cellScale);
    let cell     = vor.cell;     // unique hash per cell
    let edgeDist = vor.edge;     // closeness to cell boundary

    // Per-cell refraction direction (random vector per cell)
    let refVec = hash2f(vec2<f32>(cell * 113.0, cell * 47.0));
    let refStr = refraction * (1.0 + mouseStr * 2.0) * (1.0 + bass * 1.5);

    // Idea 2: Conchoidal ribs — concentric fracture ripples around each facet's
    // origin (its Voronoi site), widening outward (sqrt spacing) and strongest
    // toward the crack walls; they nudge the refraction radially.
    let r        = length(vor.rel);
    let radial   = vor.rel / max(r, 1e-4);
    let ribPhase = sqrt(r) * 46.0 - cell * 37.0;
    let ribs     = sin(ribPhase);
    let wallW    = 1.0 - smoothstep(0.0, 0.35, edgeDist);
    let ribAmt   = ribs * (0.35 + 0.65 * wallW);

    // 0.04: keeps the rib displacement slope below ~0.5 at rest (0.12 folded
    // the photo over itself on ~17 px rib periods).
    // ── Idea 6: chamfered shard edges (geometry half). Every wall of a shard carries a narrow ground
    // bevel; looking into it you see the shard's own interior mirrored about the inner arris
    // (reflection off the side face). Folding the lookup here lets the facet's own R/G/B taps — and
    // therefore the Chromatic fringe — carry into the mirrored strip. Tilt rides Refraction.
    let bevelW = 0.17;
    let bevelOn = smoothstep(0.0, 0.35, u.zoom_params.y);
    let bevel = (1.0 - smoothstep(bevelW * 0.7, bevelW, vor.wall)) * bevelOn;
    let mirrorOff = vor.wallN * (2.0 * max(bevelW - vor.wall, 0.0) * bevelOn / cellScale);

    let baseUV = uv + refVec * refStr + radial * ribAmt * refStr * 0.04
               + impact.piece * refStr * 0.55 * impact.zone - mirrorOff
               + vec2<f32>(0.6, -0.8) * refStr * 0.35 * conePlug;

    // Chromatic aberration: sample R/G/B at slightly offset UVs
    // Idea 4: wedge-scaled Cauchy dispersion (§12.2F). refVec is the facet's slope, i.e. the
    // prism wedge angle: a flat facet barely disperses, a steep one fringes hard. R/G/B spacing
    // follows n(λ) = A + B/λ² relative to green (1/λ²: 2.37 / 3.31 / 4.94 µm⁻² at 650/550/450 nm
    // → R −0.73 : G 0 : B +1.27 once normalised to mean magnitude 1), so blue is thrown further
    // than red. |refVec| averages ~0.77, so `wedge` averages ~1 and the default amplitude holds.
    let wedge = clamp(0.25 + 0.95 * length(refVec), 0.25, 1.6);
    let caDir = normalize(refVec + vec2<f32>(0.0001));
    let rUV = clamp(baseUV + caDir * chromatic * 0.73 * wedge, vec2<f32>(0.0), vec2<f32>(1.0));
    let gUV = clamp(baseUV,                                     vec2<f32>(0.0), vec2<f32>(1.0));
    let bUV = clamp(baseUV - caDir * chromatic * 1.27 * wedge, vec2<f32>(0.0), vec2<f32>(1.0));

    let r_ = textureSampleLevel(readTexture, u_sampler, rUV, 0.0).r;
    let gS = textureSampleLevel(readTexture, u_sampler, gUV, 0.0);
    let b_ = textureSampleLevel(readTexture, u_sampler, bUV, 0.0).b;
    let a  = gS.a;

    var col = vec3<f32>(r_, gS.g, b_);
    // rib shading (~3%): the ripple crests catch a little more light
    col = col * (1.0 + ribAmt * 0.03 * smoothstep(0.0, 0.2, u.zoom_params.y));

    // Idea 1: Facet tilt Fresnel + light flash — refVec is the facet's slope, so
    // build a flat tilted normal from it (tilt follows the Refraction slider).
    let tilt   = 0.5 + 1.6 * u.zoom_params.y;
    let nrm    = normalize(vec3<f32>(refVec * tilt, 1.0));
    let viewV  = normalize(vec3<f32>((uv - 0.5) * 0.6, 1.0));
    let cosT   = clamp(dot(nrm, viewV), 0.0, 1.0);
    // Schlick-style Fresnel (stylised exponent 3 so grazing facets read)
    let fres   = 0.04 + 0.96 * pow(1.0 - cosT, 3.0);
    let reflUV = clamp(uv + nrm.xy * 0.22, vec2<f32>(0.0), vec2<f32>(1.0));
    let envC   = textureSampleLevel(readTexture, u_sampler, reflUV, 0.0).rgb;
    let envL   = dot(envC, vec3<f32>(0.299, 0.587, 0.114));
    let envRef = mix(vec3<f32>(envL), envC, 0.4) * vec3<f32>(0.85, 0.95, 1.1);
    col = mix(col, envRef, clamp(fres, 0.0, 0.45));
    // slow sweeping key light: whole flat facets flash when aligned
    let lightL = normalize(vec3<f32>(cos(time * 0.37) * 0.55, sin(time * 0.29) * 0.55, 1.0));
    let halfV  = normalize(lightL + viewV);
    let flash  = pow(max(dot(nrm, halfV), 0.0), 90.0);
    col = col + vec3<f32>(1.0, 0.98, 0.94) * flash * 0.45 * (1.0 + treble * 1.5)
              * smoothstep(0.0, 0.15, u.zoom_params.y);

    // ── Idea 6 (light half): the sloped strip catches the sweeping key light on one side of the
    // shard and falls into shade on the other, so the pieces read as thick glass.
    let facing = dot(vor.wallN, normalize(lightL.xy + vec2<f32>(1e-4, 0.0)));
    let bevelN = normalize(vec3<f32>(vor.wallN * 0.9, 1.0));
    let bevelSpec = pow(max(dot(bevelN, halfV), 0.0), 24.0);
    let bevelCol = col * (1.0 + 0.42 * facing)
                 + vec3<f32>(0.95, 0.98, 1.0) * (bevelSpec * 0.30 + max(facing, 0.0) * 0.06) * (1.0 + treble);
    col = mix(col, bevelCol, bevel);
    // the arris: a fine bright line where the flat face breaks into the lit bevel
    let arrisD = (vor.wall - bevelW) / 0.028;
    col = col + vec3<f32>(0.9, 0.95, 1.0) * exp(-arrisD * arrisD) * max(facing, 0.0) * 0.28 * bevelOn;

    // Edge crack lines: bright and slightly tinted
    let edgeMask  = (1.0 - smoothstep(0.0, 0.04, edgeDist)) * edgeGlow;
    let crackTint = vec3<f32>(0.9, 0.95, 1.0) * (1.0 + treble);
    let glintPulse = 0.4 + 0.6 * sin(cell * 314.1 + time * 3.0 + bass * 5.0);
    col = mix(col, crackTint * glintPulse, edgeMask);

    // Idea 5: light-piping crack halo (§12.2F energy-conserving bloom, analytic from edgeDist —
    // no new taps). A fracture traps and leaks light into both walls; that glow is light taken
    // from the glass beside it: the facet gives up `piped` of its own light and receives about the
    // same in crack tint (a mid-grey facet nets ~0, a dark one brightens, a bright one dims).
    // Only cracks that are carrying light glow: glintPulse < 0 is HEAD's dark-crack subset (black
    // fracture lines, kept), and those leak nothing.
    let carry  = clamp(glintPulse, 0.0, 1.0);
    let halo   = exp(-edgeDist * 5.0) * edgeGlow * carry;
    let piped  = halo * 0.75;
    col = col * (1.0 - piped) + crackTint * (0.30 + 0.55 * carry) * piped * 0.85;

    // Idea 3: Stress-line branching — finer hairline cracks that only grow close
    // to the primary cracks, in a hashed subset of cells; bass widens the subset.
    let nearCrack  = 1.0 - smoothstep(0.02, 0.32, edgeDist);
    let branchSel  = step(fract(cell * 7.31), 0.45 + bass * 0.4);
    // (the 3x3 branch layer is only evaluated where it can show: same output, less work)
    var hair = 0.0;
    if (nearCrack * branchSel * edgeGlow > 0.0) {
        hair = 1.0 - smoothstep(0.0, 0.035, voronoiEdge3(uv * cellScale * 3.0));
    }
    let branchMask = hair * nearCrack * branchSel * edgeGlow;
    col = mix(col, crackTint * (0.55 + 0.35 * glintPulse), branchMask * 0.55);

    // Slight iridescent tint on facet interior based on cell hash + time
    let iriAngle = cell * 6.28318 + time * 0.3;
    let iri      = vec3<f32>(
        0.5 + 0.5 * cos(iriAngle),
        0.5 + 0.5 * cos(iriAngle + 2.094),
        0.5 + 0.5 * cos(iriAngle + 4.189)
    );
    col = mix(col, col * iri * 1.2, 0.12 * (1.0 + mid));

    // Idea 7 composite: open gaps shade one side, the fracture faces catch light; the crushed
    // powder at the point of impact stays pale. Visibility rides Edge Glow like the other cracks.
    col = col * (1.0 - 0.45 * impact.shadow * edgeGlow);
    let crush = 1.0 - smoothstep(0.004, 0.022, mouseDist);
    let starMask = clamp(max(impact.line, crush * 0.7 * impact.zone) * edgeGlow * 1.45, 0.0, 1.0);
    col = mix(col, crackTint * impact.glint, starMask);
    // Idea 9 composite: the cone wall is lit on the side facing the sweeping key light
    let coneLit = 0.55 + 0.45 * dot(coneDir, normalize(lightL.xy + vec2<f32>(1e-4, 0.0)));
    let coneMask = clamp((coneLine + coneHalo * (1.0 - coneLine)) * coneLit * edgeGlow * 1.3, 0.0, 1.0);
    col = mix(col, crackTint * (0.85 + 0.25 * impact.glint), coneMask);

    // Semantic alpha: source coverage, cracks (incl. branches) raise it
    let alpha = clamp(a + (edgeMask + branchMask * 0.5) * 0.5 + piped * 0.1 + max(starMask, coneMask) * 0.3, 0.0, 1.0);

    var display  = aces(clamp(col, vec3<f32>(0.0), vec3<f32>(1.5)));

    // ── Idea 8: fractoluminescent afterglow — THE C READ. Fresh fracture emits a brief blue-white
    // glow that fades. Where last frame held bright, near-neutral crack light that is gone now (the
    // impact star swept on with the pointer, a glint pulse dimming, bass-rescaled walls), the old
    // line keeps glowing and cools toward blue. Gated to the crack neighbourhood, so shard interiors
    // and a still photo stay sharp; max() cannot darken, zero C does nothing, gain < 1 per frame.
    let prev = textureLoad(dataTextureC, clamp(coord, vec2<i32>(0), vec2<i32>(dims) - vec2<i32>(1)), 0);
    let pc = clamp(prev.rgb, vec3<f32>(0.0), vec3<f32>(1.0));
    let pMax = max(pc.r, max(pc.g, pc.b));
    let pMin = min(pc.r, min(pc.g, pc.b));
    let neutral = 1.0 - smoothstep(0.08, 0.22, pMax - pMin);
    let crackBand = max(nearCrack, 1.0 - smoothstep(0.24, 0.31, mouseDist)) * smoothstep(0.0, 0.3, edgeGlow);
    let glowGate = smoothstep(0.55, 0.8, pMax) * neutral * crackBand;
    display = max(display, pc * vec3<f32>(0.70, 0.82, 0.95) * glowGate);
    let outColor = vec4<f32>(display, alpha);
    textureStore(writeTexture, coord, outColor);
    textureStore(dataTextureA, coord, outColor);

    // Depth: source depth with a truthful facet relief (tilted plane + crack groove)
    let srcDepth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let facetH   = dot(nrm.xy, vor.rel) * 0.04;
    let groove   = max((1.0 - smoothstep(0.0, 0.04, edgeDist)) * 0.06, starMask * 0.05) + bevel * 0.02;
    textureStore(writeDepthTexture, coord, vec4<f32>(clamp(srcDepth + facetH + groove, 0.0, 1.0), 0.0, 0.0, 0.0));
}
