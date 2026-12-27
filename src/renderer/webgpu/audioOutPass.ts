/**
 * audioOutPass.ts — runs `audio_main` of the sound shaders in the slots (#1947).
 *
 * AudioOut ticks on its own timer, asks AudioBlockScheduler how many
 * blocks restore the lead over playback, and submits each block by itself: the one exception to
 * "one submit per frame", so that a late frame does not hold the sound back. Every slot with a
 * sound shader is a voice with its own state; a small mix pass sums the voices.
 *
 * It needs a consumer (AudioOutConsumer: audioReadback.ts, #1948). Without one, or without a
 * sound shader in a slot, there are no buffers, no timer and no GPU work.
 */

import { reportError } from '../ErrorHandling';
import type { PassTiming } from '../passTimings';
import type { AudioPipeline } from './audioOutPipelines';
import {
  AUDIO_LEAD_MS,
  AUDIO_MAX_BLOCKS_PER_TICK,
  AUDIO_TICK_MS,
  AudioBlockScheduler,
  fadeValue,
  type AudioFade,
} from './audioOutScheduler';
import type { ShaderSlot } from './webgpuConstants';
import {
  createTimestampQueries,
  destroyTimestampQueries,
  encodeResolveAndCopy,
  profilePass,
  scheduleTimestampReadback,
  type WebGPUTimestampQueries,
} from './WebGPUTiming';
import {
  AUDIO_BLOCK_FRAMES,
  AUDIO_MAX_BLOCK_FRAMES,
  AUDIO_STATE_ELEMENTS,
} from './audioOut';

const SAMPLE_BYTES = 8;
const BLOCK_BYTES = AUDIO_MAX_BLOCK_FRAMES * SAMPLE_BYTES;
const STATE_BYTES = AUDIO_STATE_ELEMENTS * 16;
/** zoom_params in the Uniforms struct, in floats. */
const ZOOM_PARAMS_OFFSET = 8;
/** Fade for swaps without a cue: long enough not to click, short enough to feel immediate. */
const SWAP_FADE_MS = 30;
/** A voice that cannot finish its fade because playback is paused is dropped after this long. */
const FADE_GRACE_MS = 1000;
const MIX_WORKGROUP = 64;

/** Adds one voice to the mix, its gain ramped linearly over the block. */
const MIX_WGSL = /* wgsl */ `
struct Mix { gainStart: f32, gainEnd: f32, frames: f32, pad: f32 };
@group(0) @binding(0) var<storage, read> voice: array<vec2<f32>>;
@group(0) @binding(1) var<storage, read_write> mixed: array<vec2<f32>>;
@group(0) @binding(2) var<uniform> m: Mix;

// NaN or infinity: one broken voice must not take the others with it.
fn finite(x: f32) -> f32 {
  return select(x, 0.0, (bitcast<u32>(x) & 0x7f800000u) == 0x7f800000u);
}

@compute @workgroup_size(${MIX_WORKGROUP})
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  if (f32(gid.x) >= m.frames) { return; }
  let gain = mix(m.gainStart, m.gainEnd, f32(gid.x + 1u) / m.frames);
  let s = voice[gid.x];
  mixed[gid.x] += vec2<f32>(finite(s.x), finite(s.y)) * gain;
}
`;

export interface AudioOutBlock {
  /** Stream position of the block's first sample (not wrapped; audioParams.startFrame is, at 2^32). */
  startFrame: number;
  frames: number;
}

/** Who plays the blocks. One consumer is one stream: its clock and sample rate define the timeline. */
export interface AudioOutConsumer {
  readonly sampleRate: number;
  /** Stream position playback has reached, in frames. It stands still while paused. */
  playedFrames(): number;
  /** False when there is nowhere to put a block; it is generated on a later tick instead. */
  ready?(): boolean;
  /**
   * Copy the finished block (stereo f32, `frames` × 8 bytes) out of `mix`, which the next block
   * overwrites. The returned callback runs right after the submit.
   */
  encodeBlock(encoder: GPUCommandEncoder, mix: GPUBuffer, block: AudioOutBlock): (() => void) | void;
  /**
   * No block follows for now (last sound shader gone, device lost, stopping): free what belongs
   * to the device. Called repeatedly; a later encodeBlock starts over.
   */
  release?(): void;
}

