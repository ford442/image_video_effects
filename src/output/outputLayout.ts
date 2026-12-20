/**
 * outputLayout.ts — the part of a stage output that belongs in the project file.
 *
 * `OutputLayoutEntry` is what `project.outputs[]` stores (schema v5; v6 adds the mapping):
 * which output, its name, whether the show brings it up, the corner pin, the program crop,
 * the colour trim, whether
 * it is the pacing master, and a hint at which display it lives on. Test patterns
 * and the outline are calibration aids, not layout: they never persist (a grid
 * must not come back on a projector at show start).
 *
 * Pure data and pure functions, no storage and no GPU: the project service, the
 * layout store (main bundle) and the stage controller (lazy chunk) all use it.
 *
 * Reading is lenient on purpose. A project file that names an output with a bad
 * corner, an unknown display or a duplicate id must still load: the entry is
 * repaired, or dropped, and a warning says so. Nothing here throws.
 */

import { defaultOutputConfig, DEFAULT_OUTPUT_COLOUR, sanitizeOutputConfig, type OutputColour, type OutputConfig, type OutputCrop } from './outputConfig';
import type { OutputBlend } from './edgeBlend';
import type { Quad } from './homography';
import { cloneMesh, MESH_MAX, MESH_MIN, MESH_OFFSET_LIMIT, type OutputMesh } from './meshGrid';
import { isValidOutputId } from './stageProtocol';

/** Mirrors `MAX_OUTPUTS` of the renderer (webgpu/outputs.ts; a test pins them together). */
export const MAX_OUTPUT_ENTRIES = 8;
export const MAX_OUTPUT_NAME = 64;
export const MAX_DISPLAY_LABEL = 128;

/** Where an output was last shown. A hint: the display may be gone (or Window Management unavailable). */
export interface OutputDisplayHint {
  /** `Screen.label` ("DELL U2720Q"); may be empty or unstable across machines. */
  label: string;
  left: number;
  top: number;
  width: number;
  height: number;
}

export interface OutputLayoutEntry {
  id: string;
  name: string;
  /** The show brings this output up ("Reopen outputs"); false = saved but parked. */
  enabled: boolean;
  /** Corner pin (output UV, top-left / top-right / bottom-right / bottom-left). */
  corners: Quad;
  colour: OutputColour;
  /** v6: the part of the program this output shows. */
  crop: OutputCrop;
  /** v6: soft edges where it overlaps another output. */
  blend: OutputBlend;
  /** v6: control-point offsets for a curved surface; absent = flat (corner pin only). */
  mesh?: OutputMesh;
  /** Opt-in: this output's requestAnimationFrame paces the renderer (docs/STAGE_OUTPUTS.md). */
  pacingMaster: boolean;
  display?: OutputDisplayHint;
}

const isObj = (v: unknown): v is Record<string, unknown> => typeof v === 'object' && v !== null && !Array.isArray(v);
const finiteNum = (v: unknown): v is number => typeof v === 'number' && Number.isFinite(v);

export function defaultOutputEntry(id: string, name = id): OutputLayoutEntry {
  const def = defaultOutputConfig();
  return { id, name, enabled: true, corners: def.corners, colour: { ...DEFAULT_OUTPUT_COLOUR }, crop: def.crop, blend: def.blend, pacingMaster: false };
}

/** The renderer-side config for an entry: layout + a clean slate of calibration aids. */
export function entryToConfig(entry: OutputLayoutEntry): OutputConfig {
  return {
    corners: entry.corners, colour: { ...entry.colour }, crop: { ...entry.crop }, blend: { ...entry.blend }, testPattern: 'none', outline: false,
    ...(entry.mesh ? { mesh: cloneMesh(entry.mesh) } : {}),
  };
}

/** The entry with its geometry and colour replaced by a config's (test pattern and outline are dropped). */
export function withConfig(entry: OutputLayoutEntry, config: OutputConfig): OutputLayoutEntry {
  const clean = sanitizeOutputConfig(config);
  // A config without a mesh means the mesh was removed: do not keep the old one.
  const { mesh: _removed, ...rest } = entry;
  return {
    ...rest, corners: clean.corners, colour: clean.colour, crop: clean.crop, blend: clean.blend,
    ...(clean.mesh ? { mesh: clean.mesh } : {}),
  };
}

