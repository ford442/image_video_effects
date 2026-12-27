/** workletMessages.ts — what the page and the shader-sound worklet say to each other. */

import type { AudioChannelEnd } from '../../renderer/audioChannel/channel';

export const SHADER_SOUND_PROCESSOR = 'shader-sound';

/** page → worklet. The worklet answers `stop` with 'stopped' once it is silent. */
export type ToWorklet = { type: 'connect'; end: AudioChannelEnd } | { type: 'stop' };

export const SOUND_CAPTURE_PROCESSOR = 'sound-capture';
export const CAPTURE_CHUNK_FRAMES = 1024;

/** Capture worklet → page: interleaved stereo up to `endFrame` on the context's clock. Any message back stops it. */
export interface CapturedChunk {
  samples: Float32Array<ArrayBuffer>;
  endFrame: number;
}