/** What AudioOut needs from the renderer. */
export interface AudioOutHost {
  /** The live device; null before init, after a loss and during teardown. */
  device(): GPUDevice | null;
  /** The slots sound may come from; empty while the renderer is busy with something else. */
  slots(): readonly ShaderSlot[];
  /** The audio pipeline of the shader (or graph / chain) in a slot. */
  pipelineFor(shaderId: string): AudioPipeline | null;
  /** Current group-0 layout, and a value that changes whenever group 0's textures do. */
  group0(): { layout: GPUBindGroupLayout; key: unknown };
  /** Group 0 as for main, with `uniformBuf` at binding 3. */
  createGroup0(device: GPUDevice, uniformBuf: GPUBuffer): GPUBindGroup;
  /** The base sim ring's bind group, or null while no ring is armed. */
  simRing(): GPUBindGroup | null;
  /** The Uniforms the last frame used. */
  uniforms(): Float32Array;
}

export interface AudioOutStatus {
  /** Voices sounding or fading out; 0 means nothing is allocated. */
  voices: number;
  nextFrame: number;
  /** Generated but not yet played, at the last tick. */
  leadMs: number;
  /** Lowest lead since it first filled up (null before that); near 0 means the lead is too short. */
  minLeadMs: number | null;
  blocks: number;
  /** Times playback overtook generation, and the frames skipped because of it. */
  stalls: number;
  skippedFrames: number;
  /** Blocks put off because the consumer had no room. */
  deferred: number;
  /** Longest time from an audio submit to GPU completion: what the lead has to cover. */
  maxGpuLatencyMs: number;
  /** Ticks are being throttled (hidden tab), so the sound was allowed to run out. */
  starved: boolean;
}

/** One slot's sound: its state persists between blocks and dies with the voice. */
interface Voice {
  slot: number;
  shaderId: string;
  audio: AudioPipeline;
  uniformBuf: GPUBuffer;
  paramsBuf: GPUBuffer;
  mixParamsBuf: GPUBuffer;
  out: GPUBuffer;
  state: GPUBuffer;
  statePrev: GPUBuffer;
  group0: GPUBindGroup | null;
  group0Key: unknown;
  group2: GPUBindGroup;
  mixGroup: GPUBindGroup;
  params: readonly number[];
  /** Slot opacity. */
  level: number;
  fade: AudioFade;
  /** Gain the last block ended on; the next one starts there, so there is never a step. */
  gain: number;
  fresh: boolean;
  /** Set once the voice is on its way out (nowMs() after which it is just dropped). */
  dropAtMs: number | null;
}

interface MixResources {
  device: GPUDevice;
  pipeline: GPUComputePipeline;
  layout: GPUBindGroupLayout;
  mix: GPUBuffer;
  emptyGroup: GPUBindGroup;
  timing: WebGPUTimestampQueries;
}

interface SlotValues {
  shaderId: string | null;
  params: readonly number[];
  level: number;
}

function slotValues(slot: ShaderSlot): SlotValues {
  const layer = slot.layer;
  return {
    shaderId: slot.shaderId,
    params: (slot.params ?? []).slice(0, 4),
    // Opacity does nothing on a 'replace' layer, so it must not turn the sound down either.
    level: layer && layer.output !== 'replace' ? layer.opacity : 1,
  };
}

function emptyStatus(): AudioOutStatus {
  return {
    voices: 0, nextFrame: 0, leadMs: 0, minLeadMs: null, blocks: 0, stalls: 0,
    skippedFrames: 0, deferred: 0, maxGpuLatencyMs: 0, starved: false,
  };
}

function destroyVoice(v: Voice): void {
  for (const b of [v.uniformBuf, v.paramsBuf, v.mixParamsBuf, v.out, v.state, v.statePrev]) b.destroy();
}

