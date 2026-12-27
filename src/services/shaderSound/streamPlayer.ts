/**
 * streamPlayer.ts — what the AudioWorklet does with the shader-audio channel (#1949).
 *
 * Kept apart from the processor so that it can be tested without an audio thread. The rule is
 * that the output never steps: every start fades in, and every stop, planned or not, ramps out.
 *
 *   waiting ──lead restored──▶ playing ──ran dry──▶ waiting
 *
 * While waiting nothing is read, so the stream resumes where it stopped and the channel counts
 * one underrun per gap. process() runs on the audio thread: it must not allocate or block.
 */

import type { AudioChannelReader } from '../../renderer/audioChannel/channel';
import { AUDIO_LEAD_MS } from '../../renderer/webgpu/audioOutScheduler';

/** Buffered before playing. Below the scheduler's lead, whose last blocks may still be on the GPU. */
export const RESUME_LEAD_MS = AUDIO_LEAD_MS * 0.75;
export const FADE_IN_MS = 10;
/** Fade over real samples when the user turns the sound off. */
export const STOP_FADE_MS = 20;
/** Ran dry: there are no samples left to fade, so the last one is ramped to zero. */
export const DRY_RAMP_MS = 5;

export class StreamPlayer {
  private reader: AudioChannelReader | null = null;
  /** A newer stream: used once the current one is drained. */
  private next: AudioChannelReader | null = null;
  private playing = false;
  private stopping = false;
  private gain = 0;
  /** The dry ramp still to add: the samples it started from and its level, 1 → 0. */
  private rampLeft = 0;
  private rampRight = 0;
  private ramp = 0;
  private lastLeft = 0;
  private lastRight = 0;
  private readonly resumeFrames: number;
  private readonly fadeInStep: number;
  private readonly stopStep: number;
  private readonly rampStep: number;

  constructor(sampleRate: number) {
    const frames = (ms: number) => Math.max(1, Math.round((ms / 1000) * sampleRate));
    this.resumeFrames = frames(RESUME_LEAD_MS);
    this.fadeInStep = 1 / frames(FADE_IN_MS);
    this.stopStep = 1 / frames(STOP_FADE_MS);
    this.rampStep = 1 / frames(DRY_RAMP_MS);
  }

  /** Play this stream after what the current one still holds. */
  connect(reader: AudioChannelReader): void {
    this.next?.close();
    this.next = reader;
  }

  /** Fade out for good; process() returns false once it is silent. */
  stop(): void {
    this.stopping = true;
  }

  close(): void {
    this.reader?.close();
    this.next?.close();
    this.reader = null;
    this.next = null;
    this.playing = false;
  }

  /** Fill one block. False when stopped and silent: there will be no more output. */
  process(left: Float32Array, right: Float32Array): boolean {
    if (!this.playing) this.tryStart(left, right);

    let count = 0;
    if (this.playing && this.reader) {
      count = this.reader.read(left, right);
      for (let i = 0; i < count; i++) {
        this.gain = this.stopping
          ? Math.max(0, this.gain - this.stopStep)
          : Math.min(1, this.gain + this.fadeInStep);
        left[i] = (left[i] ?? 0) * this.gain;
        right[i] = (right[i] ?? 0) * this.gain;
      }
      this.addRamp(left, right, 0, count);
      if (count > 0) {
        this.lastLeft = left[count - 1] ?? 0;
        this.lastRight = right[count - 1] ?? 0;
      }
      if (count < left.length) {
        this.playing = false;
        this.gain = 0;
        this.rampLeft = this.lastLeft;
        this.rampRight = this.lastRight;
        this.ramp = 1;
      } else if (this.stopping && this.gain === 0) {
        this.playing = false;
      }
    } else {
      left.fill(0);
      right.fill(0);
    }
    this.addRamp(left, right, count, left.length);
    return !(this.stopping && !this.playing && this.ramp === 0);
  }

  private tryStart(left: Float32Array, right: Float32Array): void {
    if (this.stopping) return;
    if (this.next) {
      this.reader?.close();
      this.reader = this.next;
      this.next = null;
    }
    if (!this.reader) return;
    const ready = this.reader.available();
    if (ready >= this.resumeFrames) {
      this.playing = true;
      this.gain = 0;
    } else if (ready > 0 && this.reader.ended()) {
      // The late end of a fade-out: too short to be anything but a blip after the silence, now or
      // before the next sound. Used up unheard, so that the stream position stays right.
      this.reader.read(left, right);
    }
  }

  private addRamp(left: Float32Array, right: Float32Array, from: number, to: number): void {
    for (let i = from; i < to && this.ramp > 0; i++) {
      this.ramp = Math.max(0, this.ramp - this.rampStep);
      left[i] = (left[i] ?? 0) + this.rampLeft * this.ramp;
      right[i] = (right[i] ?? 0) + this.rampRight * this.ramp;
    }
  }
}
