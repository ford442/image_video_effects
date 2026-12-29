/**
 * protocol.ts
 *
 * Typed message protocol between the main thread and the render worker
 * (#1314 WP-1). Same style as shaderSearchProtocol.ts: discriminated unions on
 * `type`. Requests that need an answer carry a `requestId`; the worker replies
 * with an `rpcResult`.
 *
 *   main → worker   RenderCommand (fire-and-forget) | RenderRpc (request/reply)
 *   worker → main   RenderEvent
 *
 * The *_TYPES lists and the handler tables in renderWorkerHost.ts /
 * WorkerWebGPUBackend.ts are checked against each other by
 * protocol.contract.test.ts and, at compile time, by the assertions below.
 */

import type { InternalColorFormat, DeviceFormatCapabilities } from '../../config/formatPolicy';
import type { GpuChoresBreadcrumbs } from '../../gpuChores';
import type { RendererError } from '../ErrorHandling';
import type { GraphRunReport } from '../GraphRunner';
import type { VideoIngestStats } from '../media/videoFramePump';
import type { MultipassGraphDef } from '../multipassGraph';
import type { RuntimeSimRingRequest } from '../runtimeGraphs';
import type { PassTiming } from '../passTimings';
import type { GPUTimings, RendererConfig, UncappedBenchResult } from '../Renderer';
import type { InputSource } from '../types';
import type { FrameStats } from '../webgpu/deviceCounters';
import type { CanvasConfigureOptIns } from '../webgpu/device';
import type { SlotMode } from '../webgpu/webgpuConstants';
import type { SlotLayer } from '../layerState';
import type { HdrToneMapSettings } from '../../services/hdrOutput';
import type { PresentQualitySettings } from '../../services/presentQuality';
import type { AudioOutDiagnostics, DirectPresentStatus, ShaderPrecisionInfo } from '../WebGPURenderer';
import type { AudioChannelEnd } from '../audioChannel/channel';
import type { CanvasColorState, DisplayP3Result, WebGpuProbeSerializable } from '../webgpuBootProbe';
import type { ResolvedRoute } from '../../modulation/types';
import type { BeatClockAnchor, BeatGrid } from '../../modulation/beatGrid';
import type { AttachOutputResult, OutputCaptureResult, OutputStatus } from '../webgpu/outputs';
import type { PacingStatus } from '../../output/framePacer';
import type { FrameInputSnapshot, OfflineAudioRequest, OfflineRenderInfo, OfflineRenderOptions } from '../offlineRender';

export type { FrameInputSnapshot, OfflineAudioRequest, OfflineRenderInfo, OfflineRenderOptions };

/** What the worker scope supports (sent once, before init). */
export interface RenderWorkerCaps {
  gpu: boolean;
  offscreenWebgpu: boolean;
  raf: boolean;
  videoFrame: boolean;
  crossOriginIsolated: boolean;
  sharedArrayBuffer: boolean;
}

export interface TestRenderState {
  time?: number;
  mouseX?: number;
  mouseY?: number;
  bass?: number;
  mid?: number;
  treble?: number;
}

/**
 * Per-frame input coalesced on the main thread: one message per main rAF
 * instead of one per pointermove / slider tick / audio frame.
 */
export interface FrameInput {
  mouse?: [number, number];
  mouseDown?: boolean;
  audio?: [number, number, number];
  bins?: Float32Array;
  /** [slotIndex, p1, p2, p3, p4] for every slot whose params changed. */
  slotParams?: Array<[number, number, number, number, number]>;
  /** Ripples added since the last flush (stamped with the worker's clock). */
  ripples?: Array<[number, number]>;
  clearRipples?: boolean;
  /** Main-thread pump counters, folded into the worker's video stats. */
  videoStats?: { missedFrames: number; droppedFrames: number };
}

