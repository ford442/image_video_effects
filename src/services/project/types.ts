import type { RenderQualityMode } from '../../config/performancePolicy';
import type { ControlBinding } from '../controlBindings';
import type { SharedChain } from '../layerChainShare';
import type { VjSetExportPayload } from '../vjSetExport';
import type { Route } from '../../modulation/types';
import type { BeatClockSource, BeatGrid } from '../../modulation/beatGrid';
import type { OutputLayoutEntry } from '../../output/outputLayout';

/**
 * v6 (#1676): outputs carry their mapping (`crop`: which part of the program; `blend`: soft edges;
 * `mesh`: control-point offsets for curved surfaces).
 * v5 (#1676): `outputs` (stage output layout: corner pin, colour trim, display hint).
 * v4 (#1513): `tempo` (manual BPM, clock source, audio-file beat grid).
 * v3 (#1513): `modulation` routes. v2 (#1512): chain slots carry compositor fields
 * b/o/m/k; render.hdr. Older files migrate one step at a time (migrate.ts).
 */
export const PROJECT_FILE_SCHEMA_VERSION = 6 as const;
export const PROJECT_APP_NAME = 'pixelocity' as const;

export type ProjectSourceKind = 'image' | 'video' | 'webcam' | 'generative' | 'stream' | 'none';

export interface ProjectSource {
  kind: ProjectSourceKind;
  /** URL or catalog id only. Media bytes, blob URLs, and device identifiers are forbidden. */
  ref?: string;
  generativeShaderId?: string;
}

/** Final tonemap of the HDR (rgba16float, extended) canvas; ignored on SDR output. */
export interface ProjectHdrSettings {
  /** Nits the working-space 1.0 maps to. */
  paperWhiteNits: number;
  /** Highest nits the tonemap rolls off toward. */
  peakNits: number;
}

export interface ProjectRenderSettings {
  /** Reserved for a future independently-settable app scale. Current exports omit it. */
  renderScale?: number;
  quality?: RenderQualityMode;
  /** v2+. */
  hdr?: ProjectHdrSettings;
}

export interface ProjectAudioSettings {
  mappings?: ControlBinding[];
}

/** Schema v1 (2026-10, #1393): no compositor fields, no render.hdr. Read-only: migrated to v2. */
export interface ProjectFileV1 {
  schemaVersion: 1;
  app: {
    name: typeof PROJECT_APP_NAME;
    version: string;
  };
  createdAt: string;
  chain: SharedChain;
  activeSlot: number;
  source: ProjectSource;
  render: ProjectRenderSettings;
  audio?: ProjectAudioSettings;
  /** Existing VJ-set payload embedded intact; its own version remains authoritative. */
  timeline?: VjSetExportPayload;
}

/** Schema v2 (#1512): same envelope; chain slots may carry b/o/m/k and render may carry hdr. Migrated to v3. */
export interface ProjectFileV2 extends Omit<ProjectFileV1, 'schemaVersion'> {
  schemaVersion: 2;
}

/** Schema v3 (#1513): adds the modulation bus routes (empty when nothing is modulated). Migrated to v4. */
export interface ProjectFileV3 extends Omit<ProjectFileV2, 'schemaVersion'> {
  schemaVersion: 3;
  modulation: Route[];
}

/**
 * The bus tempo. `beatGrid` is the analysed grid of the soundtrack the project was made
 * with (no audio bytes: `fileIdentity` names the file); it is reused, with its nudge /
 * ×2 / ÷2 edits, when that same file is loaded again.
 */
export interface ProjectTempo {
  /** The manual (typed / tapped) BPM. */
  bpm: number;
  clockSource: BeatClockSource;
  beatGrid?: BeatGrid;
}

/** Schema v4 (#1513): adds `tempo`. Migrated to v5. */
export interface ProjectFileV4 extends Omit<ProjectFileV3, 'schemaVersion'> {
  schemaVersion: 4;
  tempo: ProjectTempo;
}

/**
 * One stage output of the show (#1676). Same shape the stage layout store keeps, so the
 * project file and the session cannot drift apart.
 */
export type ProjectOutput = OutputLayoutEntry;

/** A v5 output: no mapping yet (the whole program). */
export type ProjectOutputV5 = Omit<ProjectOutput, 'crop' | 'blend' | 'mesh'>;

/** Schema v5 (#1676): adds `outputs` (empty when the project has no stage outputs). Migrated to v6. */
export interface ProjectFileV5 extends Omit<ProjectFileV4, 'schemaVersion'> {
  schemaVersion: 5;
  outputs: ProjectOutputV5[];
}

/** Schema v6 (#1676): outputs may carry `crop` (absent = whole program), `blend` (hard edges) and `mesh` (flat). */
export interface ProjectFileV6 extends Omit<ProjectFileV5, 'schemaVersion' | 'outputs'> {
  schemaVersion: typeof PROJECT_FILE_SCHEMA_VERSION;
  outputs: ProjectOutput[];
}

export type ProjectFile = ProjectFileV6;

export interface ProjectBuildState {
  chain: SharedChain;
  activeSlot: number;
  source: ProjectSource;
  quality?: RenderQualityMode;
  hdr?: ProjectHdrSettings;
  audioMappings?: ControlBinding[];
  timeline?: VjSetExportPayload;
  /** Modulation routes (v3); absent → none. */
  modulation?: Route[];
  /** Tempo (v4); absent → 120 BPM, Auto, no grid. */
  tempo?: ProjectTempo;
  /** Stage outputs (v5); absent → none. */
  outputs?: ProjectOutput[];
  appVersion?: string;
  createdAt?: string;
}

export interface ProjectApplyPlan {
  chain: SharedChain;
  activeSlot: number;
  source: ProjectSource;
  render: ProjectRenderSettings;
  audio?: ProjectAudioSettings;
  timeline?: VjSetExportPayload;
  /** Routes whose target slot exists in the imported chain. */
  modulation: Route[];
  tempo: ProjectTempo;
  /**
   * The session's stage layout to adopt. Undefined when the file predates v5 (it said nothing
   * about outputs, so the session's own layout stays); an array — even empty — is the file's
   * word and replaces the session layout. localStorage is only the cache behind it.
   */
  outputs?: ProjectOutput[];
  warnings: string[];
}

export type ProjectValidationResult =
  /** `warnings`: things repaired or dropped without failing the load (stage outputs). */
  | { ok: true; project: ProjectFile; warnings?: string[] }
  | { ok: false; errors: string[] };

export type ProjectMigrationResult =
  /** `migratedFrom`: the version the input had (0 = a legacy chain / VJ-set export) when it was not current. */
  | { project: ProjectFile; reason?: undefined; migratedFrom?: number }
  | { project: null; reason: string; migratedFrom?: undefined };

export type ProjectParseResult =
  | { ok: true; project: ProjectFile; migrationReason?: string; migratedFrom?: number; warnings?: string[] }
  | { ok: false; errors: string[] };
