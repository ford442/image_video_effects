/**
 * WorkerWebGPUBackend.ts
 *
 * Main-thread proxy for the TS WebGPU renderer running in the render worker
 * (#1314 WP-1). It has the same surface as WebGPURenderer (WebGPUBackendApi),
 * so RendererManager, hooks and App are unchanged.
 *
 *  - The canvas is transferred to the worker. The worker runs the boot probe
 *    and owns the GPUDevice; this side publishes the probe breadcrumb so the
 *    failure overlay still works.
 *  - Per-frame input (mouse, sliders, audio, ripples) is coalesced into one
 *    `frameInput` message per main-thread animation frame.
 *  - Video: a VideoFramePump on the page's <video> feeds frames that are
 *    transferred, never copied.
 *  - Images are decoded here and transferred as ImageBitmaps.
 *  - Synchronous getters read the latest worker snapshot (~4 Hz) or the
 *    optimistic local shadow (slots, params, input source).
 */

import { loadDisplayP3 } from '../../services/displayP3';
import { DEFAULT_FORMAT_CAPABILITIES, DeviceFormatCapabilities, InternalColorFormat } from '../../config/formatPolicy';
import { createDefaultBreadcrumbs } from '../../gpuChores/types';
import { reportError } from '../ErrorHandling';
import { modulationStore, type BeatSnapshot, type ModulationSnapshot } from '../../modulation/store';
import { VideoFramePump, VideoIngestStats } from '../media/videoFramePump';
import type { MultipassGraphDef } from '../multipassGraph';
import type { RuntimeSimRingRequest } from '../runtimeGraphs';
import type { PassTiming } from '../passTimings';
import type { DeviceLossInfo, GPUTimings, RendererConfig, SlotZoomParamsUpdate, UncappedBenchResult } from '../Renderer';
import type { InputSource } from '../types';
import { createFrameStats, type FrameStats } from '../webgpu/deviceCounters';
import { resolveCanvasColorOptIns } from '../webgpu/device';
import { snapNodeScale } from '../webgpu/nodeScale';
import type { SlotMode } from '../webgpu/webgpuConstants';
import type { WebGPUBackendApi } from '../webgpuBackendApi';
import type { AttachOutputResult, OutputCanvas, OutputCaptureOptions, OutputCaptureResult, OutputStatus } from '../webgpu/outputs';
import type { PacingStatus } from '../../output/framePacer';
import type { WebGpuProbeHandoff } from '../webgpuBootProbe';
import {
  publishWebGpuProbeBreadcrumb,
  updateWebGpuProbeColor,
  type CanvasColorState,
  type DisplayP3Result,
} from '../webgpuBootProbe';
import type { FrameInput, RenderEvent, RenderInitInfo, RenderSnapshot, TestRenderState } from './protocol';
import type { FrameInputSnapshot, OfflineAudioRequest, OfflineRenderInfo, OfflineRenderOptions } from '../offlineRender';

/** A 4K frame of a deep graph on a slow GPU (or SwiftShader) can take a while. */
const OFFLINE_RPC_TIMEOUT_MS = 180_000;
import { connectRenderWorker, RenderWorkerClient } from './renderWorkerClient';
import { registerShaderCompileService } from '../../utils/shaderCompileService';
import { claimDeviceGeneration, clearRendererDevice, publishRendererDevice } from '../deviceRegistry';
import { canShareMemory, createInputRingBuffer, InputRingWriter } from './inputRing';
import { PHYSICAL_SLOT_LIMIT } from '../slotOrchestrator';
import { defaultSlotLayer, normalizeSlotLayer, type SlotLayer } from '../layerState';
import type { HdrToneMapSettings } from '../../services/hdrOutput';
import type { PresentQualitySettings } from '../../services/presentQuality';
import type { AudioOutDiagnostics, DirectPresentStatus, ShaderPrecisionInfo } from '../WebGPURenderer';
import { createAudioChannel, type AudioChannelEnd } from '../audioChannel/channel';

const FFT_BINS = 128;

type SlotShadow = { shaderId: string | null; enabled: boolean; mode: SlotMode; layer: SlotLayer };

const WALL_CLOCK_TIMINGS: GPUTimings = {
  parallelTime: 0,
  chainedTime: 0,
  totalTime: 0,
  available: false,
  timingSource: 'wall-clock',
};

/** Canvases whose control moved to a render worker (unusable for other backends). */
const transferredCanvases = new WeakSet<HTMLCanvasElement>();

export function isCanvasTransferred(canvas: HTMLCanvasElement | null | undefined): boolean {
  return !!canvas && transferredCanvases.has(canvas);
}

async function spawnAndConnect(): Promise<RenderWorkerClient> {
  const { spawnRenderWorker } = await import('./renderWorkerSpawn');
  return connectRenderWorker(spawnRenderWorker());
}

/** A failure breadcrumb for problems before the worker could run the probe. */
function publishWorkerFailure(reason: string): void {
  publishWebGpuProbeBreadcrumb({
    ok: false,
    finishedAt: new Date().toISOString(),
    userAgent: typeof navigator !== 'undefined' ? navigator.userAgent : '',
    userAgentBrands: [],
    attempts: [],
    failedStage: 'requestAdapter',
    lastError: `render worker: ${reason}`,
    backend: 'webgpu',
    renderThread: 'worker',
  });
}

