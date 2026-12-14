// ----------------------------------------------------------------
// Quantum Liquid-Gold Cymatic-Vortex: plate step pass
// Category: generative
// Persistent cymatic plate: a damped 2D wave equation on a PLATE x PLATE grid in the
// top-left corner of A, swirled by the vortex and driven by the singularity and the pointer.
// A packing (plate texels): r = height, g = previous height, b = energy EMA (h^2), a = 1
// ----------------------------------------------------------------
#include "_prelude.wgsl"
// zoom_params: .x = Vortex Speed, .y = Viscosity, .z = Cymatic Intensity, .w = Gold Purity

const PLATE: i32 = 256;
const WORLD: f32 = 5.0; // plate spans world xz in [-WORLD, WORLD]

fn loadP(c: vec2<i32>) -> vec4<f32> {
    let q = clamp(c, vec2<i32>(0), vec2<i32>(PLATE - 1));
    return textureLoad(dataTextureC, q, 0);
}

fn sampleP(g: vec2<f32>) -> vec4<f32> {
    let f = g - 0.5;
    let i = vec2<i32>(floor(f));
    let t = fract(f);
    let a = mix(loadP(i), loadP(i + vec2<i32>(1, 0)), t.x);
    let b = mix(loadP(i + vec2<i32>(0, 1)), loadP(i + vec2<i32>(1, 1)), t.x);
    return mix(a, b, t.y);
}

fn cellToWorld(g: vec2<f32>) -> vec2<f32> {
    return (g / f32(PLATE) * 2.0 - 1.0) * WORLD;
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) global_id: vec3<u32>) {
    let dims = vec2<i32>(textureDimensions(writeTexture));
    let coord = vec2<i32>(global_id.xy);
    if (coord.x >= dims.x || coord.y >= dims.y) { return; }
    if (coord.x >= PLATE || coord.y >= PLATE) {
        textureStore(dataTextureA, coord, vec4<f32>(0.0));
        return;
    }

    let g = vec2<f32>(coord) + 0.5;
    let w = cellToWorld(g);
    let r = length(w);
    let bass = plasmaBuffer[0].x;

    // Idea: vortex-swirled plate. Rotate the field by a per-step angle (a rate, not time x speed),
    // stronger near the singularity, by sampling the upstream point.
    let omega = u.zoom_params.x * 0.006 / (r + 0.35);
    let cs = cos(-omega);
    let sn = sin(-omega);
    let wUp = vec2<f32>(w.x * cs - w.y * sn, w.x * sn + w.y * cs);
    let gUp = (wUp / WORLD * 0.5 + 0.5) * f32(PLATE);
    let here = sampleP(gUp);
    let n = sampleP(gUp + vec2<f32>(0.0, 1.0)).r;
    let s = sampleP(gUp - vec2<f32>(0.0, 1.0)).r;
    let e = sampleP(gUp + vec2<f32>(1.0, 0.0)).r;
    let o = sampleP(gUp - vec2<f32>(1.0, 0.0)).r;

    // Idea: persistent cymatic plate. Damped wave equation; viscosity sets the damping.
    let lap = n + s + e + o - 4.0 * here.r;
    let damp = mix(0.0004, 0.012, u.zoom_params.y);
    var h = here.r + (here.r - here.g) * (1.0 - damp) + 0.45 * lap;

    // The singularity rings the plate: a driven annulus at radius ~0.5.
    let t = u.config.x;
    // Four-lobed drive (cos 4 theta) so the swirl has petals to twist into spirals.
    let lobes = 0.55 + 0.45 * cos(4.0 * atan2(w.y, w.x));
    let drive = (0.35 + bass * 1.2) * sin(t * 28.0) * lobes;
    let ring = exp(-pow((r - 0.55) * 6.0, 2.0));
    h = mix(h, drive, ring * 0.35);

    // Idea: pointer gold drops. Held pointer (gen rows are y-up: rescue 1 - y) pushes a well.
    if (u.zoom_config.w > 0.5 && u.zoom_config.y >= 0.0) {
        var m = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z) * 2.0 - 1.0;
        m.x *= u.config.z / u.config.w;
        let mw = m * 4.0;
        let dm = length(w - mw);
        h -= 0.25 * exp(-dm * dm * 6.0);
    }

    // Clamped plate rim: reflecting circular edge.
    h *= 1.0 - smoothstep(WORLD * 0.88, WORLD * 0.96, r);
    h = clamp(h, -3.0, 3.0);
    let energy = mix(here.b, h * h, 0.01);

    textureStore(dataTextureA, coord, vec4<f32>(h, here.r, energy, 1.0));
}
