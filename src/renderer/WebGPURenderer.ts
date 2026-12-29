/**
 * WebGPURenderer.ts
 *
 * Thin facade implementing IRenderer / ShaderSlotRenderer.
 * Delegates to webgpu/* modules (device, resources, pipeline, frame, audioDepth).
 */

import { Renderer, RendererConfig, ShaderSlotRenderer, GPUTimings, UncappedBenchResult, DeviceLossInfo, type SlotStateSnapshot } from './Renderer';
import { Ripple, MAX_RIPPLES } from './UniformBuffer';
import { reportError } from './ErrorHandling';
import { PHYSICAL_SLOT_LIMIT, checkPhysicalSlotIndex } from './slotOrchestrator';
import { GeneratorStage, type GeneratorParams, type GeneratorStatus } from './webgpu/generator';
import { clearRendererDevice, publishRendererDevice, type RendererDeviceThread } from './deviceRegistry';
import {
  initializeWebGPUDevice,
  attachDeviceLostHandler,
  attachUncapturedErrorRouter,
  buildCanvasConfigureOptions,
  type CanvasConfigureOptIns,
} from './webgpu/device';
import { WebGPUResourcePool } from './webgpu/resources';
import { OutputPresenter, type AttachOutputResult, type OutputCanvas, type OutputCaptureOptions, type OutputCaptureResult, type OutputStatus } from './webgpu/outputs';
import { WebGPUPipelineModule, createComputeBindGroup, type ShaderPrecision } from './webgpu/pipeline';

/** shader-f16 support, whether the half path is on, and what each opted-in shader compiled at. */
export interface ShaderPrecisionInfo {
  supported: boolean;
  enabled: boolean;
  precisions: Record<string, ShaderPrecision>;
}
import {
  setupTimestampQueries,
  buildGPUTimings,
  destroyTimestampQueries,
  profilePass,
  createDisabledTimestampQueries,
  WebGPUTimestampQueries,
} from './webgpu/WebGPUTiming';
import {
  createAudioDepthState,
  updateAudioData,
  updateAudioFrequencyBins,
  updateDepthMap,
  getAudioData,
} from './webgpu/audioDepth';
import {
  WebGPUFrameRenderer,
  createFrameState,
  createRendererFrameHost,
  computeScaledDimensions,
  WebGPUFrameState,
  FrameContext,
} from './webgpu/frame';
import {
  createMediaInputState,
  updateVideoFrame as mediaUpdateVideoFrame,
  loadImage as mediaLoadImage,
  ingestDecodedImage,
  ensureOffscreen,
  uploadRGBA8,
  copyExternalToSource,
  releaseStill,
  clearSourceTexture,
  restoreSourceFromOffscreen,
  WebGPUMediaInputContext,
  type ScratchCanvas,
} from './webgpu/WebGPUMediaInput';
import type { AudioOut, AudioOutConsumer, AudioOutHost, AudioOutStatus } from './webgpu/audioOutPass';
import type { AudioPipeline } from './webgpu/audioOutPipelines';
import type { AudioReadback, AudioTransportStatus } from './webgpu/audioReadback';
import type { OfflineAudioOut } from './webgpu/offlineAudioOut';
import { closeAudioChannelEnd, createAudioChannel, type AudioChannelEnd } from './audioChannel/channel';
import { canShareMemory } from './worker/inputRing';
import { getModulationRuntime } from '../modulation/runtime';
import { AUDIO_FFT_BINS, HISTORY_DEPTH, ShaderSlot, SlotMode, WG_SIZE_X, WG_SIZE_Y, WG_SIZE_1D } from './webgpu/webgpuConstants';
import type { InternalColorFormat } from '../config/formatPolicy';
import { DEFAULT_FORMAT_CAPABILITIES, DeviceFormatCapabilities, inferRequiresRgba32Float } from '../config/formatPolicy';
import { UNKNOWN_ADAPTER_IDENTITY, type AdapterIdentity } from '../config/adapterIdentity';
import { allowsFullWorkingSize, HISTORY_FULL_WORKING_SIZE, HISTORY_SAFE_WORKING_SIZE, persistHistoryOomCap } from '../config/vramBudget';
import { graphRunner } from './GraphRunner';
import { GpuChoresHost } from '../gpuChores';
import {
  negotiateCanvasColor,
  updateWebGpuProbeColor,
  type CanvasColorFallbackReason,
  type CanvasColorOptIns,
  type CanvasColorState,
  type DisplayP3Result,
  type WebGpuProbeHandoff,
} from './webgpuBootProbe';
import { allocateWorkingPool, rungsForRequest } from './webgpu/historyTexProbe';
import { declaresBindGroup1, SimRing } from './webgpu/simRing';
import { armSimRingFor } from './webgpu/simRingArm';
import { rewriteWgslStorageFormats } from './wgslFormatRewrite';
import { resolveGraphForShader, resolveSimHashRequest, resolveSimRingRequest, getGraphEntryIds, resolveMultipassChain } from './multipassRegistry';
import { graphUsesSimRing, type MultipassGraphDef } from './multipassGraph';
import { setRuntimeGraph as setRuntimeGraphOverlay, type RuntimeSimRingRequest } from './runtimeGraphs';
import { instrumentDevice, type FrameStats } from './webgpu/deviceCounters';
import type { PassTiming } from './passTimings';
import { ShaderWarmupQueue, type WarmupEntry } from './webgpu/shaderWarmup';
import { NodeScaleIslands, nodeScaleKey, snapNodeScale } from './webgpu/nodeScale';
import type { FrameCompositor, FrameIslands } from './webgpu/framePlan';
import { LayerCompositor } from './webgpu/compositor';
import {
  directPresentBlocker,
  makeDirectPresentFrame,
  type DirectPresentFrame,
  type DirectPresentIneligible,
} from './webgpu/directPresent';
import type { FrameSlotDispatchPlan } from './webgpu/slotDispatch';
import { defaultSlotLayer, isPassThroughLayer, normalizeSlotLayer, type SlotLayer } from './layerState';
import { DEFAULT_HDR_TONE_MAP, normalizeHdrToneMap, type HdrToneMapSettings } from '../services/hdrOutput';
import {
  DEFAULT_PRESENT_QUALITY,
  normalizePresentQuality,
  resolvePresentQuality,
  type PresentQualitySettings,
} from '../services/presentQuality';
import type { VideoIngestStats } from './media/videoFramePump';
import { VideoIngest } from './media/videoIngest';
import { compileCheckWgsl } from './webgpu/compileCheck';
import { registerShaderCompileService } from '../utils/shaderCompileService';
import { createRealtimeClock, createSteppedClock, type RenderClock, type SteppedRenderClock } from './webgpu/renderClock';
import { TransferredVideoFrames, safeClose } from './media/videoFramePump';
import {
  frameTimestampUs,
  validateOfflineRenderOptions,
  type FrameInputSnapshot,
  type OfflineAudioRequest,
  type OfflineRenderInfo,
  type OfflineRenderOptions,
} from './offlineRender';

/** A pending "give me the next presented frame" request (recording, capture, offline). */
interface FrameGrab {
  timestampUs: number;
  durationUs?: number;
  resolve: (frame: VideoFrame | null) => void;
}

/** An offline job (#1401) and the live renderer state it put aside. */
interface OfflineSession {
  clock: SteppedRenderClock;
  fps: number;
  /** The job's own video input: frames arrive in renderFrameAt snapshots only. */
  video: TransferredVideoFrames;
  /** The job's shader sound (#1952); made by its first renderAudioAt. */
  audio: OfflineAudioOut | null;
  /** Restored by endOfflineRender; live policy changes during the job land here. */
  live: {
    clock: RenderClock;
    canvasW: number;
    canvasH: number;
    resolutionScale: number;
    adaptiveQuality: boolean;
    colorFormat: InternalColorFormat;
  };
}

const OFFLINE_SILENT_BINS = new Float32Array(AUDIO_FFT_BINS);

/** `?no_direct_present` keeps the present blit even where the swapchain could be written directly. */
function directPresentDisabledByUrl(): boolean {
  try {
    return new URLSearchParams(globalThis.location?.search ?? '').has('no_direct_present');
  } catch {
    return false;
  }
}

/** Why the last frame did not present directly (null = it did). */
export type DirectPresentState = DirectPresentIneligible | 'compiling' | 'variant-failed' | 'no-swapchain' | null;

export interface DirectPresentStatus {
  /** The swapchain accepted STORAGE_BINDING (bgra8unorm-storage). */
  available: boolean;
  enabled: boolean;
  /** The last frame wrote the swapchain directly. */
  active: boolean;
  reason: DirectPresentState;
}

/** The 8-bit format every non-HDR configure uses (the handoff format may be the HDR one). */
function preferredCanvasFormat(applied: GPUTextureFormat): GPUTextureFormat {
  try {
    return globalThis.navigator?.gpu?.getPreferredCanvasFormat() ?? (applied === 'rgba16float' ? 'bgra8unorm' : applied);
  } catch {
    return applied === 'rgba16float' ? 'bgra8unorm' : applied;
  }
}

/** `?video_ingest=element` forces the pre-#1314 per-rAF element import (A/B, debugging). */
function videoFrameIngestDisabledByUrl(): boolean {
  try {
    const search = globalThis.location?.search ?? '';
    return new URLSearchParams(search).get('video_ingest') === 'element';
  } catch {
    return false;
  }
}

/** Shader audio: what the pass does, and the channel that carries it to the audio thread. */
export interface AudioOutDiagnostics extends AudioOutStatus {
  /** Null while no player is attached. */
  transport: AudioTransportStatus | null;
}

export interface WebGPURendererOptions {
  /** The thread the renderer runs on; defaults to 'main'. */
  thread?: RendererDeviceThread;
}

export class WebGPURenderer implements Renderer, ShaderSlotRenderer {
  /** Backend tag shared with the render-worker proxy (see webgpuBackendApi.ts). */
  readonly backendKind = 'webgpu' as const;
  /** This instance renders on the thread that owns it (the proxy reports 'worker'). */
  readonly renderThread: 'main' | 'worker' = 'main';
  private device: GPUDevice | null = null;
  private context: GPUCanvasContext | null = null;
  /** Applied swapchain format (rgba16float while the HDR canvas is live). */
  private canvasFormat: GPUTextureFormat = 'bgra8unorm';
  /** getPreferredCanvasFormat(): what every non-HDR configure uses. */
  private preferredCanvasFormat: GPUTextureFormat = 'bgra8unorm';
  private canvasCopySrcSupported = false;
  private canvasCopySrcActive = false;
  /** Boot probe: the swapchain accepted STORAGE_BINDING (direct-to-swapchain present). */
  private canvasStorageSupported = false;
  private canvasColorOptIns: CanvasColorOptIns = {};
  private canvasColorRequested = false;
  private canvasColorFallback: CanvasColorFallbackReason | undefined;

  readonly resources = new WebGPUResourcePool();
  readonly pipeline = new WebGPUPipelineModule();
  private readonly frameRenderer = new WebGPUFrameRenderer();
  /** Stage outputs (webgpu/outputs.ts): extra canvases presented from the same device. */
  private readonly outputs = new OutputPresenter();
  private readonly audioDepth = createAudioDepthState();
  private readonly mediaState = createMediaInputState();

  private computeBindGroup!: GPUBindGroup;
  private blitReadTex!: GPUTexture;
  private lastBlitReadTex: GPUTexture | null = null;
  private lastBlitScaledW = 0;
  private lastBlitScaledH = 0;

  /** Per-slot zoom_params; slot objects hold these arrays by reference. */
  private slotZoomParams: number[][] = Array.from({ length: PHYSICAL_SLOT_LIMIT }, () => [0.5, 0.5, 0.5, 0.5]);
  /** Per-slot compositing (#1512); kept across shader changes, like the params. */
  private slotLayers: SlotLayer[] = Array.from({ length: PHYSICAL_SLOT_LIMIT }, () => defaultSlotLayer());