export type RenderCommand =
  | { type: 'frameInput'; input: FrameInput }
  | { type: 'setActiveShader'; id: string }
  | { type: 'setSlotShader'; index: number; id: string }
  | { type: 'setSlotEnabled'; index: number; enabled: boolean }
  | { type: 'setSlotMode'; index: number; mode: SlotMode }
  /** Compositing for one slot (#1512): blend / opacity / mask. */
  | { type: 'setSlotLayer'; index: number; layer: SlotLayer }
  | { type: 'setInputSource'; source: InputSource }
  /** The generative source (generator.ts): a shader id, or null for off; its four sliders follow. */
  | { type: 'setGenerator'; id: string | null }
  | { type: 'setGeneratorParams'; params: [number, number, number, number] }
  | { type: 'updateDepthMap'; data: Float32Array; width: number; height: number }
  | { type: 'setVideoActive'; active: boolean }
  | { type: 'videoFrame'; frame: VideoFrame }
  | { type: 'setResolutionScale'; scale: number }
  | { type: 'setColorFormat'; format: InternalColorFormat }
  | { type: 'setMaxPassesPerFrame'; cap: number }
  | { type: 'setFramePassBudget'; budget: number }
  | { type: 'setNodeScale'; slot: number; nodeId: string; scale: number }
  /** Device-loss replay: node scales of the lost backend (`${slot}:${nodeId}` → scale). */
  | { type: 'restoreNodeScales'; scales: Record<string, number> }
  /** Device-loss replay: [x, y, ageSeconds] per live ripple. */
  | { type: 'restoreRipples'; ripples: Array<[number, number, number]> }
  | { type: 'setAdaptiveQuality'; enabled: boolean; targetFps: number }
  | { type: 'setSourceAutoExposure'; enabled: boolean }
  /** HDR canvas tonemap: paper white / peak nits (#1512). */
  | { type: 'setHdrToneMap'; settings: HdrToneMapSettings }
  /** Dither and upscale filter of the present pass (Render quality). */
  | { type: 'setPresentQuality'; settings: PresentQualitySettings }
  /** The `// @requires f16` half-variant path on / off (#1512). */
  | { type: 'setShaderF16Enabled'; enabled: boolean }
  /** Direct-to-swapchain present on / off (the page's `?no_direct_present`, #1512). */
  | { type: 'setDirectPresentEnabled'; enabled: boolean }
  | { type: 'applyTestRenderState'; state: TestRenderState }
  | { type: 'setCanvasCopySrc'; enabled: boolean }
  /**
   * Cue crossfade: freeze the last presented picture and dissolve it into the frames that
   * follow over `durationMs` (the hold and the mix both live on the worker's device). The
   * page sends the duration and the start; nothing is read back. 0 is a hard cut.
   */
  | { type: 'startCrossfade'; durationMs: number }
  | { type: 'warmShaders'; entries: Array<{ id: string; url: string }> }
  /** Test hook (?testMode=1): destroy the device but report it as a runtime loss. */
  | { type: 'simulateDeviceLoss' }
  /** Test hook: raise an uncaught error in the worker, like a crash (#1395). */
  | { type: 'simulateWorkerCrash' }
  /** Graph Lab draft: register (or, with null, drop) a runtime Tier C graph under `id`, with its sim-ring request. */
  | { type: 'setRuntimeGraph'; id: string; graph: MultipassGraphDef | null; simRing?: RuntimeSimRingRequest | null }
  /** Modulation bus (#1513): every route (ranges resolved) and the tempo; replaces the previous set. */
  | { type: 'setModulation'; routes: ResolvedRoute[]; bpm: number }
  /** Modulation bus: latest external controller values (0..1) by `${source}:${id}`. */
  | { type: 'setModulationExternal'; values: Record<string, number> }
  /**
   * Modulation bus: the audio-file beat grid (null: none) and whether the live media clock
   * drives it. Sent when the grid or the clock source changes, never per frame; it precedes
   * any beginOfflineRender on the same port, so offline frames see it.
   */
  | { type: 'setBeatGrid'; grid: BeatGrid | null; live: boolean }
  /** Modulation bus: re-anchor the media clock (transport events + a 1–2 Hz heartbeat). */
  | { type: 'syncBeatClock'; anchor: BeatClockAnchor | null }
  /** Stage outputs (webgpu/outputs.ts): stop presenting to an output and unconfigure its canvas. */
  | { type: 'detachOutput'; id: string }
  /** Stage outputs: corner pin, test pattern, colour (an OutputConfig; sanitized in the worker). */
  | { type: 'setOutputConfig'; id: string; config: unknown }
  /** Stage outputs: the stage window resized (device pixels). */
  | { type: 'setOutputSize'; id: string; width: number; height: number }
  /**
   * Stage pacing master (output/framePacer.ts): this output's rAF ticks the frame loop (null:
   * the main canvas loop, the default). Falls back to the main loop by itself when the stage
   * stops ticking for over 500 ms.
   */
  | { type: 'setPacingMaster'; id: string | null }
  /** One rAF tick of the pacing master's stage window (control window relays it; no readback, no reply). */
  | { type: 'pacingTick'; id: string }
  /**
   * Shader audio (#1948): stream samples into `channel` at the player's `sampleRate`. Replaces a
   * running stream. The other end went to the AudioWorklet, so no sample message reaches the page.
   */
  | { type: 'startAudioOut'; channel: AudioChannelEnd; sampleRate: number }
  | { type: 'stopAudioOut' };

