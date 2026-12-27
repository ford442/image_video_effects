/**
 * audioOutBuild.ts
 *
 * Builds one `audio_main` pipeline: limits, layouts, compile. The limits are checked here, against
 * device.limits, and never added to the catalog-wide requiredLimits. A chunk of its own: it loads with the first sound shader, and
 * most sessions never compile one. audioOutPipelines.ts keeps the results.
 */

import type { InternalColorFormat } from '../../config/formatPolicy';
import bindGroup2Contract from '../../contracts/bind_group2.json';
import { createComputePipelineChecked } from '../ShaderCompilation';
import { rewriteWgslStorageFormats } from '../wgslFormatRewrite';
import {
  AUDIO_OUT_ENTRY_POINT,
  audioOutWorkgroupSizeX,
  validateGroup2Declarations,
} from './audioOut';
import type { AudioPipeline, AudioPipelineContext } from './audioOutPipelines';
import { declaresBindGroup1 } from './simRing';
import { withValidationScope } from './validationScope';

type AudioLimit = keyof typeof bindGroup2Contract.requiredLimits;

/** Reasons this device cannot run an audio pipeline; empty when it can. */
export function audioOutLimitFailures(
  limits: Partial<Record<AudioLimit, number>> | undefined,
  withSimRing = false,
): string[] {
  const required = withSimRing ? bindGroup2Contract.requiredLimitsWithSimRing : bindGroup2Contract.requiredLimits;
  return (Object.entries(required) as [AudioLimit, number][])
    .filter(([name, need]) => !((limits?.[name] ?? 0) >= need))
    .map(([name, need]) => `${name}: need >= ${need}, device has ${limits?.[name] ?? 'unknown'}`);
}

export function createAudioOutBindGroupLayout(device: GPUDevice): GPUBindGroupLayout {
  return device.createBindGroupLayout({
    label: 'audioOutBGL',
    entries: bindGroup2Contract.bindings.map((b) => ({
      binding: b.binding,
      visibility: GPUShaderStage.COMPUTE,
      buffer: { type: b.bufferType as GPUBufferBindingType },
    })),
  });
}

/**
 * [group 0, sim ring or empty, audio]. Pass the base sim-ring layout when the shader declares
 * @group(1); without it, group 1 is an empty layout.
 */
export function createAudioOutPipelineLayout(
  device: GPUDevice,
  group0: GPUBindGroupLayout,
  group2: GPUBindGroupLayout,
  simRing?: GPUBindGroupLayout,
): GPUPipelineLayout {
  const group1 = simRing ?? device.createBindGroupLayout({ label: 'audioOutEmptyBGL', entries: [] });
  return device.createPipelineLayout({ label: 'computePL-audioOut', bindGroupLayouts: [group0, group1, group2] });
}

/** The pipeline, or why there is none. */
export async function buildAudioPipeline(
  { device, group0Layout, simRingLayout }: AudioPipelineContext,
  id: string,
  wgsl: string,
  colorFormat: InternalColorFormat,
): Promise<AudioPipeline | string> {
  const usesSimRing = declaresBindGroup1(wgsl);
  const problems = [
    ...validateGroup2Declarations(wgsl),
    ...audioOutLimitFailures(device.limits as never, usesSimRing),
  ];
  if (problems.length > 0) return problems.join('; ');
  const group1Layout = usesSimRing ? simRingLayout() : undefined;
  if (group1Layout === null) return 'this device cannot host the sim ring';

  const label = `${id}-audio`;
  const built = await withValidationScope(device, () =>
    device.createShaderModule({ label, code: rewriteWgslStorageFormats(wgsl, colorFormat) }),
  );
  if (!built.value || built.error) return built.error?.message ?? String(built.thrown ?? 'createShaderModule failed');
  const group2Layout = createAudioOutBindGroupLayout(device);
  const created = await createComputePipelineChecked(device, {
    label,
    layout: createAudioOutPipelineLayout(device, group0Layout, group2Layout, group1Layout),
    compute: { module: built.value, entryPoint: AUDIO_OUT_ENTRY_POINT },
  });
  if (!created.pipeline) return created.error?.message ?? 'pipeline creation failed';
  return {
    pipeline: created.pipeline,
    group0Layout,
    group2Layout,
    usesSimRing,
    workgroupSizeX: audioOutWorkgroupSizeX(wgsl),
  };
}
