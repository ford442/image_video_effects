/**
 * webgpuBackendApi.ts
 *
 * The TS WebGPU backend's public surface as RendererManager and friends use
 * it. It is implemented by the in-thread WebGPURenderer and by
 * WorkerWebGPUBackend, the main-thread proxy for the render worker (#1314
 * WP-1). Defining it as a Pick of the real class makes tsc keep the two in
 * lock-step.
 */

import type { Renderer } from './Renderer';
import type { WebGPURenderer } from './WebGPURenderer';

export type WebGPUBackendApi = Pick<
  WebGPURenderer,
  | 'backendKind'
  | 'renderThread'
  | 'init'
  | 'destroy'
  | 'releaseExclusiveGpu'
  | 'setVideo'
  | 'updateVideoFrame'
  | 'updateAudioData'
  | 'updateAudioFrequencyBins'
  | 'updateMouse'
  | 'setParam'
  | 'setInputSource'
  | 'getInputSource'
  | 'setGenerator'
  | 'getGenerator'
  | 'setGeneratorParams'
  | 'loadShader'
  | 'preloadShader'
  | 'setActiveShader'
  | 'setSlotShader'
  | 'setSlotEnabled'
  | 'setSlotMode'
  | 'getSlotMode'
  | 'getSlotState'
  | 'setSlotLayer'
  | 'getSlotLayer'
  | 'getCompositorStats'
  | 'setSlotParams'
  | 'updateSlotParams'
  | 'addRipple'
  | 'clearRipples'
  | 'restoreRipples'
  | 'loadImage'
  | 'updateDepthMap'
  | 'getGPUTimings'
  | 'getPassTimings'
  | 'getTimingInfo'
  | 'getFrameStats'
  | 'getVideoIngestStats'
  | 'getVideoStatus'
  | 'getFPS'
  | 'getAudioData'
  | 'getSupportsDeepWorkgroup'
  | 'getColorFormat'
  | 'getFormatCapabilities'
  | 'getHistoryLayers'
  | 'getWorkingSizeCap'
  | 'getResolutionScale'
  | 'setResolutionScale'
  | 'setColorFormat'
  | 'setAdaptiveQuality'
  | 'setMaxPassesPerFrame'
  | 'setFramePassBudget'
  | 'setNodeScale'
  | 'getNodeScales'
  | 'restoreNodeScales'
  | 'getScalableNodes'
  | 'isShaderCached'
  | 'warmShaders'
  | 'setRuntimeGraph'
  | 'captureChoresThumbnailPng'
  | 'setSourceAutoExposure'
  | 'setHdrToneMap'
  | 'setPresentQuality'
  | 'setShaderF16Enabled'
  | 'getShaderPrecisionInfo'
  | 'setDirectPresentEnabled'
  | 'getDirectPresentStatus'
  | 'applyTestRenderState'
  | 'attachOutput'
  | 'detachOutput'
  | 'setOutputConfig'
  | 'setOutputSize'
  | 'getOutputStatus'
  | 'benchmarkUncapped'
  | 'supportsCanvasCopySrc'
  | 'setCanvasCopySrc'
  | 'startCrossfade'
  | 'openAudioOut'
  | 'closeAudioOut'
  | 'getAudioOutStatus'
  | 'getAdapterSummary'
  | 'getAdapterAttemptLabel'
  | 'getLastGraphReport'
  | 'getGpuChoresBreadcrumbs'
  | 'setFatalErrorHandler'
  | 'getLastDeviceLoss'
  | 'simulateDeviceLoss'
  | 'beginOfflineRender'
  | 'renderFrameAt'
  | 'renderAudioAt'
  | 'endOfflineRender'
  | 'isOfflineRenderActive'
  | 'getMaxTextureDimension2D'
  | 'initialized'
> & Required<Pick<Renderer, 'loadImageFromElement' | 'getCpuInputBitmap'>>
  // Worker proxy only: the in-thread renderer records from the page canvas instead.
  & Pick<Renderer, 'grabVideoFrame'>;

/** Narrow any renderer to the TS WebGPU backend (in-thread or worker proxy). */
export function isWebGpuBackend(renderer: unknown): renderer is WebGPUBackendApi {
  return !!renderer && (renderer as { backendKind?: unknown }).backendKind === 'webgpu';
}