function scheduleOnMainFrame(cb: () => void): void {
  if (typeof requestAnimationFrame === 'function') requestAnimationFrame(cb);
  else setTimeout(cb, 16);
}

function absoluteUrl(url: string): string {
  try {
    return new URL(url, document.baseURI).href;
  } catch {
    return url;
  }
}

export class WorkerWebGPUBackend implements WebGPUBackendApi {
  readonly backendKind = 'webgpu' as const;
  readonly renderThread: 'main' | 'worker' = 'worker';
  initialized = false;
  /** The device generation this proxy and its worker serve; the worker ignores any other. */
  readonly deviceGeneration = claimDeviceGeneration();

  private client: RenderWorkerClient | null = null;
  private unsubscribe: (() => void) | null = null;
  private info: RenderInitInfo | null = null;
  private snap: RenderSnapshot | null = null;

  private readonly slots: SlotShadow[] = Array.from({ length: PHYSICAL_SLOT_LIMIT }, () => ({
    shaderId: null,
    enabled: false,
    mode: 'chained' as SlotMode,
    layer: defaultSlotLayer(),
  }));
  private readonly slotParams: [number, number, number, number][] = Array.from(
    { length: PHYSICAL_SLOT_LIMIT },
    (): [number, number, number, number] => [0.5, 0.5, 0.5, 0.5],
  );
  private readonly dirtySlots = new Set<number>();
  private pending: FrameInput = {};
  private flushScheduled = false;

  private inputSource: InputSource = 'image';
  private generatorId: string | null = null;
  private colorFormat: InternalColorFormat | null = null;
  private video: HTMLVideoElement | null = null;
  private pump: VideoFramePump | null = null;
  private cpuImage: HTMLImageElement | HTMLCanvasElement | null = null;
  private readonly cachedIds = new Set<string>();
  private readonly audio = { bass: 0, mid: 0, treble: 0, freqBins: new Float32Array(FFT_BINS) };
  private lastFrameImage = '';
  /** SAB input ring when the page and the worker are cross-origin isolated (#1314 C3). */
  private ring: InputRingWriter | null = null;
  private unregisterCompiler: (() => void) | null = null;
  private unsubscribeDied: (() => void) | null = null;
  /** The worker lost its device or died: nothing more is sent, `initialized` stays false. */
  private lost = false;
  /** The client was shut down: late events from the old worker are ignored. */
  private shutdown = false;
  private fatalErrorHandler: ((message: string, info?: DeviceLossInfo) => void) | null = null;
  private lastDeviceLoss: DeviceLossInfo | null = null;
  private unsubscribeModulation: (() => void) | null = null;

  constructor(
    private readonly config: RendererConfig,
    private readonly connect: () => Promise<RenderWorkerClient> = spawnAndConnect,
  ) {}

  /** Transfers `canvas` to the worker; it cannot be used for another backend afterwards. */
  async init(canvas: HTMLCanvasElement | OffscreenCanvas, _handoff?: WebGpuProbeHandoff): Promise<boolean> {
    if (typeof HTMLCanvasElement === 'undefined' || !(canvas instanceof HTMLCanvasElement)) return false;
    try {
      this.client = await this.connect();
    } catch (e) {
      console.warn('[RenderWorker] worker failed to start:', e);
      publishWorkerFailure(`failed to start (${e instanceof Error ? e.message : String(e)})`);
      return false;
    }
    this.client.setGeneration(this.deviceGeneration);
    const { caps } = this.client;
    if (!caps.gpu || !caps.offscreenWebgpu) {
      console.warn(`[RenderWorker] no WebGPU in the worker (gpu=${caps.gpu}, offscreen=${caps.offscreenWebgpu})`);
      publishWorkerFailure(`no WebGPU in the worker (gpu=${caps.gpu}, offscreenWebgpu=${caps.offscreenWebgpu})`);
      this.shutdownClient();
      return false;
    }

    let offscreen: OffscreenCanvas;
    try {
      offscreen = canvas.transferControlToOffscreen();
      transferredCanvases.add(canvas);
    } catch (e) {
      console.warn('[RenderWorker] transferControlToOffscreen failed:', e);
      publishWorkerFailure('transferControlToOffscreen failed');
      this.shutdownClient();
      return false;
    }

    this.unsubscribe = this.client.onEvent((event) => this.onEvent(event));
    // Shared memory needs isolation on both sides (COOP same-origin + COEP credentialless).
    const ringBuffer = canShareMemory() && caps.crossOriginIsolated && caps.sharedArrayBuffer
      ? createInputRingBuffer()
      : undefined;
    try {
      this.info = await this.client.rpc({
        type: 'init',
        canvas: offscreen,
        config: this.config,
        colorOptIns: resolveCanvasColorOptIns(undefined, undefined, loadDisplayP3()),
        appBaseUrl: absoluteUrl('.'),
        generation: this.deviceGeneration,
        ...(ringBuffer ? { inputRing: ringBuffer } : {}),
      });
    } catch (e) {
      console.warn('[RenderWorker] init failed:', e);
      publishWorkerFailure(`init failed (${e instanceof Error ? e.message : String(e)})`);
      this.shutdownClient();
      return false;
    }
    publishWebGpuProbeBreadcrumb({ ...this.info.probe, renderThread: 'worker' });
    this.initialized = this.info.ok;
    if (!this.info.ok) {
      console.warn(`[RenderWorker] ${this.info.lastInitError ?? 'init failed'}`);
      this.shutdownClient();
      return false;
    }
    if (ringBuffer) this.ring = new InputRingWriter(ringBuffer);
    const client = this.client;
    this.unsubscribeDied = client.onDied((message) => this.onWorkerDied(message));
    this.unregisterCompiler = registerShaderCompileService({
      supportsSubgroups: !!this.info.supportsSubgroups,
      compile: (id, code) => client.rpc({ type: 'compileCheck', id, code }),
    });
    publishRendererDevice(null, { supportsSubgroups: !!this.info.supportsSubgroups, thread: 'worker', owner: this });
    // The worker cannot see the page URL: forward its kill switch.
    if (typeof location !== 'undefined' && new URLSearchParams(location.search).has('no_direct_present')) {
      client.send({ type: 'setDirectPresentEnabled', enabled: false });
    }
    this.forwardModulation(client);
    console.log('✅ TypeScript WebGPU renderer running in the render worker');
    return true;
  }

