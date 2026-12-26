/**
 * audioOutPipelines.ts
 *
 * Compiles `audio_main` of sound shaders (#1947): a second pipeline from the same WGSL as the
 * picture, on the [group 0, sim ring or empty, audio] layout. A failure here is reported and
 * costs the sound only; the visual pipeline is already in place.
 */

import type { InternalColorFormat } from '../../config/formatPolicy';
import { createComputePipelineChecked, parseWorkgroupSize } from '../ShaderCompilation';
import { rewriteWgslStorageFormats } from '../wgslFormatRewrite';
import {
  AUDIO_OUT_ENTRY_POINT,
  audioOutLimitFailures,
  createAudioOutBindGroupLayout,
  createAudioOutPipelineLayout,
  validateGroup2Declarations,
} from './audioOut';
import { declaresBindGroup1 } from './simRing';
import { withValidationScope } from './validationScope';

export interface AudioPipeline {
  pipeline: GPUComputePipeline;
  /** The group-0 layout it was built on; a bind group from another layout does not fit. */
  group0Layout: GPUBindGroupLayout;
  group2Layout: GPUBindGroupLayout;
  /** Group 1 is the base sim ring rather than the empty layout. */
  usesSimRing: boolean;
  /** 1 for a serial audio_main (one invocation loops over the block). */
  workgroupSizeX: number;
}

export interface AudioPipelineContext {
  device: GPUDevice;
  group0Layout: GPUBindGroupLayout;
  /** The base sim-ring layout, built on demand; null when the device cannot host it. */
  simRingLayout: () => GPUBindGroupLayout | null;
}

export class AudioOutPipelines {
  private context: AudioPipelineContext | null = null;
  private group2Layout: GPUBindGroupLayout | null = null;
  private readonly pipelines = new Map<string, AudioPipeline & { wgsl: string }>();

  /** Group 0 changed (new device or colour format): every pipeline built on it is stale. */
  setContext(context: AudioPipelineContext | null): void {
    this.context = context;
    this.group2Layout = null;
    this.pipelines.clear();
  }

  /** No sound shader is compiled (the usual case). */
  get empty(): boolean {
    return this.pipelines.size === 0;
  }

  get(id: string): AudioPipeline | null {
    return this.pipelines.get(id) ?? null;
  }

  evict(id: string): void {
    this.pipelines.delete(id);
  }

  clear(): void {
    this.pipelines.clear();
  }

  /**
   * Build `id`'s audio pipeline from its include-expanded f32 WGSL (half precision is for the
   * picture; an oscillator phase needs all 32 bits). Returns why there is none, or null.
   */
  async compile(id: string, wgsl: string, colorFormat: InternalColorFormat): Promise<string | null> {
    if (this.pipelines.get(id)?.wgsl === wgsl) return null;
    this.pipelines.delete(id);
    const context = this.context;
    if (!context) return 'no device';

    const usesSimRing = declaresBindGroup1(wgsl);
    const problems = [
      ...validateGroup2Declarations(wgsl),
      ...audioOutLimitFailures(context.device.limits as never, usesSimRing),
    ];
    if (problems.length > 0) return problems.join('; ');
    const simRingLayout = usesSimRing ? context.simRingLayout() : undefined;
    if (simRingLayout === null) return 'this device cannot host the sim ring';

    try {
      const { device, group0Layout } = context;
      const group2Layout = (this.group2Layout ??= createAudioOutBindGroupLayout(device));
      const label = `${id}-audio`;
      const built = await withValidationScope(device, () =>
        device.createShaderModule({ label, code: rewriteWgslStorageFormats(wgsl, colorFormat) }),
      );
      if (!built.value || built.error) return built.error?.message ?? String(built.thrown ?? 'createShaderModule failed');
      const created = await createComputePipelineChecked(device, {
        label,
        layout: createAudioOutPipelineLayout(device, group0Layout, group2Layout, simRingLayout),
        compute: { module: built.value, entryPoint: AUDIO_OUT_ENTRY_POINT },
      });
      if (!created.pipeline) return created.error?.message ?? 'pipeline creation failed';
      // The layouts were replaced while it compiled: whoever replaced them reloads the shader.
      if (this.context !== context) return null;
      this.pipelines.set(id, {
        wgsl,
        pipeline: created.pipeline,
        group0Layout,
        group2Layout,
        usesSimRing,
        workgroupSizeX: parseWorkgroupSize(wgsl, AUDIO_OUT_ENTRY_POINT).x,
      });
      return null;
    } catch (e) {
      return e instanceof Error ? e.message : String(e);
    }
  }
}
