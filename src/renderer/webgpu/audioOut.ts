/**
 * audioOut.ts — opt-in @group(2) audio output: contract constants and checks.
 *
 * Contract: src/contracts/bind_group2.json. A sound shader has two entry points in one module:
 * `main` (the picture, compiled and dispatched exactly like any other shader) and `audio_main`
 * (a block of samples, its own pipeline, built by audioOutBuild.ts).
 *
 * The pass itself is audioOutPass.ts (#1947), a chunk of its own that loads with the first consumer.
 */

import bindGroup2Contract from '../../contracts/bind_group2.json';
import { audioWorkgroupSizeX, validateAudioOutWgsl } from './audioOutWgsl';

export { declaresAudioOut } from './audioOutWgsl';

export const AUDIO_OUT_ENTRY_POINT = bindGroup2Contract.entryPoint;
export const AUDIO_BLOCK_FRAMES = bindGroup2Contract.block.defaultFrames;
export const AUDIO_MAX_BLOCK_FRAMES = bindGroup2Contract.block.maxFrames;
export const AUDIO_STATE_ELEMENTS = bindGroup2Contract.state.elements;

/** Everything wrong with a sound shader's (include-expanded) WGSL. */
export function validateGroup2Declarations(wgsl: string): string[] {
  return validateAudioOutWgsl(wgsl, bindGroup2Contract);
}

/** Samples per workgroup of a valid sound shader's audio_main; 1 for a serial one. */
export function audioOutWorkgroupSizeX(wgsl: string): number {
  return audioWorkgroupSizeX(wgsl, bindGroup2Contract);
}
