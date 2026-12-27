/**
 * audioOutPipelines.ts
 *
 * Compiles and keeps `audio_main` of sound shaders (#1947): a second pipeline from the same WGSL as the
 * picture, on the [group 0, sim ring or empty, audio] layout. A failure here is reported and
 * costs the sound only; the visual pipeline is already in place.
 */

import type { InternalColorFormat } from '../../config/formatPolicy';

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
  private readonly pipelines = new Map<string, AudioPipeline & { wgsl: string }>();
  /** The latest compile() of each id. One that is no longer listed must not store its result. */
  private readonly latest = new Map<string, symbol>();

  /** Group 0 changed (new device or colour format): every pipeline built on it is stale. */
  setContext(context: AudioPipelineContext | null): void {
    this.context = context;
    this.clear();
  }

  /** No sound shader is compiled (the usual case). */
  get empty(): boolean {
    return this.pipelines.size === 0;
  }

  get(id: string): AudioPipeline | null {
    return this.pipelines.get(id) ?? null;
  }

  evict(id: string): void {
    this.latest.delete(id);
    this.pipelines.delete(id);
  }

  clear(): void {
    this.latest.clear();
    this.pipelines.clear();
  }

  /**
   * Build `id`'s audio pipeline from its include-expanded f32 WGSL (half precision is for the
   * picture; an oscillator phase needs all 32 bits). Returns why there is none, or null; also
   * null when a newer compile, an evict or a new context made this one obsolete.
   */
  async compile(id: string, wgsl: string, colorFormat: InternalColorFormat): Promise<string | null> {
    // Before the early return: loading A, then B, then A again must also drop B's result.
    const ticket = Symbol(id);
    this.latest.set(id, ticket);
    if (this.pipelines.get(id)?.wgsl === wgsl) return null;
    this.pipelines.delete(id);
    if (!this.context) return 'no device';

    let built: AudioPipeline | string;
    try {
      const { buildAudioPipeline } = await import('./audioOutBuild');
      // Evicted, replaced or on a lost device before the build even started.
      if (this.latest.get(id) !== ticket) return null;
      built = await buildAudioPipeline(this.context, id, wgsl, colorFormat);
    } catch (e) {
      built = e instanceof Error ? e.message : String(e);
    }
    // Whoever replaced the layouts, or the shader, while it compiled also loads what comes next.
    if (this.latest.get(id) !== ticket) return null;
    if (typeof built === 'string') return built;
    this.pipelines.set(id, { ...built, wgsl });
    return null;
  }
}