export class AudioOut {
  private consumer: AudioOutConsumer | null = null;
  private scheduler: AudioBlockScheduler | null = null;
  private timer: ReturnType<typeof setInterval> | null = null;
  private gpu: MixResources | null = null;
  private voices: Voice[] = [];
  /** Slot values as the last frame used them: with modulation applied. */
  private frameValues: SlotValues[] = [];
  private uniformScratch: Float32Array<ArrayBuffer> | null = null;
  /** nowMs() at which the running cue crossfade ends. */
  private crossfadeEndMs = 0;
  private latencyPending = false;
  private lastError = '';
  private stats = emptyStatus();

  /** `nowMs` times the fades; an offline render passes its stepped clock. */
  constructor(private readonly host: AudioOutHost, private readonly nowMs: () => number = () => performance.now()) {}

  /** Start a new stream for `consumer`, or stop all shader audio with null. */
  setConsumer(consumer: AudioOutConsumer | null): void {
    this.release();
    this.consumer = consumer;
    this.stats = emptyStatus();
    this.scheduler = consumer
      ? new AudioBlockScheduler(consumer.sampleRate, consumer.playedFrames(), {
          blockFrames: AUDIO_BLOCK_FRAMES,
          leadMs: AUDIO_LEAD_MS,
          maxBlocksPerTick: AUDIO_MAX_BLOCKS_PER_TICK,
        })
      : null;
  }

  /** After each frame's submit, while modulated slot values are still in place. */
  onFrame(slots: readonly ShaderSlot[]): void {
    if (!this.consumer) return;
    this.frameValues = slots.map(slotValues);
    if (this.timer === null && this.wanted().some((w) => w !== null)) {
      this.timer = setInterval(() => this.pump(), AUDIO_TICK_MS);
      this.pump();
    }
  }

  /** A cue started: voices that come or go while it runs fade along with the picture. */
  startCrossfade(durationMs: number): void {
    this.crossfadeEndMs = this.nowMs() + durationMs;
  }

  /**
   * One tick: generate what restores the lead. The timer calls it; a consumer may too, e.g. from
   * its own demand messages.
   */
  pump(): void {
    try {
      this.tick();
      this.lastError = '';
    } catch (e) {
      // The next tick may work again (as in the frame loop); do not repeat the same report.
      const message = e instanceof Error ? e.message : String(e);
      if (message !== this.lastError) reportError({ type: 'render-frame', message: `Shader audio: ${message}`, recoverable: true });
      this.lastError = message;
    }
  }

  /**
   * Offline (offlineAudioOut.ts): submit exactly the blocks that cover [startFrame, startFrame +
   * frames), the last one shortened to fit. Returns false when nothing sounds. Unlike pump() it
   * throws, because a render must not go on with a hole in its sound.
   */
  generate(slots: readonly ShaderSlot[], startFrame: number, frames: number): boolean {
    const { consumer, scheduler } = this;
    const device = this.host.device();
    if (!consumer || !scheduler || !device) throw new Error('shader audio has no device or consumer');
    if (startFrame !== scheduler.nextFrame) {
      throw new RangeError(`shader audio continues at frame ${scheduler.nextFrame}, not ${startFrame}`);
    }
    this.frameValues = slots.map(slotValues);
    this.syncVoices(device, scheduler, this.nowMs());
    let left = frames;
    while (left > 0 && this.voices.length > 0) {
      const block = Math.min(AUDIO_BLOCK_FRAMES, left);
      this.renderBlock(device, consumer, scheduler, block);
      left -= block;
    }
    scheduler.advance(left); // silence once the last voice has faded out
    return left < frames;
  }

  /** Free everything and stop ticking (teardown, device loss). The consumer stays attached. */
  release(): void {
    if (this.timer !== null) clearInterval(this.timer);
    this.timer = null;
    for (const v of this.voices) destroyVoice(v);
    this.voices = [];
    this.gpu?.mix.destroy();
    if (this.gpu) destroyTimestampQueries(this.gpu.timing);
    this.gpu = null;
    this.consumer?.release?.();
    this.frameValues = [];
    this.scheduler?.suspend();
    this.stats.minLeadMs = null;
  }