  private slots: ShaderSlot[] = Array.from({ length: PHYSICAL_SLOT_LIMIT }, (_, i) => ({
    shaderId: null, enabled: false, mode: 'chained' as SlotMode, params: this.slotZoomParams[i], layer: this.slotLayers[i],
  }));

  /** The generative-source stage: runs ahead of the slot chain in Generative input mode (webgpu/generator.ts). */
  private generator = new GeneratorStage();

  private currentTime = 0;
  private mouseX = 0.5;
  private mouseYShader = 0.5;
  private mouseDown = false;
  private zoomParams = [0.5, 0.5, 0.5, 0.5];
  private ripples: Ripple[] = [];

  private canvasW = 0;
  private canvasH = 0;
  private resolutionScale = 1.0;
  private scaledW = 0;
  private scaledH = 0;
  private workingSizeCap = HISTORY_SAFE_WORKING_SIZE;

  private supportsTimestampQuery = false;
  private timestampRuntime: WebGPUTimestampQueries = createDisabledTimestampQueries();
  private gpuTimings = this.timestampRuntime.gpuTimings;

  /** Read by diagnostics; written only by init / teardown / device loss. */
  initialized = false;
  private animationId: number | null = null;
  /** Simulation time source (#1401): realtime while live, stepped during an offline render. */
  private clock: RenderClock = createRealtimeClock();
  /** The active offline render (#1401), with the live state it replaced; null while live. */
  private offline: OfflineSession | null = null;
  /** The render worker's live video source (setTransferredVideo), restored after an offline job. */
  private liveTransferredVideo: TransferredVideoFrames | null = null;
  private frameCount = 0;
  private lastFPSTime = 0;
  private fps = 0;
  private targetFPS = 60;
  private adaptiveQuality = false;
  maxPassesPerFrame = 12;
  /** Frame-wide compute pass budget (render-quality passes × active slots). */
  framePassBudget = Number.POSITIVE_INFINITY;

  private inputSource: 'image' | 'video' | 'webcam' | 'generative' | 'live' = 'image';
  private supportsSubgroups = false;
  private supportsDeepWorkgroup = false;
  private hdrToneMap: HdrToneMapSettings = { ...DEFAULT_HDR_TONE_MAP };
  private presentQuality: PresentQualitySettings = { ...DEFAULT_PRESENT_QUALITY };
  /** The device granted shader-f16 (#1512). */
  private shaderF16Supported = false;
  /** Direct present (#1512): user / URL switch, last frame's outcome, frames to hold the blit for a capture. */
  private directPresentEnabled = !directPresentDisabledByUrl();
  private directPresentState: DirectPresentState = 'storage-unavailable';
  private captureHoldFrames = 0;
  private colorFormat: InternalColorFormat = 'rgba32float';
  /** Adapter identity from the init ladder — surfaced in diagnostics for Tier B evidence. */
  private adapterSummary = '';
  private adapterAttemptLabel: string | null = null;
  private adapterIdentity: AdapterIdentity = UNKNOWN_ADAPTER_IDENTITY;
  private unregisterCompileService: (() => void) | null = null;
  private formatCapabilities = DEFAULT_FORMAT_CAPABILITIES;
  private releasingDevice = false;
  private detachUncapturedErrors: (() => void) | null = null;
  /** Set by simulateDeviceLoss(): the next 'destroyed' of this device counts as a loss. */
  private simulatedLossDevice: GPUDevice | null = null;
  private fatalErrorHandler: ((message: string, info?: DeviceLossInfo) => void) | null = null;
  private lastDeviceLoss: DeviceLossInfo | null = null;

  readonly gpuChores = new GpuChoresHost();
  /** Opt-in @group(1) sim ring — armed only when a group-1 pipeline compiles. */
  readonly simRing = new SimRing();

  /** Shader audio (#1947): loaded with the first consumer, idle until a sound shader is in a slot. */
  private audioOut: AudioOut | null = null;
  private audioOutConsumer: AudioOutConsumer | null = null;
  /** The stream to the audio thread (#1948), and a count that makes a superseded start give up. */
  private audioReadback: AudioReadback | null = null;
  private audioOutStarts = 0;
  private readonly audioOutHost: AudioOutHost = {
    device: () => (this.initialized ? this.device : null),
    // An offline job owns the slots; its frames are not live sound.
    slots: () => (this.offline ? [] : this.slots),
    pipelineFor: (shaderId) => this.audioPipelineFor(shaderId),
    group0: () => ({ layout: this.pipeline.bindGroupLayout, key: this.computeBindGroup }),
    createGroup0: (device, uniformBuf) => createComputeBindGroup(
      device,
      this.pipeline.bindGroupLayout,
      this.resources.getTextureSet(),
      { ...this.resources.getBufferSet(), uniformBuf },
      this.resources.getSamplerSet(),
    ),
    simRing: () => this.simRing.getBindGroup(),
    uniforms: () => this.frameRenderer.getUniformData(),
  };

  private frameState?: WebGPUFrameState;
  private warmup: ShaderWarmupQueue | null = null;
  /** Scratch resources for opt-in graph nodes running below full size. */
  private readonly islands = new NodeScaleIslands();
  /** Layer stack + blend passes for non-replace slot layers (#1512). */
  private readonly compositor = new LayerCompositor();
  /** Demoted opt-in graph nodes: `${slot}:${nodeId}` → scale (< 1). */
  private readonly nodeScales = new Map<string, number>();
  /** The canvas this renderer presents to (an OffscreenCanvas in the render worker). */
  private presentCanvas: HTMLCanvasElement | OffscreenCanvas | null = null;
  /** Pending "give me the next presented frame" requests (recording / capture). */
  private frameGrabs: FrameGrab[] = [];
  /** WebCodecs VideoFrame ingest (element path as fallback). */
  private readonly videoIngest = new VideoIngest(videoFrameIngestDisabledByUrl());

  /**
   * `thread` says which thread this renderer runs on, for the device registry.
   * Only the host knows (the render worker entry passes 'worker'); the page default is 'main'.
   */
  constructor(private config: RendererConfig, private readonly options: WebGPURendererOptions = {}) {
    this.pipeline.shaderManager.setBoundIdsProvider(() => this.boundShaderIds());
  }

  getSupportsDeepWorkgroup(): boolean { return this.supportsDeepWorkgroup; }
  getSupportsSubgroups(): boolean { return this.supportsSubgroups; }
  getColorFormat(): InternalColorFormat { return this.colorFormat; }
  getFormatCapabilities(): DeviceFormatCapabilities { return this.formatCapabilities; }
  getHistoryLayers(): number { return this.resources.historyLayers; }
  getWorkingSizeCap(): number { return this.workingSizeCap; }

  /** `canvas` is an OffscreenCanvas when this renderer runs inside the render worker. */
  async init(canvas: HTMLCanvasElement | OffscreenCanvas, webGpuHandoff?: WebGpuProbeHandoff): Promise<boolean> {
    if (this.initialized) return true;

    let handoff = webGpuHandoff;
    for (let attempt = 0; attempt < 2; attempt++) {
      // A previous attempt's teardown (OOM retry) set this; the new device must report loss.
      this.releasingDevice = false;
      const outcome = await initializeWebGPUDevice(
        canvas,
        this.config.width,
        this.config.height,
        handoff,
      );
      if (!outcome.ok) return false;

      this.device = outcome.device;
      this.presentCanvas = canvas;
      instrumentDevice(outcome.device);
      this.context = outcome.context;
      this.canvasFormat = outcome.canvasFormat;
      this.preferredCanvasFormat = preferredCanvasFormat(outcome.canvasFormat);
      this.canvasCopySrcSupported = outcome.canvasCopySrc ?? false;
      this.canvasCopySrcActive = false;
      this.canvasStorageSupported = outcome.canvasStorageBinding ?? false;
      this.shaderF16Supported = outcome.shaderF16 ?? false;
      this.pipeline.shaderManager.setShaderF16(this.shaderF16Supported);
      // The probe restores a render-only swapchain; keep STORAGE_BINDING on while it is usable.
      if (this.canvasStorageSupported) this.reconfigureCanvas();
      this.canvasColorOptIns = outcome.canvasColorOptIns ?? {};
      this.canvasColorRequested =
        !!outcome.canvasColorOptIns?.displayP3 || outcome.canvasColorFallback === 'unsupported-p3';
      this.canvasColorFallback = outcome.canvasColorFallback;
      this.canvasW = outcome.canvasW;
      this.canvasH = outcome.canvasH;
      this.supportsSubgroups = outcome.supportsSubgroups;
      this.supportsDeepWorkgroup = outcome.supportsDeepWorkgroup;
      this.formatCapabilities = outcome.formatCapabilities;
      this.adapterSummary = outcome.adapterSummary ?? '';
      this.adapterAttemptLabel = outcome.adapterAttemptLabel ?? null;
      this.adapterIdentity = outcome.adapterIdentity ?? UNKNOWN_ADAPTER_IDENTITY;

      const device = outcome.device;
      attachDeviceLostHandler(device, outcome.context, (details) => {
        if (this.releasingDevice || this.device !== device) return;
        // Only a loss while rendering is a runtime stop; init failures report through init().
        const wasRendering = this.initialized;
        this.initialized = false;
        if (this.frameState) this.frameRenderer.stopRenderLoop(this.frameState);
        this.warmup?.stop();
        this.warmup = null;
        this.videoIngest.detach();
        this.resolveFrameGrabs(null);
        this.timestampRuntime.hasRealGpuTimings = false;
        this.timestampRuntime.readbackPending = false;
        this.gpuChores.detach('device lost');
        this.audioOut?.release();
        const info: DeviceLossInfo = { kind: 'device-lost', ...details, at: Date.now() };
        this.lastDeviceLoss = info;
        clearRendererDevice('device lost', this);
        if (wasRendering) this.fatalErrorHandler?.(`GPU device lost (${info.reason})`, info);
      }, {
        isSimulated: () => this.simulatedLossDevice === device,
      });

      outcome.detachUncapturedLog?.();
      this.bindOutOfMemoryHandler(device);
      this.updateScaledDimensions();
      const resourcesResult = await this.setupGpuResources(outcome.hasF32Filterable, this.colorFormat);
      if (resourcesResult !== 'ok') {
        if (resourcesResult === 'lost' && attempt === 0) {
          persistHistoryOomCap();
          this.workingSizeCap = HISTORY_SAFE_WORKING_SIZE;
          // The next requestDevice must not race the old device's release (backendLifecycle).
          await this.teardownGpuHandles(true);
          handoff = undefined;
          continue;
        }
        // Release the device so a failed init does not keep it (and its listeners) alive.
        await this.teardownGpuHandles(true);
        return false;
      }

      this.gpuChores.attach(outcome.device, 'no GPUDevice adopted', this.colorFormat);
      // The device this renderer actually ended up with (after any OOM retry), not the handoff.
      publishRendererDevice(outcome.device, { supportsSubgroups: this.supportsSubgroups, thread: this.options.thread ?? 'main', owner: this });
      // Dev tools (ShaderScanner) compile against this renderer's layout, not a bare module check.
      this.unregisterCompileService?.();
      this.unregisterCompileService = registerShaderCompileService({
        supportsSubgroups: this.supportsSubgroups,
        compile: (id, code) => this.compileCheck(id, code),
      });

      this.frameState = createFrameState(createRendererFrameHost(this.createFrameContext()));
      this.initialized = true;
      this.clock = createRealtimeClock();
      this.lastFPSTime = performance.now() / 1000;
      this.frameRenderer.startRenderLoop(this.frameState);

      console.log(
        `✅ TypeScript WebGPU renderer initialized (${this.canvasW}×${this.canvasH}` +
        `, work ${this.scaledW}²×hist${this.resources.historyLayers}` +
        `${outcome.hasF32Filterable ? ', float32-filterable' : ''}` +
        `${this.supportsSubgroups ? ', subgroups' : ''}` +
        `${this.supportsDeepWorkgroup ? ', deep-workgroup' : ''})` +
        (outcome.adapterAttemptLabel ? ` [${outcome.adapterAttemptLabel}]` : ''),
      );
      return true;
    }
    return false;
  }

