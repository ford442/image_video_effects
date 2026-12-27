/**
 * ring.ts — shader audio through shared memory: a single-producer, single-consumer ring.
 *
 * Layout (bytes):
 *   0    Int32 header[16]:  0 write cursor   1 read cursor   2 underruns   3 ended (0/1)
 *   64   Float32 samples[frames × 2], interleaved stereo; `frames` is a power of two
 *
 * Cursors count frames and wrap at 2^32 (a day at 48 kHz), so they are only ever compared by
 * their difference. Each has one writer: the producer publishes the write cursor after the
 * samples, the player the read cursor after it copied them out. A zeroed buffer is an empty ring.
 */

import {
  AUDIO_CHANNELS,
  AUDIO_RING_HEADER_BYTES,
  type AudioChannelReader,
  type AudioChannelWriter,
} from './channel';

const H_WRITE = 0;
const H_READ = 1;
const H_UNDERRUNS = 2;
const H_ENDED = 3;

function views(buffer: SharedArrayBuffer): { header: Int32Array; samples: Float32Array; frames: number } {
  const samples = new Float32Array(buffer, AUDIO_RING_HEADER_BYTES);
  const frames = samples.length / AUDIO_CHANNELS;
  if (frames < 1 || (frames & (frames - 1)) !== 0) throw new Error(`audio ring: ${frames} frames is not a power of two`);
  return { header: new Int32Array(buffer, 0, 16), samples, frames };
}

export class AudioRingWriter implements AudioChannelWriter {
  readonly kind = 'sab' as const;
  private readonly header: Int32Array;
  private readonly samples: Float32Array;
  private readonly frames: number;
  private played = 0;
  private lastRead: number;

  constructor(buffer: SharedArrayBuffer) {
    ({ header: this.header, samples: this.samples, frames: this.frames } = views(buffer));
    this.lastRead = Atomics.load(this.header, H_READ);
  }

  playedFrames(): number {
    const read = Atomics.load(this.header, H_READ);
    this.played += (read - this.lastRead) | 0;
    this.lastRead = read;
    return this.played;
  }

  bufferedFrames(): number {
    return (Atomics.load(this.header, H_WRITE) - Atomics.load(this.header, H_READ)) | 0;
  }

  underruns(): number {
    return Atomics.load(this.header, H_UNDERRUNS);
  }

  write(samples: Float32Array): boolean {
    const count = samples.length / AUDIO_CHANNELS;
    if (count > this.frames - this.bufferedFrames()) return false;
    const write = Atomics.load(this.header, H_WRITE);
    const at = write & (this.frames - 1);
    const head = Math.min(count, this.frames - at);
    this.samples.set(samples.subarray(0, head * AUDIO_CHANNELS), at * AUDIO_CHANNELS);
    if (head < count) this.samples.set(samples.subarray(head * AUDIO_CHANNELS), 0);
    // Before the cursor: the player drops the short tail of an ended stream, and must not take
    // the start of a resumed one for that.
    Atomics.store(this.header, H_ENDED, 0);
    Atomics.store(this.header, H_WRITE, (write + count) | 0); // publish after the samples
    return true;
  }

  end(): void {
    Atomics.store(this.header, H_ENDED, 1);
  }

  close(): void {
    this.end();
  }
}

/** Audio thread: no allocation and no waiting in read(). */
export class AudioRingReader implements AudioChannelReader {
  readonly kind = 'sab' as const;
  private readonly header: Int32Array;
  private readonly samples: Float32Array;
  private readonly frames: number;
  private flowing = false;

  constructor(buffer: SharedArrayBuffer) {
    ({ header: this.header, samples: this.samples, frames: this.frames } = views(buffer));
  }

  available(): number {
    return (Atomics.load(this.header, H_WRITE) - Atomics.load(this.header, H_READ)) | 0;
  }

  underruns(): number {
    return Atomics.load(this.header, H_UNDERRUNS);
  }

  read(left: Float32Array, right: Float32Array): number {
    const count = Math.min(left.length, this.available());
    const read = Atomics.load(this.header, H_READ);
    const mask = this.frames - 1;
    for (let i = 0; i < count; i++) {
      const at = ((read + i) & mask) * AUDIO_CHANNELS;
      left[i] = this.samples[at] ?? 0;
      right[i] = this.samples[at + 1] ?? 0;
    }
    if (count > 0) {
      Atomics.store(this.header, H_READ, (read + count) | 0); // free the space after the copy
      this.flowing = true;
    }
    if (count < left.length) {
      left.fill(0, count);
      right.fill(0, count);
      if (this.flowing && Atomics.load(this.header, H_ENDED) === 0) Atomics.add(this.header, H_UNDERRUNS, 1);
      this.flowing = false; // one underrun per gap, however long
    }
    return count;
  }

  ended(): boolean {
    return Atomics.load(this.header, H_ENDED) === 1;
  }

  close(): void {}
}
