/**
 * offlineAudioOut.ts — shader sound for an offline render (#1952): the samples of one video
 * frame, no more and no fewer, awaited.
 *
 * The voices, fades and mix are AudioOut's. What differs is who asks: no timer and no lead, but
 * the job, frame by frame, with the stream position it derived from the frame index. Fades run on
 * the job's stepped clock, so a render does not depend on how long it took.
 */

import { AudioOut, type AudioOutConsumer, type AudioOutHost } from './audioOutPass';
import { sanitizeSamples } from './audioReadback';
import type { ShaderSlot } from './webgpuConstants';

const FRAME_BYTES = 8;

export class OfflineAudioOut {
  private readonly out: AudioOut;
  private staging: GPUBuffer | null = null;
  /** Stream position staging starts at. */
  private base = 0;

  constructor(private readonly host: AudioOutHost, readonly sampleRate: number, nowMs: () => number) {
    this.out = new AudioOut(host, nowMs);
    const consumer: AudioOutConsumer = {
      sampleRate,
      playedFrames: () => 0,
      encodeBlock: (encoder, mix, block) => {
        if (!this.staging) throw new Error('no offline audio staging buffer');
        encoder.copyBufferToBuffer(mix, 0, this.staging, (block.startFrame - this.base) * FRAME_BYTES, block.frames * FRAME_BYTES);
      },
    };
    this.out.setConsumer(consumer);
  }

  /**
   * Interleaved stereo for [startFrame, startFrame + frames). `slots` holds this frame's modulated
   * values. Calls must follow each other without a gap: the shaders' state is where the last ended.
   */
  async generate(slots: readonly ShaderSlot[], startFrame: number, frames: number): Promise<Float32Array<ArrayBuffer>> {
    const samples = new Float32Array(frames * 2);
    const device = this.host.device();
    if (!device) throw new Error('the GPU device is gone');
    if (frames === 0) return samples;
    const bytes = frames * FRAME_BYTES;
    const staging = device.createBuffer({
      label: 'offlineAudioStaging',
      size: bytes,
      usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST,
    });
    this.staging = staging;
    this.base = startFrame;
    try {
      // Silence needs no GPU work and no readback. New buffers are zeroed, as is a silent rest.
      if (this.out.generate(slots, startFrame, frames)) {
        await staging.mapAsync(GPUMapMode.READ, 0, bytes);
        sanitizeSamples(new Float32Array(staging.getMappedRange(0, bytes)), samples);
        staging.unmap();
      }
      return samples;
    } finally {
      this.staging = null;
      staging.destroy();
    }
  }

  release(): void {
    this.out.setConsumer(null);
  }
}
