/**
 * gpuEncoder.ts — lazy "gpu-encode" chunk (never import statically).
 *
 * Recording 2.0: platform WebCodecs VideoEncoder + webm-muxer. Frames come from
 * a GpuFrameSource (the WebGPU canvas when the swapchain accepts COPY_SRC, or a
 * GPU readback for WASM); no Canvas2D putImageData and no MediaRecorder.
 */

import { ArrayBufferTarget, Muxer } from 'webm-muxer';
import { audioTrackOptions, AudioTrackEncoder, pickAudioEncoderConfig, type PickedAudioEncoder } from './audioTrackEncoder';
import type { LiveSoundCapture } from './liveSound';
import { tagWebmDisplayP3, type WebmColourTag } from './webmColour';

// Offline export (#1401) rides in the same lazy chunk: mp4-muxer is never in the page bundle.
export {
  OfflineEncodeSession,
  OFFLINE_MAX_ENCODE_QUEUE,
  pickOfflineEncoderConfig,
  type OfflineEncodeOptions,
  type PickedOfflineEncoder,
} from './offlineEncoder';
export {
  OfflineRenderCancelled,
  runOfflineRender,
  slotParamsFor,
  type OfflineJobSound,
  type OfflineRenderHost,
  type OfflineRenderJobOptions,
  type OfflineRenderProgress,
  type OfflineRenderResult,
} from './offlineRenderJob';
export { openOfflineVideoSource, type OfflineVideoSource } from './offlineVideoSource';

export interface GpuFrameSource {
  readonly kind: 'canvas' | 'readback' | 'worker';
  /** Snapshot the current output as a VideoFrame at `timestampUs`; null skips the tick. */
  grab(timestampUs: number): VideoFrame | null | Promise<VideoFrame | null>;
}

export interface GpuEncodeOptions {
  width: number;
  height: number;
  fps: number;
  bitrate: number;
  /** Shader sound for an audio track (#1952). The recorder closes it when it stops. */
  sound?: LiveSoundCapture | null;
}

/** WebM-muxable codecs in preference order (avc1 needs an MP4 muxer, so it is not offered). */
export const GPU_ENCODE_CODECS = [
  { codec: 'vp09.00.10.08', muxCodec: 'V_VP9' },
  { codec: 'av01.0.04M.08', muxCodec: 'V_AV1' },
  { codec: 'vp8', muxCodec: 'V_VP8' },
] as const;

export type GpuEncodeCodec = (typeof GPU_ENCODE_CODECS)[number];

const KEYFRAME_INTERVAL_US = 2_000_000;
/** Drop ticks while the encoder is this far behind rather than queueing unbounded frames. */
const MAX_ENCODE_QUEUE = 4;

/** The WebGPU canvas itself; valid once the swapchain was reconfigured with COPY_SRC. */
export function canvasFrameSource(canvas: HTMLCanvasElement): GpuFrameSource {
  return {
    kind: 'canvas',
    grab: (timestamp) => new VideoFrame(canvas, { timestamp, alpha: 'discard' }),
  };
}

/** Render worker (#1314): the worker grabs each presented frame and transfers it. */
export function workerFrameSource(grab: (timestampUs: number) => Promise<VideoFrame | null>): GpuFrameSource {
  return { kind: 'worker', grab };
}

/** RGBA8 readback (WASM beginFrameCapture) wrapped directly into a VideoFrame. */
export function readbackFrameSource(capture: () => Promise<ImageData>): GpuFrameSource {
  return {
    kind: 'readback',
    grab: async (timestamp) => {
      const img = await capture();
      return new VideoFrame(img.data, {
        format: 'RGBA',
        codedWidth: img.width,
        codedHeight: img.height,
        timestamp,
      });
    },
  };
}

export async function pickEncoderConfig(
  opts: GpuEncodeOptions,
  isConfigSupported: (c: VideoEncoderConfig) => Promise<VideoEncoderSupport> =
    (c) => VideoEncoder.isConfigSupported(c),
): Promise<{ codec: GpuEncodeCodec; config: VideoEncoderConfig } | null> {
  for (const codec of GPU_ENCODE_CODECS) {
    const config: VideoEncoderConfig = {
      codec: codec.codec,
      width: opts.width,
      height: opts.height,
      bitrate: opts.bitrate,
      framerate: opts.fps,
      latencyMode: 'quality',
    };
    try {
      const support = await isConfigSupported(config);
      if (support.supported) return { codec, config: support.config ?? config };
    } catch {
      // Malformed/unknown codec string on this browser: try the next one.
    }
  }
  return null;
}

type RafLike = {
  request: (cb: (now: number) => void) => number;
  cancel: (id: number) => void;
  now: () => number;
};

const browserRaf: RafLike = {
  request: (cb) => requestAnimationFrame(cb),
  cancel: (id) => cancelAnimationFrame(id),
  now: () => performance.now(),
};

export class GpuEncodeRecorder {
  private rafId: number | null = null;
  private grabbing = false;
  private stopped = false;
  private lastKeyUs = -Infinity;
  private lastFrameMs = -Infinity;
  private startMs = 0;
  private encodeError: Error | null = null;
  private firstFrameUs = -1;
  private lastFrameUs = 0;
  private wideFrames = 0;
  private narrowFrames = 0;
  framesEncoded = 0;
  /**
   * What the finished file's Colour element says. 'display-p3' only after stop()
   * when every frame reported smpte432 primaries and the in-place tag took;
   * otherwise the encoder's own tag stands (Chromium writes smpte170m).
   */
  colorTag: WebmColourTag = 'encoder-default';

