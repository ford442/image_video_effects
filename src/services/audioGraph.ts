/**
 * audioGraph.ts — the page's one AudioContext and the audio bus on it (#1950).
 *
 *   shader sound (before its volume) ─ gain ─┐
 *   microphone ─────────────────────── gain ─┼─ any number of taps, each with its own sources
 *   source video ─┬─────────────────── gain ─┘    'spectrum': FFT 256, for the shaders
 *                 └─ mute ─ speakers               'beat': 120 Hz low-pass, FFT 1024, for Auto-DJ
 *
 * Recordings take the shader sound alone, ahead of its gain: listenToShaderAudio (#1952).
 *
 * The microphone is open exactly while an open tap listens to it.
 */

export const BUS_SOURCES = ['shader', 'mic', 'media'] as const;
export type BusSource = (typeof BUS_SOURCES)[number];
export type AudioTapKind = 'spectrum' | 'beat';

/** A source a tap asked for could not be opened. The tap's other sources are connected. */
export class BusSourceError extends Error {
  constructor(readonly source: BusSource, cause: unknown) {
    super(`audio source '${source}' failed: ${cause instanceof Error ? cause.message : String(cause)}`, { cause });
    this.name = 'BusSourceError';
  }
}

export interface AudioTap {
  readonly frequencyBinCount: number;
  /** As AnalyserNode.getByteFrequencyData; it keeps working when the context is replaced. */
  getByteFrequencyData(data: Uint8Array<ArrayBuffer>): void;
  /**
   * What the tap listens to. Resolves once all of it is connected; rejects with a
   * BusSourceError when the microphone or the video could not be.
   */
  setSources(sources: readonly BusSource[]): Promise<void>;
  close(): void;
}

// Lowpass filter tuned to isolate kick/bass band for beat-triggering.
const LOWPASS_CUTOFF_HZ = 120;
// Butterworth Q for a smooth, maximally-flat passband response.
const LOWPASS_Q = 0.707;
// FFT resolution + smoothing tuned for responsive, stable beat energy estimates.
const BEAT_FFT_SIZE = 1024;
const BEAT_SMOOTHING = 0.6;
/** 128 bins: extraBuffer[5..132]. Smoothing and dB range stay at the AnalyserNode defaults. */
const SPECTRUM_FFT_SIZE = 256;

let sharedContext: AudioContext | null = null;
/** The gain of each source, on the shared context; made on first use. */
let gainNodes: Partial<Record<BusSource, GainNode>> = {};
const gains: Record<BusSource, number> = { shader: 1, mic: 1, media: 1 };
const taps = new Set<Tap>();

let shaderInput: AudioNode | null = null;
/** Recordings of the shader sound (#1952); they stay through a stop and restart of the player. */
const shaderListeners = new Set<AudioNode>();

let micStream: MediaStream | null = null;
let micNode: AudioNode | null = null;
let micOpening: Promise<void> | null = null;

interface MediaRoute {
  context: AudioContext;
  source: AudioNode;
  speakers: GainNode;
}
/** An element can be routed once in its life, so its route is never given up. */
const routes = new WeakMap<HTMLMediaElement, MediaRoute>();
let mediaElement: HTMLMediaElement | null = null;
let mediaMuted = true;

const wanted = (source: BusSource) => [...taps].some((tap) => tap.sources.has(source));

/** The page's media element is routed through the shared context. */
function currentRoute(): MediaRoute | null {
  const route = mediaElement && routes.get(mediaElement);
  return route && route.context === sharedContext ? route : null;
}

/**
 * The shared context and the media element routed into it (null when none): the beat
 * clock (beatGrid/mediaBeatClock.ts) reads output latency for that element (#1513).
 */
export function getRoutedMediaElement(): { context: AudioContext; element: HTMLMediaElement } | null {
  const route = currentRoute();
  return route && mediaElement ? { context: route.context, element: mediaElement } : null;
}

/**
 * The shared context as it is, created on first use. It may be suspended: resume() can stay
 * pending until the user clicks something, so callers that must not hang resume it themselves.
 */
