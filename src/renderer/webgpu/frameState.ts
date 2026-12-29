/**
 * frameState.ts
 *
 * Shared mutable frame state and the adapter from WebGPURenderer-owned modules.
 * Keeping this plumbing separate leaves frame.ts focused on frame lifecycle.
 */

import { ShaderBindingUsage } from '../ShaderCompilation';
import type { GeneratorStage } from './generator';
import { Ripple } from '../UniformBuffer';
import { AudioDepthState } from './audioDepth';
import { WebGPUPipelineModule, WebGPUShaderManager } from './pipeline';
import {
  WebGPUBufferSet,
  WebGPUResourcePool,
  WebGPUSamplerSet,
  WebGPUTextureSet,
} from './resources';
import { WebGPUTimestampQueries } from './WebGPUTiming';
import type { GraphSimRingBindings } from '../GraphRunner';
import type { SimRing } from './simRing';
import { SIM_HASH_HEAD_BYTES } from './simHash';
import { ShaderSlot } from './webgpuConstants';
import type { FrameCompositor, FrameIslands } from './framePlan';
import type { DirectPresentFrame } from './directPresent';
import type { FrameSlotDispatchPlan } from './slotDispatch';
import type { RenderClock } from './renderClock';

export interface WebGPUFrameState {
  device: GPUDevice | null;
  context: GPUCanvasContext | null;
  initialized: boolean;
  /** Simulation time source (#1401): realtime for the live loop, stepped for offline renders. */
  clock: RenderClock;
  /** This frame's simulation time in seconds (from `clock`, or set directly by tests / benches). */
  currentTime: number;
  animationId: number | null;

  sourceTex: GPUTexture;
  readTex: GPUTexture;
  writeTex: GPUTexture;
  dataTexA: GPUTexture;
  dataTexB: GPUTexture;
  dataTexC: GPUTexture;
  historyTex: GPUTexture;
  historyLayers: number;
  blitReadTex: GPUTexture;

  uniformBuf: GPUBuffer;
  extraBuf: GPUBuffer;
  plasmaBuf: GPUBuffer;
  computeBindGroup: GPUBindGroup;
  blitBindGroup: GPUBindGroup;
  blitBindGroupLayout: GPUBindGroupLayout;
  /** Present params uniform (blit binding 1; HDR tonemap, dither); null before setup. */
  presentParamsBuf: GPUBuffer | null;
  /** Upscale filter compiled into the present pipelines (services/presentQuality.ts; 0 = bilinear). */
  presentSharpness: number;
  blitPipeline: GPURenderPipeline;
  generativeBlitPipeline: GPURenderPipeline;
  scaleCopyPipeline: GPURenderPipeline;
  pipelineLayout: GPUPipelineLayout;
  bindGroupLayout: GPUBindGroupLayout;

  canvasW: number;
  canvasH: number;
  scaledW: number;
  scaledH: number;
  resolutionScale: number;

  slots: ShaderSlot[];
  /** The generative-source stage (generator.ts); absent or inactive → the plain slot chain. */
  generator?: GeneratorStage | null;
  getPipeline: (id: string) => GPUComputePipeline | undefined;
  getWorkgroupSize: (id: string) => { x: number; y: number };
  hasPipeline: (id: string) => boolean;
  getBindingUsage: (id: string) => ShaderBindingUsage;
  /** True when `id` was compiled against the group-1 sim-ring layout. */
  usesSimRing: (id: string) => boolean;
  /** True when `id` was compiled against the 4-binding (simHash) group-1 layout. */
  usesSimHash: (id: string) => boolean;
  /** The compiled simHash scatter pass, or null before a hash shader compiled. */
  getSimHashBuildPipeline: () => GPUComputePipeline | null;
  /** Armed sim ring bindings, or null when no ring is allocated. */
  getSimRing: () => GraphSimRingBindings | null;
  /** Upload simParams and advance the ring frame counter (once per frame). */
  writeSimRingParams: () => void;
  createBindGroupForPass: (readTex: GPUTexture, writeTex: GPUTexture) => GPUBindGroup;
  createBindGroupForRoles: (roles: {
    read: GPUTexture;
    color: GPUTexture;
    dataA: GPUTexture;
    dataB: GPUTexture;
    dataC: GPUTexture;
  }) => GPUBindGroup;
  getTextureSet: () => WebGPUTextureSet;
  maxPassesPerFrame: number;
  /** Compute passes allowed per frame across every slot (Infinity = per-graph caps only). */
  framePassBudget: number;
  /** Requested scale for an opt-in graph node (#1314; 1 = full size). */
  nodeScale?: (slotIndex: number, nodeId: string) => number;
  /** Scaled-island resources, or null when no node is demoted. */
  getIslands?: () => FrameIslands | null;
  /** Layer compositor bound to this frame's textures (#1512), or null. */
  getCompositor?: () => FrameCompositor | null;
  /** Direct present (#1512): the swapchain variant for this frame, or null → normal blit. */
  prepareDirectPresent?: (plan: FrameSlotDispatchPlan) => DirectPresentFrame | null;

