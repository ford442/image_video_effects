/**
 * liveSound.ts — shader sound for a live recording (#1952): its own lazy chunk, loaded when a
 * recording that includes sound starts.
 *
 *   openSoundCapture    samples with page timestamps, for the WebCodecs path (gpuEncoder.ts)
 *   startSoundRecorder  MediaRecorder with an audio track
 *
 * Both listen before the volume control: how loud the user has it is not part of the recording.
 * What is heard now belongs to the picture of AUDIO_LEAD_MS ago, the lead the renderer generates
 * ahead of playback, so both keep listening that much longer and move the sound back.
 */

import { AUDIO_LEAD_MS } from '../renderer/webgpu/audioOutScheduler';
import { acquireSharedAudioContext, listenToShaderAudio } from '../services/audioGraph';
import { SOUND_CAPTURE_PROCESSOR, type CapturedChunk } from '../services/shaderSound/workletMessages';
import captureWorkletUrl from '../services/shaderSound/soundCapture.worklet.ts?worker&url';
import { alignRecordedSound, CHROMIUM_RECORDER_LAG_MS } from './webmSoundSync';

const delay = (ms: number) => new Promise<void>((resolve) => { setTimeout(resolve, ms); });

/** The sound of the pictures shown in a stretch of time. Times are performance.now(). */
export interface LiveSoundCapture {
  readonly sampleRate: number;
  /** Interleaved stereo for the pictures of [fromMs, toMs); waits until it was heard. */
  read(fromMs: number, toMs: number): Promise<Float32Array<ArrayBuffer>>;
  close(): void;
}

/** An audio clock that slipped by more than this against the page's is followed, with a jump. */
const SLIP_MS = 6;
/** Chunks on each side among which one is taken to have arrived on time: about half a second. */
const NEIGHBOURS = 24;

/**
 * Places captured chunks on the page's clock. The audio clock is not a fixed distance from it: it
 * stands still while the context is suspended and slips when the machine is too busy to play.
 * Exported for tests.
 */
export class SoundTimeline {
  private readonly chunks: Array<CapturedChunk & { originMs: number }> = [];

  constructor(private readonly sampleRate: number) {}

  private toMs = (frames: number) => (frames / this.sampleRate) * 1000;

  get heardUntilMs(): number {
    const last = this.chunks.at(-1);
    return last ? this.originAt(this.chunks.length - 1) + this.toMs(last.endFrame) : -Infinity;
  }

  add(chunk: CapturedChunk, arrivedMs: number): void {
    this.chunks.push({ ...chunk, originMs: arrivedMs - this.toMs(chunk.endFrame) });
  }

  /** performance.now() at the context's frame 0, around chunk `i`. Messages come late, never early: the smallest is right. */
  private originAt(i: number): number {
    let origin = Infinity;
    for (let k = Math.max(0, i - NEIGHBOURS); k <= i + NEIGHBOURS; k++) origin = Math.min(origin, this.chunks[k]?.originMs ?? Infinity);
    return origin;
  }

  /** What was heard in the `frames` from `fromMs`; silence where there was nothing. */
  slice(fromMs: number, frames: number): Float32Array<ArrayBuffer> {
    const out = new Float32Array(frames * 2);
    let originMs = Infinity;
    this.chunks.forEach(({ samples, endFrame }, i) => {
      const here = this.originAt(i);
      if (Math.abs(here - originMs) > SLIP_MS) originMs = here;
      const length = samples.length / 2;
      const at = endFrame - length + Math.round(((originMs - fromMs) / 1000) * this.sampleRate);
      const from = Math.max(0, -at);
      const to = Math.min(length, frames - at);
      if (from < to) out.set(samples.subarray(from * 2, to * 2), (at + from) * 2);
    });
    return out;
  }
}

const loadedWorklets = new WeakMap<BaseAudioContext, Promise<void>>();