function sanitizeDisplay(raw: unknown): OutputDisplayHint | undefined {
  if (!isObj(raw)) return undefined;
  const { label, left, top, width, height } = raw;
  if (!finiteNum(left) || !finiteNum(top) || !finiteNum(width) || !finiteNum(height)) return undefined;
  if (width < 1 || height < 1 || width > 32768 || height > 32768) return undefined;
  if (Math.abs(left) > 1e6 || Math.abs(top) > 1e6) return undefined;
  return {
    label: typeof label === 'string' ? label.slice(0, MAX_DISPLAY_LABEL) : '',
    left: Math.round(left),
    top: Math.round(top),
    width: Math.round(width),
    height: Math.round(height),
  };
}

/**
 * True when the raw value already said what the sanitiser returned (absent fields aside,
 * rounding noise allowed): otherwise something was repaired and the operator is told.
 */
function matchesSanitized(raw: unknown, clean: object): boolean {
  if (!isObj(raw)) return false;
  return Object.entries(clean).every(([key, value]) => {
    const given = raw[key];
    if (given === undefined) return true;
    return finiteNum(given) && Math.abs(given - (value as number)) < 1e-9;
  });
}

function meshMatches(raw: unknown, clean: OutputMesh): boolean {
  const offsets = (raw as { offsets: unknown[] }).offsets;
  return clean.offsets.every((o, i) => {
    const given = offsets[i];
    return Array.isArray(given) && given.length === 2
      && o.every((v, k) => finiteNum(given[k]) && Math.abs((given[k] as number) - v) < 1e-8);
  });
}

export interface OutputEntryResult {
  /** Null when the entry is unusable (no valid id). */
  entry: OutputLayoutEntry | null;
  warnings: string[];
}

/**
 * One raw entry → a usable one. A bad field falls back to its default and warns; only an
 * entry without a valid id is dropped (there is nothing to attach it to).
 */
export function sanitizeOutputEntry(raw: unknown, path = 'output'): OutputEntryResult {
  const warnings: string[] = [];
  const done = (entry: OutputLayoutEntry | null): OutputEntryResult => ({ entry, warnings });

  if (!isObj(raw)) {
    warnings.push(`${path} must be an object; dropped.`);
    return done(null);
  }
  if (!isValidOutputId(raw.id)) {
    warnings.push(`${path}.id must be 1-32 lowercase letters, digits or dashes; dropped.`);
    return done(null);
  }
  const id = raw.id;

  let name = id;
  if (raw.name !== undefined) {
    if (typeof raw.name === 'string' && raw.name.trim().length > 0) name = raw.name.trim().slice(0, MAX_OUTPUT_NAME);
    else warnings.push(`${path}.name is not a usable name; using "${id}".`);
  }

  let enabled = true;
  if (raw.enabled !== undefined) {
    if (typeof raw.enabled === 'boolean') enabled = raw.enabled;
    else warnings.push(`${path}.enabled must be true or false; using true.`);
  }

  let pacingMaster = false;
  if (raw.pacingMaster !== undefined) {
    if (typeof raw.pacingMaster === 'boolean') pacingMaster = raw.pacingMaster;
    else warnings.push(`${path}.pacingMaster must be true or false; using false.`);
  }

  // Corners and colour go through the same sanitiser as live edits; note when it had to repair.
  const cornersOk = Array.isArray(raw.corners) && raw.corners.length === 4
    && raw.corners.every((c) => Array.isArray(c) && c.length === 2 && finiteNum(c[0]) && finiteNum(c[1]));
  if (raw.corners !== undefined && !cornersOk) warnings.push(`${path}.corners must be four [x, y] points; using the identity pin.`);
  const colourOk = raw.colour === undefined || (isObj(raw.colour)
    && ['gain', 'gamma', 'blackLevel'].every((k) => (raw.colour as Record<string, unknown>)[k] === undefined || finiteNum((raw.colour as Record<string, unknown>)[k])));
  if (!colourOk) warnings.push(`${path}.colour is malformed; unusable values reset to defaults.`);
  const config = sanitizeOutputConfig({ corners: cornersOk ? raw.corners : undefined, colour: raw.colour, crop: raw.crop, blend: raw.blend, mesh: raw.mesh });
  if (raw.crop !== undefined && !matchesSanitized(raw.crop, config.crop)) {
    warnings.push(`${path}.crop must be a rectangle inside the program (x, y, width, height in 0..1); repaired.`);
  }

  let display: OutputDisplayHint | undefined;
  if (raw.display !== undefined) {
    display = sanitizeDisplay(raw.display);
    if (!display) warnings.push(`${path}.display is malformed; ignored (the output opens on the default display).`);
  }

  if (raw.blend !== undefined && !matchesSanitized(raw.blend, config.blend)) {
    warnings.push(`${path}.blend has values out of range or of the wrong type; repaired.`);
  }

  if (raw.mesh !== undefined) {
    if (!config.mesh) {
      warnings.push(`${path}.mesh is not a ${MESH_MIN}×${MESH_MIN} to ${MESH_MAX}×${MESH_MAX} grid of offsets; ignored (corner pin only).`);
    } else if (!meshMatches(raw.mesh, config.mesh)) {
      warnings.push(`${path}.mesh has offsets that are not [x, y] within ±${MESH_OFFSET_LIMIT}; repaired.`);
    }
  }

  return done({
    id,
    name,
    enabled,
    corners: config.corners,
    colour: config.colour,
    crop: config.crop,
    blend: config.blend,
    ...(config.mesh ? { mesh: config.mesh } : {}),
    pacingMaster,
    ...(display ? { display } : {}),
  });
}

