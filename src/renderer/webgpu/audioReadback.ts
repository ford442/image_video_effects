/**
 * audioReadback.ts — GPU readback of finished shader-audio blocks (#1948).
 *
 * The AudioOutConsumer of the app: copies each block into a free MAP_READ staging buffer, maps
 * it without anyone waiting, cleans the samples and hands them to the audio thread's channel in
 * the order they were generated. Same shape as the timestamp ring in WebGPUTiming.ts.
 *
 * AudioOut's own device-loss and last-slot release ends up in release(): idle buffers go at
 * once, blocks still on the GPU are delivered (the end of a fade-out) or, on a dead device,
 * come back rejected; either way their buffer is destroyed then.
 */

import type { AudioChannelKind, AudioChannelWriter } from '../audioChannel/channel';
import { AUDIO_MAX_BLOCK_FRAMES } from './audioOut';
import type { AudioOutBlock, AudioOutConsumer } from './audioOutPass';

/** Blocks that may be on their way at once: the whole lead at 48 kHz (8) with room for 96 kHz. */
export const AUDIO_STAGING_DEPTH = 16;
/**
 * Six slots at full scale sum to 6. Up to here a sample is an over-loud mix and is clamped;
 * beyond it is garbage, which clamping would turn into full-scale noise, so it becomes silence.
 */
export const AUDIO_SANE_PEAK = 8;

const SAMPLE_BYTES = 8;
const STAGING_BYTES = AUDIO_MAX_BLOCK_FRAMES * SAMPLE_BYTES;

export interface AudioTransportStatus {
  channel: AudioChannelKind;
  sampleRate: number;
  /** Delivered to the player and not yet played. `leadMs` also counts blocks still on the GPU. */
  bufferedMs: number;
  /** Times the player ran dry while blocks were still expected. */
  underruns: number;
  /** Blocks whose readback failed; silence was played in their place. */
  droppedBlocks: number;
  /** NaN, infinite or out-of-range samples that were replaced. */
  replacedSamples: number;
}

/** Copy `from` to `to` with nothing a speaker should not get; returns how many samples changed. */
export function sanitizeSamples(from: Float32Array, to: Float32Array): number {
  let replaced = 0;
  for (let i = 0; i < from.length; i++) {
    const x = from[i] ?? 0;
    if (x >= -1 && x <= 1) {
      to[i] = x;
      continue;
    }
    replaced++;
    // NaN fails the comparison too.
    to[i] = Math.abs(x) <= AUDIO_SANE_PEAK ? Math.sign(x) : 0;
  }
  return replaced;
}

interface Slot {
  buffer: GPUBuffer;
  samples: Float32Array;
  /** 'free' → 'pending' (submitted, being mapped) → 'ready' (copied out, unmapped) → 'free'. */
  state: 'free' | 'pending' | 'ready';
  length: number;
}

export class AudioReadback implements AudioOutConsumer {
  private slots: Slot[] = [];
  /** Submitted blocks in startFrame order; only the head may be delivered. */
  private readonly queue: Slot[] = [];
  private droppedBlocks = 0;
  private replacedSamples = 0;
  private released = false;
  /** Something was written since the last end(). */
  private flowing = false;
  private closed = false;

  constructor(
    readonly sampleRate: number,
    private readonly writer: AudioChannelWriter,
    private readonly device: () => GPUDevice | null,
  ) {}

  playedFrames(): number {
    return this.writer.playedFrames();
  }

  /** False while every staging buffer is in use; AudioOut counts that and asks again next tick. */
  ready(): boolean {
    this.deliver(); // blocks held back by a full channel
    return !this.closed && this.freeSlot() !== null;
  }

  encodeBlock(encoder: GPUCommandEncoder, mix: GPUBuffer, block: AudioOutBlock): () => void {
    const slot = this.freeSlot();
    if (!slot) throw new Error('no free audio staging buffer');
    const bytes = block.frames * SAMPLE_BYTES;
    encoder.copyBufferToBuffer(mix, 0, slot.buffer, 0, bytes);
    // Taken only once the submit went through: a failed one must not leak the buffer.
    return () => {
      slot.state = 'pending';
      slot.length = block.frames * 2;
      this.released = false;
      this.queue.push(slot);
      void this.readBack(slot, bytes);
    };
  }

  /** AudioOut let go of its GPU resources; it may come back with a later block. */
  release(): void {
    for (const slot of this.slots) if (slot.state === 'free') slot.buffer.destroy();
    this.slots = [];
    this.released = true;
    this.deliver();
  }

  /** End the stream. Blocks still on the GPU are discarded. */
  close(): void {
    if (this.closed) return;
    this.closed = true;
    this.release();
    this.writer.close();
  }

  getStatus(): AudioTransportStatus {
    return {
      channel: this.writer.kind,
      sampleRate: this.sampleRate,
      bufferedMs: (this.writer.bufferedFrames() / this.sampleRate) * 1000,
      underruns: this.writer.underruns(),
      droppedBlocks: this.droppedBlocks,
      replacedSamples: this.replacedSamples,
    };
  }

  private freeSlot(): Slot | null {
    const free = this.slots.find((s) => s.state === 'free');
    if (free) return free;
    const device = this.device();
    if (!device || this.slots.length >= AUDIO_STAGING_DEPTH) return null;
    const slot: Slot = {
      buffer: device.createBuffer({
        label: `audioStaging-${this.slots.length}`,
        size: STAGING_BYTES,
        usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST,
      }),
      samples: new Float32Array(AUDIO_MAX_BLOCK_FRAMES * 2),
      state: 'free',
      length: 0,
    };
    this.slots.push(slot);
    return slot;
  }

  /** Never rejects and never awaited: the frame and the audio tick go on meanwhile. */
  private async readBack(slot: Slot, bytes: number): Promise<void> {
    try {
      await slot.buffer.mapAsync(GPUMapMode.READ, 0, bytes);
      this.replacedSamples += sanitizeSamples(new Float32Array(slot.buffer.getMappedRange(0, bytes)), slot.samples);
      slot.buffer.unmap();
    } catch {
      // Lost device or destroyed buffer. Silence keeps the stream position in step with startFrame.
      slot.samples.fill(0);
      if (!this.closed) this.droppedBlocks++;
    }
    slot.state = 'ready';
    this.deliver();
  }

  private deliver(): void {
    for (let slot = this.queue[0]; slot?.state === 'ready'; slot = this.queue[0]) {
      if (!this.closed && !this.writer.write(slot.samples.subarray(0, slot.length))) return;
      this.queue.shift();
      this.flowing = true;
      slot.state = 'free';
      if (!this.slots.includes(slot)) slot.buffer.destroy(); // released while in flight
    }
    if (this.released && this.flowing && !this.closed && this.queue.length === 0) {
      this.flowing = false;
      this.writer.end();
    }
  }
}
