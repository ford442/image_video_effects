// ═══════════════════════════════════════════════════════════════════
//  _audio_out.wgsl — bindings for shaders that make sound
//
//  Contract: src/contracts/bind_group2.json, checked by verify:device-policy.
//  Rules and an example: docs/BINDING_CONTRACT.md "Audio output".
//
//  Use it with:
//      #include "_prelude.wgsl"
//      #include "_audio_out.wgsl"
//
//  and add a second entry point (main stays the visual one):
//      @compute @workgroup_size(64, 1, 1)
//      fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
//        if (gid.x >= audioParams.blockFrames) { return; }
//        audioOut[gid.x] = vec2<f32>(left, right);
//      }
//
//  Read state from audioStatePrev, write the next block's to audioState.
//  Only audio_main may use these; main cannot.
// ═══════════════════════════════════════════════════════════════════

struct AudioParams {
  sampleRate: u32,   // Hz, whatever the output device runs at
  blockFrames: u32,  // samples in this block
  startFrame: u32,   // index of the block's first sample
  reset: u32,        // 1 on the first block after the shader is armed
};

@group(2) @binding(0) var<storage, read_write> audioOut: array<vec2<f32>>;
@group(2) @binding(1) var<storage, read_write> audioState: array<vec4<f32>>;
@group(2) @binding(2) var<storage, read> audioStatePrev: array<vec4<f32>>;
@group(2) @binding(3) var<uniform> audioParams: AudioParams;
