/**
 * shaderSoundPlayer.ts — plays shader sound on the page's shared AudioContext (#1949).
 *
 *   worklet ─┬─ volume ─ limiter ─ trim ─ destination
 *            └─ tap (before the volume) → the 'shader' source of the audio bus (#1950)
 *
 * Off until setOn(true), which only the user's switch calls: that click is also what browsers
 * require before audio may play. Every start builds the graph anew and every stop takes it down,
 * so a changed device or a dead context is handled by the same two steps.
 *
 * A chunk of its own: src/hooks/useShaderSound.ts loads it once a shader can make sound.
 */

import type { AudioChannelEnd, AudioOutSink } from '../../renderer/audioChannel/channel';
import { acquireSharedAudioContext, discardSharedAudioContext, releaseIdleAudioContext, setShaderAudioInput } from '../audioGraph';
import { SHADER_SOUND_PROCESSOR, type ToWorklet } from './workletMessages';
import workletUrl from './shaderSound.worklet.ts?worker&url';

export type ShaderSoundStatus =
  | { state: 'off' | 'starting' | 'on' }
  /** Built, but the browser or the output device holds the context; it carries on by itself. */
  | { state: 'paused'; message: string }
  | { state: 'failed'; message: string };

export const UNSUPPORTED_MESSAGE =
  'This browser cannot play shader sound: AudioWorklet is unavailable. It needs a current browser and a secure (https) page.';
export const PAUSED_MESSAGE = 'The browser paused the sound. Click anywhere to resume.';

/** resume() can stay pending for as long as the browser likes. */
const RESUME_TIMEOUT_MS = 2000;
/** A suspended context never answers `stop`. */
const STOP_TIMEOUT_MS = 250;
/** The limiter looks ahead: let the end of the fade leave it before disconnecting. */
const LIMITER_TAIL_MS = 40;
const VOLUME_SMOOTHING_S = 0.015;

const LIMITER = { threshold: -3, knee: 0, ratio: 20, attack: 0.001, release: 0.1 };
/**
 * DynamicsCompressorNode adds make-up gain that cannot be switched off: (1 / gain at 0 dBFS)^0.6
 * by the Web Audio spec. Undoing it leaves quiet sound as it is, and no peak above full scale.
 */
export const LIMITER_TRIM = Math.pow(10, (0.6 * LIMITER.threshold * (1 - 1 / LIMITER.ratio)) / 20);

/** Slider position to gain: loudness is closer to the square. */
export function volumeToGain(volume: number): number {
  const v = Math.min(1, Math.max(0, volume));
  return v * v;
}

export function shaderSoundSupported(): boolean {
  return typeof AudioContext !== 'undefined'
    && typeof AudioWorkletNode !== 'undefined'
    && 'audioWorklet' in AudioContext.prototype;
}

interface Graph {
  context: AudioContext;
  sampleRate: number;
  node: AudioWorkletNode;
  volume: GainNode;
  meters: AnalyserNode[];
  all: AudioNode[];
  /** Resolves when the worklet has faded out. */
  stopped: Promise<void>;
  unlisten: () => void;
}

const loadedWorklets = new WeakMap<BaseAudioContext, Promise<void>>();

function loadWorklet(context: AudioContext): Promise<void> {
  let loading = loadedWorklets.get(context);
  if (!loading) {
    loading = context.audioWorklet.addModule(workletUrl);
    loadedWorklets.set(context, loading);
    loading.catch(() => loadedWorklets.delete(context)); // a later attempt may get through
  }
  return loading;
}

const delay = (ms: number) => new Promise<void>((resolve) => { setTimeout(resolve, ms); });

/** True once the context runs; false when it does not within the timeout. Never rejects. */
async function resumeContext(context: AudioContext): Promise<boolean> {
  if (context.state === 'running') return true;
  if (context.state !== 'closed') {
    await Promise.race([context.resume().catch(() => undefined), delay(RESUME_TIMEOUT_MS)]);
  }
  return (context.state as AudioContextState) === 'running';
}

