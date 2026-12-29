/**
 * frame.ts
 *
 * Thin frame lifecycle facade: media refresh, uniforms, history ring, timing,
 * and delegation to slotDispatch.ts + present.ts. Mirrors wasm_renderer/frame.cpp.
 */

import { GPUTimings } from '../Renderer';
import {
  createUniformBufferView,
  UniformBufferView,
  MAX_RIPPLES,
} from '../UniformBuffer';
import { writeExtraBuffer, writePlasmaBuffer } from './audioDepth';
import type { WebGPUFrameState } from './frameState';
import { WebGPUPresenter } from './present';
import {
  buildFrameSlotDispatchPlan,
  dispatchFrameSlots,
} from './slotDispatch';
import {
  AUDIO_FFT_BINS,
  WG_SIZE_X,
  WG_SIZE_Y,
} from './webgpuConstants';
import { buildGPUTimings } from './WebGPUTiming';
import { FrameStats, FrameStatsTracker } from './deviceCounters';
import { createErrorRateLimiter } from './device';
import { reportError } from '../ErrorHandling';
import { getModulationRuntime } from '../../modulation/runtime';
import { getFramePacer } from '../../output/framePacer';

export {
  createFrameState,
  createRendererFrameHost,
} from './frameState';
export type {
  FrameContext,
  WebGPUFrameHost,
  WebGPUFrameState,
} from './frameState';

export class WebGPUFrameRenderer {
  private uniformView: UniformBufferView = createUniformBufferView();
  /** Simulation time (ms) of the frame being encoded: the cue crossfade ramps on it (#1401). */
  private frameTimeMs = 0;
  private presenter = new WebGPUPresenter(() => this.frameTimeMs);
  /** Staging copy of each enabled slot's zoom_params (16 bytes per slot). */
  private slotParamsBuf: GPUBuffer | null = null;
  private slotParamsDevice: GPUDevice | null = null;
  private slotParamsCapacity = 0;
  private readonly statsTracker = new FrameStatsTracker();

  /** One report per distinct message per window; a throwing frame repeats every tick. */
  private readonly shouldReportFrameError = createErrorRateLimiter();

  startRenderLoop(state: WebGPUFrameState): void {
    const loop = () => {
      if (!state.initialized) return;
      // Simulation time comes from the frame state's clock (realtime here; offline renders
      // stop this loop and step a stepped clock instead, see WebGPURenderer.renderFrameAt).
      state.currentTime = state.clock.now();
      try {
        this.renderFrame(state);
      } catch (e) {
        // A throw must not end the loop: the next frame may succeed (e.g. after a reload).
        const message = e instanceof Error ? e.message : String(e);
        if (this.shouldReportFrameError(message)) {
          reportError({ type: 'render-frame', message, recoverable: true });
        }
      }
      if (state.initialized) state.animationId = scheduleFrame(loop);
    };
    loop();
  }

  stopRenderLoop(state: WebGPUFrameState): void {
    if (state.animationId !== null) {
      cancelFrame(state.animationId);
      state.animationId = null;
    }
  }

  getGPUTimings(state: WebGPUFrameState): GPUTimings {
    const rt = state.timestampRuntime;
    return buildGPUTimings(
      state.gpuTimings,
      rt.supportsTimestampQuery,
      rt.hasRealGpuTimings,
      rt.passTimings,
    );
  }

  /**
   * Upload per-slot zoom_params and return a hook that copies a slot's params
   * into uniformBuf (bytes 32-47) before its pass. Copies are ordered within
   * the encoder, so each slot sees its own sliders (mirrors C++ WriteSlotParams).
   */
  private prepareSlotParams(
    state: WebGPUFrameState,
    slots: WebGPUFrameState['slots'],
  ): ((encoder: GPUCommandEncoder, slot: WebGPUFrameState['slots'][number]) => void) | undefined {
    const device = state.device;
    if (!device || !state.uniformBuf) return undefined;
    const withParams = slots.filter((slot) => slot.params && slot.params.length >= 4);
    if (withParams.length === 0) return undefined;

    if (!this.slotParamsBuf || this.slotParamsDevice !== device || this.slotParamsCapacity < withParams.length) {
      this.slotParamsBuf?.destroy();
      this.slotParamsCapacity = Math.max(withParams.length, state.slots.length);
      this.slotParamsBuf = device.createBuffer({
        label: 'slotParamsBuf',
        size: this.slotParamsCapacity * 16,
        usage: GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST,
      });
      this.slotParamsDevice = device;
    }

    const data = new Float32Array(withParams.length * 4);
    const offsets = new Map<WebGPUFrameState['slots'][number], number>();
    withParams.forEach((slot, i) => {
      data.set(slot.params?.slice(0, 4) ?? [], i * 4);
      offsets.set(slot, i * 16);
    });
    device.queue.writeBuffer(this.slotParamsBuf, 0, data);

    const src = this.slotParamsBuf;
    const dst = state.uniformBuf;
    return (encoder, slot) => {
      const offset = offsets.get(slot);
      if (offset === undefined) return;
      encoder.copyBufferToBuffer(src, offset, dst, 32, 16);
    };
  }

