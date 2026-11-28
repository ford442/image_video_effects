// Magmatic Cyber-Hex Lattice
// Category: generative
// Features: audio-reactive, mouse-driven, upgraded-rgba
// Complexity: High
// Upgraded: 2026-10-27, 2026-11-28
// Ideas: magma-heated hex walls; cooling Voronoi crust plates; wall thermal memory (contact heat latched in C, cooling down a red ramp); blister bubbles that swell and burst on the lake
// A packing: RGB = ACES display, a = hex-wall heat 0..1 (writeTexture alpha stays semantic)
// zoom_params: x=Hex Scale, y=Magma Speed, z=Neon Intensity, w=Heat Retention

#include "_prelude.wgsl"

// --- HELPER FUNCTIONS ---

// Where the pointer ray meets the lattice tops (set once per invocation in main)
var<private> g_mouseWorld: vec2<f32>;

// ── Idea 4: blister bubbles. One blister per lake cell swells, then bursts into an expanding ring.
// Returns (dome height, burst-ring glow). Centre jitter + capped ring radius keep it inside its cell.
fn blisters(xz: vec2<f32>) -> vec2<f32> {
    const CELL: f32 = 2.5;
    let cell = floor(xz / CELL);
    let h = hash2(cell + vec2<f32>(17.0, 41.0));
    let centre = (cell + 0.35 + 0.3 * h) * CELL;
    let r = length(xz - centre);
    let life = fract(u.config.x * u.zoom_params.y * (0.10 + 0.14 * h.x) + h.y);
    let size = 0.32 + 0.30 * fract(h.x * 7.31);
    let swell = smoothstep(0.0, 0.82, life) * (1.0 - smoothstep(0.82, 0.86, life));
    let q = r / size;
    let dome = 0.5 * swell * max(1.0 - q * q, 0.0);
    let burst = clamp((life - 0.82) / 0.18, 0.0, 1.0);
    let ringR = min(size * (0.4 + 1.4 * burst), 0.82);
    let ring = exp(-abs(r - ringR) * 14.0) * step(0.82, life) * (1.0 - burst);
    return vec2<f32>(dome, ring);
}

// 2D Rotation matrix
fn rot2(a: f32) -> mat2x2<f32> {
    let s = sin(a);
    let c = cos(a);
    return mat2x2<f32>(c, -s, s, c);
}

// 2D Hash function
fn hash2(p: vec2<f32>) -> vec2<f32> {
    var p2 = vec2<f32>(dot(p, vec2<f32>(127.1, 311.7)), dot(p, vec2<f32>(269.5, 183.3)));
    return fract(sin(p2) * 43758.5453);
}

// Voronoi Noise for magma displacement
fn voronoi(x: vec2<f32>) -> f32 {
    let n = floor(x);
    let f = fract(x);
    var md = 8.0;

    for (var j: i32 = -1; j <= 1; j++) {
        for (var i: i32 = -1; i <= 1; i++) {
            let g = vec2<f32>(f32(i), f32(j));
            let o = hash2(n + g);
            let p = g + 0.5 + 0.5 * sin(u.config.x * u.zoom_params.y + 6.2831 * o) - f;
            let d = dot(p, p);
            if (d < md) {
                md = d;
            }
        }
    }
    return md;
}

// FBM based on Voronoi for detailed magma
fn fbm(p: vec2<f32>) -> f32 {
    var f = 0.0;
    var w = 0.5;
    var x = p;
    for (var i: i32 = 0; i < 4; i++) {
        f += w * voronoi(x);
        x *= 2.0;
        w *= 0.5;
    }
    return f;
}

fn aces(x: vec3<f32>) -> vec3<f32> {
    let c = max(x, vec3<f32>(0.0));
    return clamp(c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14),
                 vec3<f32>(0.0), vec3<f32>(1.0));
}

// Smooth min/max for blending structures
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

fn smax(a: f32, b: f32, k: f32) -> f32 {
    return smin(a, b, -k);
}

// Distance to Hexagonal Prism
fn sdHexPrism(p: vec3<f32>, h: vec2<f32>) -> f32 {
    let k = vec3<f32>(-0.8660254, 0.5, 0.57735); // (-sqrt(3)/2, 1/2, 1/sqrt(3))
    var p_abs = abs(p);
    // one fold term for both components (HEAD recomputed it from the half-updated vector)
    let fold = 2.0 * min(dot(k.xy, p_abs.xy), 0.0);
    p_abs.x -= fold * k.x;
    p_abs.y -= fold * k.y;
    let d = vec2<f32>(
        length(p_abs.xy - vec2<f32>(clamp(p_abs.x, -k.z * h.x, k.z * h.x), h.x)) * sign(p_abs.y - h.x),
        p_abs.z - h.y
    );
    return min(max(d.x, d.y), 0.0) + length(max(d, vec2<f32>(0.0)));
}