  async destroy(): Promise<void> {
    this.pump?.detach();
    this.pump = null;
    const client = this.client;
    if (client) {
      try {
        await client.rpc({ type: 'dispose' }, 5000);
      } catch {
        /* worker gone or slow: terminate anyway */
      }
    }
    this.shutdownClient();
    this.initialized = false;
  }

  releaseExclusiveGpu(): Promise<void> {
    return this.destroy();
  }

  /**
   * The modulation bus lives in the worker (#1513): send the current routes now (fresh
   * worker or device-loss recovery) and every change after; no per-frame round trip.
   */
  private forwardModulation(client: RenderWorkerClient): void {
    const send = ({ routes, bpm }: ModulationSnapshot) => client.send({ type: 'setModulation', routes: [...routes], bpm });
    send(modulationStore.getSnapshot());
    const offRoutes = modulationStore.subscribe(send);
    const offExternal = modulationStore.subscribeExternal((values) => client.send({ type: 'setModulationExternal', values }));
    // Beat grid + media clock: their own messages, sent on change (never per frame).
    const sendBeat = ({ grid, live }: BeatSnapshot) => client.send({ type: 'setBeatGrid', grid, live });
    sendBeat(modulationStore.getBeatSnapshot());
    client.send({ type: 'syncBeatClock', anchor: modulationStore.getBeatAnchor() });
    const offBeat = modulationStore.subscribeBeat(sendBeat);
    const offBeatClock = modulationStore.subscribeBeatClock((anchor) => client.send({ type: 'syncBeatClock', anchor }));
    this.unsubscribeModulation = () => { offRoutes(); offExternal(); offBeat(); offBeatClock(); };
  }

  private shutdownClient(): void {
    this.shutdown = true;
    this.unsubscribeModulation?.();
    this.unsubscribeModulation = null;
    this.ring = null;
    clearRendererDevice('render worker shut down', this);
    this.unregisterCompiler?.();
    this.unregisterCompiler = null;
    this.unsubscribeDied?.();
    this.unsubscribeDied = null;
    this.unsubscribe?.();
    this.unsubscribe = null;
    this.client?.terminate();
    this.client = null;
  }

  private onEvent(event: RenderEvent): void {
    if (this.shutdown) return;
    if (event.type === 'snapshot') {
      this.snap = event.snapshot;
      // A lost worker never comes back; only a new backend (new worker) renders again.
      this.initialized = !this.lost && event.snapshot.initialized;
      // The snapshot is authoritative: the worker's pipeline LRU (#1449) evicts, so
      // replace rather than merge or evicted ids would read as cached forever.
      this.cachedIds.clear();
      for (const id of event.snapshot.cachedShaderIds) this.cachedIds.add(id);
    } else if (event.type === 'error') {
      reportError(event.error);
    } else if (event.type === 'deviceLost') {
      this.onDeviceLost(event.reason, event.message);
    }
  }

  private onDeviceLost(reason: string, message: string): void {
    this.markLost({ kind: 'device-lost', reason, message, at: Date.now() }, `GPU device lost in the render worker (${reason})`);
  }

  /** The worker crashed (uncaught error): its device went with it. Recover like a loss (#1395). */
  private onWorkerDied(message: string): void {
    if (this.shutdown) return;
    this.markLost(
      { kind: 'worker-died', reason: 'render worker crashed', message, at: Date.now() },
      `Render worker crashed (${message})`,
    );
  }

  private markLost(info: DeviceLossInfo, fatalMessage: string): void {
    if (this.lost) return;
    this.lost = true;
    this.initialized = false;
    this.pump?.detach();
    this.pump = null;
    this.ring = null;
    this.pending = {};
    this.dirtySlots.clear();
    clearRendererDevice(info.kind === 'worker-died' ? 'render worker crashed' : 'device lost', this);
    this.unregisterCompiler?.();
    this.unregisterCompiler = null;
    this.lastDeviceLoss = info;
    this.fatalErrorHandler?.(fatalMessage, info);
  }

