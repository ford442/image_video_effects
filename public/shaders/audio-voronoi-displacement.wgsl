// ═══════════════════════════════════════════════════════════════════
//  audio-voronoi-displacement
//  Category: distortion
//  Features: upgraded-rgba, depth-aware, voronoi, audio-fft, displacement-mapping
//  Upgraded: 2026-11-01, 2026-12-06, 2026-12-07
//  Ideas: site bulge; visible ridge; exact even-width walls with a lit bevel (border distance + wall normal, 12.9 G); every cell listens to its own FFT bin (log-spaced, 12.9 K); dome glint on the bulge; elastic dome hysteresis (C read: the membrane inflates at once with bass and relaxes slowly in real time, held drive in A.a); lens caustic (each dome focuses the lamp into a soft spot on its far side)
//  REPAIR: sites wandered out of the 3x3 search at loud audio (grid-aligned cut-outs); cell identity hashed an animated site (re-rolled every frame); sparkle ignored cell y (whole columns twinkled); the unit-vector bulge flipped inside its own length (pupil dot at every site); pointer gravity was an ellipse
//  A packing: A.rg = ACES display RG; A.b = frame clock (time mod 8 s); A.a = -54.001 - 0.99*H/3, H = held dome
//             drive 0..3 (band (-55,-54] = ours; zero C / other effects read H = 0). Only this shader reads its A.
//             writeTexture = ACES display RGBA, alpha = HEAD's coverage alpha (unchanged).
// ═══════════════════════════════════════════════════════════════════

#include "_prelude.wgsl"

// ═══ CHUNK: hash12 ═══
fn hash12(p: vec2<f32>) -> f32 {
    var p3 = fract(vec3<f32>(p.xyx) * 0.1031);
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

// ═══ CHUNK: hash22 ═══
fn hash22(p: vec2<f32>) -> vec2<f32> {
    var p3 = fract(vec3<f32>(p.xyx) * vec3<f32>(0.1031, 0.1030, 0.0973));
    p3 = p3 + dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

fn getAudioBands() -> vec3<f32> {
    return clamp(plasmaBuffer[0].xyz, vec3<f32>(0.0), vec3<f32>(2.0));
}

fn acesToneMap(x: vec3<f32>) -> vec3<f32> {
    return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), vec3<f32>(0.0), vec3<f32>(1.0));
}

// _std_audio.wgsl (copied verbatim): FFT bin i / interpolated at t in [0,1].
fn fftBin(i: u32) -> f32 {
    let idx = 5u + min(i, 127u);
    if (idx >= arrayLength(&extraBuffer)) {
        return 0.0;
    }
    return extraBuffer[idx];
}
fn fftAt(t: f32) -> f32 {
    let x = saturate(t) * 127.0;
    let i = u32(floor(x));
    return mix(fftBin(i), fftBin(i + 1u), fract(x));
}

// Triangle wave onto [0,1]: a site that wanders past the wall of its own cell bounces back inside it,
// so the 3x3 neighbour search always finds the true nearest site (identity while the wander is small).
fn triWave(x: vec2<f32>) -> vec2<f32> {
    return vec2<f32>(1.0) - abs(vec2<f32>(1.0) - fract(x * 0.5) * 2.0);
}

// One lamp, upper left (unit vectors precomputed: lamp = (-0.3504, -0.4506, 0.8211), its half vector with +z,
// and the lamp's xy direction).
const LAMP: vec3<f32> = vec3<f32>(-0.3504, -0.4506, 0.8211);
const LAMP_H: vec3<f32> = vec3<f32>(-0.18361, -0.23610, 0.95424);
const LAMP_XY: vec2<f32> = vec2<f32>(-0.6139, -0.7894);

struct VoronoiCell {
    cellId: vec2<f32>,
    border: f32,        // exact distance from the pixel to the nearest wall, in cell units
    wallN: vec2<f32>,   // unit vector from the pixel's site toward that wall (points out of this cell)
    toSite: vec2<f32>,  // pixel -> nearest site, uv units
    siteRel: vec2<f32>, // pixel -> nearest site, cell units
};

