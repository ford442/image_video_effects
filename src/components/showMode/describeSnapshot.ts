import { parseProjectFile } from '../../services/project';
import type { SessionSnapshot } from '../../services/session/snapshots';

const plural = (n: number, one: string) => `${n} ${one}${n === 1 ? '' : 's'}`;

/** "3 effects, 2 modulation routes, a recorded set". */
export function describeContents(contents: string): string {
  const parsed = parseProjectFile(contents);
  if (!parsed.ok) return 'unreadable';
  const { chain, modulation, audio, outputs, timeline } = parsed.project;
  const parts = [plural(chain.slots.filter((s) => s.shaderId).length, 'effect')];
  if (modulation.length) parts.push(plural(modulation.length, 'modulation route'));
  if (audio?.mappings?.length) parts.push(plural(audio.mappings.length, 'MIDI / key mapping'));
  if (outputs.length) parts.push(plural(outputs.length, 'stage output'));
  if (timeline?.timeline) parts.push('a recorded set');
  return parts.join(', ');
}

/** "21:04", or "12/29, 21:04" on another day. */
export function formatSavedAt(savedAt: number, now = Date.now()): string {
  const sameDay = new Date(savedAt).toDateString() === new Date(now).toDateString();
  return new Date(savedAt).toLocaleString(undefined, {
    hour: '2-digit', minute: '2-digit', ...(sameDay ? {} : { month: 'numeric', day: 'numeric' }),
  });
}

export const snapshotSavedAt = (s: SessionSnapshot): string => formatSavedAt(s.savedAt);
