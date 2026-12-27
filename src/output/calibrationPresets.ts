/**
 * calibrationPresets.ts — a tuned rig, saved under a name the operator gives it ("Club wall"):
 * corner pin, crop, blend, mesh and colour of every output at once, to restore at that venue.
 *
 * Presets are keyed by that name, and the outputs in one by output id (`stage-1`). Display ids are
 * no key: the Window Management API gives no stable one, labels repeat across identical
 * projectors, and without the permission there is none at all. The display an output was on is
 * kept as a hint for placing its window, as in the project file.
 *
 * The export file and the localStorage record are the same document, read through the same lenient
 * sanitiser as a project's `outputs[]`. It is not part of the project file.
 */

import { defaultStorage, type StorageLike } from './calibrationStore';
import { cloneEntry, sanitizeOutputEntries, type OutputLayoutEntry } from './outputLayout';

export const PRESETS_KEY = 'pixelocity.calibrationPresets.v1';
export const PRESET_FORMAT = 'pixelocity-calibration';
export const PRESET_VERSION = 1;
export const MAX_PRESETS = 64;
export const MAX_PRESET_NAME = 64;
/** Far above 64 presets of 8 outputs with 9×9 meshes; a bigger file is something else. */
export const MAX_PRESET_FILE_BYTES = 8 * 1024 * 1024;

export interface CalibrationPreset {
  name: string;
  outputs: OutputLayoutEntry[];
}

export type PresetParseResult =
  | { ok: true; presets: CalibrationPreset[]; warnings: string[] }
  | { ok: false; error: string };

export interface PresetImportResult {
  /** Names the presets were stored under. */
  added: string[];
  warnings: string[];
  error?: string;
}

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v);
const cleanName = (v: unknown): string => (typeof v === 'string' ? v.trim().slice(0, MAX_PRESET_NAME).trim() : '');

export function serializePresets(presets: readonly CalibrationPreset[]): string {
  return JSON.stringify({ format: PRESET_FORMAT, version: PRESET_VERSION, presets }, null, 2);
}

/** Read a preset document. Bad outputs are repaired or dropped with a warning, never fatal. */
export function parsePresets(text: string): PresetParseResult {
  let doc: unknown;
  try {
    doc = JSON.parse(text);
  } catch {
    return { ok: false, error: 'This file is not valid JSON.' };
  }
  if (!isObj(doc) || doc.format !== PRESET_FORMAT || !Array.isArray(doc.presets)) {
    return { ok: false, error: 'This is not a calibration preset file.' };
  }
  if (typeof doc.version !== 'number' || doc.version > PRESET_VERSION) {
    return { ok: false, error: 'This preset file was made by a newer version of the app.' };
  }
  const presets: CalibrationPreset[] = [];
  const warnings: string[] = [];
  doc.presets.forEach((raw: unknown, i) => {
    const name = isObj(raw) ? cleanName(raw.name) : '';
    if (!isObj(raw) || !name) {
      warnings.push(`Preset ${i + 1} has no name; dropped.`);
      return;
    }
    const outputs = sanitizeOutputEntries(raw.outputs, `"${name}" outputs`);
    warnings.push(...outputs.warnings);
    if (outputs.entries.length === 0) {
      warnings.push(`"${name}" has no usable outputs; dropped.`);
      return;
    }
    presets.push({ name, outputs: outputs.entries });
  });
  return { ok: true, presets, warnings };
}

/** A download name for one preset. */
export function presetFilename(name: string): string {
  const slug = name.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-+|-+$/g, '');
  return `${slug || 'rig'}.calibration.json`;
}

export class CalibrationPresetStore {
  constructor(private readonly storage: StorageLike | null = defaultStorage()) {}

  private read(): CalibrationPreset[] {
    try {
      const raw = this.storage?.getItem(PRESETS_KEY);
      const parsed = raw ? parsePresets(raw) : null;
      return parsed?.ok ? parsed.presets : [];
    } catch {
      return [];
    }
  }

  private write(presets: readonly CalibrationPreset[]): boolean {
    if (!this.storage) return false;
    try {
      this.storage.setItem(PRESETS_KEY, serializePresets(presets));
      return true;
    } catch {
      return false;
    }
  }

  list(): string[] {
    return this.read().map((p) => p.name).sort((a, b) => a.localeCompare(b));
  }

  load(name: string): CalibrationPreset | null {
    return this.read().find((p) => p.name === name) ?? null;
  }

  /**
   * Save the rig under `name`, replacing a preset of that name. False when the name or the rig
   * is empty, the store is full, or storage refused the write.
   */
  save(name: string, outputs: readonly OutputLayoutEntry[]): boolean {
    const key = cleanName(name);
    if (!key || outputs.length === 0) return false;
    const others = this.read().filter((p) => p.name !== key);
    if (others.length >= MAX_PRESETS) return false;
    return this.write([...others, { name: key, outputs: outputs.map(cloneEntry) }]);
  }

  /** False when storage refused the write (the preset is still there). */
  remove(name: string): boolean {
    return this.write(this.read().filter((p) => p.name !== name));
  }

  /** The export document for one preset, or null when there is none of that name. */
  exportPreset(name: string): string | null {
    const preset = this.load(name);
    return preset ? serializePresets([preset]) : null;
  }

  /** Add a file's presets. A name already taken gets a number: a tuned rig is never overwritten. */
  importPresets(text: string): PresetImportResult {
    const parsed = parsePresets(text);
    if (!parsed.ok) return { added: [], warnings: [], error: parsed.error };
    const all = this.read();
    const added: string[] = [];
    const warnings = [...parsed.warnings];
    for (const preset of parsed.presets) {
      if (all.length >= MAX_PRESETS) {
        warnings.push(`Only ${MAX_PRESETS} presets fit; "${preset.name}" was not imported.`);
        continue;
      }
      let name = preset.name;
      for (let n = 2; all.some((p) => p.name === name); n++) {
        const suffix = ` (${n})`;
        name = `${preset.name.slice(0, MAX_PRESET_NAME - suffix.length)}${suffix}`;
      }
      all.push({ ...preset, name });
      added.push(name);
    }
    if (added.length === 0) return { added, warnings, error: 'No presets were imported.' };
    if (!this.write(all)) return { added: [], warnings, error: 'The browser refused to store the presets.' };
    return { added, warnings };
  }
}
