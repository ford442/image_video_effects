/** transports.ts — the reader or writer for whichever end arrived. Not for the page's main bundle. */

import type { AudioChannelEnd, AudioChannelReader, AudioChannelWriter } from './channel';
import { AudioPortReader, AudioPortWriter } from './port';
import { AudioRingReader, AudioRingWriter } from './ring';

/** Producer side. `onProgress`: see AudioPortWriter (shared memory sends no messages). */
export function createAudioChannelWriter(end: AudioChannelEnd, onProgress?: () => void): AudioChannelWriter {
  return end.kind === 'sab' ? new AudioRingWriter(end.buffer) : new AudioPortWriter(end.port, onProgress);
}

/** Player side, for the AudioWorklet (#1949). */
export function createAudioChannelReader(end: AudioChannelEnd): AudioChannelReader {
  return end.kind === 'sab' ? new AudioRingReader(end.buffer) : new AudioPortReader(end.port);
}