// Distance to Hexagonal Grid (infinite)
// Returns vec4: (x, y) = local pos, (z, w) = cell id
fn opRepHex(p: vec2<f32>, s: f32) -> vec4<f32> {
    let r = vec2<f32>(1.0, 1.7320508) * s;
    let h = r * 0.5;
    // floored modulo: WGSL % keeps the dividend's sign, which broke the grid left of / behind the origin
    let a = p - r * floor(p / r) - h;
    let b = (p - h) - r * floor((p - h) / r) - h;
    let gv = select(b, a, dot(a, a) < dot(b, b));
    let id = p - gv;
    return vec4<f32>(gv, id);
}

// Map the scene distance
struct MapResult {
    d: f32,
    mat: i32, // 0 = grid, 1 = magma
    magma_height: f32,
}

fn map(pos: vec3<f32>) -> MapResult {
    let hex_scale = u.zoom_params.x * 2.0; // Slider: 0.1 to 5.0

    // Domain repetition for hex grid in XZ plane
    let rep = opRepHex(pos.xz, hex_scale);
    let local_xz = rep.xy;
    let cell_id = rep.zw;

    // Mouse Interaction: localized magnetic distortion
    var disp_y = 0.0;
    if (u.zoom_config.w > 0.5) {
        let d_mouse = length(cell_id - g_mouseWorld);
        let well_radius = 5.0;
        if (d_mouse < well_radius) {
            disp_y -= (1.0 - d_mouse / well_radius) * 2.0;
        }
    }

    // Audio Reactivity
    let bass = clamp(plasmaBuffer[0].x, 0.0, 1.0);
    let mids = clamp(plasmaBuffer[0].y, 0.0, 1.0);
    disp_y += sin(length(cell_id) * 0.5 - u.config.x * 2.0) * bass * 0.5;

    // The Grid: Hex prisms
    let hex_radius = hex_scale * 0.48; // Leave a gap
    let hex_height = max(0.5 + disp_y, 0.03);
    // sdHexPrism extrudes along its z: feed world height there (flat faces toward the x neighbours)
    let p_hex = vec3<f32>(local_xz.y, local_xz.x, pos.y);
    var d_grid = sdHexPrism(p_hex, vec2<f32>(hex_radius, hex_height));

    // Hollow out the hex prisms (make them rims)
    let inner_radius = hex_radius * 0.8;
    let d_inner = sdHexPrism(p_hex, vec2<f32>(inner_radius, hex_height * 1.01));
    d_grid = smax(d_grid, -d_inner, 0.1);

    // The Magma: Wavy plane with Voronoi displacement
    let base_y = -1.0;
    let magma_noise = fbm(pos.xz * 0.2 + u.config.x * 0.1 * u.zoom_params.y);
    let d_magma = pos.y - (base_y + magma_noise * 1.5 + mids * 0.5 + blisters(pos.xz).x);

    var res = MapResult(d_grid, 0, 0.0);
    if (d_magma < d_grid) {
        res.d = d_magma;
        res.mat = 1;
        res.magma_height = magma_noise;
    }

    return res;
}

// Calculate normal
fn calcNormal(p: vec3<f32>) -> vec3<f32> {
    let e = vec2<f32>(0.001, 0.0);
    return normalize(vec3<f32>(
        map(p + e.xyy).d - map(p - e.xyy).d,
        map(p + e.yxy).d - map(p - e.yxy).d,
        map(p + e.yyx).d - map(p - e.yyx).d
    ));
}