function loadCaptureWorklet(context: AudioContext): Promise<void> {
  let loading = loadedWorklets.get(context);
  if (!loading) {
    loading = context.audioWorklet.addModule(captureWorkletUrl);
    loadedWorklets.set(context, loading);
    loading.catch(() => loadedWorklets.delete(context));
  }
  return loading;
}

export async function openSoundCapture(): Promise<LiveSoundCapture> {
  const context = acquireSharedAudioContext();
  await loadCaptureWorklet(context);
  const node = new AudioWorkletNode(context, SOUND_CAPTURE_PROCESSOR, {
    numberOfInputs: 1,
    numberOfOutputs: 1,
    channelCount: 2,
    channelCountMode: 'explicit',
  });
  const { sampleRate } = context;
  const timeline = new SoundTimeline(sampleRate);
  node.port.onmessage = ({ data }: MessageEvent<CapturedChunk>) => timeline.add(data, performance.now());
  node.connect(context.destination); // silent; an unconnected node is not run
  const unlisten = listenToShaderAudio(node);
  return {
    sampleRate,
    async read(fromMs, toMs) {
      const until = toMs + AUDIO_LEAD_MS;
      const giveUp = Math.max(performance.now(), until) + 500; // a suspended context sends nothing
      while (timeline.heardUntilMs < until && performance.now() < giveUp) await delay(10);
      return timeline.slice(fromMs + AUDIO_LEAD_MS, Math.round(((toMs - fromMs) / 1000) * sampleRate));
    },
    close() {
      unlisten();
      node.port.postMessage('stop');
      node.port.onmessage = null;
      node.disconnect();
    },
  };
}

const SOUND_MIME_TYPES = ['video/webm;codecs=vp9,opus', 'video/webm;codecs=vp8,opus', 'video/webm'];

export interface SoundRecorder {
  stop(): Promise<Blob>;
}

/** MediaRecorder on the canvas and the shader sound. */
export function startSoundRecorder(canvas: HTMLCanvasElement, fps: number, videoBitsPerSecond: number): SoundRecorder {
  const context = acquireSharedAudioContext();
  const destination = context.createMediaStreamDestination();
  // With nothing connected a destination delivers no samples at all, and the track would have holes.
  const silence = context.createConstantSource();
  silence.offset.value = 0;
  silence.connect(destination);
  silence.start();
  const unlisten = listenToShaderAudio(destination);
  const stream = new MediaStream([...canvas.captureStream(fps).getVideoTracks(), ...destination.stream.getAudioTracks()]);
  const cleanUp = () => {
    unlisten();
    silence.stop();
    silence.disconnect();
    for (const track of stream.getTracks()) track.stop();
  };

  let recorder: MediaRecorder;
  const chunks: Blob[] = [];
  let finished: Promise<void>;
  try {
    const mimeType = SOUND_MIME_TYPES.find((t) => MediaRecorder.isTypeSupported(t));
    recorder = new MediaRecorder(stream, { mimeType, videoBitsPerSecond });
    recorder.ondataavailable = (e) => { if (e.data.size > 0) chunks.push(e.data); };
    finished = new Promise((resolve, reject) => {
      recorder.onstop = () => resolve();
      recorder.onerror = (e) => reject((e as ErrorEvent).error ?? new Error('MediaRecorder failed'));
    });
    finished.catch(() => undefined); // reported by stop()
    recorder.start(100);
  } catch (e) {
    cleanUp();
    throw e;
  }

  return {
    async stop() {
      try {
        // The sound of the last pictures has not been heard yet; the pictures after them go again.
        await delay(AUDIO_LEAD_MS + CHROMIUM_RECORDER_LAG_MS);
        if (recorder.state !== 'inactive') recorder.stop();
        await finished;
      } finally {
        cleanUp();
      }
      const buffer = await new Blob(chunks).arrayBuffer();
      if (!alignRecordedSound(buffer, AUDIO_LEAD_MS)) {
        console.warn('[Recording] this browser\'s file could not be aligned: the sound is about 0.1 s late');
      }
      return new Blob([buffer], { type: 'video/webm' });
    },
  };
}