  private bindOutOfMemoryHandler(device: GPUDevice): void {
    const onOom = () => {
      persistHistoryOomCap();
      this.workingSizeCap = HISTORY_SAFE_WORKING_SIZE;
      if (this.scaledW > HISTORY_SAFE_WORKING_SIZE) {
        console.warn('[WebGPU] GPUOutOfMemoryError — capping working size at 1024, not retrying 2048');
        this.updateScaledDimensions();
        if (this.device && this.initialized && this.scaledW <= HISTORY_SAFE_WORKING_SIZE) {
          this.resources.recreateScaleTextures(
            this.device, this.canvasW, this.canvasH, this.scaledW, this.scaledH,
            this.colorFormat, this.resources.historyLayers,
          );
          this.rebuildComputeBindGroup();
        }
      }
    };
    this.detachUncapturedErrors?.();
    this.detachUncapturedErrors = attachUncapturedErrorRouter(device, { onOom });
  }

  private rebuildComputeBindGroup(): void {
    if (!this.device) return;
    this.computeBindGroup = createComputeBindGroup(
      this.device,
      this.pipeline.bindGroupLayout,
      this.resources.getTextureSet(),
      this.resources.getBufferSet(),
      this.resources.getSamplerSet(),
    );
    this.blitReadTex = this.resources.blitReadTex;
    this.lastBlitReadTex = null;
  }

  private async setupGpuResources(
    hasF32Filt: boolean,
    colorFormat: InternalColorFormat,
  ): Promise<'ok' | 'lost' | 'oom'> {
    const d = this.device;
    if (!d) return 'lost';
    this.colorFormat = colorFormat;
    this.pipeline.setupComputeLayout(d, hasF32Filt, colorFormat);

    this.updateScaledDimensions();
    const requested = Math.max(this.scaledW, this.scaledH);
    let bootRungs = rungsForRequest(requested, this.workingSizeCap);
    if (bootRungs.length === 0) {
      const size = Math.max(1, Math.min(requested, this.workingSizeCap));
      bootRungs = [
        { size, layers: HISTORY_DEPTH },
        { size, layers: 4 },
        { size, layers: 1 },
      ];
    }
    let allocated: Awaited<ReturnType<typeof allocateWorkingPool>> | null = null;
    for (const rung of bootRungs) {
      const result = await allocateWorkingPool(
        d, this.canvasW, this.canvasH, rung.size, rung.layers, colorFormat,
      );
      if (result.deviceLost) {
        console.error('[WebGPU] working pool: device lost during OOM — will requestDevice at 1024');
        return 'lost';
      }
      if (result.ok && result.set) {
        allocated = result;
        console.log(`[WebGPU] working pool OK ${rung.size}²×hist${rung.layers} (${colorFormat})`);
        break;
      }
      console.warn(
        `[WebGPU] working pool OOM at ${rung.size}²×${rung.layers} — dropping (do not retry 2048)`,
      );
    }
    if (!allocated?.set) {
      console.error('[WebGPU] working pool failed at 1024');
      return 'oom';
    }

    this.scaledW = allocated.workingSize;
    this.scaledH = allocated.workingSize;
    this.resources.colorFormat = colorFormat;
    this.resources.applyTextureSet(allocated.set);
    this.resources.ensureSamplersAndBuffers(d);

    const gate = {
      maxBufferSize: d.limits?.maxBufferSize ?? 0,
      adapterGpuType: this.formatCapabilities.adapterGpuType,
      adapterSummary: this.adapterSummary,
      adapterIdentity: this.adapterIdentity,
      isFallbackAdapter:
        this.adapterIdentity.isFallbackAdapter
        || (this.adapterAttemptLabel ?? '').includes('forceFallback'),
    };
    if (allowsFullWorkingSize(gate)) {
      const upgraded = await this.tryUpgradeToFullWorkingSize(d, colorFormat, allocated.layers);
      if (upgraded === 'lost' || upgraded === 'oom') return upgraded;
    }

    this.rebuildComputeBindGroup();
    // The upscale default follows the adapter, which is known from here on.
    this.applyPresentQuality();
    this.pipeline.setupBlitPipelines(d, this.canvasFormat, this.blitReadTex, colorFormat);
    this.lastBlitReadTex = this.blitReadTex;
    this.lastBlitScaledW = this.scaledW;
    this.lastBlitScaledH = this.scaledH;

    const timing = setupTimestampQueries(d);
    this.timestampRuntime = timing;
    this.supportsTimestampQuery = timing.supportsTimestampQuery;
    this.gpuTimings = timing.gpuTimings;
    return 'ok';
  }

  private async tryUpgradeToFullWorkingSize(
    device: GPUDevice,
    colorFormat: InternalColorFormat,
    bootLayers: number,
  ): Promise<'ok' | 'lost' | 'oom' | 'kept'> {
    const full = HISTORY_FULL_WORKING_SIZE;
    console.log(`[WebGPU] attempting ${full} working-pool upgrade (fat discrete adapter)`);
    this.resources.destroyWorkingTextures();
    const up = await allocateWorkingPool(
      device, this.canvasW, this.canvasH, full, bootLayers, colorFormat,
    );
    if (up.ok && up.set) {
      this.scaledW = full;
      this.scaledH = full;
      this.workingSizeCap = full;
      this.resources.applyTextureSet(up.set);
      console.log(`[WebGPU] working pool upgraded to ${full}²×hist${bootLayers}`);
      return 'ok';
    }
    persistHistoryOomCap();
    this.workingSizeCap = HISTORY_SAFE_WORKING_SIZE;
    console.warn('[WebGPU] 2048 upgrade OOM — staying at 1024, not retrying 2048');
    if (up.deviceLost) return 'lost';
    const restore = await allocateWorkingPool(
      device, this.canvasW, this.canvasH, HISTORY_SAFE_WORKING_SIZE, bootLayers, colorFormat,
    );
    if (restore.deviceLost) return 'lost';
    // Only an actual device loss forces a new device; a failed restore on a live device is plain OOM.
    if (!restore.ok || !restore.set) return 'oom';
    this.scaledW = HISTORY_SAFE_WORKING_SIZE;
    this.scaledH = HISTORY_SAFE_WORKING_SIZE;
    this.resources.applyTextureSet(restore.set);
    return 'kept';
  }

  private getMediaContext(): WebGPUMediaInputContext {
    return {
      device: this.device,
      sourceTex: this.resources.sourceTex,
      readTex: this.resources.readTex,
      canvasW: this.canvasW,
      canvasH: this.canvasH,
      colorFormat: this.colorFormat,
      filterSampler: this.resources.filterSampler,
      supportsExternalTexture: this.pipeline.supportsExternalTexture,
      videoCopyPipeline: this.pipeline.videoCopyPipeline,
      videoCopyBindGroupLayout: this.pipeline.videoCopyBindGroupLayout,
    };
  }

  /** Boot probe saw the swapchain accept RENDER_ATTACHMENT | COPY_SRC. */
  supportsCanvasCopySrc(): boolean {
    return this.canvasCopySrcSupported;
  }

  /**
   * Reconfigure the swapchain with (or without) COPY_SRC for GPU-encode capture,
   * keeping the applied color opt-ins. Returns false when the probe refused it.
   */
  setCanvasCopySrc(enabled: boolean): boolean {
    if (!this.device || !this.context) return false;
    if (enabled && !this.canvasCopySrcSupported) return false;
    if (this.canvasCopySrcActive === enabled) return true;
    try {
      this.context.configure(buildCanvasConfigureOptions(
        this.device, this.preferredCanvasFormat, { ...this.canvasColorOptIns, ...this.canvasUsageOptIns(), copySrc: enabled },
      ));
      this.canvasCopySrcActive = enabled;
      return true;
    } catch (e) {
      console.warn('[WebGPU] canvas COPY_SRC reconfigure failed:', e);
      if (enabled) this.canvasCopySrcSupported = false;
      return false;
    }
  }

  /**
   * Live Display P3 toggle (Render quality → Display P3). Re-negotiates on the
   * existing device/context (no second device), preserving the COPY_SRC bit.
   * `isHdr` is evaluated by the page (a worker cannot see the media query).
   * Deferred, with nothing changed, while a GPU-encode capture holds COPY_SRC so
   * one recording never mixes color spaces.
   */
  async setDisplayP3(enabled: boolean, isHdr: boolean): Promise<DisplayP3Result> {
    const hdr = enabled && isHdr;
    const requested: CanvasColorOptIns = { displayP3: enabled, extendedToneMapping: hdr, hdrCanvas: hdr };
    const current = (): DisplayP3Result => ({
      requested,
      applied: this.canvasColorOptIns,
      colorSpace: this.canvasColorOptIns.displayP3 ? 'display-p3' : 'srgb',
      toneMapping: this.canvasColorOptIns.extendedToneMapping ? 'extended' : 'standard',
      canvasFormat: this.canvasFormat,
      ...(this.canvasColorFallback ? { reason: this.canvasColorFallback } : {}),
    });
    if (!this.device || !this.context) return { ...current(), deferred: true };
    if (this.canvasCopySrcActive) return { ...current(), deferred: true };
    // Negotiation reconfigures, then awaits error scopes: a frame presenting in between
    // would pair the new swapchain format (HDR on / off) with the old present pipeline.
    const state = this.frameState;
    const looping = state?.animationId != null;
    if (state && looping) this.frameRenderer.stopRenderLoop(state);
    try {
      const result = await negotiateCanvasColor(
        // STORAGE_BINDING rides along; buildCanvasConfigureOptions drops it on the HDR rung.
        this.device, this.context, this.preferredCanvasFormat, requested, this.canvasCopySrcActive,
        this.canvasStorageSupported,
      );
      this.canvasColorOptIns = result.applied;
      this.canvasColorRequested = enabled;
      this.canvasColorFallback = result.reason;
      this.applyCanvasFormat(result.canvasFormat);
      updateWebGpuProbeColor(result);
      return result;
    } finally {
      // Teardown during the negotiation owns the loop from here.
      if (state && looping && this.frameState === state && state.initialized) this.frameRenderer.startRenderLoop(state);
    }
  }

  /** Swapchain format changed (HDR on / off): re-specialise the present pipelines for it. */
  private applyCanvasFormat(format: GPUTextureFormat): void {
    if (format === this.canvasFormat) return;
    this.canvasFormat = format;
    if (!this.device) return;
    this.pipeline.setCanvasFormat(this.device, format);
    this.lastBlitReadTex = null;
    console.log(`[WebGPU] present pipeline re-specialised for ${format}`);
  }

  /** Re-apply the live configure (colour + usage opt-ins); drops direct present if it is refused. */
  private reconfigureCanvas(): void {
    if (!this.device || !this.context) return;
    try {
      this.context.configure(buildCanvasConfigureOptions(
        this.device, this.preferredCanvasFormat,
        { ...this.canvasColorOptIns, ...this.canvasUsageOptIns(), copySrc: this.canvasCopySrcActive },
      ));
    } catch (e) {
      console.warn('[WebGPU] STORAGE_BINDING swapchain refused — direct present off:', e);
      this.canvasStorageSupported = false;
      this.context.configure(buildCanvasConfigureOptions(
        this.device, this.preferredCanvasFormat, { ...this.canvasColorOptIns, copySrc: this.canvasCopySrcActive },
      ));
    }
  }

