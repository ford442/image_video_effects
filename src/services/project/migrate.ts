import { parseVjSetExport } from '../vjSetExport';
import type { SharedChain } from '../layerChainShare';
import {
  PROJECT_APP_NAME,
  PROJECT_FILE_SCHEMA_VERSION,
  type ProjectFile,
  type ProjectFileV1,
  type ProjectFileV2,
  type ProjectFileV3,
  type ProjectFileV4,
  type ProjectFileV5,
  type ProjectMigrationResult,
  type ProjectTempo,
} from './types';

const DEFAULT_APP_VERSION = process.env.REACT_APP_VERSION || '0.1.0';

function isRecord(value: unknown): value is Record<string, unknown> {
  return !!value && typeof value === 'object' && !Array.isArray(value);
}

function makeV1(chain: SharedChain, createdAt: string): ProjectFileV1 {
  return {
    schemaVersion: 1,
    app: { name: PROJECT_APP_NAME, version: DEFAULT_APP_VERSION },
    createdAt,
    chain,
    activeSlot: 0,
    source: { kind: 'none' },
    render: {},
  };
}

/**
 * v1 → v2 (#1512). v2 only adds optional fields (chain-slot compositor fields
 * b/o/m/k, render.hdr), and a v1 file cannot contain them, so the step is the
 * version bump: every v1 slot becomes a replace layer, which is what v1 rendered.
 */
export function migrateV1ToV2(project: ProjectFileV1): ProjectFileV2 {
  return { ...project, schemaVersion: 2 };
}

/** v2 → v3 (#1513). v2 had no modulation bus, so a v2 file has no routes. */
export function migrateV2ToV3(project: ProjectFileV2): ProjectFileV3 {
  return { ...project, schemaVersion: 3, modulation: [] };
}

/** The tempo a pre-v4 session ran with: the bus default BPM on the wall clock, no grid. */
export const DEFAULT_PROJECT_TEMPO: ProjectTempo = { bpm: 120, clockSource: 'auto' };

/**
 * v3 → v4 (#1513). v3 never stored a tempo (the bus ran at its 120 BPM default, beats on
 * the wall clock), so the step adds exactly that: same LFO values, and no beat grid —
 * a grid would move beats onto the media clock. Auto keeps a later-loaded soundtrack's
 * analysis usable.
 */
export function migrateV3ToV4(project: ProjectFileV3): ProjectFileV4 {
  return { ...project, schemaVersion: 4, tempo: { ...DEFAULT_PROJECT_TEMPO } };
}

/**
 * v4 → v5 (#1676). v4 stored no stage layout (it lived in localStorage only), so the step
 * adds an empty `outputs` and nothing else. The import path knows the file was migrated and
 * leaves the session's own layout alone instead of treating "[]" as "no outputs".
 */
export function migrateV4ToV5(project: ProjectFileV4): ProjectFileV5 {
  return { ...project, schemaVersion: 5, outputs: [] };
}

/**
 * v5 → v6 (#1676). v6 only adds optional mapping fields to each output, which a v5 file
 * cannot contain: the step is the version bump, and validation fills the defaults (the whole
 * program), which is what v5 showed. A v5 file still says what the outputs are, so importing
 * it replaces the session layout (importProject.ts).
 */
export function migrateV5ToV6(project: ProjectFileV5): ProjectFile {
  // Validation completes each entry; a v5 entry is a valid v6 entry with the fields left out.
  return { ...project, schemaVersion: PROJECT_FILE_SCHEMA_VERSION, outputs: project.outputs as ProjectFile['outputs'] };
}

const v4ToCurrent = (project: ProjectFileV4): ProjectFile => migrateV5ToV6(migrateV4ToV5(project));
const v3ToCurrent = (project: ProjectFileV3): ProjectFile => v4ToCurrent(migrateV3ToV4(project));
const v2ToCurrent = (project: ProjectFileV2): ProjectFile => v3ToCurrent(migrateV2ToV3(project));
const v1ToCurrent = (project: ProjectFileV1): ProjectFile => v2ToCurrent(migrateV1ToV2(project));

/**
 * Migrate one version at a time toward the current project format.
 *
 * v0 is the pair of pre-project portable formats: a bare SharedChain or a bare
 * VjSetExportPayload, lifted into v1 and then stepped to v6. Current v6 input
 * is returned unchanged; the caller validates the result.
 */
export function migrateProjectFile(
  raw: unknown,
  now: () => Date = () => new Date(),
): ProjectMigrationResult {
  if (!isRecord(raw)) return { project: null, reason: 'Project data must be an object' };

  if ('schemaVersion' in raw) {
    if (raw.schemaVersion === PROJECT_FILE_SCHEMA_VERSION) return { project: raw as unknown as ProjectFile };
    if (raw.schemaVersion === 5) {
      return { project: migrateV5ToV6(raw as unknown as ProjectFileV5), migratedFrom: 5 };
    }
    if (raw.schemaVersion === 4) {
      return { project: v4ToCurrent(raw as unknown as ProjectFileV4), migratedFrom: 4 };
    }
    if (raw.schemaVersion === 3) {
      return { project: v3ToCurrent(raw as unknown as ProjectFileV3), migratedFrom: 3 };
    }
    if (raw.schemaVersion === 2) {
      return { project: v2ToCurrent(raw as unknown as ProjectFileV2), migratedFrom: 2 };
    }
    if (raw.schemaVersion === 1) {
      return { project: v1ToCurrent(raw as unknown as ProjectFileV1), migratedFrom: 1 };
    }
    return { project: null, reason: `Unsupported project schema version: ${String(raw.schemaVersion)}` };
  }

  // v0 SharedChain: the chain's own `v` remains untouched inside the envelope.
  if (typeof raw.v === 'number' && Array.isArray(raw.slots)) {
    return { project: v1ToCurrent(makeV1(raw as unknown as SharedChain, now().toISOString())), migratedFrom: 0 };
  }

  // v0 VJ set export: preserve the entire payload for recorder playback while
  // promoting its chain and bindings to the project-level fields.
  if (raw.exportVersion === 1) {
    const parsed = parseVjSetExport(JSON.stringify(raw));
    if (!parsed) return { project: null, reason: 'Legacy VJ set payload is malformed' };
    const savedAt = Number.isFinite(parsed.savedAt) ? new Date(parsed.savedAt) : now();
    const project = makeV1(
      parsed.chain,
      Number.isFinite(savedAt.getTime()) ? savedAt.toISOString() : now().toISOString(),
    );
    if (parsed.bindings) project.audio = { mappings: parsed.bindings };
    project.timeline = parsed;
    return { project: v1ToCurrent(project), migratedFrom: 0 };
  }

  return { project: null, reason: 'Unrecognized project file or legacy export format' };
}
