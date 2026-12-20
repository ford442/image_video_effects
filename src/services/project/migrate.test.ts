import { buildVjSetExport } from '../vjSetExport';
import type { SharedChain } from '../layerChainShare';
import { DEFAULT_PROJECT_TEMPO, migrateProjectFile, migrateV1ToV2, migrateV2ToV3, migrateV3ToV4, migrateV4ToV5 } from './migrate';
import { parseProjectFile } from './importProject';
import type { ProjectFileV1, ProjectFileV2, ProjectFileV3, ProjectFileV4 } from './types';
import { createProjectApplyPlan } from './importProject';
import { buildProjectFile } from './exportProject';
import { ModulationRuntime } from '../../modulation/runtime';
import type { ResolvedRoute } from '../../modulation/types';
import { validateProjectFile } from './validate';

const chain: SharedChain = {
  v: 1,
  slots: [{ shaderId: 'demo', params: { zoomParam1: 0.25 } }],
};
const fixedNow = () => new Date('2026-10-11T00:00:00.000Z');

describe('project file migration', () => {
  it('lifts a bare SharedChain into the current version', () => {
    const migrated = migrateProjectFile(chain, fixedNow);
    expect(migrated.migratedFrom).toBe(0);
    expect(migrated.project).toMatchObject({
      schemaVersion: 5,
      modulation: [],
      tempo: { bpm: 120, clockSource: 'auto' },
      outputs: [],
      createdAt: '2026-10-11T00:00:00.000Z',
      chain,
      activeSlot: 0,
      source: { kind: 'none' },
      render: {},
    });
    expect(validateProjectFile(migrated.project).ok).toBe(true);
  });

  it('lifts a bare VJ set export and preserves mappings/timeline payload', () => {
    const payload = buildVjSetExport('Legacy', chain, {
      bindings: [{
        trigger: { source: 'key', id: 'KeyA' },
        action: { type: 'randomizeAll' },
      }],
      timeline: {
        hz: 20,
        durationMs: 100,
        events: [{ t: 0, slot: 0, kind: 'shader', value: 'demo' }],
      },
    });
    payload.savedAt = Date.parse('2026-10-10T12:00:00.000Z');

    const migrated = migrateProjectFile(payload, fixedNow);
    expect(migrated.project?.chain).toEqual(chain);
    expect(migrated.project?.audio?.mappings).toEqual(payload.bindings);
    expect(migrated.project?.timeline).toEqual(payload);
    expect(migrated.project?.createdAt).toBe('2026-10-10T12:00:00.000Z');
    expect(validateProjectFile(migrated.project).ok).toBe(true);
  });

  it('returns null with a reason for an unknown project version', () => {
    const migrated = migrateProjectFile({ schemaVersion: 99 });
    expect(migrated.project).toBeNull();
    expect(migrated.reason).toContain('99');
  });

  it('migrates a v1 project to v5: every slot becomes a replace layer, no routes', () => {
    const v1: ProjectFileV1 = {
      schemaVersion: 1,
      app: { name: 'pixelocity', version: '0.1.0' },
      createdAt: '2026-10-11T00:00:00.000Z',
      chain: { v: 1, slots: [{ shaderId: 'demo', mode: 'parallel', params: { zoomParam1: 0.25 } }, { shaderId: null }] },
      activeSlot: 1,
      source: { kind: 'generative', generativeShaderId: 'gen-orb' },
      render: { quality: 'balanced' },
      audio: { mappings: [{ trigger: { source: 'key', id: 'KeyA' }, action: { type: 'randomizeAll' } }] },
    };
    const migrated = migrateProjectFile(JSON.parse(JSON.stringify(v1)));
    expect(migrated.migratedFrom).toBe(1);
    expect(migrated.project).toEqual({ ...v1, schemaVersion: 5, modulation: [], tempo: DEFAULT_PROJECT_TEMPO, outputs: [] });
    expect(migrateV1ToV2(v1)).toEqual({ ...v1, schemaVersion: 2 });
    expect(validateProjectFile(migrated.project).ok).toBe(true);

    const parsed = parseProjectFile(JSON.stringify(v1));
    expect(parsed.ok && parsed.migrationReason).toBe('Upgraded project schema v1 to v5');
    expect(parsed.ok && parsed.project.chain.slots[0]).toEqual(v1.chain.slots[0]);
  });

  it('migrates a v2 project to v5 with no routes (#1513)', () => {
    const v2: ProjectFileV2 = {
      schemaVersion: 2,
      app: { name: 'pixelocity', version: '0.1.0' },
      createdAt: '2026-10-11T00:00:00.000Z',
      chain: { v: 1, slots: [{ shaderId: 'a', mode: 'parallel', b: 'screen', o: 0.5 }] },
      activeSlot: 0,
      source: { kind: 'none' },
      render: { hdr: { paperWhiteNits: 203, peakNits: 1000 } },
    };
    const migrated = migrateProjectFile(JSON.parse(JSON.stringify(v2)));
    expect(migrated.migratedFrom).toBe(2);
    expect(migrated.project).toEqual({ ...v2, schemaVersion: 5, modulation: [], tempo: DEFAULT_PROJECT_TEMPO, outputs: [] });
    expect(migrateV2ToV3(v2)).toEqual({ ...v2, schemaVersion: 3, modulation: [] });
    const parsed = parseProjectFile(JSON.stringify(v2));
    expect(parsed.ok && parsed.migrationReason).toBe('Upgraded project schema v2 to v5');
    expect(parsed.ok && parsed.project.modulation).toEqual([]);
  });

  it('passes a current v5 project through untouched', () => {
    const v5 = { schemaVersion: 5, chain: { v: 1, slots: [{ shaderId: 'a', b: 'add' }] }, modulation: [], tempo: DEFAULT_PROJECT_TEMPO, outputs: [] };
    const migrated = migrateProjectFile(v5);
    expect(migrated.project).toBe(v5);
    expect(migrated.migratedFrom).toBeUndefined();
  });

  describe('v3 → v4 (#1513 tempo)', () => {
    const lfoRoute: ResolvedRoute = {
      id: 'lfo', source: { kind: 'lfo', shape: 'sine', unit: 'beats', rate: 1 }, target: { slot: 0, param: 'p1' },
      depth: 1, offset: 0, curve: 'linear', min: 0, max: 1,
    };
    const v3: ProjectFileV3 = {
      schemaVersion: 3,
      app: { name: 'pixelocity', version: '0.1.0' },
      createdAt: '2026-10-11T00:00:00.000Z',
      chain: { v: 1, slots: [{ shaderId: 'a', mode: 'parallel' }] },
      activeSlot: 0,
      source: { kind: 'none' },
      render: {},
      modulation: [lfoRoute],
    };

    it('adds the default tempo (no grid) and validates', () => {
      const migrated = migrateProjectFile(JSON.parse(JSON.stringify(v3)));
      expect(migrated.migratedFrom).toBe(3);
      expect(migrated.project).toEqual({ ...v3, schemaVersion: 5, tempo: { bpm: 120, clockSource: 'auto' }, outputs: [] });
      expect(migrateV3ToV4(v3)).toEqual({ ...v3, schemaVersion: 4, tempo: { bpm: 120, clockSource: 'auto' } });
      expect(migrateV3ToV4(v3).tempo).not.toBe(DEFAULT_PROJECT_TEMPO);
      expect(validateProjectFile(migrated.project).ok).toBe(true);
      const parsed = parseProjectFile(JSON.stringify(v3));
      expect(parsed.ok && parsed.migrationReason).toBe('Upgraded project schema v3 to v5');
    });

    it('produces identical LFO values from t = 0 to 10 s', () => {
      // A v3 session: the bus at its default tempo, no beat grid.
      const before = new ModulationRuntime(() => 0);
      before.setRoutes([lfoRoute]);
      // The migrated project applied the way useProjectFile does (bpm + clock source; Auto + no grid → no grid).
      const migrated = migrateProjectFile(JSON.parse(JSON.stringify(v3))).project;
      const after = new ModulationRuntime(() => 0);
      after.setRoutes([lfoRoute]);
      after.setBpm(migrated?.tempo.bpm ?? NaN);
      after.setBeatGrid(migrated?.tempo.beatGrid ?? null, false);
      for (let f = 0; f <= 600; f++) {
        const t = f / 60;
        const a = [{ params: [0.5, 0.5, 0.5, 0.5] }];
        const b = [{ params: [0.5, 0.5, 0.5, 0.5] }];
        before.applyOverlay(a, t, { bass: 0, mid: 0, treble: 0 });
        after.applyOverlay(b, t, { bass: 0, mid: 0, treble: 0 });
        expect(b[0]?.params[0]).toBe(a[0]?.params[0]);
      }
    });

    it('a v4 round-trip preserves beatsSec and phaseOffsetBeats', () => {
      const beatGrid = {
        version: 1 as const, bpm: 127.98, firstBeatSec: 0.512, beatsSec: [0.512, 0.981, 1.45, 1.919, 2.388],
        barStride: 4, phaseOffsetBeats: -0.15, confidence: 0.71, source: 'auto' as const,
        fileIdentity: { name: 'track.flac', size: 31_337_000, durationSec: 241.3 },
      };
      const project = buildProjectFile({
        chain: v3.chain, activeSlot: 0, source: { kind: 'none' }, modulation: [lfoRoute],
        tempo: { bpm: 96, clockSource: 'file', beatGrid }, createdAt: v3.createdAt,
      });
      const parsed = parseProjectFile(JSON.stringify(project));
      expect(parsed.ok).toBe(true);
      if (!parsed.ok) return;
      expect(parsed.project.tempo).toEqual({ bpm: 96, clockSource: 'file', beatGrid });
      expect(parsed.migrationReason).toBeUndefined();
    });
  });
  describe('v4 → v5 (#1676 stage outputs)', () => {
    const v4: ProjectFileV4 = {
      schemaVersion: 4,
      app: { name: 'pixelocity', version: '0.1.0' },
      createdAt: '2026-10-11T00:00:00.000Z',
      chain: { v: 1, slots: [{ shaderId: 'a', mode: 'parallel' }] },
      activeSlot: 0,
      source: { kind: 'none' },
      render: {},
      modulation: [],
      tempo: { bpm: 133, clockSource: 'auto' },
    };

    it('adds an empty outputs block and changes nothing else (defaults: none)', () => {
      const migrated = migrateProjectFile(JSON.parse(JSON.stringify(v4)));
      expect(migrated.migratedFrom).toBe(4);
      expect(migrated.project).toEqual({ ...v4, schemaVersion: 5, outputs: [] });
      expect(migrateV4ToV5(v4)).toEqual({ ...v4, schemaVersion: 5, outputs: [] });
      expect(migrateV4ToV5(v4).outputs).not.toBe(migrateV4ToV5(v4).outputs);
    });

    it('a migrated v4 file leaves the session layout alone; a v5 file replaces it', () => {
      const v4ok = { ...v4, tempo: { bpm: 133, clockSource: 'auto' } };
      const parsed4 = parseProjectFile(JSON.stringify(v4ok));
      expect(parsed4.ok && parsed4.migratedFrom).toBe(4);
      expect(parsed4.ok && parsed4.migrationReason).toBe('Upgraded project schema v4 to v5');
      if (!parsed4.ok) return;
      const plan4 = createProjectApplyPlan(parsed4.project, { knownShaderIds: new Set(), migratedFrom: parsed4.migratedFrom });
      expect(plan4.outputs).toBeUndefined();

      const parsed5 = parseProjectFile(JSON.stringify({ ...v4ok, schemaVersion: 5, outputs: [] }));
      expect(parsed5.ok && parsed5.migratedFrom).toBeUndefined();
      if (!parsed5.ok) return;
      // An explicit empty list is the file's word: no outputs.
      expect(createProjectApplyPlan(parsed5.project, { knownShaderIds: new Set() }).outputs).toEqual([]);
    });
  });
});
