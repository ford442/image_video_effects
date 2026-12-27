/**
 * audioOutScheduler.ts
 *
 * When to generate shader-audio blocks (#1947), and how loud each voice is over a block. Pure
 * arithmetic, no GPU: audioOutPass.ts asks it on every tick.
 *
 * Audio does not follow the frame loop. The question on each tick is "how far ahead of playback
 * are we?", and the answer is the number of blocks that restores the lead.
 */

import { crossfadeMix } from '../../utils/transitionMath';

export interface AudioScheduleOptions {
  /** Samples per block. */
  blockFrames: number;
  /** How far ahead of playback to stay; has to cover the longest normal frame. */
  leadMs: number;
  /** Catch-up limit: a late tick must not flood the queue the frame also uses. */
  maxBlocksPerTick: number;
}

/** Starting values, to be tuned on real hardware. */
export const AUDIO_LEAD_MS = 80;
export const AUDIO_MAX_BLOCKS_PER_TICK = 4;
/** Ticks come this often: about one block at 48 kHz. */
export const AUDIO_TICK_MS = 10;
/** This many ticks in a row spaced wider than the lead: the host cannot keep up, stay silent. */
export const AUDIO_STARVED_TICKS = 2;

export interface AudioTickPlan {
  /** Blocks to generate now, in order from `nextFrame`. */
  blocks: number;
  /** Frames `nextFrame` jumped forward because playback had already passed it. */
  skipped: number;
}

/**
 * Tracks the next block's first frame. It moves only forward:
 * `advance()` after a block was submitted, or a skip after a stall.
 */
export class AudioBlockScheduler {
  private next: number;
  private lastTickMs: number | null = null;
  private lateTicks = 0;

  constructor(
    readonly sampleRate: number,
    startFrame: number,
    private readonly options: AudioScheduleOptions,
  ) {
    this.next = Math.max(0, Math.floor(startFrame));
  }

  /** First frame of the next block (not wrapped to u32). */
  get nextFrame(): number {
    return this.next;
  }

  get leadFrames(): number {
    return Math.ceil((this.options.leadMs / 1000) * this.sampleRate);
  }

  /** Ticks are too far apart to keep sound going (a throttled hidden tab). */
  get starved(): boolean {
    return this.lateTicks >= AUDIO_STARVED_TICKS;
  }

  /**
   * What to do now that playback has reached `playedFrames`. A paused consumer stops moving, so
   * the lead fills up once and nothing more is generated.
   */
  plan(playedFrames: number, nowMs: number): AudioTickPlan {
    const idle = { blocks: 0, skipped: 0 };
    const late = this.lastTickMs !== null && nowMs - this.lastTickMs > this.options.leadMs;
    this.lastTickMs = nowMs;
    this.lateTicks = late ? this.lateTicks + 1 : 0;
    if (!Number.isFinite(playedFrames)) return idle;
    // A burst once a second would be a stutter; let the lead run out once instead.
    if (this.starved) return idle;

    const { blockFrames, maxBlocksPerTick } = this.options;
    let skipped = 0;
    if (this.next < playedFrames) {
      // Those samples are already late. Resume half a lead ahead, so that the first new block
      // still has time to get through the GPU.
      const resumeAt = playedFrames + this.leadFrames / 2;
      skipped = Math.ceil((resumeAt - this.next) / blockFrames) * blockFrames;
      this.next += skipped;
    }
    const missing = Math.ceil((playedFrames + this.leadFrames - this.next) / blockFrames);
    return { blocks: Math.max(0, Math.min(maxBlocksPerTick, missing)), skipped };
  }

  /** One block was submitted. Offline blocks may be shorter: a video frame ends inside them. */
  advance(frames = this.options.blockFrames): void {
    this.next += frames;
  }

  /** Ticking stopped on purpose; the pause before the next tick is not a stall. */
  suspend(): void {
    this.lastTickMs = null;
    this.lateTicks = 0;
  }
}

/** A fade on the stream's own timeline, on the same curve as the cue's picture dissolve. */
export interface AudioFade {
  from: number;
  to: number;
  startFrame: number;
  frames: number;
}

export function fadeValue(fade: AudioFade, frame: number): number {
  if (fade.frames <= 0 || frame >= fade.startFrame + fade.frames) return fade.to;
  const progress = (frame - fade.startFrame) / fade.frames;
  return fade.from + (fade.to - fade.from) * (1 - crossfadeMix(progress));
}