  /**
   * Frame-plan hook: this frame's direct-present variant, or null for the normal blit.
   * The variant compiles in the background on the first eligible frame.
   */
  prepareDirectPresent(plan: FrameSlotDispatchPlan): DirectPresentFrame | null {
    const device = this.device;
    const hold = this.captureHoldFrames > 0;
    if (hold) this.captureHoldFrames--;
    const blocker = directPresentBlocker({
      storageReady: this.canvasStorageSupported && this.canvasFormat === this.preferredCanvasFormat && !this.canvasColorOptIns.hdrCanvas,
      enabled: this.directPresentEnabled,
      plan,
      scaledW: this.scaledW,
      scaledH: this.scaledH,
      canvasW: this.canvasW,
      canvasH: this.canvasH,
      inputSource: this.inputSource,
      captureHold: hold,
      outputsAttached: this.outputs.count > 0,
    });
    const only = plan.chained[0];
    const shaderId = only?.program.kind === 'chain' ? only.program.shaderIds[0] : undefined;
    if (blocker || !device || !this.context || !shaderId) {
      this.directPresentState = blocker ?? 'no-swapchain';
      return null;
    }
    const manager = this.pipeline.shaderManager;
    const pipeline = manager.getDirectPipeline(shaderId);
    if (pipeline === undefined) {
      manager.requestDirectPipeline(device, this.pipeline.getDirectLayout(device).pipelineLayout, shaderId);
      this.directPresentState = 'compiling';
      return null;
    }
    if (pipeline === null) {
      this.directPresentState = 'variant-failed';
      return null;
    }
    let swapchain: GPUTexture;
    try {
      swapchain = this.context.getCurrentTexture();
    } catch {
      this.directPresentState = 'no-swapchain';
      return null;
    }
    const bindGroup = this.pipeline.createDirectBindGroup(
      device, swapchain, this.resources.getTextureSet(), this.resources.getBufferSet(), this.resources.getSamplerSet(),
    );
    this.directPresentState = null;
    return makeDirectPresentFrame(shaderId, pipeline, bindGroup);
  }

  /** Kill switch for direct present (also `?no_direct_present`). */
  setDirectPresentEnabled(enabled: boolean): void {
    this.directPresentEnabled = enabled;
  }

  /** Direct present: available on this swapchain, used by the last frame, and why not. */
  getDirectPresentStatus(): DirectPresentStatus {
    return {
      available: this.canvasStorageSupported,
      enabled: this.directPresentEnabled,
      active: this.directPresentState === null,
      reason: this.directPresentState,
    };
  }

  /** Usage opt-ins every configure keeps (direct present's STORAGE_BINDING). */
  private canvasUsageOptIns(color: CanvasColorOptIns = this.canvasColorOptIns): Pick<CanvasConfigureOptIns, 'storageBinding'> {
    return { storageBinding: this.canvasStorageSupported && !color.hdrCanvas };
  }

  getCanvasColorState(): CanvasColorState {
    return {
      requestedDisplayP3: this.canvasColorRequested,
      colorSpace: this.canvasColorOptIns.displayP3 ? 'display-p3' : 'srgb',
      toneMapping: this.canvasColorOptIns.extendedToneMapping ? 'extended' : 'standard',
      canvasFormat: this.canvasFormat,
      copySrc: this.canvasCopySrcActive,
      ...(this.canvasColorFallback ? { fallbackReason: this.canvasColorFallback } : {}),
    };
  }

  /** Probe summary: attempt, adapter identity, limits, features, formats; '' before init. */
  getAdapterSummary(): string {
    return this.adapterSummary;
  }

  /** Which rung of ADAPTER_ATTEMPT_LADDER produced the device, if any. */
  getAdapterAttemptLabel(): string | null {
    return this.adapterAttemptLabel;
  }

  /** Last Tier C graph run (truncated steps + validation errors). */
  getLastGraphReport() {
    return graphRunner.lastReport;
  }

  getGpuChoresBreadcrumbs() {
    return this.gpuChores.getBreadcrumbs();
  }

  encodePreFxChores(encoder: GPUCommandEncoder): void {
    this.gpuChores.setPhysicsPinned(this.hasPhysicsPinnedSlot());
    this.gpuChores.encodePreFx(
      encoder,
      this.resources.readTex,
      this.scaledW,
      this.scaledH,
      this.resources.writeTex,
      (label) => profilePass(this.timestampRuntime, { kind: 'chores', label }),
    );
  }

  setSourceAutoExposure(enabled: boolean): void {
    this.gpuChores.setSourceNormalizeEnabled(enabled);
  }

  /**
   * The `// @requires f16` half-variant path (#1512): on by default when the device has
   * shader-f16. Clears the pipeline cache, so shaders compile at the new precision on
   * their next load (as a colour-format change does).
   */
  setShaderF16Enabled(enabled: boolean): void {
    this.pipeline.shaderManager.setShaderF16(enabled && this.shaderF16Supported);
  }

  getShaderPrecisionInfo(): ShaderPrecisionInfo {
    const manager = this.pipeline.shaderManager;
    return { supported: this.shaderF16Supported, enabled: manager.getShaderF16(), precisions: manager.getPrecisions() };
  }

  /** Paper white / peak nits of the HDR present tonemap (#1512); stored even while SDR. */
  setHdrToneMap(settings: HdrToneMapSettings): void {
    this.hdrToneMap = normalizeHdrToneMap(settings);
    this.pipeline.setHdrToneMap(this.device, this.hdrToneMap);
  }

  /**
   * Dither and upscale filter of the last step of a frame (docs/COLOR_PIPELINE.md): the canvas
   * present, its direct variant, stage outputs and offline renders all follow it.
   */
  setPresentQuality(settings: PresentQualitySettings): void {
    this.presentQuality = normalizePresentQuality(settings);
    this.applyPresentQuality();
  }

  private applyPresentQuality(): void {
    const quality = resolvePresentQuality(this.presentQuality, this.formatCapabilities.adapterGpuType);
    this.pipeline.setPresentQuality(this.device, quality);
    this.outputs.setPresentQuality(quality);
  }

  /**
   * Cue crossfade: dissolve over `durationMs` from the picture last presented into whatever
   * the next frames render (the blit lives in webgpu/presentHold.ts). Call it with the
   * shader-stack change it covers. False when the picture cuts instead: duration 0,
   * nothing presented yet, or the hold could not be created.
   */
  startCrossfade(durationMs: number): boolean {
    if (!this.frameState || !this.initialized) return false;
    const started = this.frameRenderer.startCrossfade(this.frameState, durationMs);
    // A cut (false) still de-clicks; only a real dissolve stretches the sound's fade.
    this.audioOut?.startCrossfade(started ? durationMs : 0);
    return started;
  }

  /**
   * Play sound shaders into `consumer` (null: stop). Nothing is generated without one, so loading
   * a sound shader never makes noise by itself. The app goes through openAudioOut / startAudioOut.
   */
  async setAudioOutConsumer(consumer: AudioOutConsumer | null): Promise<void> {
    this.audioOutConsumer = consumer;
    if (!this.audioOut && consumer) {
      const { AudioOut: Pass } = await import('./webgpu/audioOutPass');
      // Replaced or stopped while the chunk loaded: the later call decides.
      if (this.audioOutConsumer !== consumer) return;
      this.audioOut ??= new Pass(this.audioOutHost);
    }
    this.audioOut?.setConsumer(consumer);
  }

  /** Generate audio blocks now if the lead is short: for a consumer's demand messages. */
  pumpAudioOut(): void {
    this.audioOut?.pump();
  }

  /**
   * Start streaming shader audio at the player's sample rate and return the player's end of the
   * channel. Replaces a running stream. A new renderer (device-loss recovery) needs it again;
   * RendererManager does that.
   */
  openAudioOut(sampleRate: number): AudioChannelEnd | null {
    if (!this.initialized) return null;
    const { producer, player } = createAudioChannel(canShareMemory());
    void this.startAudioOut(producer, sampleRate);
    return player;
  }

  /** The producer's side of openAudioOut: stream into `end` (the render worker gets it by message). */
  async startAudioOut(end: AudioChannelEnd, sampleRate: number): Promise<void> {
    this.closeAudioOut();
    const start = this.audioOutStarts;
    try {
      const [{ AudioReadback: Readback }, { createAudioChannelWriter }] = await Promise.all([
        import('./webgpu/audioReadback'),
        import('./audioChannel/transports'),
      ]);
      if (start !== this.audioOutStarts) {
        closeAudioChannelEnd(end);
        return;
      }
      // The player's messages arrive on time in a hidden tab, where the page's timers do not.
      const writer = createAudioChannelWriter(end, () => this.pumpAudioOut());
      this.audioReadback = new Readback(sampleRate, writer, this.audioOutHost.device);
      await this.setAudioOutConsumer(this.audioReadback);
    } catch (e) {
      if (start === this.audioOutStarts) this.closeAudioOut();
      closeAudioChannelEnd(end);
      reportError({
        type: 'render-frame',
        message: `Shader audio could not start: ${e instanceof Error ? e.message : String(e)}`,
        recoverable: true,
      });
    }
  }

  /** Stop generating shader audio; the player plays out what it already has. */
  closeAudioOut(): void {
    this.audioOutStarts++;
    if (!this.audioReadback) return;
    this.audioReadback.close();
    this.audioReadback = null;
    void this.setAudioOutConsumer(null);
  }

  /** Voices, lead, stalls, GPU latency and the channel of shader audio; null before it was ever used. */
  getAudioOutStatus(): AudioOutDiagnostics | null {
    if (!this.audioOut) return null;
    return { ...this.audioOut.getStatus(), transport: this.audioReadback?.getStatus() ?? null };
  }

  /** The slot shader's own audio_main, or the first one in its chain / graph. */
  private audioPipelineFor(shaderId: string): AudioPipeline | null {
    const { audio } = this.pipeline.shaderManager;
    if (audio.empty) return null;
    for (const id of [shaderId, ...resolveMultipassChain(shaderId), ...getGraphEntryIds(shaderId)]) {
      const found = audio.get(id);
      if (found) return found;
    }
    return null;
  }

  async captureChoresThumbnailPng(outSize: number): Promise<string | null> {
    // A direct-present frame never wrote the working texture: render one that does.
    if (this.directPresentState === null && this.frameState?.initialized) {
      this.captureHoldFrames = 2;
      this.frameRenderer.renderFrame(this.frameState);
    }
    // The texture the last frame presented. resources.blitReadTex is always
    // readTex, which holds the *input* for a single chained slot (output → writeTex).
    const src = this.blitReadTex ?? this.resources.readTex;
    if (!src) return null;
    return this.gpuChores.captureDownsampledPng(src, this.scaledW, this.scaledH, outSize);
  }

  private hasPhysicsPinnedSlot(): boolean {
    return this.slots.some(
      (slot) => slot.enabled && !!slot.shaderId && inferRequiresRgba32Float({ id: slot.shaderId }),
    );
  }

  encodePostFxChores(encoder: GPUCommandEncoder): void {
    this.gpuChores.encodeReadback(encoder);
  }

  encodeOutputs(encoder: GPUCommandEncoder): void {
    if (this.outputs.count === 0 || !this.blitReadTex) return;
    this.outputs.encode(encoder, this.blitReadTex, this.inputSource === 'generative');
  }

  /**
   * Present the program to another canvas too (a stage window's, transferred here).
   * Same device, one extra render pass per frame; replaces an output with the same id.
   */
  async attachOutput(
    id: string,
    canvas: OutputCanvas,
    width: number,
    height: number,
    config: unknown,
  ): Promise<AttachOutputResult> {
    if (!this.device || !this.initialized) return { ok: false, error: 'renderer is not initialized' };
    const gpu = typeof navigator !== 'undefined' ? navigator.gpu : undefined;
    const format = gpu?.getPreferredCanvasFormat?.() ?? 'bgra8unorm';
    return this.outputs.attach(this.device, id, canvas, { width, height }, config, format);
  }

  detachOutput(id: string): void {
    this.outputs.detach(id);
  }

  setOutputConfig(id: string, config: unknown): void {
    this.outputs.setConfig(id, config);
  }

  setOutputSize(id: string, width: number, height: number): void {
    this.outputs.setSize(id, width, height);
  }

  getOutputStatus(): OutputStatus[] {
    return this.outputs.status();
  }