  setFatalErrorHandler(handler: ((message: string, info?: DeviceLossInfo) => void) | null): void {
    this.fatalErrorHandler = handler;
  }

  getLastDeviceLoss(): DeviceLossInfo | null {
    return this.lastDeviceLoss;
  }

  /** Test hook (?testMode=1): the worker destroys its device and reports a runtime loss. */
  simulateDeviceLoss(): boolean {
    if (!this.client || this.lost || !this.initialized) return false;
    this.client.send({ type: 'simulateDeviceLoss' });
    return true;
  }

  // ── Per-frame input: coalesced, one message per main animation frame ──────

  private markDirty(): void {
    if (this.flushScheduled) return;
    this.flushScheduled = true;
    scheduleOnMainFrame(() => this.flush());
  }

  /** Exposed for tests; normally runs on the next animation frame. */
  flush(): void {
    this.flushScheduled = false;
    const client = this.client;
    if (!client || this.lost) return;
    const input = this.pending;
    this.pending = {};
    if (this.dirtySlots.size > 0) {
      input.slotParams = [];
      for (const slot of this.dirtySlots) {
        const p = this.slotParams[slot];
        if (p) input.slotParams.push([slot, p[0], p[1], p[2], p[3]]);
      }
      this.dirtySlots.clear();
    }
    const pump = this.pump;
    if (pump) {
      const frame = pump.takeLatest();
      if (frame) client.send({ type: 'videoFrame', frame });
      const stats = pump.getStats();
      input.videoStats = { missedFrames: stats.missedFrames, droppedFrames: stats.droppedFrames };
      // Keep forwarding frames while a video source is attached.
      this.markDirty();
    }
    if (Object.keys(input).length > 0) client.send({ type: 'frameInput', input });
  }

  /** 'sab' when input is written straight into shared memory, else coalesced messages. */
  get inputChannel(): 'sab' | 'postMessage' {
    return this.ring ? 'sab' : 'postMessage';
  }

  updateMouse(x: number, y: number): void {
    if (this.ring) {
      this.ring.setMouse(x, y);
      return;
    }
    this.pending.mouse = [x, y];
    this.markDirty();
  }

  setParam(name: string, value: number): void {
    switch (name) {
      case 'mouseDown':
        if (this.ring) {
          this.ring.setMouseDown(value > 0);
          break;
        }
        this.pending.mouseDown = value > 0;
        this.markDirty();
        break;
      case 'zoomParam1': this.updateSlotParams({ zoomParam1: value }, 0); break;
      case 'zoomParam2': this.updateSlotParams({ zoomParam2: value }, 0); break;
      case 'zoomParam3': this.updateSlotParams({ zoomParam3: value }, 0); break;
      case 'zoomParam4': this.updateSlotParams({ zoomParam4: value }, 0); break;
    }
  }

  updateAudioData(bass: number, mid: number, treble: number): void {
    this.audio.bass = bass;
    this.audio.mid = mid;
    this.audio.treble = treble;
    if (this.ring) {
      this.ring.setAudio(bass, mid, treble);
      return;
    }
    this.pending.audio = [bass, mid, treble];
    this.markDirty();
  }

  updateAudioFrequencyBins(bins: Float32Array): void {
    this.audio.freqBins.set(bins.subarray(0, FFT_BINS));
    if (this.ring) {
      this.ring.setBins(bins);
      return;
    }
    // Copy: the caller reuses its array, and ours is transferred.
    this.pending.bins = bins.slice();
    this.markDirty();
  }

  setSlotParams(slotIndex: number, p1: number, p2: number, p3: number, p4: number): void {
    this.updateSlotParams({ zoomParam1: p1, zoomParam2: p2, zoomParam3: p3, zoomParam4: p4 }, slotIndex);
  }

  updateSlotParams(params: SlotZoomParamsUpdate, slotIndex = 0): void {
    const target = this.slotParams[slotIndex];
    if (!target) return;
    if (params.zoomParam1 !== undefined) target[0] = params.zoomParam1;
    if (params.zoomParam2 !== undefined) target[1] = params.zoomParam2;
    if (params.zoomParam3 !== undefined) target[2] = params.zoomParam3;
    if (params.zoomParam4 !== undefined) target[3] = params.zoomParam4;
    if (this.ring) {
      this.ring.setSlotParams(slotIndex, target);
      return;
    }
    this.dirtySlots.add(slotIndex);
    this.markDirty();
  }

  addRipple(x: number, y: number): void {
    if (this.ring) {
      this.ring.pushRipple(x, y);
      return;
    }
    (this.pending.ripples ??= []).push([x, y]);
    this.markDirty();
  }

  clearRipples(): void {
    if (this.ring) {
      this.ring.clearRipples();
      return;
    }
    this.pending.clearRipples = true;
    this.pending.ripples = [];
    this.markDirty();
  }

  /** Device-loss replay: ripples with their age, so they resume mid-animation. */
  restoreRipples(ripples: ReadonlyArray<readonly [number, number, number]>): void {
    this.client?.send({ type: 'restoreRipples', ripples: ripples.map(([x, y, age]) => [x, y, age]) });
  }

  // ── Slots and shaders (optimistic shadow + command) ───────────────────────