  ripples: Ripple[];
  mouseX: number;
  mouseYShader: number;
  mouseDown: boolean;
  zoomParams: number[];
  audioDepth: AudioDepthState;

  inputSource: 'image' | 'video' | 'webcam' | 'generative' | 'live';
  video: HTMLVideoElement | null;
  /** Encode this frame's video ingest into the frame encoder; true when commands were added. */
  encodeVideoFrame: (encoder: GPUCommandEncoder) => boolean;

  frameCount: number;
  lastFPSTime: number;
  fps: number;
  adaptiveQuality: boolean;
  targetFPS: number;
  adaptQualityIfNeeded: () => void;

  lastBlitReadTex: GPUTexture | null;
  lastBlitScaledW: number;
  lastBlitScaledH: number;

  supportsTimestampQuery: boolean;
  gpuTimings: { parallelTime: number; chainedTime: number; totalTime: number };
  /** Mutable GPU timestamp runtime (shared with WebGPURenderer). */
  timestampRuntime: WebGPUTimestampQueries;
  encodePreFxChores?: (encoder: GPUCommandEncoder) => void;
  /** Encode chore readback copies into the frame encoder (before finish). */
  encodePostFxChores?: (encoder: GPUCommandEncoder) => void;
  /** Stage outputs (webgpu/outputs.ts): one present pass per attached output, after the main present. */
  encodeOutputs?: (encoder: GPUCommandEncoder) => void;
  afterFrameSubmitChores?: () => void;
  /** After every frame submit (both paths): release per-frame inputs such as VideoFrames. */
  afterFrameSubmit?: () => void;
  /** Before encoding each frame: pull input (the render worker drains its SAB ring here). */
  beforeFrame?: () => void;
}

/** Minimal host surface the frame loop reads/writes through getters. */
export interface WebGPUFrameHost {
  device: GPUDevice | null;
  context: GPUCanvasContext | null;
  initialized: boolean;
  clock: RenderClock;
  currentTime: number;
  animationId: number | null;
  sourceTex: GPUTexture;
  readTex: GPUTexture;
  writeTex: GPUTexture;
  dataTexA: GPUTexture;
  dataTexB: GPUTexture;
  dataTexC: GPUTexture;
  historyTex: GPUTexture;
  historyLayers: number;
  blitReadTex: GPUTexture;
  uniformBuf: GPUBuffer;
  extraBuf: GPUBuffer;
  plasmaBuf: GPUBuffer;
  computeBindGroup: GPUBindGroup;
  blitBindGroup: GPUBindGroup;
  blitBindGroupLayout: GPUBindGroupLayout;
  presentParamsBuf: GPUBuffer | null;
  presentSharpness: number;
  blitPipeline: GPURenderPipeline;
  generativeBlitPipeline: GPURenderPipeline;
  scaleCopyPipeline: GPURenderPipeline;
  pipelineLayout: GPUPipelineLayout;
  bindGroupLayout: GPUBindGroupLayout;
  canvasW: number;
  canvasH: number;
  scaledW: number;
  scaledH: number;
  resolutionScale: number;
  slots: ShaderSlot[];
  generator?: GeneratorStage | null;
  shaderManager: WebGPUShaderManager;
  getSimRing: () => GraphSimRingBindings | null;
  getSimHashBuildPipeline: () => GPUComputePipeline | null;
  writeSimRingParams: () => void;
  getTextureSet: () => WebGPUTextureSet;
  getBufferSet: () => WebGPUBufferSet;
  getSamplerSet: () => WebGPUSamplerSet;
  createBindGroupForPass: (readTex: GPUTexture, writeTex: GPUTexture) => GPUBindGroup;
  createBindGroupForRoles: (roles: {
    read: GPUTexture;
    color: GPUTexture;
    dataA: GPUTexture;
    dataB: GPUTexture;
    dataC: GPUTexture;
  }) => GPUBindGroup;
  maxPassesPerFrame: number;
  framePassBudget: number;
  nodeScale?: (slotIndex: number, nodeId: string) => number;
  getIslands?: () => FrameIslands | null;
  getCompositor?: () => FrameCompositor | null;
  prepareDirectPresent?: (plan: FrameSlotDispatchPlan) => DirectPresentFrame | null;
  ripples: Ripple[];
  mouseX: number;
  mouseYShader: number;
  mouseDown: boolean;
  zoomParams: number[];
  audioDepth: AudioDepthState;
  inputSource: 'image' | 'video' | 'webcam' | 'generative' | 'live';
  mediaVideo: HTMLVideoElement | null;
  encodeVideoFrame: (encoder: GPUCommandEncoder) => boolean;
  frameCount: number;
  lastFPSTime: number;
  fps: number;
  adaptiveQuality: boolean;
  targetFPS: number;
  adaptQualityIfNeeded: () => void;
  lastBlitReadTex: GPUTexture | null;
  lastBlitScaledW: number;
  lastBlitScaledH: number;
  supportsTimestampQuery: boolean;
  gpuTimings: { parallelTime: number; chainedTime: number; totalTime: number };
  timestampRuntime: WebGPUTimestampQueries;
  encodePreFxChores?: (encoder: GPUCommandEncoder) => void;
  /** Encode chore readback copies into the frame encoder (before finish). */
  encodePostFxChores?: (encoder: GPUCommandEncoder) => void;
  /** Stage outputs (webgpu/outputs.ts): one present pass per attached output, after the main present. */
  encodeOutputs?: (encoder: GPUCommandEncoder) => void;
  afterFrameSubmitChores?: () => void;
  /** After every frame submit (both paths): release per-frame inputs such as VideoFrames. */
  afterFrameSubmit?: () => void;
  /** Before encoding each frame: pull input (the render worker drains its SAB ring here). */
  beforeFrame?: () => void;
}