  /**
   * One output's warped picture, read back on demand (the output pass drawn once off-screen,
   * never per frame). See OutputPresenter.capture.
   */
  async captureOutputFrame(id: string, options: OutputCaptureOptions = {}): Promise<OutputCaptureResult> {
    if (!this.device || !this.initialized || !this.blitReadTex) return { ok: false, error: 'renderer is not initialized' };
    return this.outputs.capture(id, this.blitReadTex, this.inputSource === 'generative', options);
  }

  afterFrameSubmitChores(): void {
    this.gpuChores.afterSubmit();
  }

  /** Submits / bind groups created per frame (instrumented device counters). */
  getFrameStats(): FrameStats {
    return this.frameRenderer.getFrameStats();
  }

  getGPUTimings(): GPUTimings {
    return buildGPUTimings(
      this.gpuTimings,
      this.supportsTimestampQuery,
      this.timestampRuntime.hasRealGpuTimings,
      this.getPassTimings(),
    );
  }

  /** Smoothed per-pass GPU ms (empty until timestamps resolve). */
  getPassTimings(): PassTiming[] {
    const timing = this.timestampRuntime;
    if (!timing.hasRealGpuTimings) return [];
    return [...timing.passTimings.map((p) => ({ ...p })), ...(this.audioOut?.getPassTimings() ?? [])];
  }

  /** Timestamp source + query usage, for diagnostics. */
  getTimingInfo(): { source: 'gpu-timestamp' | 'wall-clock'; periodNs: number; profiledPasses: number; overflow: number } {
    const timing = this.timestampRuntime;
    return {
      source: this.supportsTimestampQuery && timing.hasRealGpuTimings ? 'gpu-timestamp' : 'wall-clock',
      periodNs: timing.timestampPeriodNs,
      profiledPasses: timing.passTimings.reduce((n, p) => n + p.iterations, 0),
      overflow: timing.lastOverflow,
    };
  }

  applyTestRenderState(state: {
    time?: number; mouseX?: number; mouseY?: number;
    bass?: number; mid?: number; treble?: number;
  }): void {
    if (state.time !== undefined) this.currentTime = state.time;
    if (state.mouseX !== undefined) this.mouseX = state.mouseX;
    if (state.mouseY !== undefined) this.mouseYShader = state.mouseY;
    if (state.bass !== undefined) updateAudioData(this.audioDepth, state.bass, state.mid ?? 0, state.treble ?? 0);
    if (this.frameState) this.frameRenderer.renderFrame(this.frameState);
  }

  /**
   * Bench only (#1080): render `frames` frames back to back with the rAF loop
   * stopped, then time to onSubmittedWorkDone(). Vsync cannot cap the result.
   */
  async benchmarkUncapped(frames: number): Promise<UncappedBenchResult | null> {
    const state = this.frameState;
    const device = this.device;
    if (!device || !state?.initialized || frames <= 0) return null;
    this.frameRenderer.stopRenderLoop(state);
    try {
      await device.queue.onSubmittedWorkDone();
      const t0 = performance.now();
      for (let i = 0; i < frames; i++) {
        this.currentTime += 1 / 60;
        this.frameRenderer.renderFrame(state);
      }
      await device.queue.onSubmittedWorkDone();
      const wallMs = performance.now() - t0;
      return { frames, wallMs, msPerFrame: wallMs / frames };
    } finally {
      // Teardown during the run owns the loop from here.
      if (this.frameState === state && state.initialized) this.frameRenderer.startRenderLoop(state);
    }
  }

  /** The device's 2D texture limit: the largest edge an offline job (#1401) can render. */
  getMaxTextureDimension2D(): number {
    return this.device?.limits?.maxTextureDimension2D ?? 0;
  }

  /** True while an offline job (#1401) owns the renderer. */
  isOfflineRenderActive(): boolean {
    return this.offline !== null;
  }

  /**
   * Start an offline job (#1401): stop the rAF loop, switch to a stepped clock, resize the
   * render target to `width × height` and start every simulation from a clean slate
   * (fresh working textures, sim-ring frame 0, no ripples, no crossfade), so the same job
   * renders the same frames every time on the same adapter. A job that is already running
   * is replaced.
   */
  async beginOfflineRender(options: OfflineRenderOptions): Promise<OfflineRenderInfo> {
    const device = this.device;
    const state = this.frameState;
    if (!device || !state?.initialized) throw new Error('renderer is not initialized');
    const maxDim = device.limits?.maxTextureDimension2D ?? 8192;
    const opts = validateOfflineRenderOptions(options, maxDim);
    if (this.offline) await this.endOfflineRender();

    this.frameRenderer.stopRenderLoop(state);
    // Nothing of the live loop may still be in flight when the textures are replaced.
    await device.queue.onSubmittedWorkDone();
    if (this.device !== device || !state.initialized) throw new Error('renderer was torn down');

    // Live recorders waiting for a frame get none: this job's frames are its own.
    this.resolveFrameGrabs(null);
    // A running cue fade belongs to the live picture; duration 0 cancels it.
    this.frameRenderer.startCrossfade(state, 0);

    const clock = createSteppedClock(opts.fps, 0);
    const offlineVideo = new TransferredVideoFrames();
    this.offline = {
      clock,
      fps: opts.fps,
      video: offlineVideo,
      audio: null,
      live: {
        clock: this.clock,
        canvasW: this.canvasW,
        canvasH: this.canvasH,
        resolutionScale: this.resolutionScale,
        adaptiveQuality: this.adaptiveQuality,
        colorFormat: this.colorFormat,
      },
    };
    this.clock = clock;
    this.currentTime = clock.now();
    // Beat grid (#1513): offline frames read the grid at their own simulation time, which is
    // the soundtrack's media time (offlineRenderJob analyses audio at the same t). The grid
    // itself arrived earlier (setBeatGrid precedes this call on the same port / realm).
    getModulationRuntime().setOfflineBeatClock(true);
    this.adaptiveQuality = false;
    // Its own (initially empty) video source: a live <video> or worker pump never feeds it.
    this.videoIngest.setExternalSource(offlineVideo);
    this.resolutionScale = opts.resolutionScale;
    try {
      await this.resizeRenderTarget(opts.width, opts.height, true);
    } catch (e) {
      // e.g. an 8K target the device cannot allocate: hand the live picture back, then fail.
      await this.endOfflineRender();
      throw e;
    }
    this.resetSimulationState();

    return {
      width: this.canvasW,
      height: this.canvasH,
      scaledW: this.scaledW,
      scaledH: this.scaledH,
      fps: opts.fps,
      maxTextureDimension2D: maxDim,
    };
  }

  /**
   * Render exactly one frame at simulation time `timeSec` from `input` and return what was
   * presented, as a VideoFrame stamped `timeSec` (µs). No rAF is involved, so a hidden tab
   * or a GPU slower than real time changes how long the job takes, not what it renders.
   */
  async renderFrameAt(timeSec: number, input: FrameInputSnapshot = {}): Promise<VideoFrame | null> {
    const session = this.offline;
    const state = this.frameState;
    if (!session) {
      safeClose(input.videoFrame ?? null);
      throw new Error('no offline render is active (call beginOfflineRender first)');
    }
    if (!state?.initialized || !this.device || !this.presentCanvas) {
      safeClose(input.videoFrame ?? null);
      return null;
    }
    if (!Number.isFinite(timeSec) || timeSec < 0) {
      safeClose(input.videoFrame ?? null);
      throw new RangeError(`renderFrameAt needs a time >= 0 (got ${timeSec})`);
    }

    this.applyOfflineInput(session, input);
    session.clock.seek(timeSec);
    this.currentTime = session.clock.now();

    const timestampUs = frameTimestampUs(session.clock.frame, session.fps);
    const durationUs = input.durationUs ?? Math.round(1_000_000 / session.fps);
    let resolveGrab: (frame: VideoFrame | null) => void = () => {};
    const grabbed = new Promise<VideoFrame | null>((resolve) => { resolveGrab = resolve; });
    // Seeks off the frame grid (timeSec not a multiple of 1/fps) keep their exact time.
    const exactUs = Math.abs(timeSec * session.fps - session.clock.frame) < 1e-6 ? timestampUs : Math.round(timeSec * 1e6);
    const grab: FrameGrab = { timestampUs: exactUs, durationUs, resolve: resolveGrab };
    this.frameGrabs.push(grab);
    try {
      this.frameRenderer.renderFrame(state);
    } finally {
      // A frame that never reached submit (teardown mid-call) answers null, never hangs.
      const pending = this.frameGrabs.indexOf(grab);
      if (pending >= 0) {
        this.frameGrabs.splice(pending, 1);
        grab.resolve(null);
      }
    }
    return grabbed;
  }

  /**
   * The shader sound of the offline frame at `timeSec`, as interleaved stereo (#1952). Call it
   * before renderFrameAt for the same time: `audio_main` sees this frame's time, sliders and audio
   * input, and the textures the previous frame left. Successive requests must be contiguous.
   */
  async renderAudioAt(
    timeSec: number,
    input: Omit<FrameInputSnapshot, 'videoFrame'>,
    { sampleRate, startFrame, frames }: OfflineAudioRequest,
  ): Promise<Float32Array<ArrayBuffer>> {
    const session = this.offline;
    if (!session) throw new Error('no offline render is active (call beginOfflineRender first)');
    if (!Number.isFinite(timeSec) || timeSec < 0) throw new RangeError(`renderAudioAt needs a time >= 0 (got ${timeSec})`);
    if (!Number.isInteger(startFrame) || startFrame < 0 || !Number.isInteger(frames) || frames < 0) {
      throw new RangeError(`renderAudioAt needs whole sample positions (got ${startFrame} + ${frames})`);
    }
    const { OfflineAudioOut: Offline } = await import('./webgpu/offlineAudioOut');
    const state = this.frameState;
    if (this.offline !== session || !state?.initialized || !this.device) throw new Error('the offline render has ended');
    const audio = (session.audio ??= new Offline(
      { ...this.audioOutHost, slots: () => this.slots },
      sampleRate,
      () => session.clock.now() * 1000,
    ));
    if (audio.sampleRate !== sampleRate) throw new RangeError('the sample rate cannot change during an offline render');

    this.applyOfflineInput(session, input);
    session.clock.seek(timeSec);
    this.currentTime = session.clock.now();
    let samples: Promise<Float32Array<ArrayBuffer>> | null = null;
    this.frameRenderer.withFrameInputs(state, () => {
      samples = audio.generate(this.slots, startFrame, frames);
    });
    return samples ?? new Float32Array(frames * 2);
  }

  /** End the offline job: back to the live size, clock, quality policy and rAF loop. */
  async endOfflineRender(): Promise<void> {
    const session = this.offline;
    if (!session) return;
    this.offline = null;
    session.audio?.release();
    session.video.detach();
    getModulationRuntime().setOfflineBeatClock(false);
    const live = session.live;
    this.clock = live.clock;
    this.adaptiveQuality = live.adaptiveQuality;
    this.ripples = [];
    this.videoIngest.setExternalSource(this.liveTransferredVideo);
    const state = this.frameState;
    if (!this.device || !state?.initialized) return;

    await this.device.queue.onSubmittedWorkDone();
    if (!state.initialized || this.frameState !== state) return;
    this.resolutionScale = live.resolutionScale;
    await this.resizeRenderTarget(live.canvasW, live.canvasH, true);
    if (live.colorFormat !== this.colorFormat) this.setColorFormat(live.colorFormat);
    if (this.offline === null && this.frameState === state && state.initialized && state.animationId === null) {
      this.frameRenderer.startRenderLoop(state);
    }
  }

  /** The complete input of one offline frame; absent fields are neutral, never live values. */
  private applyOfflineInput(session: OfflineSession, input: FrameInputSnapshot): void {
    const [mx, my] = input.mouse ?? [0.5, 0.5];
    this.mouseX = mx;
    this.mouseYShader = my;
    this.mouseDown = !!input.mouseDown;
    const [bass, mid, treble] = input.audio ?? [0, 0, 0];
    updateAudioData(this.audioDepth, bass, mid, treble);
    updateAudioFrequencyBins(this.audioDepth, input.bins ?? OFFLINE_SILENT_BINS);
    for (const [slot, p1, p2, p3, p4] of input.slotParams ?? []) this.setSlotParams(slot, p1, p2, p3, p4);
    this.ripples = [];
    if (input.videoFrame) session.video.push(input.videoFrame);
  }