  /**
   * Cue crossfade (webgpu/presentHold.ts): dissolve from the last presented picture into
   * what the next frames render. False when the picture cuts instead.
   */
  startCrossfade(state: WebGPUFrameState, durationMs: number): boolean {
    return this.presenter.startCrossfade(state, durationMs);
  }

  /** Free the cue hold and the scale pass's uniform (renderer teardown). */
  releasePresentHold(): void {
    this.presenter.release();
  }

  /** Submits / bind groups per frame, read from the instrumented device. */
  getFrameStats(): FrameStats {
    return { ...this.statsTracker.stats };
  }

  /** The Uniforms last uploaded (zoom_params are the global ones, not a slot's). */
  getUniformData(): Float32Array {
    return this.uniformView.data;
  }

  /**
   * Encode and submit one frame. Every GPU command of a steady-state frame —
   * video ingest, input copy, chores, all slots / graph passes, feedback,
   * history, present, chore readback and timestamp resolve — goes into a
   * single encoder and a single queue.submit (#1314 WP-3). The one exception runs
   * outside this method: shader audio (audioOutPass.ts) submits its blocks on its own timer.
   */
  renderFrame(state: WebGPUFrameState): void {
    if (!state.device || !state.context || !state.initialized) return;

    this.statsTracker.onFrameStart(state.device);
    state.beforeFrame?.();
    this.frameTimeMs = state.currentTime * 1000;
    // Modulation bus (#1513): overlay modulated p1..p4 / opacity on the slots for this
    // frame only; the base values the UI set are restored once the frame is encoded.
    const restoreBase = getModulationRuntime().applyOverlay(state.slots, state.currentTime, state.audioDepth);
    try {
      this.encodeFrame(state, state.device);
    } finally {
      restoreBase();
    }
  }

  /**
   * Upload this frame's inputs without rendering it, and call `run` while the slots hold their
   * modulated values: an offline render generates a frame's sound before its picture (#1952).
   * renderFrame at the same time evaluates the modulation again with no time passed.
   */
  withFrameInputs(state: WebGPUFrameState, run: () => void): void {
    const restoreBase = getModulationRuntime().applyOverlay(state.slots, state.currentTime, state.audioDepth);
    try {
      this.writeUniforms(state);
      run();
    } finally {
      restoreBase();
    }
  }

