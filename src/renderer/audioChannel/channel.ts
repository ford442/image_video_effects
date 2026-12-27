/**
 * channel.ts — the shader-audio sample channel (#1948): renderer thread → audio thread.
 *
 * One producer (AudioReadback, next to the GPUDevice: the render worker, or the page with
 * `?renderer=main`) and one player (the AudioWorklet, #1949). Two transports, one interface:
 *
 *   'sab'   ring.ts  interleaved stereo f32 in a SharedArrayBuffer (cross-origin isolated)
 *   'port'  port.ts  transferred, pooled ArrayBuffers over a MessagePort (everywhere else)
 *
 * The page only creates the channel and hands out its two ends; samples never pass through it
 * (with `?renderer=main` the page is the producer). A channel is one stream: every start, and
 * every new renderer after a device loss, gets a new one whose position begins at 0.
 *
 * This file is in the page's main bundle; the transports are not. Keep it free of imports.
 */

/** One end of a channel, as posted to the render worker or the worklet. */
export type AudioChannelEnd =
  | { kind: 'sab'; buffer: SharedArrayBuffer }
  | { kind: 'port'; port: MessagePort };

export type AudioChannelKind = AudioChannelEnd['kind'];

export const AUDIO_CHANNELS = 2;
/** Power of two, so that the ring's cursors may wrap. Over twice the 80 ms lead at 192 kHz. */
export const AUDIO_RING_FRAMES = 32_768;
export const AUDIO_RING_HEADER_BYTES = 64;

export interface AudioChannelWriter {
  readonly kind: AudioChannelKind;
  /** Frames the player has consumed: the scheduler's demand signal. Stands still when paused or dry. */
  playedFrames(): number;
  /** Frames delivered but not yet consumed. */
  bufferedFrames(): number;
  /** Times the player ran dry in the middle of the stream. */
  underruns(): number;
  /** Append interleaved stereo samples; false (and nothing written) when there is no room. */
  write(samples: Float32Array): boolean;
  /** Nothing follows for now: running dry from here on is not an underrun. The next write resumes. */
  end(): void;
  close(): void;
}

export interface AudioChannelReader {
  readonly kind: AudioChannelKind;
  /** Frames ready to be read. */
  available(): number;
  /** Fill both channels, padding with silence; returns the frames that were real. Never blocks. */
  read(left: Float32Array, right: Float32Array): number;
  underruns(): number;
  /** Nothing follows what is buffered now; a later write resumes the stream. */
  ended(): boolean;
  close(): void;
}

/** What the page's player gives the renderer; RendererManager calls `connect` for every new stream. */
export interface AudioOutSink {
  /** The AudioContext's real rate. */
  readonly sampleRate: number;
  /** Drain what the previous channel still holds, then read from this one. */
  connect(end: AudioChannelEnd): void;
}

/** Create a channel: the producer's end and the player's. `shared` needs isolation on both sides. */
export function createAudioChannel(shared: boolean): { producer: AudioChannelEnd; player: AudioChannelEnd } {
  if (shared) {
    const buffer = new SharedArrayBuffer(AUDIO_RING_HEADER_BYTES + AUDIO_RING_FRAMES * AUDIO_CHANNELS * 4);
    return { producer: { kind: 'sab', buffer }, player: { kind: 'sab', buffer } };
  }
  const { port1, port2 } = new MessageChannel();
  return { producer: { kind: 'port', port: port1 }, player: { kind: 'port', port: port2 } };
}

/** Discard an end nobody will use. */
export function closeAudioChannelEnd(end: AudioChannelEnd): void {
  if (end.kind === 'port') end.port.close();
}
