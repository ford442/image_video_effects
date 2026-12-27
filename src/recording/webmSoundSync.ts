/**
 * webmSoundSync.ts — move the sound of a finished MediaRecorder WebM earlier (#1952).
 *
 * Shader sound is heard one playback lead after the picture it belongs to, and MediaRecorder takes
 * both as they come. Here the sound is shifted back in the file, in place and without re-encoding:
 * its first `shiftMs`, which belong to pictures from before the recording, and the pictures at the
 * end whose sound was not recorded any more become Void elements. (webmColour.ts patches in place
 * for the same reason.)
 *
 * No block gets a negative time relative to its cluster, which Chromium's MSE parser rejects:
 * where it can, the cluster moves back and its video blocks move forward.
 */

const ID = {
  segment: 0x18538067,
  info: 0x1549a966,
  duration: 0x4489,
  muxingApp: 0x4d80,
  tracks: 0x1654ae6b,
  trackEntry: 0xae,
  trackNumber: 0xd7,
  trackType: 0x83,
  cluster: 0x1f43b675,
  timestamp: 0xe7,
  simpleBlock: 0xa3,
  blockGroup: 0xa0,
  block: 0xa1,
  void: 0xec,
} as const;
/** Walked into rather than over. Their size may be unknown: MediaRecorder writes a live file. */
const CONTAINERS: ReadonlySet<number> = new Set([ID.segment, ID.info, ID.tracks, ID.trackEntry, ID.cluster]);

interface Element {
  id: number;
  at: number;
  data: number;
  size: number;
}

/** An EBML number at `at`: the value, its length, and whether it is the reserved "unknown". */
function vint(bytes: Uint8Array, at: number, keepMarker: boolean): { value: number; length: number; unknown: boolean } | null {
  const first = bytes[at];
  if (!first) return null;
  const length = Math.clz32(first) - 23;
  if (at + length > bytes.length) return null;
  let value = keepMarker ? first : first & (0xff >> length);
  let ones = (first & (0xff >> length)) === 0xff >> length;
  for (let i = 1; i < length; i++) {
    const b = bytes[at + i] ?? 0;
    value = value * 256 + b;
    ones &&= b === 0xff;
  }
  return { value, length, unknown: ones };
}

function element(bytes: Uint8Array, at: number): Element | null {
  const id = vint(bytes, at, true);
  const size = id && vint(bytes, at + id.length, false);
  if (!id || !size) return null;
  const data = at + id.length + size.length;
  return { id: id.value, at, data, size: size.unknown ? Infinity : size.value };
}

interface Block {
  /** Of the element to blank: the BlockGroup, or the SimpleBlock. */
  at: number;
  /** Of the 16-bit time relative to the cluster. */
  timeAt: number;
  time: number;
  cluster: number;
  audio: boolean;
}

/** How late MediaRecorder itself places sound against the picture: measured in Chromium 40-50 ms. */
export const CHROMIUM_RECORDER_LAG_MS = 45;

/** Shift the sound by `leadMs` plus the recorder's own lag. False, and nothing changed, when the file is not understood. */
export function alignRecordedSound(buffer: ArrayBuffer, leadMs: number): boolean {
  const bytes = new Uint8Array(buffer);
  const view = new DataView(buffer);
  const uint = (e: Element) => {
    let v = 0;
    for (let i = 0; i < e.size; i++) v = v * 256 + (bytes[e.data + i] ?? 0);
    return v;
  };

  const clusters: Array<{ element: Element; time: number }> = [];
  const blocks: Block[] = [];
  const audioTracks = new Set<number>();
  let durationAt = -1;
  let longDuration = false;
  let track = 0;
  let chromium = false;

  for (let at = 0; at < bytes.length;) {
    const e = element(bytes, at);
    if (!e) return false;
    if (CONTAINERS.has(e.id)) {
      at = e.data;
      continue;
    }
    // A recorder that was cut off may leave a last element without its end.
    if (e.data + e.size > bytes.length) return false;
    if (e.id === ID.muxingApp) chromium = String.fromCharCode(...bytes.subarray(e.data, e.data + e.size)).startsWith('Chrome');
    else if (e.id === ID.duration) {
      durationAt = e.data;
      longDuration = e.size === 8;
    }
    else if (e.id === ID.trackNumber) track = uint(e);
    else if (e.id === ID.trackType && uint(e) === 2) audioTracks.add(track);
    else if (e.id === ID.timestamp) clusters.push({ element: e, time: uint(e) });
    else if (e.id === ID.simpleBlock || e.id === ID.blockGroup) {
      let block: Element | null = e;
      if (e.id === ID.blockGroup) {
        for (let p = e.data; (block = element(bytes, p)) && block.id !== ID.block; p = block.data + block.size) {
          if (p >= e.data + e.size) return false;
        }
      }
      const number = block && vint(bytes, block.data, false);
      if (!block || !number || clusters.length === 0) return false;
      const timeAt = block.data + number.length;
      blocks.push({ at: e.at, timeAt, time: view.getInt16(timeAt), cluster: clusters.length - 1, audio: audioTracks.has(number.value) });
    }
    at = e.data + e.size;
  }
  if (audioTracks.size !== 1 || !blocks.some((b) => b.audio)) return false;

  const shift = Math.round(leadMs + (chromium ? CHROMIUM_RECORDER_LAG_MS : 0));
  const absolute = (b: Block) => (clusters[b.cluster]?.time ?? 0) + b.time;
  const sound = blocks.filter((b) => b.audio).map(absolute);
  const lastSound = sound.reduce((a, b) => Math.max(a, b));
  // The last packet lasts as long as the one before it.
  const packet = sound.length > 1 ? lastSound - (sound.at(-2) ?? lastSound) : 0;
  const end = lastSound + packet - shift;
  if (end <= 0) return false;

  const edits: Array<() => void> = [];
  for (const b of blocks) {
    const back = Math.min(clusters[b.cluster]?.time ?? 0, shift);
    const gone = b.audio ? absolute(b) < shift : absolute(b) >= end;
    if (gone) {
      edits.push(() => { bytes[b.at] = ID.void; });
      continue;
    }
    const time = b.audio ? b.time - (shift - back) : b.time + back;
    if (time > 0x7fff || time < -0x8000) return false;
    edits.push(() => view.setInt16(b.timeAt, time));
  }
  for (const { element: e, time } of clusters) {
    let rest = time - Math.min(time, shift);
    edits.push(() => {
      for (let i = e.size - 1; i >= 0; i--) {
        bytes[e.data + i] = rest % 256;
        rest = Math.floor(rest / 256);
      }
    });
  }
  // In milliseconds, as the block times are: every browser writes the default timestamp scale.
  if (durationAt >= 0) edits.push(() => (longDuration ? view.setFloat64(durationAt, end) : view.setFloat32(durationAt, end)));
  for (const edit of edits) edit();
  return true;
}
