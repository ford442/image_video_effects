/**
 * audioTrackEncoder.ts — the sound track of a recording or export (#1952). Part of the lazy
 * "gpu-encode" chunk, shared by gpuEncoder.ts (live, WebM) and offlineEncoder.ts (WebM / MP4).
 *
 * The track starts exactly at the first sample and ends within one packet of the last:
 *   - An encoder that delays the sound without saying so in the file (AAC: about 20-45 ms, by
 *     platform) is measured once, padded to whole packets, and those packets are left out.
 *   - A packet that starts at or after the end holds only that delay's remainder, so it is left out.
 */

import { AUDIO_TRACK_BITRATE, type OfflineContainer } from './offlineExportPlan';

const CHANNELS = 2;
/** Chunks the encoder may hold before `add` waits for it. */
const MAX_QUEUE = 64;

export interface AudioCodecCandidate {
  codec: string;
  /** The muxer's name for it. */
  muxCodec: string;
  /** The encoder's delay is not in the file, so players hear it. Opus states it in its header. */
  hiddenDelay: boolean;
}

/** Best first. MP4 prefers AAC: editors and older players do not take Opus in MP4. */
export const AUDIO_CODECS: Record<OfflineContainer, readonly AudioCodecCandidate[]> = {
  webm: [{ codec: 'opus', muxCodec: 'A_OPUS', hiddenDelay: false }],
  mp4: [
    { codec: 'mp4a.40.2', muxCodec: 'aac', hiddenDelay: true },
    { codec: 'opus', muxCodec: 'opus', hiddenDelay: false },
  ],
};

export interface PickedAudioEncoder {
  candidate: AudioCodecCandidate;
  config: AudioEncoderConfig;
}

type IsAudioConfigSupported = (config: AudioEncoderConfig) => Promise<AudioEncoderSupport>;

/** The first codec this browser can encode for `container`, or null. */
export async function pickAudioEncoderConfig(
  container: OfflineContainer,
  sampleRate: number,
  isConfigSupported?: IsAudioConfigSupported,
): Promise<PickedAudioEncoder | null> {
  if (!isConfigSupported && typeof AudioEncoder === 'undefined') return null;
  const supports = isConfigSupported ?? ((c: AudioEncoderConfig) => AudioEncoder.isConfigSupported(c));
  for (const candidate of AUDIO_CODECS[container]) {
    const config: AudioEncoderConfig = {
      codec: candidate.codec,
      sampleRate,
      numberOfChannels: CHANNELS,
      bitrate: AUDIO_TRACK_BITRATE,
    };
    try {
      if ((await supports(config)).supported) return { candidate, config };
    } catch {
      // Unknown codec string on this browser: try the next one.
    }
  }
  return null;
}

/** What the muxer's audio option needs. */
export function audioTrackOptions({ candidate, config }: PickedAudioEncoder) {
  return { codec: candidate.muxCodec, numberOfChannels: CHANNELS, sampleRate: config.sampleRate };
}

function audioData(samples: Float32Array<ArrayBuffer>, sampleRate: number, startFrame: number): AudioData {
  return new AudioData({
    format: 'f32',
    sampleRate,
    numberOfFrames: samples.length / CHANNELS,
    numberOfChannels: CHANNELS,
    timestamp: Math.round((startFrame * 1e6) / sampleRate),
    data: samples,
  });
}

/** Samples by which encoding and decoding again delays the sound: a click, sent through both. */
export async function measureCodecDelay(config: AudioEncoderConfig): Promise<number> {
  const { sampleRate } = config;
  const clickAt = 8192;
  const samples = new Float32Array(clickAt * 2 * CHANNELS);
  samples.fill(0.9, clickAt * CHANNELS, (clickAt + 32) * CHANNELS);

  let failure: unknown = null;
  let peak = 0;
  let peakAt = clickAt;
  let position = 0;
  const decoder = new AudioDecoder({
    output: (data) => {
      const plane = new Float32Array(data.numberOfFrames);
      data.copyTo(plane, { planeIndex: 0, format: 'f32-planar' });
      plane.forEach((x, i) => {
        if (Math.abs(x) > peak) {
          peak = Math.abs(x);
          peakAt = position + i;
        }
      });
      position += data.numberOfFrames;
      data.close();
    },
    error: (e) => { failure = e; },
  });
  const encoder = new AudioEncoder({
    output: (chunk, meta) => {
      if (meta?.decoderConfig) decoder.configure(meta.decoderConfig);
      decoder.decode(chunk);
    },
    error: (e) => { failure = e; },
  });
  try {
    encoder.configure(config);
    const data = audioData(samples, sampleRate, 0);
    encoder.encode(data);
    data.close();
    await encoder.flush();
    await decoder.flush();
    if (failure) throw failure;
    // The peak is somewhere in the 32-sample click; its middle is within 0.4 ms of it.
    return peak > 0.1 ? Math.max(0, peakAt - clickAt - 16) : 0;
  } finally {
    if (encoder.state !== 'closed') encoder.close();
    if (decoder.state !== 'closed') decoder.close();
  }
}