  /** What the first frame of a simulation sees: nothing left over from earlier frames. */
  private resetSimulationState(): void {
    this.simRing.resetFrame();
    this.audioDepth.historyHead = 0;
    this.ripples = [];
    getModulationRuntime().resetState();
  }

  /**
   * Resize the canvas (the swapchain follows) and every canvas- or working-sized texture.
   * `fresh` recreates the textures even at the same size: zeroed feedback / history.
   * The current still is letterboxed again at the new size (the page can re-send the
   * full-resolution source afterwards for the best quality).
   */
  private async resizeRenderTarget(width: number, height: number, fresh: boolean): Promise<void> {
    const device = this.device;
    const canvas = this.presentCanvas;
    if (!device || !canvas) return;
    const sizeChanged = width !== this.canvasW || height !== this.canvasH;
    if (!sizeChanged && !fresh) return;
    // Keep a reference to the current picture before the offscreen is replaced.
    const prior: ImageBitmap | ScratchCanvas | null = this.mediaState.still?.bitmap ?? this.mediaState.offscreen ?? null;
    if (canvas.width !== width) canvas.width = width;
    if (canvas.height !== height) canvas.height = height;
    this.canvasW = width;
    this.canvasH = height;
    this.updateScaledDimensions();
    this.resources.recreateScaleTextures(
      device, this.canvasW, this.canvasH, this.scaledW, this.scaledH, this.colorFormat,
    );
    this.rebuildComputeBindGroup();
    this.lastBlitReadTex = null;
    if (this.inputSource === 'generative') return;
    if (!sizeChanged) {
      restoreSourceFromOffscreen(this.getMediaContext(), this.mediaState);
    } else if (prior) {
      await ingestDecodedImage(() => this.getMediaContext(), this.mediaState, prior, prior.width, prior.height);
    }
  }

  async loadShader(id: string, url: string): Promise<boolean> {
    const ok = await this.pipeline.shaderManager.loadShader(
      this.device, this.pipeline.pipelineLayout, id, url,
    );
    if (ok && this.device && this.pipeline.shaderManager.usesSimRing(id)) {
      const armed = await armSimRingFor(
        this.device, this.pipeline, this.simRing, id, resolveSimRingRequest(id), resolveSimHashRequest(id),
      );
      if (!armed) {
        console.warn(`[WebGPU] "${id}" declares @group(1) but the sim ring could not be armed`);
        return false;
      }
    }
    return ok;
  }

  /** Re-arm sim-ring seeding when a slot switches to a group-1 shader. */
  private rearmSimRingFor(id: string | null): void {
    if (!id || !this.simRing.allocated) return;
    const graph = resolveGraphForShader(id);
    if (this.pipeline.shaderManager.usesSimRing(id) || (graph && graphUsesSimRing(graph))) {
      this.simRing.resetFrame();
    }
  }

  /** Requested scale for an opt-in node (frame-plan hook). */
  nodeScale(slot: number, nodeId: string): number {
    return this.nodeScales.get(nodeScaleKey(slot, nodeId)) ?? 1;
  }

  /** Island resources while any node is demoted; frees scratch otherwise. */
  getIslands(): FrameIslands | null {
    if (this.nodeScales.size === 0 || !this.device) {
      if (this.islands.allocatedScales().length > 0) this.islands.releaseLevels();
      return null;
    }
    this.islands.attach({
      device: this.device,
      colorFormat: this.colorFormat,
      bindGroupLayout: this.pipeline.bindGroupLayout,
      textures: this.resources.getTextureSet(),
      buffers: this.resources.getBufferSet(),
      samplers: this.resources.getSamplerSet(),
      scaledW: this.scaledW,
      scaledH: this.scaledH,
    });
    return this.islands;
  }

  /** The compositor bound to this frame's textures; null (and its stack freed) while every layer is replace. */
  getCompositor(): FrameCompositor | null {
    const device = this.device;
    const composites = this.slots.some((slot) => slot.enabled && !!slot.shaderId && !isPassThroughLayer(slot.layer));
    if (!device || !composites) {
      if (this.compositor.allocatedLayers() > 0) this.compositor.releaseTextures();
      return null;
    }
    this.compositor.attach({
      device,
      colorFormat: this.colorFormat,
      readTex: this.resources.readTex,
      writeTex: this.resources.writeTex,
      depthTex: this.resources.depthRead,
      scaledW: this.scaledW,
      scaledH: this.scaledH,
    });
    return this.compositor;
  }

  /** Layer-stack memory and last frame's composite count (diagnostics). */
  getCompositorStats(): { layers: number; bytes: number; compositesLastFrame: number } {
    return {
      layers: this.compositor.allocatedLayers(),
      bytes: this.compositor.allocatedBytes(),
      compositesLastFrame: this.compositor.lastFrameComposites,
    };
  }

  /** Opt-in graph nodes of the bound slots, with their floor and current scale. */
  getScalableNodes(): Array<{ slot: number; nodeId: string; minScale: number; scale: number }> {
    const nodes: Array<{ slot: number; nodeId: string; minScale: number; scale: number }> = [];
    this.slots.forEach((slot, index) => {
      if (!slot.enabled || !slot.shaderId) return;
      const graph = resolveGraphForShader(slot.shaderId);
      for (const node of graph?.nodes ?? []) {
        if (!node.scalable || node.dispatch === 'simState') continue;
        nodes.push({
          slot: index,
          nodeId: node.id,
          minScale: node.minScale ?? 0.5,
          scale: this.nodeScale(index, node.id),
        });
      }
    });
    return nodes;
  }

  /**
   * Register (or, with `null`, drop) a runtime Tier C graph under `id` (Graph Lab
   * draft; see runtimeGraphs.ts). Takes effect on the next frame's slot plan; the
   * sim-ring request takes effect when a group-1 entry next compiles (loadShader).
   */
  setRuntimeGraph(id: string, graph: MultipassGraphDef | null, simRing: RuntimeSimRingRequest | null = null): void {
    setRuntimeGraphOverlay(id, graph, simRing);
  }

  /**
   * Run one opt-in graph node below the working size (#1314). Ignored for
   * nodes that are not `scalable`; snapped to 0.25 steps above minScale;
   * 1 restores full size. Returns the scale that will be used.
   */
  setNodeScale(slot: number, nodeId: string, scale: number): number {
    const node = this.getScalableNodes().find((n) => n.slot === slot && n.nodeId === nodeId);
    if (!node) return 1;
    const snapped = snapNodeScale(scale, node.minScale);
    const key = nodeScaleKey(slot, nodeId);
    if (snapped >= 1) this.nodeScales.delete(key);
    else this.nodeScales.set(key, snapped);
    return snapped;
  }

  getNodeScales(): Record<string, number> {
    return Object.fromEntries(this.nodeScales);
  }

  /** Device-loss replay: re-apply `${slot}:${nodeId}` → scale once the slots are bound again. */
  restoreNodeScales(scales: Record<string, number>): void {
    for (const [key, scale] of Object.entries(scales)) {
      const sep = key.indexOf(':');
      const slot = Number(key.slice(0, sep));
      if (sep < 0 || !Number.isInteger(slot)) continue;
      this.setNodeScale(slot, key.slice(sep + 1), scale);
    }
  }

  private clearNodeScales(slot: number): void {
    for (const key of Array.from(this.nodeScales.keys())) {
      if (key.startsWith(`${slot}:`)) this.nodeScales.delete(key);
    }
  }

  setActiveShader(id: string): void {
    if (this.slots[0]?.shaderId !== id) this.rearmSimRingFor(id);
    for (let i = 0; i < PHYSICAL_SLOT_LIMIT; i++) this.clearNodeScales(i);
    this.slots[0] = { shaderId: id, enabled: true, mode: 'chained', params: this.slotZoomParams[0], layer: this.slotLayers[0] };
    for (let i = 1; i < PHYSICAL_SLOT_LIMIT; i++) {
      this.slots[i] = { shaderId: null, enabled: false, mode: 'chained', params: this.slotZoomParams[i], layer: this.slotLayers[i] };
    }
  }

  setSlotShader(index: number, id: string): void {
    if (!checkPhysicalSlotIndex('WebGPURenderer', index)) return;
    const mode = this.slots[index]?.mode ?? 'chained';
    if (this.slots[index]?.shaderId !== id) {
      this.rearmSimRingFor(id);
      this.clearNodeScales(index);
    }
    this.slots[index] = { shaderId: id, enabled: !!id, mode, params: this.slotZoomParams[index], layer: this.slotLayers[index] };
  }

  /** How slot `index` composites over the image below it (#1512). Takes effect next frame. */
  setSlotLayer(index: number, layer: SlotLayer): void {
    if (index < 0 || index >= PHYSICAL_SLOT_LIMIT) return;
    const next = normalizeSlotLayer(layer);
    this.slotLayers[index] = next;
    const slot = this.slots[index];
    if (slot) slot.layer = next;
  }

  getSlotLayer(index: number): SlotLayer | null {
    const layer = this.slotLayers[index];
    return layer ? { ...layer, mask: { ...layer.mask } } : null;
  }

  /**
   * The generative source (Generative input mode): a shader that produces the picture the effect
   * slots process, without taking one of them. Null/'' turns it off. Load the shader first
   * (`loadShader`); until it is compiled the source stays black. Takes effect next frame.
   */
  setGenerator(id: string | null): void {
    this.generator.setShader(id);
  }

  getGenerator(): string | null {
    return this.generator.getShader();
  }

  /** The generator's four zoom_params sliders. */
  setGeneratorParams(p1: number, p2: number, p3: number, p4: number): void {
    this.generator.setParams(p1, p2, p3, p4);
  }

  getGeneratorParams(): GeneratorParams {
    return this.generator.getParams();
  }

  /** What the generator did in the last frame (ran / why not). */
  getGeneratorStatus(): GeneratorStatus {
    return this.generator.getStatus();
  }

  setSlotEnabled(index: number, enabled: boolean): void {
    if (index < 0 || index >= PHYSICAL_SLOT_LIMIT) return;
    const slot = this.slots[index];
    if (slot) slot.enabled = enabled;
  }

  setSlotMode(index: number, mode: SlotMode): void {
    if (index < 0 || index >= PHYSICAL_SLOT_LIMIT) return;
    const slot = this.slots[index];
    if (slot) slot.mode = mode;
  }

  getSlotMode(index: number): SlotMode | null {
    if (index < 0 || index >= PHYSICAL_SLOT_LIMIT) return null;
    return this.slots[index]?.mode ?? null;
  }

  getSlotState(index: number): SlotStateSnapshot | null {
    if (index < 0 || index >= PHYSICAL_SLOT_LIMIT) return null;
    const slot = this.slots[index];
    if (!slot) return null;
    return { shaderId: slot.shaderId, enabled: slot.enabled, mode: slot.mode, layer: this.getSlotLayer(index) ?? defaultSlotLayer() };
  }

  addRipple(x: number, y: number): void {
    // Live clicks must not land in an offline render (its input is the snapshot).
    if (this.offline) return;
    if (this.ripples.length >= MAX_RIPPLES) this.ripples.shift();
    this.ripples.push({ x, y, startTime: this.currentTime });
  }

  /**
   * Device-loss replay: re-add ripples with their age (seconds), so each one
   * resumes its animation where it was instead of restarting.
   */
  restoreRipples(ripples: ReadonlyArray<readonly [number, number, number]>): void {
    this.ripples = ripples.slice(-MAX_RIPPLES).map(([x, y, age]) => ({
      x, y, startTime: this.currentTime - Math.max(0, age),
    }));
  }

  clearRipples(): void { this.ripples = []; }
  getFPS(): number { return this.fps; }
  getAudioData() { return getAudioData(this.audioDepth); }