/** The renderer state the frame loop reads and writes; WebGPURenderer.createFrameContext builds it. */
export interface FrameContext {
  get device(): GPUDevice | null;
  set device(v: GPUDevice | null);
  get context(): GPUCanvasContext | null;
  set context(v: GPUCanvasContext | null);
  get initialized(): boolean;
  set initialized(v: boolean);
  get clock(): RenderClock;
  set clock(v: RenderClock);
  get currentTime(): number;
  set currentTime(v: number);
  get animationId(): number | null;
  set animationId(v: number | null);
  resources: WebGPUResourcePool;
  pipeline: WebGPUPipelineModule;
  simRing?: SimRing;
  get computeBindGroup(): GPUBindGroup;
  get blitReadTex(): GPUTexture;
  set blitReadTex(v: GPUTexture);
  canvasW: number;
  canvasH: number;
  scaledW: number;
  scaledH: number;
  resolutionScale: number;
  slots: ShaderSlot[];
  generator?: GeneratorStage | null;
  ripples: Ripple[];
  mouseX: number;
  mouseYShader: number;
  mouseDown: boolean;
  zoomParams: number[];
  audioDepth: AudioDepthState;
  inputSource: 'image' | 'video' | 'webcam' | 'generative' | 'live';
  mediaVideo: HTMLVideoElement | null;
  encodeVideoFrame: (encoder: GPUCommandEncoder) => boolean;
  frameCount: number;
  lastFPSTime: number;
  fps: number;
  adaptiveQuality: boolean;
  targetFPS: number;
  adaptQualityIfNeeded: () => void;
  lastBlitReadTex: GPUTexture | null;
  lastBlitScaledW: number;
  lastBlitScaledH: number;
  supportsTimestampQuery: boolean;
  gpuTimings: { parallelTime: number; chainedTime: number; totalTime: number };
  timestampRuntime: WebGPUTimestampQueries;
  maxPassesPerFrame: number;
  framePassBudget: number;
  nodeScale?: (slotIndex: number, nodeId: string) => number;
  getIslands?: () => FrameIslands | null;
  getCompositor?: () => FrameCompositor | null;
  prepareDirectPresent?: (plan: FrameSlotDispatchPlan) => DirectPresentFrame | null;
  encodePreFxChores?: (encoder: GPUCommandEncoder) => void;
  /** Encode chore readback copies into the frame encoder (before finish). */
  encodePostFxChores?: (encoder: GPUCommandEncoder) => void;
  /** Stage outputs (webgpu/outputs.ts): one present pass per attached output, after the main present. */
  encodeOutputs?: (encoder: GPUCommandEncoder) => void;
  afterFrameSubmitChores?: () => void;
  /** After every frame submit (both paths): release per-frame inputs such as VideoFrames. */
  afterFrameSubmit?: () => void;
  /** Before encoding each frame: pull input (the render worker drains its SAB ring here). */
  beforeFrame?: () => void;
}