// ═══ VORONOI WITH AUDIO ═══
fn voronoiAudio(p: vec2<f32>, cellCount: f32, audioBands: vec3<f32>, time: f32) -> VoronoiCell {
    let cellSize = cellCount;
    let i = floor(p * cellSize);
    let f = fract(p * cellSize);

    var rel: array<vec2<f32>, 9>;   // pixel -> site vectors, cell units
    var minDist1 = 1000.0;
    var minDist2 = 1000.0;
    var bestK = 4;
    var cellId = vec2<f32>(0.0);

    for (var y: i32 = -1; y <= 1; y = y + 1) {
        for (var x: i32 = -1; x <= 1; x = x + 1) {
            let neighbor = vec2<f32>(f32(x), f32(y));
            let cell = i + neighbor;
            let k = (y + 1) * 3 + (x + 1);

            // Hash-based random position with audio modulation
            var hashVal = hash22(cell);
            let bassMod = audioBands.x * 0.3;
            let midMod = audioBands.y * 0.2;

            // Animate cell centers with audio
            hashVal += vec2<f32>(
                sin(time * (1.0 + hashVal.x) + cell.x * 0.5) * bassMod,
                cos(time * (1.0 + hashVal.y) + cell.y * 0.5) * midMod
            );
            hashVal = triWave(hashVal);

            let r = neighbor + hashVal - f;
            rel[k] = r;
            let dist = length(r);

            if (dist < minDist1) {
                minDist2 = minDist1;
                minDist1 = dist;
                bestK = k;
                cellId = cell;
            } else if (dist < minDist2) {
                minDist2 = dist;
            }
        }
    }

    // ── Idea 3: exact border distance ─────────────────────────────
    // F2 - F1 is not a distance (wide on long walls, pinched at junctions). Second pass over the same
    // sites: the distance to the bisector with every other site, keep the nearest wall (and its normal).
    // d >= (F2 - F1) / 2 always holds, so only pixels that can be inside the wall ramp pay for the pass.
    let r0 = rel[bestK];
    var border = 0.5 * (minDist2 - minDist1);
    var wallN = vec2<f32>(1.0, 0.0);
    if (border < 0.1) {
        border = 8.0;
        for (var k = 0; k < 9; k = k + 1) {
            let dv = rel[k] - r0;
            if (dot(dv, dv) > 0.00001) {
                let nd = normalize(dv);
                let bd = dot(0.5 * (r0 + rel[k]), nd);
                if (bd < border) {
                    border = bd;
                    wallN = nd;
                }
            }
        }
    }

    var cell: VoronoiCell;
    cell.cellId = cellId;
    cell.border = border;
    cell.wallN = wallN;
    cell.siteRel = r0;
    cell.toSite = r0 / max(cellSize, 0.001);
    return cell;
}