  getStatus(): AudioOutStatus {
    return {
      ...this.stats,
      voices: this.voices.length,
      nextFrame: this.scheduler?.nextFrame ?? 0,
      starved: this.scheduler?.starved ?? false,
    };
  }

  /** GPU time per audio block (not per frame), one entry per sounding slot. */
  getPassTimings(): PassTiming[] {
    const timing = this.gpu?.timing;
    return timing?.hasRealGpuTimings ? timing.passTimings.map((p) => ({ ...p })) : [];
  }

  private tick(): void {
    const { consumer, scheduler } = this;
    const device = this.host.device();
    if (!consumer || !scheduler || !device || (this.gpu && this.gpu.device !== device)) {
      this.release();
      return;
    }
    const now = this.nowMs();
    this.syncVoices(device, scheduler, now);
    if (this.voices.length === 0) {
      this.release();
      return;
    }

    const played = consumer.playedFrames();
    const lead = Math.max(0, ((scheduler.nextFrame - played) / scheduler.sampleRate) * 1000);
    const plan = scheduler.plan(played, now);
    this.stats.leadMs = lead;
    if (this.stats.minLeadMs !== null) this.stats.minLeadMs = Math.min(this.stats.minLeadMs, lead);
    else if (plan.blocks <= 1 && !scheduler.starved) this.stats.minLeadMs = lead;
    // Before the first block there was nothing to stall.
    if (plan.skipped > 0 && this.voices.some((v) => !v.fresh)) {
      this.stats.stalls++;
      this.stats.skippedFrames += plan.skipped;
    }

    let submitted = false;
    for (let i = 0; i < plan.blocks && this.voices.length > 0; i++) {
      if (consumer.ready && !consumer.ready()) {
        this.stats.deferred++;
        break;
      }
      this.renderBlock(device, consumer, scheduler, AUDIO_BLOCK_FRAMES);
      submitted = true;
    }
    if (submitted) this.watchLatency(device);
  }

  /** Per physical slot: what should be sounding. */
  private wanted(): Array<{ audio: AudioPipeline; values: SlotValues } | null> {
    const layout = this.host.group0().layout;
    return this.host.slots().map((slot, i) => {
      if (!slot.enabled || !slot.shaderId) return null;
      const audio = this.host.pipelineFor(slot.shaderId);
      if (!audio || audio.group0Layout !== layout || (audio.usesSimRing && !this.host.simRing())) return null;
      // A shader newer than the last frame has no modulated values yet.
      const seen = this.frameValues[i];
      return { audio, values: seen?.shaderId === slot.shaderId ? seen : slotValues(slot) };
    });
  }

  private syncVoices(device: GPUDevice, scheduler: AudioBlockScheduler, now: number): void {
    // Voices that can no longer run (group 0 rebuilt for another colour format, sim ring gone).
    const layout = this.host.group0().layout;
    this.dropVoices((v) =>
      v.audio.group0Layout !== layout
      || (v.audio.usesSimRing && !this.host.simRing())
      || (v.dropAtMs !== null && now > v.dropAtMs));

    const at = scheduler.nextFrame;
    const fadeMs = Math.max(SWAP_FADE_MS, this.crossfadeEndMs - now);
    const fadeTo = (from: number, to: number, ms: number): AudioFade =>
      ({ from, to, startFrame: at, frames: Math.round((ms / 1000) * scheduler.sampleRate) });

    const wanted = this.wanted();
    for (const v of this.voices) {
      if (v.dropAtMs !== null) continue;
      const want = wanted[v.slot];
      if (want && want.audio === v.audio && want.values.shaderId === v.shaderId) {
        v.params = want.values.params;
        v.level = want.values.level;
        wanted[v.slot] = null;
        continue;
      }
      // Swapped again before the last voice was gone: hurry that one along.
      for (const old of this.voices) {
        if (old.slot === v.slot && old.dropAtMs !== null) {
          old.fade = fadeTo(fadeValue(old.fade, at), 0, SWAP_FADE_MS);
        }
      }
      v.fade = fadeTo(fadeValue(v.fade, at), 0, fadeMs);
      v.dropAtMs = now + fadeMs + FADE_GRACE_MS;
    }
    wanted.forEach((want, slot) => {
      if (want) this.voices.push(this.createVoice(device, slot, want.audio, want.values, fadeTo(0, 1, fadeMs)));
    });
  }