  getVideoStatus() {
    const v = this.mediaState.video;
    if (!v) return null;
    return {
      hasVideo: true, playing: !v.paused, readyState: v.readyState,
      currentTime: v.currentTime, videoWidth: v.videoWidth, videoHeight: v.videoHeight,
      ...this.getVideoIngestStats(),
    };
  }

  isShaderCached(id: string): boolean { return this.pipeline.shaderManager.hasPipeline(id); }

  /**
   * Compile pipelines the user is likely to pick next (gallery viewport) in
   * idle time, so selecting one hits the cache. Compiles only: no slot binding
   * and no sim-ring allocation (that happens on a real load).
   */
  warmShaders(entries: WarmupEntry[]): void {
    if (!this.device || !this.initialized) return;
    if (!this.warmup) {
      this.warmup = new ShaderWarmupQueue({
        load: (e) =>
          this.pipeline.shaderManager.loadShader(this.device, this.pipeline.pipelineLayout, e.id, e.url),
        isCached: (id) => this.pipeline.shaderManager.hasPipeline(id),
        boundIds: () => this.boundShaderIds(),
        evict: (id) => this.pipeline.shaderManager.evict(id),
        // Graph roots pull in several entries + maybe a sim ring: load those for real only.
        canWarm: (id) => !resolveGraphForShader(id),
      });
    }
    this.warmup.request(entries);
  }

  private boundShaderIds(): Set<string> {
    const ids = new Set<string>();
    for (const slot of this.slots) {
      if (!slot.shaderId) continue;
      for (const step of resolveMultipassChain(slot.shaderId)) ids.add(step);
      for (const entry of getGraphEntryIds(slot.shaderId)) ids.add(entry);
    }
    return ids;
  }
  getPipelineCacheStats() { return this.pipeline.shaderManager.getCacheStats(); }
  async preloadShader(id: string, url: string): Promise<boolean> { return this.loadShader(id, url); }

  getWorkgroupConfig() {
    return {
      size2D: [WG_SIZE_X, WG_SIZE_Y] as [number, number],
      size1D: WG_SIZE_1D,
      invocationsPerGroup: WG_SIZE_X * WG_SIZE_Y,
      dispatch2D: {
        x: Math.ceil(this.canvasW / WG_SIZE_X),
        y: Math.ceil(this.canvasH / WG_SIZE_Y),
      },
    };
  }

  setResolutionScale(scale: number): void {
    const snapped = Math.round(Math.max(0.25, Math.min(1.0, scale)) * 8) / 8;
    if (this.offline) {
      // The page's performance policy keeps running during a job: apply its choice afterwards.
      this.offline.live.resolutionScale = snapped;
      return;
    }
    if (this.resolutionScale === snapped) return;
    this.resolutionScale = snapped;
    this.updateScaledDimensions();
    if (this.device && this.initialized) {
      this.resources.recreateScaleTextures(
        this.device, this.canvasW, this.canvasH, this.scaledW, this.scaledH, this.colorFormat,
      );
      this.rebuildComputeBindGroup();
      // recreateScaleTextures destroys sourceTex/readTex. Re-upload the last
      // image/video frame so image-effect shaders don't go blank black after
      // adaptive quality changes scale. Generative mode intentionally stays clear.
      if (this.inputSource !== 'generative') {
        restoreSourceFromOffscreen(this.getMediaContext(), this.mediaState);
      }
    }
  }

  setColorFormat(format: InternalColorFormat): void {
    if (this.offline) {
      // A format change recreates every working texture (and wipes simulation state).
      this.offline.live.colorFormat = format;
      return;
    }
    if (this.colorFormat === format) return;
    this.colorFormat = format;
    this.gpuChores.setColorFormat(format);
    if (!this.device || !this.initialized) return;

    this.pipeline.setColorFormat(this.device, format);
    this.resources.recreateScaleTextures(
      this.device, this.canvasW, this.canvasH, this.scaledW, this.scaledH, format,
    );
    this.rebuildComputeBindGroup();
    if (this.inputSource !== 'generative') {
      restoreSourceFromOffscreen(this.getMediaContext(), this.mediaState);
    }
  }

  getResolutionScale() {
    const fullPixels = this.canvasW * this.canvasH;
    const scaledPixels = this.scaledW * this.scaledH;
    return {
      scale: this.resolutionScale,
      full: { w: this.canvasW, h: this.canvasH },
      scaled: { w: this.scaledW, h: this.scaledH },
      pixelReduction: `${Math.round((1 - scaledPixels / fullPixels) * 100)}%`,
    };
  }

  setAdaptiveQuality(enabled: boolean, targetFPS = 60): void {
    this.targetFPS = targetFPS;
    // Adaptive quality reacts to FPS; an offline frame's FPS says nothing about quality.
    if (this.offline) this.offline.live.adaptiveQuality = enabled;
    else this.adaptiveQuality = enabled;
  }

  private updateScaledDimensions(): void {
    const dims = computeScaledDimensions(this.canvasW, this.canvasH, this.resolutionScale);
    const cap = this.workingSizeCap;
    this.scaledW = Math.min(dims.scaledW, cap);
    this.scaledH = Math.min(dims.scaledH, cap);
  }

  /**
   * The frame loop's view of this renderer (#1395): explicit accessors instead of
   * casting `this`, so the compiler checks every field the frame code reads or writes.
   */
  private createFrameContext(): FrameContext {
    // eslint-disable-next-line @typescript-eslint/no-this-alias
    const r = this;
    return {
      get resources() { return r.resources; },
      get pipeline() { return r.pipeline; },
      get simRing() { return r.simRing; },
      get computeBindGroup() { return r.computeBindGroup; },
      get audioDepth() { return r.audioDepth; },
      get mediaVideo() { return r.mediaVideo; },
      get device() { return r.device; },
      set device(v) { r.device = v; },
      get context() { return r.context; },
      set context(v) { r.context = v; },
      get initialized() { return r.initialized; },
      set initialized(v) { r.initialized = v; },
      get clock() { return r.clock; },
      set clock(v) { r.clock = v; },
      get currentTime() { return r.currentTime; },
      set currentTime(v) { r.currentTime = v; },
      get animationId() { return r.animationId; },
      set animationId(v) { r.animationId = v; },
      get blitReadTex() { return r.blitReadTex; },
      set blitReadTex(v) { r.blitReadTex = v; },
      get canvasW() { return r.canvasW; },
      set canvasW(v) { r.canvasW = v; },
      get canvasH() { return r.canvasH; },
      set canvasH(v) { r.canvasH = v; },
      get scaledW() { return r.scaledW; },
      set scaledW(v) { r.scaledW = v; },
      get scaledH() { return r.scaledH; },
      set scaledH(v) { r.scaledH = v; },
      get resolutionScale() { return r.resolutionScale; },
      set resolutionScale(v) { r.resolutionScale = v; },
      get slots() { return r.slots; },
      set slots(v) { r.slots = v; },
      get generator() { return r.generator; },
      get ripples() { return r.ripples; },
      set ripples(v) { r.ripples = v; },
      get mouseX() { return r.mouseX; },
      set mouseX(v) { r.mouseX = v; },
      get mouseYShader() { return r.mouseYShader; },
      set mouseYShader(v) { r.mouseYShader = v; },
      get mouseDown() { return r.mouseDown; },
      set mouseDown(v) { r.mouseDown = v; },
      get zoomParams() { return r.zoomParams; },
      set zoomParams(v) { r.zoomParams = v; },
      get inputSource() { return r.inputSource; },
      set inputSource(v) { r.inputSource = v; },
      get frameCount() { return r.frameCount; },
      set frameCount(v) { r.frameCount = v; },
      get lastFPSTime() { return r.lastFPSTime; },
      set lastFPSTime(v) { r.lastFPSTime = v; },
      get fps() { return r.fps; },
      set fps(v) { r.fps = v; },
      get adaptiveQuality() { return r.adaptiveQuality; },
      set adaptiveQuality(v) { r.adaptiveQuality = v; },
      get targetFPS() { return r.targetFPS; },
      set targetFPS(v) { r.targetFPS = v; },
      get lastBlitReadTex() { return r.lastBlitReadTex; },
      set lastBlitReadTex(v) { r.lastBlitReadTex = v; },
      get lastBlitScaledW() { return r.lastBlitScaledW; },
      set lastBlitScaledW(v) { r.lastBlitScaledW = v; },
      get lastBlitScaledH() { return r.lastBlitScaledH; },
      set lastBlitScaledH(v) { r.lastBlitScaledH = v; },
      get supportsTimestampQuery() { return r.supportsTimestampQuery; },
      set supportsTimestampQuery(v) { r.supportsTimestampQuery = v; },
      get gpuTimings() { return r.gpuTimings; },
      set gpuTimings(v) { r.gpuTimings = v; },
      get timestampRuntime() { return r.timestampRuntime; },
      set timestampRuntime(v) { r.timestampRuntime = v; },
      get maxPassesPerFrame() { return r.maxPassesPerFrame; },
      set maxPassesPerFrame(v) { r.maxPassesPerFrame = v; },
      get framePassBudget() { return r.framePassBudget; },
      set framePassBudget(v) { r.framePassBudget = v; },
      encodeVideoFrame: r.encodeVideoFrame.bind(r),
      adaptQualityIfNeeded: r.adaptQualityIfNeeded.bind(r),
      nodeScale: r.nodeScale.bind(r),
      getIslands: r.getIslands.bind(r),
      getCompositor: r.getCompositor.bind(r),
      prepareDirectPresent: r.prepareDirectPresent.bind(r),
      encodePreFxChores: r.encodePreFxChores.bind(r),
      encodePostFxChores: r.encodePostFxChores.bind(r),
      encodeOutputs: r.encodeOutputs.bind(r),
      afterFrameSubmitChores: r.afterFrameSubmitChores.bind(r),
      afterFrameSubmit: r.afterFrameSubmit.bind(r),
      beforeFrame: r.beforeFrame.bind(r),
    };
  }

  private adaptQualityIfNeeded(): void {
    if (!this.adaptiveQuality) return;
    const ratio = this.fps / this.targetFPS;
    if (ratio < 0.7 && this.resolutionScale > 0.25) {
      this.setResolutionScale(this.resolutionScale - 0.125);
    } else if (ratio > 0.95 && this.resolutionScale < 1.0) {
      this.setResolutionScale(this.resolutionScale + 0.0625);
    }
  }

  /** Idempotent: WebGPUCanvas calls this every rAF with the same element. */
  setVideo(video: HTMLVideoElement | undefined): void {
    const next = video ?? null;
    if (this.mediaState.video === next) return;
    this.videoIngest.detach();
    this.mediaState.video = next;
  }

  get mediaVideo(): HTMLVideoElement | null {
    return this.mediaState.video;
  }

  /** Stand-alone upload with its own submit (input rebind); the frame loop uses encodeVideoFrame. */
  updateVideoFrame(): void {
    mediaUpdateVideoFrame(this.getMediaContext(), this.mediaState);
  }

  encodeVideoFrame(encoder: GPUCommandEncoder): boolean {
    return this.videoIngest.encode(encoder, {
      device: this.device,
      media: this.mediaState,
      context: () => this.getMediaContext(),
      timestamps: () => profilePass(this.timestampRuntime, { kind: 'video', label: 'videoCopyPass' }),
    });
  }

  private beforeFrameHook: (() => void) | null = null;

  /** Run `hook` at the start of every frame (the render worker drains its input ring). */
  setBeforeFrame(hook: (() => void) | null): void {
    this.beforeFrameHook = hook;
  }

  beforeFrame(): void {
    // Offline frames take their input from renderFrameAt's snapshot only (the worker's
    // live SAB ring is not drained into them).
    if (this.offline) return;
    this.beforeFrameHook?.();
  }

  /** The input the next frame will use — diagnostics / tests prove input reached this thread. */
  getInputEcho(): { mouse: [number, number]; mouseDown: boolean; audio: [number, number, number]; slot0: number[] } {
    const audio = getAudioData(this.audioDepth);
    return {
      mouse: [this.mouseX, this.mouseYShader],
      mouseDown: this.mouseDown,
      audio: [audio.bass, audio.mid, audio.treble],
      slot0: [...(this.slotZoomParams[0] ?? [])],
    };
  }