export interface ShaderSoundHost {
  /** RendererManager.setAudioOutSink on the current renderer, if there is one. */
  setSink(sink: AudioOutSink | null): void;
  onStatus(status: ShaderSoundStatus): void;
}

export class ShaderSoundPlayer {
  private wanted = false;
  private volume = 1;
  private graph: Graph | null = null;
  /** Starts and stops run one after another; each looks at `wanted` when its turn comes. */
  private work: Promise<void> = Promise.resolve();
  private meterData = new Float32Array(0);

  constructor(private readonly host: ShaderSoundHost) {}

  /** Call from the user's click. */
  setOn(on: boolean): Promise<void> {
    this.wanted = on;
    // At once, while the click still counts; build() waits for the result.
    if (on && shaderSoundSupported()) void acquireSharedAudioContext().resume().catch(() => undefined);
    return this.enqueue(async () => {
      if (this.wanted && !this.graph) await this.build();
      else if (!this.wanted) await this.fadeOutAndDrop();
    });
  }

  setVolume(volume: number): void {
    this.volume = volume;
    const { graph } = this;
    graph?.volume.gain.setTargetAtTime(volumeToGain(volume), graph.context.currentTime, VOLUME_SMOOTHING_S);
  }

  /** The renderer was replaced (the canvas remounted): give the new one the sink. */
  reattach(): void {
    if (this.graph) this.host.setSink(this.sinkFor(this.graph));
  }

  /** Peak of what is going to the speakers, 0..1. */
  readLevel(): number {
    let peak = 0;
    for (const meter of this.graph?.context.state === 'running' ? this.graph.meters : []) {
      if (this.meterData.length !== meter.fftSize) this.meterData = new Float32Array(meter.fftSize);
      meter.getFloatTimeDomainData(this.meterData);
      for (const x of this.meterData) peak = Math.max(peak, Math.abs(x));
    }
    return Math.min(1, peak);
  }

  private enqueue(step: () => Promise<void>): Promise<void> {
    this.work = this.work.then(step).catch((e) => {
      console.error('[ShaderSound]', e);
      this.fail('Shader sound could not start.');
    });
    return this.work;
  }

  private fail(message: string): void {
    this.wanted = false;
    this.drop();
    releaseIdleAudioContext();
    this.host.onStatus({ state: 'failed', message });
  }

  private async build(): Promise<void> {
    if (!shaderSoundSupported()) {
      this.fail(UNSUPPORTED_MESSAGE);
      return;
    }
    this.host.onStatus({ state: 'starting' });
    const context = acquireSharedAudioContext();
    try {
      await loadWorklet(context);
    } catch (e) {
      console.error('[ShaderSound] worklet failed to load', e);
      this.fail('Shader sound could not load its audio player. Check the connection and try again.');
      return;
    }
    if (!this.wanted) {
      this.host.onStatus({ state: 'off' });
      return;
    }

    const graph = this.createGraph(context);
    this.graph = graph;
    this.host.setSink(this.sinkFor(graph));
    await resumeContext(context);
    this.reportState(graph);
  }

  private createGraph(context: AudioContext): Graph {
    const node = new AudioWorkletNode(context, SHADER_SOUND_PROCESSOR, {
      numberOfInputs: 0,
      numberOfOutputs: 1,
      outputChannelCount: [2],
    });
    const tap = context.createGain();
    const volume = context.createGain();
    volume.gain.value = volumeToGain(this.volume);
    const limiter = context.createDynamicsCompressor();
    for (const [name, value] of Object.entries(LIMITER)) limiter[name as keyof typeof LIMITER].value = value;
    const trim = context.createGain();
    trim.gain.value = LIMITER_TRIM;
    // One analyser per channel: mixed to mono, opposite channels would read as silence.
    const splitter = context.createChannelSplitter(2);
    const meters = [context.createAnalyser(), context.createAnalyser()];

    node.connect(tap);
    node.connect(volume);
    setShaderAudioInput(tap);
    volume.connect(limiter);
    limiter.connect(trim);
    trim.connect(context.destination);
    trim.connect(splitter);
    meters.forEach((meter, channel) => {
      meter.fftSize = 1024;
      splitter.connect(meter, channel);
    });

    const graph: Graph = {
      context, node, volume, meters,
      sampleRate: context.sampleRate,
      all: [node, tap, volume, limiter, trim, splitter, ...meters],
      stopped: new Promise((resolve) => { node.port.onmessage = () => resolve(); }),
      unlisten: () => undefined,
    };
    node.onprocessorerror = () => {
      if (this.graph === graph) this.fail('Shader sound stopped because of an error.');
    };
    graph.unlisten = this.listen(graph);
    return graph;
  }