function simRingBindings(ring: SimRing | undefined): GraphSimRingBindings | null {
  const bindGroup = ring?.getBindGroup();
  if (!ring || !bindGroup || !ring.stateBuffer || !ring.indexBuffer) return null;
  const hashBuffers = ring.getHashBuffers();
  const hashBindGroup = ring.getHashBindGroup();
  const hashBuildBindGroup = ring.getHashBuildBindGroup();
  return {
    bindGroup,
    hash:
      hashBuffers && hashBindGroup && hashBuildBindGroup
        ? {
            bindGroup: hashBindGroup,
            buildBindGroup: hashBuildBindGroup,
            buffer: hashBuffers.hashBuffer,
            emptyBuffer: hashBuffers.emptyBuffer,
            headBytes: SIM_HASH_HEAD_BYTES,
          }
        : null,
    stateBuffer: ring.stateBuffer,
    indexBuffer: ring.indexBuffer,
    stateCount: ring.stateCount,
    byteSize: ring.byteSize,
  };
}

export function createRendererFrameHost(d: FrameContext): WebGPUFrameHost {
  return {
    get device() { return d.device; },
    set device(v) { d.device = v; },
    get context() { return d.context; },
    set context(v) { d.context = v; },
    get initialized() { return d.initialized; },
    set initialized(v) { d.initialized = v; },
    get clock() { return d.clock; },
    set clock(v) { d.clock = v; },
    get currentTime() { return d.currentTime; },
    set currentTime(v) { d.currentTime = v; },
    get animationId() { return d.animationId; },
    set animationId(v) { d.animationId = v; },
    get sourceTex() { return d.resources.sourceTex; },
    get readTex() { return d.resources.readTex; },
    get writeTex() { return d.resources.writeTex; },
    get dataTexA() { return d.resources.dataTexA; },
    get dataTexB() { return d.resources.dataTexB; },
    get dataTexC() { return d.resources.dataTexC; },
    get historyTex() { return d.resources.historyTex; },
    get historyLayers() { return d.resources.historyLayers; },
    get blitReadTex() { return d.blitReadTex; },
    set blitReadTex(v) { d.blitReadTex = v; },
    get uniformBuf() { return d.resources.uniformBuf; },
    get extraBuf() { return d.resources.extraBuf; },
    get plasmaBuf() { return d.resources.plasmaBuf; },
    get computeBindGroup() { return d.computeBindGroup; },
    get blitBindGroup() { return d.pipeline.blitBindGroup; },
    set blitBindGroup(v) { d.pipeline.blitBindGroup = v; },
    get blitBindGroupLayout() { return d.pipeline.blitBindGroupLayout; },
    get presentParamsBuf() { return d.pipeline.presentParamsBuf; },
    get presentSharpness() { return d.pipeline.presentSharpness; },
    get blitPipeline() { return d.pipeline.blitPipeline; },
    get generativeBlitPipeline() { return d.pipeline.generativeBlitPipeline; },
    get scaleCopyPipeline() { return d.pipeline.scaleCopyPipeline; },
    get pipelineLayout() { return d.pipeline.pipelineLayout; },
    get bindGroupLayout() { return d.pipeline.bindGroupLayout; },
    get canvasW() { return d.canvasW; },
    get canvasH() { return d.canvasH; },
    get scaledW() { return d.scaledW; },
    get scaledH() { return d.scaledH; },
    get resolutionScale() { return d.resolutionScale; },
    get slots() { return d.slots; },
    get generator() { return d.generator ?? null; },
    get shaderManager() { return d.pipeline.shaderManager; },
    getSimRing: () => simRingBindings(d.simRing),
    getSimHashBuildPipeline: () => d.pipeline.getSimHashBuildResources()?.pipeline ?? null,
    writeSimRingParams: () => {
      if (d.device && d.simRing?.allocated) d.simRing.writeParams(d.device.queue, d.scaledW, d.scaledH);
    },
    getTextureSet: () => d.resources.getTextureSet(),
    getBufferSet: () => d.resources.getBufferSet(),
    getSamplerSet: () => d.resources.getSamplerSet(),
    createBindGroupForPass: (read, write) =>
      d.pipeline.createBindGroupForPass(
        requireDevice(d.device), read, write,
        d.resources.getTextureSet(), d.resources.getBufferSet(), d.resources.getSamplerSet(),
      ),
    createBindGroupForRoles: (roles) =>
      d.pipeline.createBindGroupForRoles(
        requireDevice(d.device), roles,
        d.resources.getTextureSet(), d.resources.getBufferSet(), d.resources.getSamplerSet(),
      ),
    get maxPassesPerFrame() { return d.maxPassesPerFrame; },
    set maxPassesPerFrame(v) { d.maxPassesPerFrame = v; },
    get framePassBudget() { return d.framePassBudget; },
    nodeScale: (slot, nodeId) => d.nodeScale?.(slot, nodeId) ?? 1,
    getIslands: () => d.getIslands?.() ?? null,
    getCompositor: () => d.getCompositor?.() ?? null,
    prepareDirectPresent: (plan) => d.prepareDirectPresent?.(plan) ?? null,
    get ripples() { return d.ripples; },
    get mouseX() { return d.mouseX; },
    get mouseYShader() { return d.mouseYShader; },
    get mouseDown() { return d.mouseDown; },
    get zoomParams() { return d.zoomParams; },
    get audioDepth() { return d.audioDepth; },
    get inputSource() { return d.inputSource; },
    get mediaVideo() { return d.mediaVideo; },
    encodeVideoFrame: (encoder) => d.encodeVideoFrame(encoder),
    get frameCount() { return d.frameCount; },
    set frameCount(v) { d.frameCount = v; },
    get lastFPSTime() { return d.lastFPSTime; },
    set lastFPSTime(v) { d.lastFPSTime = v; },
    get fps() { return d.fps; },
    set fps(v) { d.fps = v; },
    get adaptiveQuality() { return d.adaptiveQuality; },
    get targetFPS() { return d.targetFPS; },
    adaptQualityIfNeeded: () => d.adaptQualityIfNeeded(),
    get lastBlitReadTex() { return d.lastBlitReadTex; },
    set lastBlitReadTex(v) { d.lastBlitReadTex = v; },
    get lastBlitScaledW() { return d.lastBlitScaledW; },
    set lastBlitScaledW(v) { d.lastBlitScaledW = v; },
    get lastBlitScaledH() { return d.lastBlitScaledH; },
    set lastBlitScaledH(v) { d.lastBlitScaledH = v; },
    get supportsTimestampQuery() { return d.supportsTimestampQuery; },
    get gpuTimings() { return d.gpuTimings; },
    get timestampRuntime() { return d.timestampRuntime; },
    encodePreFxChores: (encoder) => d.encodePreFxChores?.(encoder),
    encodePostFxChores: (encoder) => d.encodePostFxChores?.(encoder),
    encodeOutputs: (encoder) => d.encodeOutputs?.(encoder),
    afterFrameSubmitChores: () => d.afterFrameSubmitChores?.(),
    afterFrameSubmit: () => d.afterFrameSubmit?.(),
    beforeFrame: () => d.beforeFrame?.(),
  };
}

