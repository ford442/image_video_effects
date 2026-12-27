/**
 * audioOut.ts — opt-in @group(2) audio output: contract constants, limits and layouts.
 *
 * Contract: src/contracts/bind_group2.json. A sound shader has two entry points in one module:
 * `main` (the picture, compiled and dispatched exactly like any other shader) and `audio_main`
 * (a block of samples, its own pipeline on the layout below). Nothing here runs unless a shader
 * asks for it, and its limits are checked against device.limits when the first audio pipeline is
 * built, never added to the catalog-wide requiredLimits.
 *
 * The pass itself is audioOutPass.ts (#1947), a chunk of its own that loads with the first consumer.
 */

import bindGroup2Contract from '../../contracts/bind_group2.json';
import { validateAudioOutWgsl } from './audioOutWgsl';

export { declaresAudioOut } from './audioOutWgsl';

export const AUDIO_OUT_ENTRY_POINT = bindGroup2Contract.entryPoint;
export const AUDIO_BLOCK_FRAMES = bindGroup2Contract.block.defaultFrames;
export const AUDIO_MAX_BLOCK_FRAMES = bindGroup2Contract.block.maxFrames;
export const AUDIO_STATE_ELEMENTS = bindGroup2Contract.state.elements;

/** Everything wrong with a sound shader's (include-expanded) WGSL. */
export function validateGroup2Declarations(wgsl: string): string[] {
  return validateAudioOutWgsl(wgsl, bindGroup2Contract);
}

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
