# Shaders that make sound

A shader can make sound as well as a picture. This page is all you need to write one. The engine side
(scheduling, transport, player, audio bus) is described in
[`BINDING_CONTRACT.md`](BINDING_CONTRACT.md#audio-output-opt-in-group2-ts-renderer-only).

Reading sound (microphone, video, other shaders) is a different thing: `plasmaBuffer` and the FFT bins, `audioReactive`.

## Five minutes

```bash
python3 scripts/new_shader.py "My Drone" --sound
```

```bash
npm run verify:shader-audio -- my-drone --wav=/tmp/my-drone
```

The first command writes `public/shaders/my-drone.wgsl` and its definition: a working sound shader to
change. The second renders it without a GPU or a browser window, checks it, and leaves WAV files to listen to.

To hear it live, run `npm start`, put the shader in a **slot**, and turn on **Shader sound** in the sidebar's Output group.
Sound is always off until the user turns it on, and nothing a shader does can change that.

## The convention

One WGSL file, two entry points:

- `main` draws the picture, exactly as in any other shader.
- `audio_main` writes one **block** of stereo samples, 512 at a time, about 94 times a second at 48 kHz. In an offline export the last block of each video frame is shorter, so always go by `blockFrames`.

The definition sets `"audioOutput": true`. CI fails if the flag and the WGSL disagree. Add the tag `audio-output` too, so that search finds it.

Use a category other than `generative`. A sound shader is heard only from a slot, and the slot menus leave the generative ones out.

### Minimal example

A 440 Hz tone whose level is the first slider, and a bar that shows the level:

```wgsl
#include "_prelude.wgsl"
#include "_audio_out.wgsl"

const TAU: f32 = 6.28318530717959;

// Used by both entry points, so what you see is what you hear.
fn level() -> f32 { return 0.4 * u.zoom_params.x; }

@compute @workgroup_size(64, 1, 1)
fn audio_main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (gid.x >= audioParams.blockFrames) { return; }
  let n = f32(gid.x);
  let frames = f32(audioParams.blockFrames);
  let step = 440.0 / f32(audioParams.sampleRate);           // turns per sample
  let was = audioStatePrev[0];                              // x = phase, y = level, end of last block
  let phase = fract(was.x + step * n);
  let gain = mix(was.y, level(), (n + 1.0) / frames);       // ramp, never jump
  audioOut[gid.x] = vec2<f32>(sin(TAU * phase) * gain);     // left, right
  if (gid.x == 0u) {
    audioState[0] = vec4<f32>(fract(was.x + step * frames), level(), 0.0, 0.0);
  }
}

@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  let uv = (vec2<f32>(gid.xy) + 0.5) / u.config.zw;
  let lit = select(0.1, 1.0, 1.0 - uv.y < level() / 0.4);
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(vec3<f32>(lit), 1.0));
  textureStore(writeDepthTexture, vec2<i32>(gid.xy), vec4<f32>(0.0));
}
```

### What `audio_main` can use

| Name | What it is |
|---|---|
| `audioOut[i]` | Write `vec2(left, right)` for every `i` in `0..blockFrames-1`, within -1..1 |
| `audioStatePrev[k]` | Read: your state as the last block left it. 4096 `vec4<f32>` |
| `audioState[k]` | Write: your state for the next block |
| `audioParams.sampleRate` | Hz. Often 44100 or 48000; never assume one |
| `audioParams.blockFrames` | Samples in this block |
| `audioParams.startFrame` | Index of the block's first sample. For seeding noise, not for phases |
| `audioParams.reset` | 1 on the very first block, when all state is zero |
| `_prelude.wgsl` | Sliders, time, pointer, `readTexture`, `dataTextureC`, audio input: all readable |

It must not call `textureStore` or write `extraBuffer`. `main` must not touch any of the audio names, not even through a helper function. The gate checks both.

## Block and state rules

1. **The samples of a block run in parallel.** Sample 7 cannot see sample 6. Work out each one directly from the state at the start of the block.
2. **Read `audioStatePrev`, write `audioState`.** Reading `audioState` is a race.
3. **Write each element from one invocation only**: `if (gid.x == 0u) { ... }`, or `if (gid.x == k)` for voice `k`. Elements you do not write keep their value.
4. **Store where the block ended**, not where the last sample was: the phase at `n = blockFrames` is the next block's `n = 0`.
5. **Everything that can change must ramp.** Sliders, time, pointer and textures change once per frame, between blocks. Keep the old value in state and move to the new one across the block. A level that steps is a click; a pitch that steps is a zipper noise.
6. **On `reset == 1` state is zero.** For a level that is right: it fades in. For a pitch, start at the target instead: `select(was.y, step1, audioParams.reset == 1u)`.

A filter whose output feeds back into itself needs the previous sample. Declare `@workgroup_size(1, 1, 1)`, and loop over `blockFrames` in the one invocation. It is slower, so use it only for that. No other workgroup size is allowed.

## Keeping sound and picture together

`main` cannot read `audioState`, and `audio_main` cannot write a texture. Three ways to connect them:

- **Same function.** Both call `level()` or `swell(k)`, computed from sliders and `u.config.x`. The simplest, and exact. [`oscilloscope-tone`](../public/shaders/oscilloscope-tone.wgsl) does this.
- **Same simulation.** `main` keeps its state in `dataTextureA`; `audio_main` reads it back from `dataTextureC`. For events such as a collision, let the simulation keep a **hit counter** and compare it with the last one you saw, kept in `audioState`. An event flag that lasts one frame would be heard by several blocks, or by none.
- **Through the audio bus.** While sound is on, `plasmaBuffer[0].xyz` and the FFT bins hold the spectrum of what is playing, about 100 ms late. With sound off they hold only the microphone or the video, if the user chose one, and are zero otherwise, so do not make the picture depend on them alone.

`audio_main` may read the bus too, and then hears itself. Values stay within 0..1, so that cannot run away, but a level that is only a multiple of its own input never starts. See [the audio bus](BINDING_CONTRACT.md#the-audio-bus-1950).

## Precision

`f32` has 24 bits of precision. That decides how to write an oscillator:

- **Never compute a phase from time.** `sin(TAU * hz * seconds)` goes out of tune and then turns to noise within minutes. `f32(audioParams.startFrame)` has the same fault: it can no longer count single samples after six minutes.
- **Carry a phase in state, in turns, wrapped with `fract`.** It stays accurate forever.
- For motion slower than about 5 Hz, `fract(u.config.x * rate)` is fine.

## Aliasing

Anything above half the sample rate folds back as a wrong, usually harsh, pitch.

- Do not write `2.0 * phase - 1.0` for a saw or `sign(sin(...))` for a square. Use `synthSaw` and `synthSquare`, which round off the edges.
- In a sum of partials, fade out the high ones: multiply each by `synthPartialGain(step)`.
- Distortion makes new harmonics. Keep `synthSoftClip` gentle on high, bright sounds.

## Levels

- Aim for a **peak of 0.25 to 0.5** (-12 to -6 dB) at the default sliders. Several slots add up, and people wear headphones.
- Never exceed 1 at any slider position: the player clamps there. The limiter after it is a safety net, not a mixer.
- For voices that come and go, divide by the number that usually sound together, and put `synthSoftClip` last.
- Keep the mean at zero. A lopsided wave wastes headroom and thumps when it starts or stops.
- Give every note an attack of at least 2 ms. Anything faster is a click.

## Helpers

[`_std/_std_synth.wgsl`](../public/shaders/_std/_std_synth.wgsl) has the pieces; the table with ranges and costs is in [`SHADER_STDLIB.md`](SHADER_STDLIB.md#synth):

| For | Use |
|---|---|
| Phase | `synthPhase`, `synthGlidePhase` (pitch follows a slider) |
| Waves | `synthSine`, `synthSaw`, `synthSquare`, `synthNoise` |
| Levels | `synthRamp`, `synthDecay`, `synthEnvelope` |
| Output | `synthSoftClip`, `synthPan`, `synthPartialGain` |
| Notes | `synthNoteHz` (MIDI number to Hz) |

`_std` files cannot be `#include`d yet: **copy the functions you need, unchanged**, along with any they call (`synthNoise` needs `pcg2d` from `_std_hash.wgsl`). A unit test fails if a copy in a sound shader differs from the original.

## The audio test

```bash
npm run verify:shader-audio
```

It renders every `audioOutput` shader on software WebGPU: at the default sliders at 48 and 44.1 kHz, with every slider jumping between its ends, and with loud audio input and the pointer held. CI runs it. It fails on:

| Fault | Usual cause |
|---|---|
| NaN or infinite samples | `sqrt` or `pow` of a negative number, division by zero, state that was never written |
| Silence at the default sliders | A level that starts at zero, or that depends on audio input |
| DC offset above 0.01 | A lopsided pulse; an envelope added to the sound instead of multiplied |
| Peak above 1 | Too many voices at full level |
| Jumps at block boundaries | A phase or level that is not carried in state, or not ramped |

Limits are in [`scripts/lib/audioChecks.mjs`](../scripts/lib/audioChecks.mjs). It does not measure speed, and it cannot render `simRing` or multipass shaders yet: those fail with a message saying so.

The usual shader gates apply as well: [`AUTHORING.md`](AUTHORING.md).

## Debugging

- **No sound in the app.** Is it in a slot, not the generative source? Is **Shader sound** on? A compile error in `audio_main` is reported, but the picture keeps running.
- **Clicks.** Write the WAV with `--wav=` and look at it in an audio editor. Clicks every 512 samples mean state is wrong. Clicks only in the app, not in the WAV, mean dropouts: `getDiagnostics().webgpu.audioOut` on the renderer has `transport.underruns`, `stalls` and `minLeadMs`.
- **What does this value do?** Send it to the output instead of a sound: `audioOut[gid.x] = vec2<f32>(value * 0.1)` and look at the WAV.
- **Too slow.** The timing panel lists audio per slot, in GPU ms **per block**. A block lasts 10.7 ms and shares the GPU with the picture, so stay well below 1 ms.
- **WASM renderer.** It has no sound and refuses these shaders.