export interface OutputEntriesResult {
  entries: OutputLayoutEntry[];
  warnings: string[];
}

/**
 * A whole `outputs` value → usable entries. Never fails: a non-array is "no outputs", bad
 * entries are repaired or dropped, duplicate ids keep the first, entries past the cap are
 * dropped, and at most one entry is the pacing master (the first).
 */
export function sanitizeOutputEntries(raw: unknown, path = 'project.outputs'): OutputEntriesResult {
  const warnings: string[] = [];
  if (raw === undefined) return { entries: [], warnings };
  if (!Array.isArray(raw)) {
    warnings.push(`${path} must be an array; no outputs imported.`);
    return { entries: [], warnings };
  }
  const entries: OutputLayoutEntry[] = [];
  const seen = new Set<string>();
  let master: string | null = null;
  raw.forEach((item, i) => {
    const r = sanitizeOutputEntry(item, `${path}[${i}]`);
    warnings.push(...r.warnings);
    const entry = r.entry;
    if (!entry) return;
    if (seen.has(entry.id)) {
      warnings.push(`${path}[${i}].id "${entry.id}" is a duplicate; dropped.`);
      return;
    }
    if (entries.length >= MAX_OUTPUT_ENTRIES) {
      warnings.push(`${path}[${i}] is past the ${MAX_OUTPUT_ENTRIES}-output limit; dropped.`);
      return;
    }
    seen.add(entry.id);
    if (entry.pacingMaster) {
      if (master) {
        warnings.push(`${path}[${i}] is a second pacing master; only "${master}" paces the renderer.`);
        entries.push({ ...entry, pacingMaster: false });
        return;
      }
      master = entry.id;
    }
    entries.push(entry);
  });
  return { entries, warnings };
}

/** Plain deep copy (entries cross storage, structured clone and the project file). */
export function cloneEntry(entry: OutputLayoutEntry): OutputLayoutEntry {
  return {
    ...entry,
    corners: entry.corners.map((c) => [c[0], c[1]] as const) as unknown as Quad,
    colour: { ...entry.colour },
    crop: { ...entry.crop },
    blend: { ...entry.blend },
    ...(entry.mesh ? { mesh: cloneMesh(entry.mesh) } : {}),
    ...(entry.display ? { display: { ...entry.display } } : {}),
  };
}

/** A display the Window Management API listed (stageController.ScreenPlacement, structurally). */
export interface DisplayLike {
  label: string;
  left: number;
  top: number;
  width: number;
  height: number;
}

/**
 * The display a saved hint refers to, or null. Matches by label first (the same monitor
 * after it moved), then by exact geometry (the same layout with unlabeled displays). A
 * missing display is not an error: the caller opens the output on the default window and
 * says so.
 */
export function matchDisplay<T extends DisplayLike>(hint: OutputDisplayHint | undefined, screens: readonly T[] | null): T | null {
  if (!hint || !screens || screens.length === 0) return null;
  const byLabel = hint.label ? screens.filter((s) => s.label === hint.label) : [];
  if (byLabel.length === 1) return byLabel[0] ?? null;
  const pool = byLabel.length > 1 ? byLabel : screens;
  return pool.find((s) => s.left === hint.left && s.top === hint.top && s.width === hint.width && s.height === hint.height) ?? null;
}