type AddChunk = (chunk: EncodedAudioChunk, meta: EncodedAudioChunkMetadata | undefined, timestampUs: number) => void;

export interface AudioTrackEncoderDeps {
  createEncoder?: (init: AudioEncoderInit) => AudioEncoder;
  measureDelay?: (config: AudioEncoderConfig) => Promise<number>;
}

export class AudioTrackEncoder {
  private readonly encoder: AudioEncoder;
  private error: Error | null = null;
  /** Samples given so far, padding included. */
  private position = 0;
  private packet = 0;
  private skipUs = 0;
  /** Meta of a skipped packet: the muxer needs it with the first one it gets. */
  private meta: EncodedAudioChunkMetadata | undefined;

  private constructor(
    private readonly picked: PickedAudioEncoder,
    private readonly endUs: number,
    private readonly delay: number,
    private readonly addChunk: AddChunk,
    deps: AudioTrackEncoderDeps,
  ) {
    const init: AudioEncoderInit = {
      output: (chunk, meta) => this.onChunk(chunk, meta),
      error: (e) => { this.error = e instanceof Error ? e : new Error(String(e)); },
    };
    this.encoder = deps.createEncoder ? deps.createEncoder(init) : new AudioEncoder(init);
    this.encoder.configure(picked.config);
  }

  /** `totalFrames`: the length of the whole track, which `add` calls must add up to. */
  static async start(
    picked: PickedAudioEncoder,
    totalFrames: number,
    addChunk: AddChunk,
    deps: AudioTrackEncoderDeps = {},
  ): Promise<AudioTrackEncoder> {
    const delay = picked.candidate.hiddenDelay ? await (deps.measureDelay ?? measureCodecDelay)(picked.config) : 0;
    const track = new AudioTrackEncoder(picked, (totalFrames * 1e6) / picked.config.sampleRate, delay, addChunk, deps);
    if (delay > 0) track.padToPackets();
    return track;
  }

  /** AAC packets are 1024 samples: silence in front makes the delay a whole number of them. */
  private padToPackets(): void {
    const PACKET = 1024;
    const packets = Math.ceil(this.delay / PACKET);
    this.skipUs = (packets * PACKET * 1e6) / this.picked.config.sampleRate;
    const padding = packets * PACKET - this.delay;
    if (padding > 0) this.encode(new Float32Array(padding * CHANNELS));
  }

  private onChunk(chunk: EncodedAudioChunk, meta: EncodedAudioChunkMetadata | undefined): void {
    if (meta?.decoderConfig) this.meta = meta;
    // Half a microsecond of rounding must not decide.
    const timestampUs = chunk.timestamp - this.skipUs;
    if (timestampUs < -1 || timestampUs >= this.endUs - 1) return;
    this.addChunk(chunk, this.packet++ === 0 ? this.meta : undefined, Math.max(0, Math.round(timestampUs)));
  }

  private encode(samples: Float32Array<ArrayBuffer>): void {
    const data = audioData(samples, this.picked.config.sampleRate, this.position);
    this.encoder.encode(data);
    data.close();
    this.position += samples.length / CHANNELS;
  }

  /** The next stretch of interleaved stereo. */
  async add(samples: Float32Array<ArrayBuffer>): Promise<void> {
    if (this.error) throw this.error;
    if (samples.length === 0) return;
    this.encode(samples);
    while (this.encoder.encodeQueueSize > MAX_QUEUE && !this.error) await new Promise((r) => { setTimeout(r, 1); });
    if (this.error) throw this.error;
  }

  async finish(): Promise<void> {
    if (this.error) throw this.error;
    // Push the sound that is still inside the delay out of the encoder.
    if (this.delay > 0) this.encode(new Float32Array(this.delay * CHANNELS));
    await this.encoder.flush();
    this.close();
    if (this.error) throw this.error;
  }

  close(): void {
    if (this.encoder.state !== 'closed') this.encoder.close();
  }
}