export function acquireSharedAudioContext(): AudioContext {
  if (!sharedContext || sharedContext.state === 'closed') {
    sharedContext = new AudioContext();
    gainNodes = {};
    shaderInput = null;
    micNode = null;
    connectMic();
    for (const tap of taps) tap.build();
  }
  return sharedContext;
}

/**
 * Give up on a context that no longer resumes (its output device is gone); open taps move to a
 * new one. Refused while the video is routed through it: that cannot be done a second time.
 */
export function discardSharedAudioContext(): boolean {
  if (currentRoute()) return false;
  const context = sharedContext;
  sharedContext = null;
  if (context && context.state !== 'closed') void context.close().catch(() => undefined);
  if (taps.size) acquireSharedAudioContext();
  return true;
}

function gainOf(source: BusSource): GainNode {
  const context = acquireSharedAudioContext();
  let node = gainNodes[source];
  if (!node) {
    node = context.createGain();
    node.gain.value = gains[source];
    gainNodes[source] = node;
  }
  return node;
}

/** How loud a source is for the visuals and the beat detector. Not a speaker volume. */
export function setSourceGain(source: BusSource, gain: number): void {
  gains[source] = gain;
  const node = gainNodes[source];
  if (node) node.gain.value = gain;
}

class Tap implements AudioTap {
  readonly frequencyBinCount: number;
  sources: ReadonlySet<BusSource> = new Set();
  private input: AudioNode | null = null;
  private analyser: AnalyserNode | null = null;

  constructor(private readonly kind: AudioTapKind) {
    this.frequencyBinCount = (kind === 'beat' ? BEAT_FFT_SIZE : SPECTRUM_FFT_SIZE) / 2;
  }

  /** Make the nodes on the shared context, also when it has been replaced. */
  build(): void {
    const context = acquireSharedAudioContext();
    this.analyser = context.createAnalyser();
    this.analyser.fftSize = this.frequencyBinCount * 2;
    this.input = this.analyser;
    if (this.kind === 'beat') {
      this.analyser.smoothingTimeConstant = BEAT_SMOOTHING;
      const lowpass = context.createBiquadFilter();
      lowpass.type = 'lowpass';
      lowpass.frequency.value = LOWPASS_CUTOFF_HZ;
      lowpass.Q.value = LOWPASS_Q;
      lowpass.connect(this.analyser);
      this.input = lowpass;
    }
    for (const source of this.sources) gainOf(source).connect(this.input);
  }

  getByteFrequencyData(data: Uint8Array<ArrayBuffer>): void {
    if (this.analyser) this.analyser.getByteFrequencyData(data);
    else data.fill(0);
  }

  async setSources(sources: readonly BusSource[]): Promise<void> {
    if (!taps.has(this) || !this.input) return;
    const before = this.sources;
    this.sources = new Set(sources);
    for (const source of before) if (!this.sources.has(source)) gainOf(source).disconnect(this.input);
    for (const source of this.sources) if (!before.has(source)) gainOf(source).connect(this.input);
    closeMicUnlessWanted();
    await Promise.all([
      this.sources.has('mic') ? openMic() : undefined,
      this.sources.has('media') ? routeMedia() : undefined,
    ]);
  }

  close(): void {
    if (!taps.delete(this)) return;
    if (this.input) for (const source of this.sources) gainOf(source).disconnect(this.input);
    this.input?.disconnect();
    this.input = null;
    this.analyser = null;
    closeMicUnlessWanted();
    releaseIdleAudioContext();
  }
}

/**
 * Let go of the audio device once nothing uses it. The video would stop with the context, so not
 * while it is routed; nor under a recording, whose sound would stop short of its picture.
 */
export function releaseIdleAudioContext(): void {
  if (taps.size || shaderInput || shaderListeners.size || currentRoute()) return;
  if (sharedContext?.state === 'running') void sharedContext.suspend().catch(() => undefined);
}

/** Start listening. Call from a user gesture: browsers require one before audio runs. */
export function openAudioTap(kind: AudioTapKind): AudioTap {
  const tap = new Tap(kind);
  tap.build();
  taps.add(tap);
  watchContext();
  resumeIfUsed();
  return tap;
}

function resumeIfUsed(): void {
  if (!sharedContext || sharedContext.state === 'running' || sharedContext.state === 'closed') return;
  if (taps.size || currentRoute()) void sharedContext.resume().catch(() => undefined);
}