  async loadShader(id: string, url: string): Promise<boolean> {
    if (!this.client) return false;
    const ok = await this.client.rpc({ type: 'loadShader', id, url: absoluteUrl(url) });
    if (ok) this.cachedIds.add(id);
    return ok;
  }

  preloadShader(id: string, url: string): Promise<boolean> {
    return this.loadShader(id, url);
  }

  isShaderCached(id: string): boolean {
    return this.cachedIds.has(id);
  }

  warmShaders(entries: Array<{ id: string; url: string }>): void {
    this.client?.send({
      type: 'warmShaders',
      entries: entries.map((e) => ({ id: e.id, url: absoluteUrl(e.url) })),
    });
  }

  /** The worker realm has its own graph overlay: forward the draft (fresh object per edit). */
  setRuntimeGraph(id: string, graph: MultipassGraphDef | null, simRing: RuntimeSimRingRequest | null = null): void {
    this.client?.send({ type: 'setRuntimeGraph', id, graph, simRing });
  }

  setActiveShader(id: string): void {
    this.slots.forEach((slot, i) => {
      this.slots[i] = { shaderId: i === 0 ? id : null, enabled: i === 0, mode: 'chained', layer: slot.layer };
    });
    this.client?.send({ type: 'setActiveShader', id });
  }

  setSlotShader(index: number, id: string): void {
    const slot = this.slots[index];
    if (!slot) return;
    this.slots[index] = { shaderId: id, enabled: !!id, mode: slot.mode, layer: slot.layer };
    this.client?.send({ type: 'setSlotShader', index, id });
  }

  setSlotLayer(index: number, layer: SlotLayer): void {
    const slot = this.slots[index];
    if (!slot) return;
    slot.layer = normalizeSlotLayer(layer);
    this.client?.send({ type: 'setSlotLayer', index, layer: slot.layer });
  }

  getSlotLayer(index: number): SlotLayer | null {
    const layer = this.slots[index]?.layer;
    return layer ? { ...layer, mask: { ...layer.mask } } : null;
  }

  getCompositorStats(): { layers: number; bytes: number; compositesLastFrame: number } {
    return { ...(this.snap?.compositor ?? { layers: 0, bytes: 0, compositesLastFrame: 0 }) };
  }

  setSlotEnabled(index: number, enabled: boolean): void {
    const slot = this.slots[index];
    if (slot) slot.enabled = enabled;
    this.client?.send({ type: 'setSlotEnabled', index, enabled });
  }

  setSlotMode(index: number, mode: SlotMode): void {
    const slot = this.slots[index];
    if (slot) slot.mode = mode;
    this.client?.send({ type: 'setSlotMode', index, mode });
  }

  getSlotMode(index: number): SlotMode | null {
    return this.slots[index]?.mode ?? null;
  }

  getSlotState(index: number): SlotShadow | null {
    const slot = this.slots[index];
    return slot ? { ...slot, layer: { ...slot.layer, mask: { ...slot.layer.mask } } } : null;
  }

  setInputSource(source: InputSource): void {
    this.inputSource = source;
    this.client?.send({ type: 'setInputSource', source });
  }

  getInputSource(): InputSource {
    return this.inputSource;
  }

  /** The generative source (webgpu/generator.ts) lives in the worker's renderer; this mirrors the choice. */
  setGenerator(id: string | null): void {
    this.generatorId = id ? id : null;
    this.client?.send({ type: 'setGenerator', id: this.generatorId });
  }

  getGenerator(): string | null {
    return this.generatorId;
  }

  setGeneratorParams(p1: number, p2: number, p3: number, p4: number): void {
    this.client?.send({ type: 'setGeneratorParams', params: [p1, p2, p3, p4] });
  }

  // ── Media ──────────────────────────────────────────────────────────────────

  /** Idempotent (called every rAF). The worker receives this element's frames. */
  setVideo(video: HTMLVideoElement | undefined): void {
    const next = video ?? null;
    if (this.video === next) return;
    if (this.lost) {
      // Remembered for readRendererVideo(); the recovered backend pumps it.
      this.video = next;
      return;
    }
    this.pump?.detach();
    this.pump = null;
    this.video = next;
    const canPump =
      !!next &&
      !!this.client?.caps.videoFrame &&
      typeof VideoFrame !== 'undefined' &&
      typeof (next as HTMLVideoElement & { requestVideoFrameCallback?: unknown }).requestVideoFrameCallback === 'function';
    if (next && canPump) this.pump = new VideoFramePump(next);
    this.client?.send({ type: 'setVideoActive', active: !!this.pump });
    if (this.pump) this.markDirty();
  }

  /** The worker drives its own frame loop; nothing to do per main-thread rAF. */
  updateVideoFrame(): void {}

  async loadImage(url: string): Promise<string> {
    try {
      const img = new Image();
      img.crossOrigin = 'anonymous';
      img.src = url;
      await img.decode();
      this.cpuImage = img;
      await this.sendBitmap(await createImageBitmap(img));
      return url;
    } catch (error) {
      const message = (error as Error | null)?.message || String(error);
      const text = `Failed to load image "${url}": ${message}`;
      reportError({ type: 'media-load', message: text, recoverable: true });
      // decode() rejects with a DOMException that names no URL and has no stack: uncaught, it
      // showed up as an empty page error. Throw a real Error, as the page renderer does.
      throw new Error(text, { cause: error });
    }
  }