  private sinkFor({ node, sampleRate }: Graph): AudioOutSink {
    return {
      sampleRate,
      connect: (end: AudioChannelEnd) => {
        const message: ToWorklet = { type: 'connect', end };
        node.port.postMessage(message, end.kind === 'port' ? [end.port] : []);
      },
    };
  }

  /** Notice a context that stopped or changed underneath us. */
  private listen(graph: Graph): () => void {
    const { context } = graph;
    const stateChanged = () => {
      this.reportState(graph);
      if (context.state === 'closed') this.rebuild(graph);
      else if (context.state !== 'running') void context.resume().catch(() => undefined);
    };
    const gesture = () => {
      if (context.state !== 'running') void context.resume().catch(() => undefined);
    };
    const deviceChanged = () => void this.checkDevice(graph);
    const targets: Array<[EventTarget | undefined, string, () => void]> = [
      [context, 'statechange', stateChanged],
      [context, 'error', deviceChanged],
      [navigator.mediaDevices, 'devicechange', deviceChanged],
      [document, 'visibilitychange', gesture],
      [window, 'pointerdown', gesture],
      [window, 'keydown', gesture],
    ];
    for (const [target, type, handler] of targets) target?.addEventListener(type, handler);
    return () => {
      for (const [target, type, handler] of targets) target?.removeEventListener(type, handler);
    };
  }

  private reportState(graph: Graph): void {
    if (this.graph !== graph || !this.wanted) return;
    this.host.onStatus(graph.context.state === 'running' ? { state: 'on' } : { state: 'paused', message: PAUSED_MESSAGE });
  }

  /** Usually the context moves to the new device by itself. If not, start over on a new one. */
  private async checkDevice(graph: Graph): Promise<void> {
    const running = await resumeContext(graph.context);
    if (this.graph !== graph) return;
    if (graph.context.sampleRate !== graph.sampleRate) this.rebuild(graph);
    // Refused while the source video plays through the same context: then keep waiting for a resume.
    else if (!running && discardSharedAudioContext()) this.rebuild(graph);
  }

  private rebuild(graph: Graph): void {
    void this.enqueue(async () => {
      if (!this.wanted || this.graph !== graph) return;
      this.drop();
      await this.build();
    });
  }

  private async fadeOutAndDrop(): Promise<void> {
    const { graph } = this;
    if (graph?.context.state === 'running') {
      const stop: ToWorklet = { type: 'stop' };
      graph.node.port.postMessage(stop);
      await Promise.race([graph.stopped, delay(STOP_TIMEOUT_MS)]);
      await delay(LIMITER_TAIL_MS);
    }
    // A failed start keeps its message until the next try.
    if (graph && this.graph === graph) {
      this.drop();
      this.host.onStatus({ state: 'off' });
    }
    if (this.wanted) await this.build(); // switched back on during the fade
    else releaseIdleAudioContext();
  }

  private drop(): void {
    const { graph } = this;
    if (!graph) return;
    this.graph = null;
    graph.unlisten();
    this.host.setSink(null);
    setShaderAudioInput(null);
    const stop: ToWorklet = { type: 'stop' }; // lets the processor go, if it still runs
    graph.node.port.postMessage(stop);
    for (const node of graph.all) node.disconnect();
  }
}
