/** workletMessages.ts — what the page and the shader-sound worklet say to each other. */

import type { AudioChannelEnd } from '../../renderer/audioChannel/channel';

export const SHADER_SOUND_PROCESSOR = 'shader-sound';

/** page → worklet. The worklet answers `stop` with 'stopped' once it is silent. */
export type ToWorklet = { type: 'connect'; end: AudioChannelEnd } | { type: 'stop' };