  private dropVoices(gone: (v: Voice) => boolean): void {
    this.voices = this.voices.filter((v) => {
      if (!gone(v)) return true;
      destroyVoice(v);
      return false;
    });
  }

  private ensureGpu(device: GPUDevice): MixResources {
    if (this.gpu) return this.gpu;
    const layout = device.createBindGroupLayout({
      label: 'audioMixBGL',
      entries: (['read-only-storage', 'storage', 'uniform'] as const).map((type, binding) => ({
        binding, visibility: GPUShaderStage.COMPUTE, buffer: { type },
      })),
    });
    this.gpu = {
      device,
      layout,
      pipeline: device.createComputePipeline({
        label: 'audioMix',
        layout: device.createPipelineLayout({ label: 'audioMixPL', bindGroupLayouts: [layout] }),
        compute: { module: device.createShaderModule({ label: 'audioMix', code: MIX_WGSL }), entryPoint: 'main' },
      }),
      mix: device.createBuffer({
        label: 'audioMix',
        size: BLOCK_BYTES,
        usage: GPUBufferUsage.STORAGE | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST,
      }),
      emptyGroup: device.createBindGroup({
        label: 'audioOutEmptyBG',
        layout: device.createBindGroupLayout({ label: 'audioOutEmptyBGL', entries: [] }),
        entries: [],
      }),
      // Its own query set: a frame may not have resolved its stamps yet when a block is submitted.
      timing: createTimestampQueries(device),
    };
    return this.gpu;
  }

  private createVoice(device: GPUDevice, slot: number, audio: AudioPipeline, values: SlotValues, fade: AudioFade): Voice {
    const gpu = this.ensureGpu(device);
    const buffer = (label: string, size: number, usage: number) => device.createBuffer({ label, size, usage });
    const { STORAGE, UNIFORM, COPY_SRC, COPY_DST } = GPUBufferUsage;
    // New buffers are zeroed, so a new voice always starts from clear state.
    const uniformBuf = buffer('audioUniforms', this.host.uniforms().byteLength, UNIFORM | COPY_DST);
    const paramsBuf = buffer('audioParams', 16, UNIFORM | COPY_DST);
    const mixParamsBuf = buffer('audioMixParams', 16, UNIFORM | COPY_DST);
    const out = buffer('audioOut', BLOCK_BYTES, STORAGE);
    const state = buffer('audioState', STATE_BYTES, STORAGE | COPY_SRC);
    const statePrev = buffer('audioStatePrev', STATE_BYTES, STORAGE | COPY_DST);
    const entries = (buffers: GPUBuffer[]) => buffers.map((b, binding) => ({ binding, resource: { buffer: b } }));
    return {
      slot,
      shaderId: values.shaderId ?? '',
      audio, uniformBuf, paramsBuf, mixParamsBuf, out, state, statePrev,
      group0: null,
      group0Key: null,
      group2: device.createBindGroup({
        label: 'audioOutBG', layout: audio.group2Layout, entries: entries([out, state, statePrev, paramsBuf]),
      }),
      mixGroup: device.createBindGroup({
        label: 'audioMixBG', layout: gpu.layout, entries: entries([out, gpu.mix, mixParamsBuf]),
      }),
      params: values.params,
      level: values.level,
      fade,
      gain: 0,
      fresh: true,
      dropAtMs: null,
    };
  }