  private encodeFrame(state: WebGPUFrameState, device: GPUDevice): void {
    state.timestampRuntime.frame.reset();

    const encoder = device.createCommandEncoder({ label: 'frame' });
    // A cue's hold copies the picture the last frame presented; this frame's compute
    // and input copy overwrite it, so this comes first.
    this.presenter.encodeHoldCapture(state, encoder);
    this.encodeVideoIngest(state, encoder);

    const slotPlan = buildFrameSlotDispatchPlan(state);
    // Generative source: the generator runs ahead of the slot chain and fills readTex (generator.ts).
    const generator = state.generator?.isActive(state) ? state.generator : null;
    if (slotPlan.enabledCount === 0) {
      // Nothing composites, so this frees the compositor's layer / mask textures (#1512).
      state.getCompositor?.();
      // No effects: still refresh readTex from the (possibly video) source.
      if (generator) this.writeUniforms(state);
      this.presenter.encodeInputCopy(state, encoder);
      generator?.encode(state, encoder);
      state.blitReadTex = state.readTex;
      this.presenter.updateBlitBindGroup(state);
      this.presenter.encodePresent(state, encoder);
      state.encodeOutputs?.(encoder);
      this.presenter.submitFrame(state, encoder);
      state.afterFrameSubmit?.();
      this.updateFPS(state);
      return;
    }

    this.writeUniforms(state);

    this.presenter.encodeInputCopy(state, encoder);
    generator?.encode(state, encoder);
    state.encodePreFxChores?.(encoder);
    // Direct present (#1512): the single slot writes the swapchain; no blit this frame.
    const direct = state.prepareDirectPresent?.(slotPlan) ?? null;
    const dispatch = dispatchFrameSlots(
      state,
      encoder,
      slotPlan,
      this.prepareSlotParams(state, [...slotPlan.parallel, ...slotPlan.chained].map((p) => p.slot)),
      direct,
    );

    const historyLayers = state.historyLayers;
    const useHistoryRing = slotPlan.anyUsesHistory && historyLayers > 1;
    if (useHistoryRing) {
      encoder.copyTextureToTexture(
        { texture: state.blitReadTex },
        { texture: state.historyTex, origin: [0, 0, state.audioDepth.historyHead] },
        [state.scaledW, state.scaledH, 1],
      );
    }

    if (!direct) {
      this.presenter.updateBlitBindGroup(state);
      this.presenter.encodePresent(state, encoder);
    }
    // Stage outputs read the frame's final picture (direct present is off while any is attached).
    state.encodeOutputs?.(encoder);
    state.encodePostFxChores?.(encoder);
    this.presenter.submitFrame(state, encoder);
    state.afterFrameSubmit?.();
    state.afterFrameSubmitChores?.();

    if (!state.timestampRuntime.hasRealGpuTimings) {
      state.timestampRuntime.gpuTimings.parallelTime = dispatch.wallParallel;
      state.timestampRuntime.gpuTimings.chainedTime = dispatch.wallChained;
      state.timestampRuntime.gpuTimings.totalTime = performance.now() - dispatch.wallStart;
    }

    if (useHistoryRing) {
      state.audioDepth.historyHead = (state.audioDepth.historyHead + 1) % historyLayers;
    }

    this.updateFPS(state);
  }

  /** The renderer decides (playing <video>, VideoFrame pump, or worker transfers). */
  private encodeVideoIngest(state: WebGPUFrameState, encoder: GPUCommandEncoder): void {
    state.encodeVideoFrame(encoder);
  }

  private writeUniforms(state: WebGPUFrameState): void {
    if (!state.device) return;

    const uniforms = this.uniformView;
    uniforms.setConfig(
      state.currentTime,
      state.ripples.length,
      state.scaledW,
      state.scaledH,
    );
    uniforms.setZoomConfig(
      state.currentTime,
      state.mouseX,
      state.mouseYShader,
      state.mouseDown ? 1 : 0,
    );
    uniforms.setZoomParams(
      state.zoomParams[0] ?? 0.5,
      state.zoomParams[1] ?? 0.5,
      state.zoomParams[2] ?? 0.5,
      state.zoomParams[3] ?? 0.5,
    );

    for (let i = 0; i < MAX_RIPPLES; i++) {
      const ripple = state.ripples[i];
      if (ripple) {
        uniforms.setRipple(i, ripple.x, ripple.y, ripple.startTime);
      } else {
        uniforms.clearRipple(i);
      }
    }

    state.device.queue.writeBuffer(state.uniformBuf, 0, uniforms.data);
    writeExtraBuffer(state.device, state.extraBuf, state.audioDepth);
    writePlasmaBuffer(state.device, state.plasmaBuf, state.audioDepth);
  }

  private updateFPS(state: WebGPUFrameState): void {
    state.frameCount++;
    const now = performance.now() / 1000;
    if (now - state.lastFPSTime < 1.0) return;

    state.fps = state.frameCount / (now - state.lastFPSTime);
    state.frameCount = 0;
    state.lastFPSTime = now;
    state.adaptQualityIfNeeded();
  }
}

// Who ticks the loop is the frame pacer's call (output/framePacer.ts): by default the thread's
// requestAnimationFrame (dedicated workers have it in Chromium, paced to the OffscreenCanvas'
// display; a 60 Hz timer where it is missing), or an opted-in stage window's rAF. #1676.
function scheduleFrame(cb: () => void): number {
  return getFramePacer().schedule(cb);
}

function cancelFrame(handle: number): void {
  getFramePacer().cancel(handle);
}

export function computeScaledDimensions(
  canvasW: number,
  canvasH: number,
  resolutionScale: number,
): { scaledW: number; scaledH: number } {
  const scaledW = Math.ceil((canvasW * resolutionScale) / WG_SIZE_X) * WG_SIZE_X;
  const scaledH = Math.ceil((canvasH * resolutionScale) / WG_SIZE_Y) * WG_SIZE_Y;
  return { scaledW, scaledH };
}

export function createDefaultAudioFreqBins(): Float32Array {
  return new Float32Array(AUDIO_FFT_BINS);
}