// --- MAIN COMPUTE SHADER ---
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let resolution = u.config.zw;
    if (f32(global_id.x) >= resolution.x || f32(global_id.y) >= resolution.y) {
        return;
    }
    var uv = (vec2<f32>(global_id.xy) - 0.5 * resolution) / resolution.y;
    uv.y = -uv.y; // texture row 0 is the top: world +y must point up the image

    // Camera setup
    let ro = vec3<f32>(0.0, 6.0, -8.0);
    let ta = vec3<f32>(0.0, 0.0, 0.0);
    let ww = normalize(ta - ro);
    let uu = normalize(cross(ww, vec3<f32>(0.0, 1.0, 0.0)));
    let vv = normalize(cross(uu, ww));
    let rd = normalize(uv.x * uu + uv.y * vv + 1.5 * ww);

    // pointer → lattice: cast the pointer's own ray onto the hex tops with the same camera
    var muv = (u.zoom_config.yz - 0.5) * vec2<f32>(resolution.x / resolution.y, 1.0);
    muv.y = -muv.y;
    let mrd = normalize(muv.x * uu + muv.y * vv + 1.5 * ww);
    g_mouseWorld = ro.xz + mrd.xz * ((0.5 - ro.y) / min(mrd.y, -0.05));

    // Raymarching
    var t = 0.0;
    let max_t = 30.0;
    var hit = false;
    var mat = 0;
    var magma_h = 0.0;

    for (var i: i32 = 0; i < 100; i++) {
        let p = ro + t * rd;
        let res = map(p);
        if (abs(res.d) < 0.001) {
            hit = true;
            mat = res.mat;
            magma_h = res.magma_height;
            break;
        }
        t += res.d * 0.7; // Step slightly conservatively
        if (t > max_t) {
            break;
        }
    }

    // Shading
    var col = vec3<f32>(0.0); // Background
    var coverage = 0.0;
    var wallHeat = 0.0;
    // Fog starts near the lattice (HEAD fogged from the lens and left 13 % at the look-at point)
    let fogDist = max(t - 7.0, 0.0);
    let fogKeep = exp(-0.02 * fogDist * fogDist);

    if (hit) {
        let p = ro + t * rd;
        let n = calcNormal(p);
        let l = normalize(vec3<f32>(1.0, 2.0, -1.0));
        let diff = max(dot(n, l), 0.0);
        coverage = fogKeep;

        if (mat == 0) { // Grid
            col = vec3<f32>(0.1) * diff;
            let hex_scale = u.zoom_params.x * 2.0;
            let rep = opRepHex(p.xz, hex_scale);
            let local_xz = rep.xy;
            let hex_radius = hex_scale * 0.48;
            let inner_radius = hex_radius * 0.8;
            let dist_to_center = length(local_xz);

            let neon_color = vec3<f32>(0.0, 1.0, 1.0) * u.zoom_params.z;
            let treble = clamp(plasmaBuffer[0].z, 0.0, 1.0);
            if (n.y > 0.8) {
                col += neon_color * (0.2 + treble * 0.8);
            }
            let magmaLevel = -1.0 + fbm(p.xz * 0.2 + u.config.x * 0.1 * u.zoom_params.y) * 1.5 +
                clamp(plasmaBuffer[0].y, 0.0, 1.0) * 0.5;
            let heatContact = exp(-abs(p.y - magmaLevel) * 2.5);
            col += vec3<f32>(1.0, 0.22, 0.02) * heatContact * 0.8;

            // ── Idea 3: wall thermal memory. A wall the tide touched stays hot after the magma
            // drops (or after a pressed cell rises again) and cools orange → dull red.
            // Heat Retention sets the half-life: 4 frames at 0, ~1 s at 0.5, ~4 s at 1.
            let halfLife = mix(4.0, 240.0, u.zoom_params.w * u.zoom_params.w);
            let stored = clamp(textureLoad(dataTextureC, vec2<i32>(global_id.xy), 0).a, 0.0, 1.0);
            // (side walls only: the cyan top rims do not inherit a neighbour's screen-space memory)
            let wallness = 1.0 - smoothstep(0.55, 0.85, n.y);
            wallHeat = max(heatContact, stored * exp2(-1.0 / halfLife) * wallness);
            let lingering = max(wallHeat - heatContact, 0.0);
            let cooling = mix(vec3<f32>(0.45, 0.0, 0.04), vec3<f32>(1.0, 0.5, 0.06), wallHeat * wallHeat);
            col += cooling * lingering * 1.4;
        } else if (mat == 1) { // Magma
            let c1 = vec3<f32>(0.5, 0.0, 0.0);
            let c2 = vec3<f32>(1.0, 0.5, 0.0);
            let c3 = vec3<f32>(1.0, 1.0, 0.5);

            col = mix(c1, c2, smoothstep(0.0, 0.5, magma_h));
            col = mix(col, c3, smoothstep(0.5, 1.0, magma_h));
            col *= 1.5;
            let cellDistance = voronoi(p.xz * 0.65 + u.config.x * 0.08 * u.zoom_params.y);
            let plateEdges = smoothstep(0.22, 0.65, cellDistance);
            col *= 1.0 - 0.48 * plateEdges;
            col += vec3<f32>(1.0, 0.2, 0.02) * (1.0 - plateEdges) * 0.22;

            // Idea 4 (surface): the swelling skin thins and brightens, the burst throws a white-hot ring
            let bl = blisters(p.xz);
            let pop = 1.0 + clamp(plasmaBuffer[0].z, 0.0, 1.0);
            col += vec3<f32>(1.0, 0.55, 0.12) * bl.x * 1.6 + vec3<f32>(1.0, 0.85, 0.45) * bl.y * 1.5 * pop;
        }

        // Fog
        col *= fogKeep;
    }

    let coord = vec2<i32>(global_id.xy);
    let alpha = clamp(coverage * (0.65 + 0.35 * length(aces(col))), 0.0, 1.0);
    let final_color = vec4<f32>(aces(col), alpha);
    textureStore(writeTexture, coord, final_color);
    textureStore(dataTextureA, coord, vec4<f32>(final_color.rgb, wallHeat));
    let depth = select(0.0, clamp(1.0 - t / max_t, 0.0, 1.0), hit);
    textureStore(writeDepthTexture, coord, vec4<f32>(depth, 0.0, 0.0, 0.0));
}
