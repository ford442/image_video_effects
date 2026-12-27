/**
 * port.ts — shader audio over a MessagePort, for pages without shared memory (Safari, hosts
 * without the isolation headers).
 *
 * Each block travels in its own ArrayBuffer, transferred to the player and transferred back once
 * it was played. The returned message carries the played position, so the producer's demand
 * signal moves one block (about 10 ms) at a time. Buffers are reused; after the first lead's
 * worth, steady state allocates no sample memory. read() posts one message per finished block.
 */

import { AUDIO_CHANNELS, AUDIO_RING_FRAMES, type AudioChannelReader, type AudioChannelWriter } from './channel';

/** producer → player. No buffer: the stream ended. */
interface BlockMessage {
  buffer?: ArrayBuffer;
  frames: number;
}

/** player → producer. No buffer: only the counters changed. */
interface ReturnMessage {
  buffer?: ArrayBuffer;
  played: number;
  underruns: number;
}

export class AudioPortWriter implements AudioChannelWriter {
  readonly kind = 'port' as const;
  private readonly pool: ArrayBuffer[] = [];
  private written = 0;
  private played = 0;
  private underrunCount = 0;

  /** `onProgress` runs whenever the player reports back; its messages arrive even in a hidden tab. */
  constructor(private readonly port: MessagePort, onProgress?: () => void) {
    port.onmessage = ({ data }: MessageEvent<ReturnMessage>) => {
      this.played = data.played;
      this.underrunCount = data.underruns;
      if (data.buffer) this.pool.push(data.buffer);
      onProgress?.();
    };
  }

  playedFrames(): number {
    return this.played;
  }

  bufferedFrames(): number {
    return this.written - this.played;
  }

  underruns(): number {
    return this.underrunCount;
  }

  write(samples: Float32Array): boolean {
    const frames = samples.length / AUDIO_CHANNELS;
    if (frames > AUDIO_RING_FRAMES - this.bufferedFrames()) return false;
    let buffer = this.pool.pop();
    if (!buffer || buffer.byteLength < samples.byteLength) buffer = new ArrayBuffer(samples.byteLength);
    new Float32Array(buffer).set(samples);
    this.port.postMessage({ buffer, frames } satisfies BlockMessage, [buffer]);
    this.written += frames;
    return true;
  }

  end(): void {
    this.port.postMessage({ frames: 0 } satisfies BlockMessage);
  }

  close(): void {
    this.end();
    this.port.onmessage = null;
    this.port.close();
    this.pool.length = 0;
  }
}

export class AudioPortReader implements AudioChannelReader {
  readonly kind = 'port' as const;
  private readonly queue: Array<{ samples: Float32Array<ArrayBuffer>; frames: number }> = [];
  /** Frames of queue[0] already read. */
  private offset = 0;
  private queued = 0;
  private played = 0;
  private underrunCount = 0;
  private flowing = false;
  private endReached = true;

  constructor(private readonly port: MessagePort) {
    port.onmessage = ({ data }: MessageEvent<BlockMessage>) => {
      this.endReached = !data.buffer;
      if (!data.buffer) return;
      this.queue.push({ samples: new Float32Array(data.buffer), frames: data.frames });
      this.queued += data.frames;
    };
  }

  available(): number {
    return this.queued;
  }

  underruns(): number {
    return this.underrunCount;
  }

  ended(): boolean {
    return this.endReached;
  }

  read(left: Float32Array, right: Float32Array): number {
    let count = 0;
    while (count < left.length) {
      const block = this.queue[0];
      if (!block) break;
      const n = Math.min(left.length - count, block.frames - this.offset);
      for (let i = 0; i < n; i++) {
        const at = (this.offset + i) * AUDIO_CHANNELS;
        left[count + i] = block.samples[at] ?? 0;
        right[count + i] = block.samples[at + 1] ?? 0;
      }
      count += n;
      this.offset += n;
      this.queued -= n;
      this.played += n;
      if (this.offset < block.frames) break;
      this.queue.shift();
      this.offset = 0;
      this.report(block.samples.buffer);
    }
    if (count > 0) this.flowing = true;
    if (count < left.length) {
      left.fill(0, count);
      right.fill(0, count);
      if (this.flowing && !this.endReached) {
        this.underrunCount++;
        this.report();
      }
      this.flowing = false; // one underrun per gap, however long
    }
    return count;
  }

  close(): void {
    this.port.onmessage = null;
    this.port.close();
    this.queue.length = 0;
    this.queued = 0;
    this.offset = 0;
  }

  private report(buffer?: ArrayBuffer): void {
    const message: ReturnMessage = { buffer, played: this.played, underruns: this.underrunCount };
    this.port.postMessage(message, buffer ? [buffer] : []);
  }
}
