/**
 * shaderSound.worklet.ts — the AudioWorkletProcessor for shader sound (#1949).
 *
 * A file of its own in the build (`?worker&url` in shaderSoundPlayer.ts), with its imports
 * bundled in: a worklet has neither fetch nor dynamic import. Logic is in streamPlayer.ts.
 */

import type { AudioChannelEnd } from '../../renderer/audioChannel/channel';
import { createAudioChannelReader } from '../../renderer/audioChannel/transports';
import { SHADER_SOUND_PROCESSOR, type ToWorklet } from './workletMessages';
import { StreamPlayer } from './streamPlayer';

// AudioWorkletGlobalScope is not in TypeScript's DOM lib.
declare const sampleRate: number;
declare class AudioWorkletProcessor {
  readonly port: MessagePort;
}
declare function registerProcessor(name: string, processor: new () => AudioWorkletProcessor): void;

class ShaderSoundProcessor extends AudioWorkletProcessor {
  private readonly player = new StreamPlayer(sampleRate);
  private done = false;

  constructor() {
    super();
    this.port.onmessage = ({ data }: MessageEvent<ToWorklet>) => {
      if (data.type === 'connect') this.connect(data.end);
      else this.player.stop();
    };
  }

  private connect(end: AudioChannelEnd): void {
    this.player.connect(createAudioChannelReader(end));
  }

  process(_inputs: Float32Array[][], outputs: Float32Array[][]): boolean {
    const left = outputs[0]?.[0];
    const right = outputs[0]?.[1];
    if (this.done || !left || !right) return !this.done;
    if (this.player.process(left, right)) return true;
    this.done = true;
    this.player.close();
    this.port.postMessage('stopped');
    return false;
  }
}

registerProcessor(SHADER_SOUND_PROCESSOR, ShaderSoundProcessor);