// ═══ MAIN ═══
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (global_id.x >= u32(resolution.x) || global_id.y >= u32(resolution.y)) { return; }
    
    let uv = (vec2<f32>(global_id.xy) + vec2<f32>(0.5)) / resolution;
    let aspect = resolution.x / max(resolution.y, 1.0);
    let time = u.config.x;
    let id = vec2<i32>(global_id.xy);
    
    // Parameters
    let cellCount = mix(5.0, 30.0, u.zoom_params.x);    // x: Cell count
    let audioReact = u.zoom_params.y * 2.0;              // y: Audio reactivity
    let displacement = mix(0.0, 0.1, u.zoom_params.z);   // z: Displacement strength
    let colorIntensity = mix(0.3, 1.5, u.zoom_params.w); // w: Color intensity
    
    // Mouse interaction (distance in height units, so the gravity disc is round)
    let mousePos = u.zoom_config.yz;
    let isMouseDown = u.zoom_config.w > 0.5;
    let dm = (uv - mousePos) * vec2<f32>(aspect, 1.0);
    let distToMouse = length(dm);
    let mouseGravity = 1.0 - smoothstep(0.0, 0.25, distToMouse);
    let clickPulse = select(0.0, 1.0, isMouseDown) * sin(distToMouse * 35.0 - time * 7.0) * exp(-distToMouse * 5.0);
    
    let audioBands = getAudioBands();

    // Calculate Voronoi with audio-reactive cells
    let voronoi = voronoiAudio(uv, cellCount, audioBands * audioReact, time);
    // Stable per-cell identity (HEAD hashed the animated site x, so the slide direction and tint
    // re-rolled every frame whenever any audio played).
    let cellHash = hash12(voronoi.cellId);

    // Cell boundary: 0 on the wall, 1 inside. Ramp ~20% wider than 0.5 x the old (F2 - F1) one, because
    // F2 - F1 = 2d cos(phi) understates the distance, so HEAD's walls were a little fatter than their ramp.
    let edge = smoothstep(0.03, 0.09, voronoi.border);
    let ridge = 1.0 - edge;

    // ── Idea 4: every cell listens to its own FFT bin ─────────────
    // The stable cell id picks a log-spaced bin (86 Hz .. ~12 kHz); the tilt offsets the falling
    // spectrum. Zero in silence, so the cell still moves with bass as before.
    let fx = fract(cellHash * 5.31 + 0.37);
    let cellE = clamp(fftAt(0.55 * (exp2(6.0 * fx) - 1.0) / 63.0) * (1.0 + 2.0 * fx), 0.0, 1.5) * audioReact;

    // Audio-reactive displacement (hash slide kept) plus a bulge toward the site.
    let toCenter = vec2<f32>(cos(cellHash * 6.28), sin(cellHash * 6.28));
    let audioDisplacement = toCenter * audioBands.x * displacement;
    // ── Idea 1: site bulge
    // The vector to the nearest site. The displacement slider still sets the length; bass pushes on a
    // silence floor, and the cell's own bin adds to it (idea 4). Beyond one push-length from the site
    // this is HEAD's unit-vector x length exactly; inside it the push ramps down (smoothstep) instead of
    // overshooting the site and flipping, which drew a pupil dot at every site.
    // ── Idea 6: elastic dome hysteresis (THE READ) ────────────────
    // A dome is a membrane: it inflates at once when its drive (bass + its own bin) rises and relaxes
    // slowly when the drive falls. H = max(drive, H_prev x decay) lives in A.a (band (-55,-54]); a zero C
    // or another effect's C reads H = 0. Only the excess H - drive is added, so a steady drive renders
    // exactly as before; after a kick the photo slides back out of each lens over ~0.15 s. Same texel,
    // scalar state (never colour); gain < 1, H <= 3, bounded.
    let driveNow = audioBands.x + 0.6 * cellE;
    // The relaxation runs in real time: A.b keeps the frame clock (time mod 8 s), so the decay is
    // exp(-dt / 0.18 s) whatever the frame rate (x0.91 per frame at 60 fps).
    let prevC = textureLoad(dataTextureC, id, 0);
    let heldPrev = select(0.0, clamp((-54.001 - prevC.a) / 0.99, 0.0, 1.0) * 3.0, prevC.a <= -54.0 && prevC.a > -55.0);
    let clockNow = time % 8.0;
    let dtPrev = clamp((clockNow - prevC.b + 8.0) % 8.0, 0.0, 0.5);
    let heldDrive = clamp(max(driveNow, heldPrev * exp(-dtPrev / 0.18)), 0.0, 3.0);
    let sag = heldDrive - driveNow;
    let bulgeMag = displacement * (0.55 + audioBands.x + 0.6 * cellE + sag);
    let siteLen = length(voronoi.toSite);
    let bulge = voronoi.toSite / max(siteLen, 1e-5) * bulgeMag * smoothstep(0.0, 1.0, siteLen / max(bulgeMag, 1e-5));

    let cursorDir = dm / max(distToMouse, 0.001) * vec2<f32>(1.0 / aspect, 1.0);
    let cursorDisplacement = cursorDir * mouseGravity * 0.05 + clickPulse * 0.03;
    let displacedUV = clamp(uv + audioDisplacement + bulge + cursorDisplacement, vec2<f32>(0.0), vec2<f32>(1.0));
    
    // Sample image at displaced position
    var color = textureSampleLevel(readTexture, u_sampler, displacedUV, 0.0).rgb;
    
    // Color based on frequency bands per cell
    let freqColor = vec3<f32>(
        audioBands.x * cellHash * 1.5,
        audioBands.y * fract(cellHash * 1.618) * 1.5,
        audioBands.z * fract(cellHash * 2.618) * 1.5
    );
    
    // Blend based on audio intensity
    color = mix(color, color * (1.0 + freqColor), audioReact * 0.5);
    color *= colorIntensity;
    color *= (1.0 + mouseGravity * 0.5);

    // ── Idea 5: dome glint on the bulge ───────────────────────────
    // The bulge pulls the photo toward the site like a convex lens; light the lens. The normal tilts
    // away from the site with the vector to it, one lamp upper left: lit crescent, shaded far side, a
    // tight glint. Relief follows the Displacement slider (0 = flat, as the bulge is) and bass.
    let slope = 2.4 * u.zoom_params.z * (0.75 + 0.5 * (audioBands.x + sag));   // Idea 6: the relaxing dome keeps its relief
    let nDome = normalize(vec3<f32>(-voronoi.siteRel * slope, 1.0));
    let lit = dot(nDome, LAMP) - LAMP.z;
    let gh = max(dot(nDome, LAMP_H), 0.0);
    let gh2 = gh * gh;
    let gh4 = gh2 * gh2;
    let gh8 = gh4 * gh4;
    let glint = gh8 * gh8 * gh2;                     // gh^18
    color = color * (1.0 + 0.55 * lit * edge) + vec3<f32>(0.22 * glint * edge * (u.zoom_params.z + 0.1));

    // ── Idea 7: lens caustic ──────────────────────────────────────
    // Lit from the upper left, each convex dome focuses the lamp into a soft bright spot on its far side
    // of the site (lower right); a taller dome focuses tighter and farther. Flat lens (Displacement 0):
    // no caustic. Cell units, so the spot scales with the cell.
    let focus = -LAMP_XY * (0.10 + 0.08 * slope);
    let dc = voronoi.siteRel - focus;
    let caustic = exp(-dot(dc, dc) * (18.0 + 14.0 * slope)) * min(slope, 1.5);
    color += vec3<f32>(1.0, 0.93, 0.78) * caustic * 0.32 * edge;

    // ── Idea 3 (cont.): the wall as a raised bevel
    // The exact distance gives the true wall normal. This cell's face of the wall tilts toward the cell
    // interior (-wallN): lit when that faces the lamp, dark on the far face. The ridge darkening below
    // still applies on top.
    let crestLit = -dot(voronoi.wallN, LAMP_XY);
    color = color * (1.0 + 0.6 * crestLit * ridge);

    // ── Idea 2: visible ridge
    // The wall between the two nearest sites is dark even in silence.
    // Mids still brighten it; the cell's own bin lights its own side of the wall.
    color = mix(color, color * 0.55, ridge * 0.75);
    let edgeGlow = ridge * (0.12 + audioBands.y * 0.45 + cellE * 0.4);
    color += vec3<f32>(edgeGlow * 0.8, edgeGlow * 0.6, edgeGlow);
    color += vec3<f32>(mouseGravity * 0.3, mouseGravity * 0.2, mouseGravity * 0.4);
    
    // Treble sparkle (per cell: both coordinates; HEAD hashed cellX only, so whole columns twinkled)
    let sparkle = step(0.95, hash12(voronoi.cellId + vec2<f32>(13.1, floor(time * 4.0) * 7.31))) * audioBands.z;
    color += vec3<f32>(sparkle);
    
    let depth = textureSampleLevel(readDepthTexture, non_filtering_sampler, uv, 0.0).r;
    let shiftMag = clamp(length(audioDisplacement + bulge) * 8.0, 0.0, 1.0);
    let alpha = clamp(0.4 + ridge * 0.35 + shiftMag * 0.2 + mouseGravity * 0.15, 0.0, 1.0);
    let display = vec4<f32>(acesToneMap(max(color, vec3<f32>(0.0))), alpha);

    textureStore(writeTexture, id, display);
    textureStore(dataTextureA, id, vec4<f32>(display.rg, clockNow, -54.001 - 0.99 * heldDrive / 3.0));
    textureStore(writeDepthTexture, id, vec4<f32>(depth * (1.0 - audioBands.x * 0.1), 0.0, 0.0, 0.0));
}