export interface RenderInitInfo {
  ok: boolean;
  probe: WebGpuProbeSerializable;
  formatCapabilities?: DeviceFormatCapabilities;
  supportsDeepWorkgroup?: boolean;
  canvasCopySrc?: boolean;
  adapterSummary?: string;
  adapterAttemptLabel?: string | null;
  supportsSubgroups?: boolean;
  /** The worker device's limit: the largest offline output edge (#1401). */
  maxTextureDimension2D?: number;
  lastInitError?: string;
}

export type RenderRpc =
  | {
      type: 'init';
      requestId: number;
      canvas: OffscreenCanvas;
      config: RendererConfig;
      colorOptIns: Pick<CanvasConfigureOptIns, 'displayP3' | 'extendedToneMapping'>;
      /** Absolute app root; relative fetches in the worker resolve against it. */
      appBaseUrl: string;
      /** SharedArrayBuffer input ring (inputRing.ts) when both sides are cross-origin isolated. */
      inputRing?: SharedArrayBuffer;
      /**
       * The device generation this worker serves (deviceRegistry.claimDeviceGeneration). From
       * here on the worker applies only messages stamped with it; absent → no check.
       */
      generation?: number;
    }
  | { type: 'loadShader'; requestId: number; id: string; url: string }
  | { type: 'loadImageBitmap'; requestId: number; bitmap: ImageBitmap }
  | { type: 'captureThumbnail'; requestId: number; size: number }
  /** VideoFrame of the next presented frame (recording; transferred back). */
  | { type: 'grabVideoFrame'; requestId: number; timestampUs: number }
  /** PNG (base64, no data: prefix) of the next presented frame (screenshots, tests). */
  | { type: 'captureFrame'; requestId: number }
  /** Re-negotiate the canvas color space live (Display P3); result is what was applied. */
  | { type: 'setDisplayP3'; requestId: number; enabled: boolean; isHdr: boolean }
  /** Compile WGSL on the worker's device and return its compilation messages. */
  | { type: 'compileCheck'; requestId: number; id: string; code: string }
  /** Bench only (#1080): N frames without rAF, timed in the worker to GPU idle. */
  | { type: 'benchmarkUncapped'; requestId: number; frames: number }
  /** Stage outputs: present the program to a stage window's canvas too (same device). */
  | {
      type: 'attachOutput';
      requestId: number;
      id: string;
      canvas: OffscreenCanvas;
      width: number;
      height: number;
      config: unknown;
    }
  /**
   * Stage outputs: read back one output's warped picture (the output's own pass drawn once
   * off-screen at `width × height`, default the output's size). On demand only; the result's
   * RGBA buffer is transferred back, never copied on the frame path (#1676).
   */
  | { type: 'captureOutputFrame'; requestId: number; id: string; width?: number; height?: number }
  /**
   * Offline render (#1401): stop the rAF loop and step a fresh clock at `options.fps`, at
   * `options.width × height`. The worker drops live `frameInput` / `videoFrame` until
   * `endOfflineRender`; renderFrameAt snapshots are the only input.
   */
  | { type: 'beginOfflineRender'; requestId: number; options: OfflineRenderOptions }
  /** One frame at exactly `timeSec` from `input`; answers the presented VideoFrame (transferred). */
  | { type: 'renderFrameAt'; requestId: number; timeSec: number; input: FrameInputSnapshot }
  /** The shader sound of the frame at `timeSec` (#1952); answers interleaved stereo (transferred). */
  | { type: 'renderAudioAt'; requestId: number; timeSec: number; input: FrameInputSnapshot; request: OfflineAudioRequest }
  /** Back to the live size, clock and rAF loop. */
  | { type: 'endOfflineRender'; requestId: number }
  | { type: 'dispose'; requestId: number };

