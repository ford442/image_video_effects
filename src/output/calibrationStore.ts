/**
 * calibrationStore.ts — persisted output layout and named calibrations.
 *
 *  - layout: the last config of every output id, restored when a stage with that
 *    id is opened again (so a corner pin survives a reload). Since schema v5 this is a
 *    convenience cache: the project file (`outputs[]`) is the source of truth and wins
 *    when one is loaded (outputLayoutStore.ts). The record per id is an OutputConfig plus
 *    the layout extras (name, enabled, pacingMaster, display); older builds ignore the extras.
 *  - calibrations: named snapshots ("Club wall", "Left projector") to load into
 *    any output. Whole rigs (every output at once, with file export) are calibrationPresets.ts,
 *    which only the lazy stage panel loads.
 *
 * localStorage only, every access guarded: private windows and blocked storage
 * just mean nothing is remembered.
 */

import { sanitizeOutputConfig, type OutputConfig } from './outputConfig';
import { MAX_OUTPUT_ENTRIES, sanitizeOutputEntry, type OutputLayoutEntry } from './outputLayout';

export const LAYOUT_KEY = 'pixelocity.stageOutputs.v1';
export const CALIBRATIONS_KEY = 'pixelocity.outputCalibrations.v1';
const MAX_NAMED = 64;
const MAX_NAME = 64;

export type StorageLike = Pick<Storage, 'getItem' | 'setItem'>;

export function defaultStorage(): StorageLike | null {
  try {
    return typeof localStorage !== 'undefined' ? localStorage : null;
  } catch {
    return null;
  }
}

function readMap(storage: StorageLike | null, key: string): Record<string, OutputConfig> {
  if (!storage) return {};
  try {
    const raw = storage.getItem(key);
    if (!raw) return {};
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) return {};
    const out: Record<string, OutputConfig> = {};
    for (const [name, value] of Object.entries(parsed as Record<string, unknown>)) {
      if (name.length > 0 && name.length <= MAX_NAME) out[name] = sanitizeOutputConfig(value);
    }
    return out;
  } catch {
    return {};
  }
}

function writeMap(storage: StorageLike | null, key: string, map: Record<string, OutputConfig>): boolean {
  if (!storage) return false;
  try {
    storage.setItem(key, JSON.stringify(map));
    return true;
  } catch {
    return false;
  }
}

function readRawMap(storage: StorageLike | null, key: string): Record<string, Record<string, unknown>> {
  if (!storage) return {};
  try {
    const raw = storage.getItem(key);
    if (!raw) return {};
    const parsed: unknown = JSON.parse(raw);
    if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) return {};
    const out: Record<string, Record<string, unknown>> = {};
    for (const [name, value] of Object.entries(parsed as Record<string, unknown>)) {
      if (name.length > 0 && name.length <= MAX_NAME && typeof value === 'object' && value !== null && !Array.isArray(value)) {
        out[name] = value as Record<string, unknown>;
      }
    }
    return out;
  } catch {
    return {};
  }
}

const EXTRA_KEYS = ['name', 'enabled', 'pacingMaster', 'display'] as const;

export class CalibrationStore {
  constructor(private readonly storage: StorageLike | null = defaultStorage()) {}

  /** Every cached output layout entry (corners, colour, name, enabled, display). Bad records are skipped. */
  loadLayoutEntries(): OutputLayoutEntry[] {
    const entries: OutputLayoutEntry[] = [];
    for (const [id, record] of Object.entries(readRawMap(this.storage, LAYOUT_KEY))) {
      const entry = sanitizeOutputEntry({ ...record, id }).entry;
      if (entry && entries.length < MAX_OUTPUT_ENTRIES) entries.push(entry);
    }
    return entries;
  }

  /** Replace the cached layout with these entries. */
  saveLayoutEntries(entries: readonly OutputLayoutEntry[]): void {
    const map: Record<string, unknown> = {};
    for (const e of entries) {
      map[e.id] = {
        ...sanitizeOutputConfig({ corners: e.corners, colour: e.colour, crop: e.crop, blend: e.blend, mesh: e.mesh }),
        name: e.name,
        enabled: e.enabled,
        pacingMaster: e.pacingMaster,
        ...(e.display ? { display: e.display } : {}),
      };
    }
    if (!this.storage) return;
    try {
      this.storage.setItem(LAYOUT_KEY, JSON.stringify(map));
    } catch {
      /* storage is only a cache */
    }
  }

  /** The config an output had when it was last changed, or null. */
  loadLayout(outputId: string): OutputConfig | null {
    return readMap(this.storage, LAYOUT_KEY)[outputId] ?? null;
  }

  saveLayout(outputId: string, config: OutputConfig): void {
    const raw = readRawMap(this.storage, LAYOUT_KEY);
    const extras: Record<string, unknown> = {};
    for (const k of EXTRA_KEYS) if (raw[outputId]?.[k] !== undefined) extras[k] = raw[outputId][k];
    raw[outputId] = { ...sanitizeOutputConfig(config), ...extras };
    writeMap(this.storage, LAYOUT_KEY, raw as unknown as Record<string, OutputConfig>);
  }

  listNamed(): string[] {
    return Object.keys(readMap(this.storage, CALIBRATIONS_KEY)).sort((a, b) => a.localeCompare(b));
  }

  loadNamed(name: string): OutputConfig | null {
    return readMap(this.storage, CALIBRATIONS_KEY)[name] ?? null;
  }

  /** False when the name is unusable, the store is full, or storage refused the write. */
  saveNamed(name: string, config: OutputConfig): boolean {
    const key = name.trim();
    if (key.length === 0 || key.length > MAX_NAME) return false;
    const map = readMap(this.storage, CALIBRATIONS_KEY);
    if (!(key in map) && Object.keys(map).length >= MAX_NAMED) return false;
    map[key] = sanitizeOutputConfig(config);
    return writeMap(this.storage, CALIBRATIONS_KEY, map);
  }

  deleteNamed(name: string): void {
    const map = readMap(this.storage, CALIBRATIONS_KEY);
    if (!(name in map)) return;
    delete map[name];
    writeMap(this.storage, CALIBRATIONS_KEY, map);
  }
}