  async loadImageFromElement(
    element: HTMLCanvasElement | HTMLImageElement,
  ): Promise<{ width: number; height: number } | null> {
    try {
      await this.sendBitmap(await createImageBitmap(element));
    } catch (e) {
      console.warn('[RenderWorker] loadImageFromElement failed:', e);
      return null;
    }
    this.cpuImage = element;
    return { width: this.config.width, height: this.config.height };
  }

  private async sendBitmap(bitmap: ImageBitmap): Promise<void> {
    if (!this.client) {
      bitmap.close();
      return;
    }
    await this.client.rpc({ type: 'loadImageBitmap', bitmap });
  }

  getCpuInputBitmap(): HTMLCanvasElement | HTMLImageElement | HTMLVideoElement | null {
    if (this.inputSource === 'generative') return null;
    if (this.inputSource === 'video' || this.inputSource === 'webcam' || this.inputSource === 'live') {
      return this.video ?? this.cpuImage;
    }
    return this.cpuImage ?? this.video;
  }

  updateDepthMap(data: Float32Array, width: number, height: number): void {
    this.client?.send({ type: 'updateDepthMap', data: data.slice(), width, height });
  }

  // ── Quality / performance (commands) ───────────────────────────────────────

  setResolutionScale(scale: number): void {
    this.client?.send({ type: 'setResolutionScale', scale });
  }

  setColorFormat(format: InternalColorFormat): void {
    this.colorFormat = format;
    this.client?.send({ type: 'setColorFormat', format });
  }

  setAdaptiveQuality(enabled: boolean, targetFPS = 60): void {
    this.client?.send({ type: 'setAdaptiveQuality', enabled, targetFps: targetFPS });
  }

  setMaxPassesPerFrame(cap: number): void {
    this.client?.send({ type: 'setMaxPassesPerFrame', cap });
  }

  setFramePassBudget(budget: number): void {
    this.client?.send({ type: 'setFramePassBudget', budget });
  }

  setNodeScale(slot: number, nodeId: string, scale: number): number {
    const node = this.getScalableNodes().find((n) => n.slot === slot && n.nodeId === nodeId);
    if (!node) return 1;
    this.client?.send({ type: 'setNodeScale', slot, nodeId, scale });
    return snapNodeScale(scale, node.minScale);
  }

  getNodeScales(): Record<string, number> {
    return { ...(this.snap?.nodeScales ?? {}) };
  }

  /** Device-loss replay; the worker validates each node against its own (fresh) slots. */
  restoreNodeScales(scales: Record<string, number>): void {
    if (Object.keys(scales).length > 0) this.client?.send({ type: 'restoreNodeScales', scales });
  }

  getScalableNodes(): RenderSnapshot['scalableNodes'] {
    return this.snap?.scalableNodes.map((n) => ({ ...n })) ?? [];
  }

  setSourceAutoExposure(enabled: boolean): void {
    this.client?.send({ type: 'setSourceAutoExposure', enabled });
  }

  setHdrToneMap(settings: HdrToneMapSettings): void {
    this.client?.send({ type: 'setHdrToneMap', settings: { ...settings } });
  }

  setPresentQuality(settings: PresentQualitySettings): void {
    this.client?.send({ type: 'setPresentQuality', settings: { ...settings } });
  }

  setShaderF16Enabled(enabled: boolean): void {
    // The worker clears its pipeline cache; drop our view of it too until the next snapshot.
    this.cachedIds.clear();
    this.client?.send({ type: 'setShaderF16Enabled', enabled });
  }

  setDirectPresentEnabled(enabled: boolean): void {
    this.client?.send({ type: 'setDirectPresentEnabled', enabled });
  }

  getDirectPresentStatus(): DirectPresentStatus {
    return { ...(this.snap?.directPresent ?? { available: false, enabled: true, active: false, reason: 'storage-unavailable' }) };
  }

  getShaderPrecisionInfo(): ShaderPrecisionInfo {
    const info = this.snap?.shaderPrecision;
    return info ? { ...info, precisions: { ...info.precisions } } : { supported: false, enabled: false, precisions: {} };
  }

  applyTestRenderState(state: TestRenderState): void {
    this.flush();
    this.client?.send({ type: 'applyTestRenderState', state });
  }

  supportsCanvasCopySrc(): boolean {
    return !!this.info?.canvasCopySrc;
  }

  setCanvasCopySrc(enabled: boolean): boolean {
    if (enabled && !this.supportsCanvasCopySrc()) return false;
    this.client?.send({ type: 'setCanvasCopySrc', enabled });
    return true;
  }

  /**
   * Cue crossfade: the worker freezes the picture it last presented and dissolves it into
   * the next frames. Fire-and-forget; false when nothing was sent (lost, not started). A
   * duration of 0 is sent too: it is a hard cut that also ends a fade still running.
   */
  startCrossfade(durationMs: number): boolean {
    if (!this.client || this.lost || !Number.isFinite(durationMs) || durationMs < 0) return false;
    this.client.send({ type: 'startCrossfade', durationMs });
    return true;
  }