  /** Frame-loop hook after queue.submit: release the frame's VideoFrame, serve frame grabs. */
  afterFrameSubmit(): void {
    this.videoIngest.afterSubmit();
    this.audioOut?.onFrame(this.slots);
    if (this.frameGrabs.length > 0) this.resolveFrameGrabs();
  }

  /**
   * A VideoFrame of the next presented frame. Taken in the same task as the
   * submit, which is when the canvas still holds it (worker included; no
   * COPY_SRC needed). Resolves null when no frame will come (teardown).
   */
  grabPresentedFrame(timestampUs: number): Promise<VideoFrame | null> {
    // An offline job owns every presented frame: a live recorder skips ticks meanwhile.
    if (!this.initialized || !this.presentCanvas || typeof VideoFrame === 'undefined' || this.offline) {
      return Promise.resolve(null);
    }
    return new Promise((resolve) => this.frameGrabs.push({ timestampUs, resolve }));
  }

  private resolveFrameGrabs(canvas: HTMLCanvasElement | OffscreenCanvas | null = this.presentCanvas): void {
    for (const grab of this.frameGrabs.splice(0)) {
      if (!canvas) {
        grab.resolve(null);
        continue;
      }
      try {
        grab.resolve(new VideoFrame(canvas, {
          timestamp: grab.timestampUs,
          ...(grab.durationUs !== undefined ? { duration: grab.durationUs } : {}),
          alpha: 'discard',
        }));
      } catch (e) {
        console.warn('[WebGPU] frame grab failed:', e);
        grab.resolve(null);
      }
    }
  }

  /** WGSL compile check on this renderer's device (ShaderScanner in worker mode). */
  async compileCheck(id: string, code: string): Promise<Array<{ type: GPUCompilationMessageType; lineNum: number; linePos: number; message: string }>> {
    if (!this.device) throw new Error('No GPUDevice');
    // As loadShader compiles it: storage formats rewritten to the active tier, then checked
    // against the catalog layout, so "compiles but does not fit the bind group" fails here too.
    // @group(1) sim-ring shaders need the two-group layout; those get the module check only.
    const compiled = rewriteWgslStorageFormats(code, this.colorFormat);
    const layout = declaresBindGroup1(code) ? undefined : this.pipeline.pipelineLayout;
    return compileCheckWgsl(this.device, id, compiled, { layout });
  }

  /** Render-worker video: frames arrive as transfers (null when the source stops). */
  setTransferredVideo(source: TransferredVideoFrames | null): void {
    this.liveTransferredVideo = source;
    // An offline job keeps its own source; the live one is restored when it ends.
    if (!this.offline) this.videoIngest.setExternalSource(source);
  }

  getVideoIngestStats(): VideoIngestStats {
    return this.videoIngest.stats(!!this.mediaState.video);
  }

  async loadImage(url: string): Promise<string> {
    // Getter, not a snapshot: textures can be recreated while the image decodes.
    const result = await mediaLoadImage(() => this.getMediaContext(), this.mediaState, url);
    this.gpuChores.ingestOffscreen(this.mediaState.offscreen, this.mediaState.offCtx);
    return result;
  }

  updateAudioData(bass: number, mid: number, treble: number): void {
    updateAudioData(this.audioDepth, bass, mid, treble);
  }

  updateAudioFrequencyBins(bins: Float32Array): void {
    updateAudioFrequencyBins(this.audioDepth, bins);
  }

  updateDepthMap(data: Float32Array, width: number, height: number): void {
    if (!this.device) return;
    updateDepthMap(this.device, this.resources.depthRead, data, width, height, this.canvasW, this.canvasH);
  }

  /** Canvas-normalized mouse Y (0 = top, 1 = bottom) — matches WASM + WGSL_BUILTINS mouse_uv. */
  updateMouse(x: number, y: number): void {
    this.mouseX = x;
    this.mouseYShader = y;
  }

  setParam(name: string, value: number): void {
    switch (name) {
      case 'mouseDown': this.mouseDown = value > 0; break;
      case 'zoomParam1': this.updateSlotParams({ zoomParam1: value }, 0); break;
      case 'zoomParam2': this.updateSlotParams({ zoomParam2: value }, 0); break;
      case 'zoomParam3': this.updateSlotParams({ zoomParam3: value }, 0); break;
      case 'zoomParam4': this.updateSlotParams({ zoomParam4: value }, 0); break;
    }
  }

  setSlotParams(slotIndex: number, p1: number, p2: number, p3: number, p4: number): void {
    this.updateSlotParams({ zoomParam1: p1, zoomParam2: p2, zoomParam3: p3, zoomParam4: p4 }, slotIndex);
  }

  updateSlotParams(
    params: { zoomParam1?: number; zoomParam2?: number; zoomParam3?: number; zoomParam4?: number },
    slotIndex = 0,
  ): void {
    const target = this.slotZoomParams[slotIndex];
    if (!target) return;
    if (params.zoomParam1 !== undefined) target[0] = params.zoomParam1;
    if (params.zoomParam2 !== undefined) target[1] = params.zoomParam2;
    if (params.zoomParam3 !== undefined) target[2] = params.zoomParam3;
    if (params.zoomParam4 !== undefined) target[3] = params.zoomParam4;
    // Global uniform default (legacy single-shader path) tracks slot 0.
    if (slotIndex === 0) this.zoomParams = [...target];
  }

  setInputSource(source: 'image' | 'video' | 'webcam' | 'generative' | 'live'): void {
    this.inputSource = source;
    if (source === 'generative') {
      clearSourceTexture(this.getMediaContext());
    } else if (source === 'image') {
      // Leaving generative: restore last uploaded image if still in offscreen.
      restoreSourceFromOffscreen(this.getMediaContext(), this.mediaState);
    }
  }

  getInputSource() { return this.inputSource; }

  getCpuInputBitmap(): HTMLCanvasElement | HTMLImageElement | HTMLVideoElement | null {
    if (this.inputSource === 'generative') return null;
    if (
      (this.inputSource === 'video' || this.inputSource === 'webcam' || this.inputSource === 'live')
      && this.mediaState.video
    ) {
      return this.mediaState.video;
    }
    const off = this.mediaState.offscreen;
    // Only a DOM canvas can be handed to main-thread consumers (the worker's is offscreen).
    if (off && typeof HTMLCanvasElement !== 'undefined' && off instanceof HTMLCanvasElement
      && off.width > 0 && off.height > 0) {
      return off;
    }
    return this.mediaState.video;
  }

  /**
   * Upload an image decoded elsewhere (the render worker receives the main
   * thread's decode as a transferred ImageBitmap). Letterboxed like loadImage.
   */
  async loadImageBitmap(bitmap: ImageBitmap): Promise<void> {
    await ingestDecodedImage(() => this.getMediaContext(), this.mediaState, bitmap, bitmap.width, bitmap.height);
    this.gpuChores.ingestOffscreen(this.mediaState.offscreen, this.mediaState.offCtx);
  }

  loadImageFromElement(
    element: HTMLCanvasElement | HTMLImageElement,
  ): { width: number; height: number } | null {
    const w = element instanceof HTMLImageElement
      ? (element.naturalWidth || element.width)
      : element.width;
    const h = element instanceof HTMLImageElement
      ? (element.naturalHeight || element.height)
      : element.height;
    if (!w || !h) return null;
    const dstW = this.canvasW || w;
    const dstH = this.canvasH || h;
    if (!ensureOffscreen(this.mediaState, dstW, dstH) || !this.mediaState.offscreen) return null;
    if (!this.mediaState.offCtx) return null;
    this.mediaState.offCtx.fillStyle = 'black';
    this.mediaState.offCtx.fillRect(0, 0, dstW, dstH);
    this.mediaState.offCtx.drawImage(element, 0, 0, dstW, dstH);
    releaseStill(this.mediaState);
    const ctx = this.getMediaContext();
    if (!copyExternalToSource(ctx, this.mediaState.offscreen, dstW, dstH)) {
      const imageData = this.mediaState.offCtx.getImageData(0, 0, dstW, dstH);
      uploadRGBA8(ctx, imageData.data, dstW, dstH);
    }
    return { width: dstW, height: dstH };
  }

  setMaxPassesPerFrame(cap: number): void {
    this.maxPassesPerFrame = cap;
    if (this.frameState) {
      this.frameState.maxPassesPerFrame = cap;
    }
  }

  /**
   * One per-frame pass budget across linear chains and Tier C graphs: chains
   * are charged first (they cannot be truncated), graphs share the rest, each
   * still within maxPassesPerFrame. Non-finite or < 1 → per-graph caps only.
   */
  setFramePassBudget(budget: number): void {
    this.framePassBudget = Number.isFinite(budget) && budget >= 1 ? Math.floor(budget) : Number.POSITIVE_INFINITY;
  }

  /** Notified once per device when a runtime GPUDevice loss stops rendering. */
  setFatalErrorHandler(handler: ((message: string, info?: DeviceLossInfo) => void) | null): void {
    this.fatalErrorHandler = handler;
  }

  /** The live device (null until init succeeds and after a loss / teardown). */
  getGpuDevice(): GPUDevice | null {
    return this.initialized ? this.device : null;
  }

  getLastDeviceLoss(): DeviceLossInfo | null {
    return this.lastDeviceLoss;
  }

  /**
   * Test hook (?testMode=1): destroy the live device so it really is dead, but route its
   * `lost` through the device-loss path instead of the silent intentional-destroy path.
   */
  simulateDeviceLoss(): boolean {
    const device = this.device;
    if (!device || !this.initialized) return false;
    this.simulatedLossDevice = device;
    try {
      device.destroy();
    } catch {
      /* already destroyed */
    }
    return true;
  }

  /** Resolves once `device.lost` settles, so a remount can re-probe without racing it. */
  destroy(): Promise<void> {
    return this.teardownGpuHandles(true) ?? Promise.resolve();
  }

  async releaseExclusiveGpu(): Promise<void> {
    await this.teardownGpuHandles(true);
  }

  private teardownGpuHandles(awaitLost: boolean): Promise<void> | void {
    this.unregisterCompileService?.();
    this.unregisterCompileService = null;
    if (this.frameState) this.frameRenderer.stopRenderLoop(this.frameState);
    this.warmup?.stop();
    this.warmup = null;
    this.islands.destroy();
    this.compositor.destroy();
    // Private feedback state belongs to the device; the chosen shader + sliders survive a re-init.
    this.generator.destroy();
    this.frameRenderer.releasePresentHold();
    this.outputs.releaseAll();
    this.nodeScales.clear();
    this.videoIngest.detach();
    this.resolveFrameGrabs(null);
    // An offline job dies with its device; the next init starts live.
    this.offline?.audio?.release();
    this.offline?.video.detach();
    this.offline = null;
    this.initialized = false;
    this.gpuChores.destroy();
    this.closeAudioOut();
    this.audioOut?.release();
    this.simRing.destroy();
    destroyTimestampQueries(this.timestampRuntime);
    this.supportsTimestampQuery = false;
    this.pipeline.clear();
    // Buffers and samplers belong to the device being released; the OOM retry
    // (and any re-init) must allocate them again on the next device.
    this.resources.resetForDevice();
    try {
      this.context?.unconfigure();
    } catch {
      /* ignore */
    }
    this.detachUncapturedErrors?.();
    this.detachUncapturedErrors = null;
    clearRendererDevice('renderer released', this);
    const device = this.device;
    this.device = null;
    this.context = null;
    if (!device) return awaitLost ? Promise.resolve() : undefined;
    this.releasingDevice = true;
    const lost = device.lost;
    try {
      device.destroy();
    } catch {
      /* already destroyed */
    }
    if (!awaitLost) return undefined;
    return lost.then(() => undefined).catch(() => undefined);
  }
}