export interface CompileMessage {
  type: GPUCompilationMessageType;
  lineNum: number;
  linePos: number;
  message: string;
}

/** Results by RPC type. */
export interface RenderRpcResults {
  init: RenderInitInfo;
  loadShader: boolean;
  loadImageBitmap: true;
  captureThumbnail: string | null;
  grabVideoFrame: VideoFrame | null;
  captureFrame: string | null;
  setDisplayP3: DisplayP3Result;
  compileCheck: CompileMessage[];
  benchmarkUncapped: UncappedBenchResult | null;
  attachOutput: AttachOutputResult;
  captureOutputFrame: OutputCaptureResult;
  beginOfflineRender: OfflineRenderInfo;
  renderFrameAt: VideoFrame | null;
  renderAudioAt: Float32Array<ArrayBuffer>;
  endOfflineRender: true;
  dispose: true;
}

/** Everything the main thread's synchronous getters need, refreshed ~4×/s. */
export interface RenderSnapshot {
  initialized: boolean;
  fps: number;
  gpuTimings: GPUTimings;
  passTimings: PassTiming[];
  timing: { source: 'gpu-timestamp' | 'wall-clock'; periodNs: number; profiledPasses: number; overflow: number };
  frameStats: FrameStats;
  video: VideoIngestStats;
  nodeScales: Record<string, number>;
  scalableNodes: Array<{ slot: number; nodeId: string; minScale: number; scale: number }>;
  slots: Array<{ shaderId: string | null; enabled: boolean; mode: SlotMode; layer?: SlotLayer } | null>;
  /** Layer-stack memory and last frame's composites (#1512). */
  compositor?: { layers: number; bytes: number; compositesLastFrame: number };
  /** shader-f16 support and per-shader compiled precision (#1512). */
  shaderPrecision?: ShaderPrecisionInfo;
  /** Direct-to-swapchain present (#1512). */
  directPresent?: DirectPresentStatus;
  graphReport: GraphRunReport | null;
  chores: GpuChoresBreadcrumbs;
  cachedShaderIds: string[];
  colorFormat: InternalColorFormat;
  historyLayers: number;
  workingSizeCap: number;
  resolution: { scale: number; full: { w: number; h: number }; scaled: { w: number; h: number }; pixelReduction: string };
  /** Most recent uncaptured GPU errors in the worker (newest last). */
  gpuErrors: string[];
  /** GPUDevices alive in this worker (its boot probe's count; 1 while rendering). */
  liveGpuDevices: number;
  /** Applied canvas color state (Display P3 toggle / diagnostics). */
  canvasColor?: CanvasColorState;
  /** Attached stage outputs (webgpu/outputs.ts). */
  outputs?: OutputStatus[];
  /** Who paces the frame loop (stage master or the main canvas) and why (output/framePacer.ts). */
  pacing?: PacingStatus;
  /** Shader audio: scheduling and the channel to the audio thread; null until it was first started. */
  audioOut?: AudioOutDiagnostics | null;
  /** An offline render owns the renderer (#1401): the rAF loop is stopped. */
  offlineRender?: boolean;
  /** How page input reaches the worker. */
  inputChannel: 'sab' | 'postMessage';
  /** The input the worker's renderer currently holds (proves the channel works). */
  input: { mouse: [number, number]; mouseDown: boolean; audio: [number, number, number]; slot0: number[] };
}