  /** Encode and submit one block: every voice, summed into the mix, then the consumer's copy. */
  private renderBlock(device: GPUDevice, consumer: AudioOutConsumer, scheduler: AudioBlockScheduler, frames: number): void {
    const { mix, pipeline, emptyGroup, timing } = this.ensureGpu(device);
    const startFrame = scheduler.nextFrame;
    timing.frame.reset();
    const encoder = device.createCommandEncoder({ label: 'audioBlock' });
    encoder.clearBuffer(mix);
    const gains = this.voices.map((v) => {
      const gainEnd = this.writeVoice(device.queue, v, scheduler.sampleRate, startFrame, frames);
      encoder.copyBufferToBuffer(v.state, 0, v.statePrev, 0, STATE_BYTES);
      const pass = encoder.beginComputePass({
        label: `audio-${v.shaderId}`,
        timestampWrites: profilePass(timing, { kind: 'audio', label: `audio slot ${v.slot + 1}`, shaderId: v.shaderId }),
      });
      pass.setPipeline(v.audio.pipeline);
      pass.setBindGroup(0, this.group0For(device, v));
      pass.setBindGroup(1, (v.audio.usesSimRing ? this.host.simRing() : null) ?? emptyGroup);
      pass.setBindGroup(2, v.group2);
      const size = v.audio.workgroupSizeX;
      pass.dispatchWorkgroups(size === 1 ? 1 : Math.ceil(frames / size));
      pass.setPipeline(pipeline);
      pass.setBindGroup(0, v.mixGroup);
      pass.dispatchWorkgroups(Math.ceil(frames / MIX_WORKGROUP));
      pass.end();
      return gainEnd;
    });
    const afterSubmit = consumer.encodeBlock(encoder, mix, { startFrame, frames });
    const ticket = encodeResolveAndCopy(encoder, timing);
    device.queue.submit([encoder.finish()]);
    // Only now: a block that failed before its submit is generated again from the same state.
    this.voices.forEach((v, i) => {
      v.gain = gains[i] ?? v.gain;
      v.fresh = false;
    });
    scheduler.advance(frames);
    this.stats.blocks++;
    if (ticket) scheduleTimestampReadback(timing, ticket);
    this.dropVoices((v) => v.dropAtMs !== null && v.gain === 0);
    afterSubmit?.();
  }

  /** Upload what the voice's pass reads. Returns the gain the block ends on. */
  private writeVoice(queue: GPUQueue, v: Voice, sampleRate: number, startFrame: number, frames: number): number {
    // The frame patches zoom_params into the shared uniform buffer slot by slot, so a pass that
    // runs between frames would see whichever slot came last. Each voice has its own copy.
    const source = this.host.uniforms();
    const uniforms = this.uniformScratch?.length === source.length
      ? this.uniformScratch
      : (this.uniformScratch = new Float32Array(source.length));
    uniforms.set(source);
    uniforms.set(v.params, ZOOM_PARAMS_OFFSET);
    queue.writeBuffer(v.uniformBuf, 0, uniforms);
    queue.writeBuffer(v.paramsBuf, 0, new Uint32Array([sampleRate, frames, startFrame % 2 ** 32, v.fresh ? 1 : 0]));
    const gainEnd = fadeValue(v.fade, startFrame + frames) * v.level;
    queue.writeBuffer(v.mixParamsBuf, 0, new Float32Array([v.gain, gainEnd, frames, 0]));
    return gainEnd;
  }

  private group0For(device: GPUDevice, v: Voice): GPUBindGroup {
    const { key } = this.host.group0();
    if (!v.group0 || v.group0Key !== key) {
      v.group0 = this.host.createGroup0(device, v.uniformBuf);
      v.group0Key = key;
    }
    return v.group0;
  }

  /** Sample how long audio work sits in the queue; one probe at a time. */
  private watchLatency(device: GPUDevice): void {
    if (this.latencyPending) return;
    this.latencyPending = true;
    const { stats } = this;
    const from = performance.now();
    device.queue.onSubmittedWorkDone().then(
      () => { stats.maxGpuLatencyMs = Math.max(stats.maxGpuLatencyMs, performance.now() - from); },
      () => undefined,
    ).finally(() => { this.latencyPending = false; });
  }
}