  /**
   * Shader audio: the worker streams samples straight to whoever holds the returned end (the
   * AudioWorklet). A lost worker just stops writing; the player runs dry until the next backend's
   * channel (RendererManager.setAudioOutSink).
   */
  openAudioOut(sampleRate: number): AudioChannelEnd | null {
    if (!this.client || this.lost) return null;
    const { caps } = this.client;
    const { producer, player } = createAudioChannel(canShareMemory() && caps.crossOriginIsolated && caps.sharedArrayBuffer);
    this.client.send({ type: 'startAudioOut', channel: producer, sampleRate });
    return player;
  }

  closeAudioOut(): void {
    this.client?.send({ type: 'stopAudioOut' });
  }

  getAudioOutStatus(): AudioOutDiagnostics | null {
    return this.lost ? null : this.snap?.audioOut ?? null;
  }

  /** Live Display P3 toggle; the worker re-negotiates on its own device and reports what applied. */
  async setDisplayP3(enabled: boolean, isHdr: boolean): Promise<DisplayP3Result | null> {
    if (!this.client) return null;
    const result = await this.client.rpc({ type: 'setDisplayP3', enabled, isHdr });
    if (!result.deferred) updateWebGpuProbeColor(result);
    return result;
  }

  getCanvasColorState(): CanvasColorState | null {
    return this.snap?.canvasColor ?? null;
  }

  /**
   * Stage outputs: hand a stage window's OffscreenCanvas to the worker, which configures it
   * on its own device and presents the program to it every frame. The canvas is transferred.
   */
  async attachOutput(
    id: string,
    canvas: OutputCanvas,
    width: number,
    height: number,
    config: unknown,
  ): Promise<AttachOutputResult> {
    if (!this.client || this.lost) return { ok: false, error: 'render worker is not running' };
    if (typeof OffscreenCanvas === 'undefined' || !(canvas instanceof OffscreenCanvas)) {
      return { ok: false, error: 'the render worker needs a transferable OffscreenCanvas' };
    }
    return this.client.rpc({ type: 'attachOutput', id, canvas, width, height, config });
  }

  detachOutput(id: string): void {
    this.client?.send({ type: 'detachOutput', id });
  }

  setOutputConfig(id: string, config: unknown): void {
    this.client?.send({ type: 'setOutputConfig', id, config });
  }

  setOutputSize(id: string, width: number, height: number): void {
    this.client?.send({ type: 'setOutputSize', id, width, height });
  }

  getOutputStatus(): OutputStatus[] {
    return this.snap?.outputs?.map((o) => ({ ...o })) ?? [];
  }

  /**
   * Read back one output's warped picture from the worker's device (on demand: screenshots,
   * warp goldens). The RGBA buffer is transferred, not copied.
   */
  async captureOutputFrame(id: string, options: OutputCaptureOptions = {}): Promise<OutputCaptureResult> {
    if (!this.client || this.lost) return { ok: false, error: 'render worker is not running' };
    return this.client.rpc({ type: 'captureOutputFrame', id, width: options.width, height: options.height });
  }

  /** Stage pacing master (null: the main canvas loop). The worker falls back by itself if the stage stalls. */
  setPacingMaster(id: string | null): void {
    this.client?.send({ type: 'setPacingMaster', id });
  }

  /** Relay one rAF tick of the pacing master's stage window (~60-240 Hz; a tiny message, no reply). */
  paceTick(id: string): void {
    this.client?.send({ type: 'pacingTick', id });
  }

  /** Who paces the worker's loop right now (refreshed with the snapshot, ~4 Hz). */
  getPacingStatus(): PacingStatus | null {
    return this.snap?.pacing ? { ...this.snap.pacing } : null;
  }

  // ── Offline render (#1401): the worker steps its own clock, no rAF ─────────

  private offlineActive = false;

  isOfflineRenderActive(): boolean {
    return this.offlineActive;
  }

  getMaxTextureDimension2D(): number {
    return this.info?.maxTextureDimension2D ?? 0;
  }

  async beginOfflineRender(options: OfflineRenderOptions): Promise<OfflineRenderInfo> {
    if (!this.client || this.lost) throw new Error('render worker is not running');
    // Whatever the page queued so far belongs to the live picture: send it before the gate.
    this.flush();
    this.offlineActive = true;
    try {
      return await this.client.rpc({ type: 'beginOfflineRender', options: { ...options } }, OFFLINE_RPC_TIMEOUT_MS);
    } catch (e) {
      this.offlineActive = false;
      throw e;
    }
  }

  /** The presented frame at exactly `timeSec`, rendered and grabbed in the worker, transferred here. */
  async renderFrameAt(timeSec: number, input: FrameInputSnapshot = {}): Promise<VideoFrame | null> {
    if (!this.client || this.lost) {
      input.videoFrame?.close();
      throw new Error('render worker is not running');
    }
    return this.client.rpc({ type: 'renderFrameAt', timeSec, input }, OFFLINE_RPC_TIMEOUT_MS);
  }

  /** The shader sound of the frame at `timeSec` (#1952), transferred here. */
  async renderAudioAt(
    timeSec: number,
    input: Omit<FrameInputSnapshot, 'videoFrame'>,
    request: OfflineAudioRequest,
  ): Promise<Float32Array<ArrayBuffer>> {
    if (!this.client || this.lost) throw new Error('render worker is not running');
    return this.client.rpc({ type: 'renderAudioAt', timeSec, input, request }, OFFLINE_RPC_TIMEOUT_MS);
  }

