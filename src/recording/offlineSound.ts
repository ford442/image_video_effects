/**
 * offlineSound.ts — which samples belong to which frame of an offline render, and what is made of
 * them (#1952): the export's sound track, the signal for audio-reactive shaders, and WAV files.
 */

import {
  OFFLINE_AUDIO_FFT_SIZE,
  OfflineAudioAnalyser,
  type AudioFrameFeatures,
  type StereoAudio,
} from '../services/offlineAudio';
import { OFFLINE_SOUND_RATE } from './offlineExportPlan';

/**
 * Samples before frame `n`. Rounded from the total each time, so a frame may be a sample longer
 * than the next (29.97 fps) but the error never adds up.
 */
export function samplesBeforeFrame(frame: number, fps: number, sampleRate = OFFLINE_SOUND_RATE): number {
  return Math.round((frame / fps) * sampleRate);
}

/** Unity up to 0.8, then bent so that no sum reaches full scale. */
const KNEE = 0.8;
export function softLimit(x: number): number {
  const over = Math.abs(x) - KNEE;
  return over <= 0 ? x : Math.sign(x) * (KNEE + (1 - KNEE) * Math.tanh(over / (1 - KNEE)));
}

export interface OfflineSoundOptions {
  fps: number;
  /** Frames in the whole render. */
  totalFrames: number;
  /** Timeline position of frame 0, which is also where the soundtrack starts. */
  startSec: number;
  /** Decoded at OFFLINE_SOUND_RATE. It drives the shaders in any case. */
  soundtrack: StereoAudio | null;
  /** Put the soundtrack into the file too. */
  mixSoundtrack: boolean;
}

export class OfflineSound {
  readonly totalSamples: number;
  private readonly analyser: OfflineAudioAnalyser;
  /** The shaders' latest samples, mono, by stream position modulo its length. */
  private readonly history: Float32Array;
  private generated = 0;
  /** Samples of the frame added last. */
  private lastFrames = 0;
  private readonly soundtrackStart: number;

  constructor(private readonly options: OfflineSoundOptions) {
    const { fps, totalFrames, startSec, soundtrack } = options;
    this.totalSamples = samplesBeforeFrame(totalFrames, fps);
    this.soundtrackStart = Math.round(startSec * OFFLINE_SOUND_RATE);
    this.history = new Float32Array(OFFLINE_AUDIO_FFT_SIZE);
    const sampleAt = (i: number) => {
      // The soundtrack is read up to the frame's start, as without shader sound. The shaders'
      // sound is read up to the frame's end, so that the picture answers a sound it starts with.
      const at = i + this.soundtrackStart;
      const track = soundtrack ? ((soundtrack.left[at] ?? 0) + (soundtrack.right[at] ?? 0)) / 2 : 0;
      const own = i + this.lastFrames;
      return track + (own >= 0 && own < this.generated ? this.history[own % this.history.length] ?? 0 : 0);
    };
    this.analyser = new OfflineAudioAnalyser({ sampleRate: OFFLINE_SOUND_RATE, sampleAt }, fps);
  }

  /** The stretch to generate for frame `n`. */
  request(n: number): { sampleRate: number; startFrame: number; frames: number } {
    const startFrame = samplesBeforeFrame(n, this.options.fps);
    return { sampleRate: OFFLINE_SOUND_RATE, startFrame, frames: samplesBeforeFrame(n + 1, this.options.fps) - startFrame };
  }

  /**
   * Take the shaders' samples of the next frame (interleaved stereo). Returns the file's samples
   * for it; `features(n)` then includes them.
   */
  add(shader: Float32Array<ArrayBuffer>): Float32Array<ArrayBuffer> {
    const { soundtrack, mixSoundtrack } = this.options;
    const frames = shader.length / 2;
    const out = soundtrack && mixSoundtrack ? new Float32Array(shader.length) : shader;
    for (let i = 0; i < frames; i++) {
      const left = shader[i * 2] ?? 0;
      const right = shader[i * 2 + 1] ?? 0;
      const at = this.generated + i;
      this.history[at % this.history.length] = (left + right) / 2;
      if (out !== shader) {
        out[i * 2] = softLimit(left + (soundtrack?.left[this.soundtrackStart + at] ?? 0));
        out[i * 2 + 1] = softLimit(right + (soundtrack?.right[this.soundtrackStart + at] ?? 0));
      }
    }
    this.generated += frames;
    this.lastFrames = frames;
    return out;
  }

  /** What the audio-reactive shaders get in frame `n`; frames in order. */
  features(n: number): AudioFrameFeatures {
    return this.analyser.at(n);
  }
}

const WAV_HEADER_BYTES = 56;

/** Header of a stereo 32-bit float WAV with `frames` samples per channel. */
export function wavHeader(frames: number, sampleRate: number): ArrayBuffer {
  const dataBytes = frames * 8;
  if (dataBytes + WAV_HEADER_BYTES > 0xffffffff) throw new RangeError('a WAV file cannot hold more than 4 GiB');
  const view = new DataView(new ArrayBuffer(WAV_HEADER_BYTES));
  const text = (at: number, s: string) => [...s].forEach((c, i) => view.setUint8(at + i, c.charCodeAt(0)));
  text(0, 'RIFF');
  view.setUint32(4, WAV_HEADER_BYTES - 8 + dataBytes, true);
  text(8, 'WAVEfmt ');
  view.setUint32(16, 16, true);
  view.setUint16(20, 3, true); // IEEE float
  view.setUint16(22, 2, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * 8, true);
  view.setUint16(32, 8, true);
  view.setUint16(34, 32, true);
  text(36, 'fact'); // required for formats other than integer PCM
  view.setUint32(40, 4, true);
  view.setUint32(44, frames, true);
  text(48, 'data');
  view.setUint32(52, dataBytes, true);
  return view.buffer;
}

/** The sound alone, written as it is generated: to a file, or kept for a Blob. */
export class WavWriter {
  private readonly parts: ArrayBuffer[] = [];

  constructor(totalSamples: number, private readonly stream: FileSystemWritableFileStream | null) {
    this.parts.push(wavHeader(totalSamples, OFFLINE_SOUND_RATE));
  }

  async add(samples: Float32Array<ArrayBuffer>): Promise<void> {
    this.parts.push(samples.buffer);
    if (!this.stream) return;
    for (const part of this.parts.splice(0)) await this.stream.write(part);
  }

  /** Null when it went to the file. */
  finish(): Blob | null {
    return this.stream ? null : new Blob(this.parts, { type: 'audio/wav' });
  }
}
