/**
 * soundCapture.worklet.ts — hands shader sound to a recording, sample by sample (#1952).
 * A file of its own in the build, like shaderSound.worklet.ts.
 */

import { CAPTURE_CHUNK_FRAMES, SOUND_CAPTURE_PROCESSOR, type CapturedChunk } from './workletMessages';

// AudioWorkletGlobalScope is not in TypeScript's DOM lib.
declare const currentFrame: number;
declare class AudioWorkletProcessor {
  readonly port: MessagePort;
}
declare function registerProcessor(name: string, processor: new () => AudioWorkletProcessor): void;

class SoundCaptureProcessor extends AudioWorkletProcessor {
  private samples = new Float32Array(CAPTURE_CHUNK_FRAMES * 2);
  private filled = 0;
  private done = false;

  constructor() {
    super();
    this.port.onmessage = () => { this.done = true; };
  }

  process(inputs: Float32Array[][]): boolean {
    const [left, right] = inputs[0] ?? [];
    // Without a connected source there is no channel at all: that is silence too.
    const frames = left?.length ?? 128;
    for (let i = 0; i < frames; i++) {
      this.samples[this.filled * 2] = left?.[i] ?? 0;
      this.samples[this.filled * 2 + 1] = right?.[i] ?? 0;
      if (++this.filled < CAPTURE_CHUNK_FRAMES) continue;
      const chunk: CapturedChunk = { samples: this.samples, endFrame: currentFrame + i + 1 };
      this.port.postMessage(chunk, { transfer: [this.samples.buffer] });
      this.samples = new Float32Array(CAPTURE_CHUNK_FRAMES * 2);
      this.filled = 0;
    }
    return !this.done;
  }
}

registerProcessor(SOUND_CAPTURE_PROCESSOR, SoundCaptureProcessor);