export type RenderEvent =
  | { type: 'hello'; caps: RenderWorkerCaps }
  | { type: 'snapshot'; snapshot: RenderSnapshot }
  | { type: 'error'; error: RendererError }
  /** The worker's GPUDevice was lost at runtime; it renders nothing more (recover on a new worker). */
  | { type: 'deviceLost'; reason: string; message: string }
  | { type: 'rpcResult'; requestId: number; ok: true; value: unknown }
  | { type: 'rpcResult'; requestId: number; ok: false; error: string };

export type RenderToWorker = RenderCommand | RenderRpc;

/** What goes over the wire: the client stamps `gen` once it knows its device generation. */
export type StampedRenderToWorker = RenderToWorker & { gen?: number };

export const RENDER_COMMAND_TYPES = [
  'frameInput',
  'setActiveShader',
  'setSlotShader',
  'setSlotEnabled',
  'setSlotMode',
  'setSlotLayer',
  'setInputSource',
  'setGenerator',
  'setGeneratorParams',
  'updateDepthMap',
  'setVideoActive',
  'videoFrame',
  'setResolutionScale',
  'setColorFormat',
  'setMaxPassesPerFrame',
  'setFramePassBudget',
  'setNodeScale',
  'restoreNodeScales',
  'restoreRipples',
  'setAdaptiveQuality',
  'setSourceAutoExposure',
  'setHdrToneMap',
  'setPresentQuality',
  'setShaderF16Enabled',
  'setDirectPresentEnabled',
  'applyTestRenderState',
  'setCanvasCopySrc',
  'startCrossfade',
  'warmShaders',
  'simulateDeviceLoss',
  'simulateWorkerCrash',
  'setRuntimeGraph',
  'setModulation',
  'setModulationExternal',
  'setBeatGrid',
  'syncBeatClock',
  'detachOutput',
  'setOutputConfig',
  'setOutputSize',
  'setPacingMaster',
  'pacingTick',
  'startAudioOut',
  'stopAudioOut',
] as const;

export const RENDER_RPC_TYPES = [
  'init',
  'loadShader',
  'loadImageBitmap',
  'captureThumbnail',
  'grabVideoFrame',
  'captureFrame',
  'setDisplayP3',
  'compileCheck',
  'benchmarkUncapped',
  'attachOutput',
  'captureOutputFrame',
  'beginOfflineRender',
  'renderFrameAt',
  'renderAudioAt',
  'endOfflineRender',
  'dispose',
] as const;

export const RENDER_EVENT_TYPES = ['hello', 'snapshot', 'error', 'deviceLost', 'rpcResult'] as const;

// Compile-time exhaustiveness: every union member is listed, and nothing else.
type Exact<A, B> = [A] extends [B] ? ([B] extends [A] ? true : never) : never;
export const PROTOCOL_LISTS_ARE_EXHAUSTIVE: [
  Exact<RenderCommand['type'], (typeof RENDER_COMMAND_TYPES)[number]>,
  Exact<RenderRpc['type'], (typeof RENDER_RPC_TYPES)[number]>,
  Exact<RenderEvent['type'], (typeof RENDER_EVENT_TYPES)[number]>,
  Exact<RenderRpc['type'], keyof RenderRpcResults>,
] = [true, true, true, true];

/** Payloads that can be moved instead of copied. */
export function transferablesOf(message: RenderToWorker | RenderEvent): Transferable[] {
  switch (message.type) {
    case 'init':
    case 'attachOutput':
      return [message.canvas];
    case 'videoFrame':
      return [message.frame as unknown as Transferable];
    case 'loadImageBitmap':
      return [message.bitmap];
    case 'startAudioOut':
      return message.channel.kind === 'port' ? [message.channel.port] : [];
    case 'updateDepthMap':
      return [message.data.buffer];
    case 'frameInput':
      return message.input.bins ? [message.input.bins.buffer] : [];
    case 'renderFrameAt':
      return message.input.videoFrame ? [message.input.videoFrame as unknown as Transferable] : [];
    default:
      return [];
  }
}