  async endOfflineRender(): Promise<void> {
    this.offlineActive = false;
    if (!this.client || this.lost) return;
    await this.client.rpc({ type: 'endOfflineRender' }, OFFLINE_RPC_TIMEOUT_MS);
  }

  /** VideoFrame of the next presented frame, transferred from the worker (recording). */
  async grabVideoFrame(timestampUs: number): Promise<VideoFrame | null> {
    if (!this.client) return null;
    return this.client.rpc({ type: 'grabVideoFrame', timestampUs });
  }

  /** PNG data URL of the next presented frame (the page cannot read a transferred canvas). */
  async refreshFrameImage(): Promise<string> {
    if (!this.client) return '';
    const png = await this.client.rpc({ type: 'captureFrame' });
    this.lastFrameImage = png ? `data:image/png;base64,${png}` : '';
    return this.lastFrameImage;
  }

  getFrameImage(): string {
    return this.lastFrameImage;
  }

  /** Bench only (#1080): timed in the worker, so the page's postMessage hop is excluded. */
  async benchmarkUncapped(frames: number): Promise<UncappedBenchResult | null> {
    if (!this.client) return null;
    return this.client.rpc({ type: 'benchmarkUncapped', frames }, 180_000);
  }

  async captureChoresThumbnailPng(outSize: number): Promise<string | null> {
    if (!this.client) return null;
    return this.client.rpc({ type: 'captureThumbnail', size: outSize });
  }

  // ── Snapshot-backed getters ────────────────────────────────────────────────

  getFPS(): number {
    return this.snap?.fps ?? 0;
  }

  getGPUTimings(): GPUTimings {
    return this.snap?.gpuTimings ?? { ...WALL_CLOCK_TIMINGS };
  }

  getPassTimings(): PassTiming[] {
    return this.snap?.passTimings.map((p) => ({ ...p })) ?? [];
  }

  getTimingInfo(): RenderSnapshot['timing'] {
    return this.snap?.timing ?? { source: 'wall-clock', periodNs: 0, profiledPasses: 0, overflow: 0 };
  }

  getFrameStats(): FrameStats {
    return this.snap ? { ...this.snap.frameStats } : createFrameStats();
  }

  getVideoIngestStats(): VideoIngestStats {
    const worker = this.snap?.video;
    if (worker && this.pump) return { ...worker };
    return worker ?? { ingestPath: this.video ? 'element' : 'none', framesIngested: 0, droppedFrames: 0, missedFrames: 0, queueDepth: 0 };
  }

  getVideoStatus() {
    const v = this.video;
    if (!v) return null;
    return {
      hasVideo: true, playing: !v.paused, readyState: v.readyState,
      currentTime: v.currentTime, videoWidth: v.videoWidth, videoHeight: v.videoHeight,
      ...this.getVideoIngestStats(),
    };
  }

  getAudioData() {
    return { ...this.audio, freqBins: this.audio.freqBins.slice() };
  }

  getSupportsDeepWorkgroup(): boolean {
    return !!this.info?.supportsDeepWorkgroup;
  }

  getFormatCapabilities(): DeviceFormatCapabilities {
    return this.info?.formatCapabilities ?? DEFAULT_FORMAT_CAPABILITIES;
  }

  getColorFormat(): InternalColorFormat {
    return this.snap?.colorFormat ?? this.colorFormat ?? 'rgba32float';
  }

  getHistoryLayers(): number {
    return this.snap?.historyLayers ?? 0;
  }

  getWorkingSizeCap(): number {
    return this.snap?.workingSizeCap ?? 0;
  }

  getResolutionScale(): RenderSnapshot['resolution'] {
    return this.snap?.resolution ?? {
      scale: 1,
      full: { w: this.config.width, h: this.config.height },
      scaled: { w: this.config.width, h: this.config.height },
      pixelReduction: '0%',
    };
  }

  getAdapterSummary(): string {
    return this.info?.adapterSummary ?? '';
  }

  getAdapterAttemptLabel(): string | null {
    return this.info?.adapterAttemptLabel ?? null;
  }

  getLastGraphReport(): RenderSnapshot['graphReport'] {
    return this.snap?.graphReport ?? null;
  }

  getGpuChoresBreadcrumbs(): RenderSnapshot['chores'] {
    return this.snap?.chores ?? createDefaultBreadcrumbs();
  }

  getInputEcho(): RenderSnapshot['input'] | null {
    return this.snap?.input ?? null;
  }

  /** Uncaptured GPU errors seen in the worker (newest last). */
  getGpuErrors(): string[] {
    return [...(this.snap?.gpuErrors ?? [])];
  }

  /** GPUDevices alive in this backend's worker (0 once it is lost, dead or shut down). */
  getLiveGpuDevices(): number {
    return this.lost || this.shutdown ? 0 : this.snap?.liveGpuDevices ?? 0;
  }

  /** Test hook (?testMode=1): crash the worker with an uncaught error. */
  simulateWorkerCrash(): boolean {
    if (!this.client || this.lost) return false;
    this.client.send({ type: 'simulateWorkerCrash' });
    return true;
  }
}