export function createFrameState(host: WebGPUFrameHost): WebGPUFrameState {
  const h = host;
  return {
    get device() { return h.device; },
    set device(v) { h.device = v; },
    get context() { return h.context; },
    set context(v) { h.context = v; },
    get initialized() { return h.initialized; },
    set initialized(v) { h.initialized = v; },
    get clock() { return h.clock; },
    set clock(v) { h.clock = v; },
    get currentTime() { return h.currentTime; },
    set currentTime(v) { h.currentTime = v; },
    get animationId() { return h.animationId; },
    set animationId(v) { h.animationId = v; },
    get sourceTex() { return h.sourceTex; },
    get readTex() { return h.readTex; },
    get writeTex() { return h.writeTex; },
    get dataTexA() { return h.dataTexA; },
    get dataTexB() { return h.dataTexB; },
    get dataTexC() { return h.dataTexC; },
    get historyTex() { return h.historyTex; },
    get historyLayers() { return h.historyLayers; },
    get blitReadTex() { return h.blitReadTex; },
    set blitReadTex(v) { h.blitReadTex = v; },
    get uniformBuf() { return h.uniformBuf; },
    get extraBuf() { return h.extraBuf; },
    get plasmaBuf() { return h.plasmaBuf; },
    get computeBindGroup() { return h.computeBindGroup; },
    get blitBindGroup() { return h.blitBindGroup; },
    set blitBindGroup(v) { h.blitBindGroup = v; },
    get blitBindGroupLayout() { return h.blitBindGroupLayout; },
    get presentParamsBuf() { return h.presentParamsBuf; },
    get presentSharpness() { return h.presentSharpness; },
    get blitPipeline() { return h.blitPipeline; },
    get generativeBlitPipeline() { return h.generativeBlitPipeline; },
    get scaleCopyPipeline() { return h.scaleCopyPipeline; },
    get pipelineLayout() { return h.pipelineLayout; },
    get bindGroupLayout() { return h.bindGroupLayout; },
    get canvasW() { return h.canvasW; },
    get canvasH() { return h.canvasH; },
    get scaledW() { return h.scaledW; },
    get scaledH() { return h.scaledH; },
    get resolutionScale() { return h.resolutionScale; },
    get slots() { return h.slots; },
    get generator() { return h.generator ?? null; },
    getPipeline: (id) => h.shaderManager.getPipeline(id),
    getWorkgroupSize: (id) => h.shaderManager.getWorkgroupSize(id),
    hasPipeline: (id) => h.shaderManager.hasPipeline(id),
    getBindingUsage: (id) => h.shaderManager.getBindingUsage(id),
    usesSimRing: (id) => h.shaderManager.usesSimRing(id),
    usesSimHash: (id) => h.shaderManager.usesSimHash(id),
    getSimHashBuildPipeline: () => h.getSimHashBuildPipeline(),
    getSimRing: () => h.getSimRing(),
    writeSimRingParams: () => h.writeSimRingParams(),
    createBindGroupForPass: (read, write) => h.createBindGroupForPass(read, write),
    createBindGroupForRoles: (roles) => h.createBindGroupForRoles(roles),
    getTextureSet: () => h.getTextureSet(),
    get maxPassesPerFrame() { return h.maxPassesPerFrame; },
    set maxPassesPerFrame(v) { h.maxPassesPerFrame = v; },
    get framePassBudget() { return h.framePassBudget; },
    nodeScale: (slot, nodeId) => h.nodeScale?.(slot, nodeId) ?? 1,
    getIslands: () => h.getIslands?.() ?? null,
    getCompositor: () => h.getCompositor?.() ?? null,
    prepareDirectPresent: (plan) => h.prepareDirectPresent?.(plan) ?? null,
    get ripples() { return h.ripples; },
    get mouseX() { return h.mouseX; },
    get mouseYShader() { return h.mouseYShader; },
    get mouseDown() { return h.mouseDown; },
    get zoomParams() { return h.zoomParams; },
    get audioDepth() { return h.audioDepth; },
    get inputSource() { return h.inputSource; },
    get video() { return h.mediaVideo; },
    encodeVideoFrame: (encoder) => h.encodeVideoFrame(encoder),
    get frameCount() { return h.frameCount; },
    set frameCount(v) { h.frameCount = v; },
    get lastFPSTime() { return h.lastFPSTime; },
    set lastFPSTime(v) { h.lastFPSTime = v; },
    get fps() { return h.fps; },
    set fps(v) { h.fps = v; },
    get adaptiveQuality() { return h.adaptiveQuality; },
    get targetFPS() { return h.targetFPS; },
    adaptQualityIfNeeded: () => h.adaptQualityIfNeeded(),
    get lastBlitReadTex() { return h.lastBlitReadTex; },
    set lastBlitReadTex(v) { h.lastBlitReadTex = v; },
    get lastBlitScaledW() { return h.lastBlitScaledW; },
    set lastBlitScaledW(v) { h.lastBlitScaledW = v; },
    get lastBlitScaledH() { return h.lastBlitScaledH; },
    set lastBlitScaledH(v) { h.lastBlitScaledH = v; },
    get supportsTimestampQuery() { return h.supportsTimestampQuery; },
    get gpuTimings() { return h.gpuTimings; },
    get timestampRuntime() { return h.timestampRuntime; },
    encodePreFxChores: (encoder) => h.encodePreFxChores?.(encoder),
    encodePostFxChores: (encoder) => h.encodePostFxChores?.(encoder),
    encodeOutputs: (encoder) => h.encodeOutputs?.(encoder),
    afterFrameSubmitChores: () => h.afterFrameSubmitChores?.(),
    afterFrameSubmit: () => h.afterFrameSubmit?.(),
    beforeFrame: () => h.beforeFrame?.(),
  };
}

function requireDevice(device: GPUDevice | null | undefined): GPUDevice {
  if (!device) throw new Error('createBindGroup called without a GPU device');
  return device;
}