  private constructor(
    private readonly source: GpuFrameSource,
    private readonly opts: GpuEncodeOptions,
    private readonly encoder: VideoEncoder,
    private readonly muxer: Muxer<ArrayBufferTarget>,
    readonly codec: GpuEncodeCodec,
    private readonly raf: RafLike,
    private readonly audioCodec: PickedAudioEncoder | null,
  ) {}

  /** Resolves null when no WebM codec is supported, for sound too if asked (caller falls back to MediaRecorder). */
  static async start(
    source: GpuFrameSource,
    opts: GpuEncodeOptions,
    raf: RafLike = browserRaf,
  ): Promise<GpuEncodeRecorder | null> {
    const picked = await pickEncoderConfig(opts);
    if (!picked) return null;
    const audioCodec = opts.sound ? await pickAudioEncoderConfig('webm', opts.sound.sampleRate) : null;
    if (opts.sound && !audioCodec) return null;

    const muxer = new Muxer({
      target: new ArrayBufferTarget(),
      video: { codec: picked.codec.muxCodec, width: opts.width, height: opts.height, frameRate: opts.fps },
      ...(audioCodec ? { audio: audioTrackOptions(audioCodec) } : {}),
      firstTimestampBehavior: 'offset',
    });

    let recorder: GpuEncodeRecorder | null = null;
    const encoder = new VideoEncoder({
      output: (chunk, meta) => muxer.addVideoChunk(chunk, meta),
      error: (e) => {
        if (recorder) recorder.encodeError = e instanceof Error ? e : new Error(String(e));
      },
    });
    encoder.configure(picked.config);

    recorder = new GpuEncodeRecorder(source, opts, encoder, muxer, picked.codec, raf, audioCodec);
    recorder.startMs = raf.now();
    recorder.rafId = raf.request(recorder.tick);
    return recorder;
  }

  private tick = (now: number): void => {
    if (this.stopped) return;
    this.rafId = this.raf.request(this.tick);

    // Pace to the requested fps; allow 1ms slack so 60fps on a 60Hz display never drops.
    if (now - this.lastFrameMs < 1000 / this.opts.fps - 1) return;
    if (this.grabbing || this.encodeError || this.encoder.encodeQueueSize > MAX_ENCODE_QUEUE) return;
    this.lastFrameMs = now;

    const timestampUs = Math.round((now - this.startMs) * 1000);
    this.grabbing = true;
    Promise.resolve()
      .then(() => this.source.grab(timestampUs))
      .then((frame) => {
        if (!frame) return;
        try {
          if (!this.stopped && this.encoder.state === 'configured') {
            const keyFrame = timestampUs - this.lastKeyUs >= KEYFRAME_INTERVAL_US;
            if (keyFrame) this.lastKeyUs = timestampUs;
            this.encoder.encode(frame, { keyFrame });
            this.framesEncoded++;
            if (this.firstFrameUs < 0) this.firstFrameUs = timestampUs;
            this.lastFrameUs = timestampUs;
            if ((frame.colorSpace?.primaries as string | null | undefined) === 'smpte432') this.wideFrames++;
            else this.narrowFrames++;
          }
        } finally {
          frame.close();
        }
      })
      .catch((err) => {
        console.warn(`[GPU encode] ${this.source.kind} frame skipped:`, err);
      })
      .finally(() => {
        this.grabbing = false;
      });
  };

  /** Encode the sound of the recorded pictures, first to last, as the audio track. */
  private async addSound(sound: LiveSoundCapture, codec: PickedAudioEncoder): Promise<void> {
    const fromMs = this.startMs + this.firstFrameUs / 1000;
    const toMs = this.startMs + this.lastFrameUs / 1000 + 1000 / this.opts.fps;
    const samples = await sound.read(fromMs, toMs);
    const track = await AudioTrackEncoder.start(codec, samples.length / 2, (chunk, meta, t) => this.muxer.addAudioChunk(chunk, meta, t));
    try {
      const second = sound.sampleRate * 2;
      for (let i = 0; i < samples.length; i += second) await track.add(samples.slice(i, i + second));
      await track.finish();
    } finally {
      track.close();
    }
  }

  stop(): Promise<Blob> {
    return this.finish().finally(() => this.opts.sound?.close());
  }

  private async finish(): Promise<Blob> {
    if (!this.stopped) {
      this.stopped = true;
      if (this.rafId !== null) this.raf.cancel(this.rafId);
      this.rafId = null;
    }
    if (this.encodeError) {
      if (this.encoder.state !== 'closed') this.encoder.close();
      throw this.encodeError;
    }
    if (this.framesEncoded === 0) {
      if (this.encoder.state !== 'closed') this.encoder.close();
      throw new Error('[GPU encode] no frames were captured');
    }
    await this.encoder.flush();
    this.encoder.close();
    if (this.opts.sound && this.audioCodec) await this.addSound(this.opts.sound, this.audioCodec);
    this.muxer.finalize();
    const buffer = this.muxer.target.buffer;
    if (this.wideFrames > 0 && this.narrowFrames === 0 && tagWebmDisplayP3(buffer)) {
      this.colorTag = 'display-p3';
    } else if (this.wideFrames > 0) {
      console.warn(
        `[GPU encode] Display P3 frames (${this.wideFrames}/${this.wideFrames + this.narrowFrames}) `
        + 'were not tagged; players will assume the encoder default (smpte170m).',
      );
    }
    return new Blob([buffer], { type: 'video/webm' });
  }
}