let watching = false;
/** A context the browser suspended, or never let start, carries on with the next gesture. */
function watchContext(): void {
  if (watching) return;
  watching = true;
  for (const type of ['pointerdown', 'keydown']) window.addEventListener(type, resumeIfUsed);
  document.addEventListener('visibilitychange', resumeIfUsed);
}

/**
 * Shader sound, before its volume control; null when it stops (then releaseIdleAudioContext, unless
 * it starts again at once). The node is on the shared context.
 */
export function setShaderAudioInput(node: AudioNode | null): void {
  shaderInput?.disconnect();
  shaderInput = node;
  node?.connect(gainOf('shader'));
  for (const listener of shaderListeners) if (node?.context === listener.context) node.connect(listener);
}

/**
 * Connect `node`, on the shared context, to the shader sound as it is generated: before the volume
 * and without the gain that is meant for the visuals. Silent while there is none. Returns the undo.
 */
export function listenToShaderAudio(node: AudioNode): () => void {
  shaderListeners.add(node);
  if (shaderInput?.context === node.context) shaderInput.connect(node);
  return () => {
    if (!shaderListeners.delete(node)) return;
    if (shaderInput?.context === node.context) shaderInput.disconnect(node);
    releaseIdleAudioContext();
  };
}

function connectMic(): void {
  if (!micStream || micNode) return;
  micNode = acquireSharedAudioContext().createMediaStreamSource(micStream);
  micNode.connect(gainOf('mic'));
}

async function requestMic(): Promise<void> {
  try {
    micStream = await navigator.mediaDevices.getUserMedia({ audio: true });
    connectMic();
  } catch (e) {
    stopMic();
    throw new BusSourceError('mic', e);
  }
}

function openMic(): Promise<void> {
  if (micStream) return Promise.resolve();
  if (!micOpening) {
    micOpening = requestMic();
    const done = () => {
      micOpening = null;
      closeMicUnlessWanted(); // nobody may be waiting for it any more
    };
    micOpening.then(done, done);
  }
  return micOpening;
}

/** Stops the tracks, which turns the browser's indicator off. */
function stopMic(): void {
  micNode?.disconnect();
  micNode = null;
  for (const track of micStream?.getTracks() ?? []) track.stop();
  micStream = null;
}

function closeMicUnlessWanted(): void {
  if (micStream && !wanted('mic')) stopMic();
}

/**
 * The page's video. Nothing happens to it until a tap listens to 'media': from then on it plays
 * through the shared context, as createMediaElementSource takes it off the speakers for good.
 */
export function attachMediaElement(element: HTMLMediaElement): () => void {
  mediaElement = element;
  if (routes.has(element)) connectRoute();
  else if (wanted('media')) routeMedia().catch((e) => console.error('[audio]', e));
  return () => {
    const route = currentRoute();
    route?.source.disconnect();
    if (mediaElement === element) mediaElement = null;
  };
}

/**
 * Mute the video for the speakers. A muted element is silent in the graph too, so once it is
 * routed the mute moves behind the point where the visuals listen.
 */
export function setMediaMuted(muted: boolean): void {
  mediaMuted = muted;
  if (!mediaElement) return;
  const route = currentRoute();
  mediaElement.muted = muted && !route;
  if (route) route.speakers.gain.value = muted ? 0 : 1;
}

function connectRoute(): void {
  const route = currentRoute();
  if (!route) return;
  route.source.connect(route.speakers);
  route.source.connect(gainOf('media'));
  setMediaMuted(mediaMuted);
}

async function routeMedia(): Promise<void> {
  const element = mediaElement;
  if (!element || currentRoute()) return;
  const context = acquireSharedAudioContext();
  // A suspended context stops the playback of an element routed into it.
  if (context.state !== 'running') await context.resume();
  if (element !== mediaElement || context !== sharedContext || routes.has(element) || !wanted('media')) return;
  try {
    const source = context.createMediaElementSource(element);
    const speakers = context.createGain();
    speakers.connect(context.destination);
    routes.set(element, { context, source, speakers });
  } catch (e) {
    throw new BusSourceError('media', e);
  }
  connectRoute();
}
