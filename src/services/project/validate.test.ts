import projectFileSchema from '../../contracts/project_file.json';
import { SHARED_CHAIN_VERSION } from '../layerChainShare';
import { PROJECT_FILE_SCHEMA_VERSION, type ProjectFile } from './types';
import { validateProjectFile } from './validate';

function validationErrors(raw: unknown): string[] {
  const result = validateProjectFile(raw);
  if (result.ok) throw new Error('Expected project validation to fail');
  return result.errors;
}

const minimalProject = (): ProjectFile => ({
  schemaVersion: 6,
  app: { name: 'pixelocity', version: '0.1.0' },
  createdAt: '2026-10-11T00:00:00.000Z',
  chain: { v: 1, slots: [] },
  activeSlot: 0,
  source: { kind: 'none' },
  render: {},
  modulation: [],
  tempo: { bpm: 120, clockSource: 'auto' },
  outputs: [],
});

describe('project file v5 validation', () => {
  it('keeps the JSON contract version aligned with code and SharedChain', () => {
    expect(projectFileSchema.properties.schemaVersion.const).toBe(PROJECT_FILE_SCHEMA_VERSION);
    expect(projectFileSchema.$defs.sharedChain.properties.v.const).toBe(SHARED_CHAIN_VERSION);
    expect(projectFileSchema.additionalProperties).toBe(false);
  });

  it('accepts a minimal valid v5 project', () => {
    expect(validateProjectFile(minimalProject())).toEqual({ ok: true, project: minimalProject() });
  });

  it('rejects a v1 envelope (migrate first) and an unknown version', () => {
    expect(validationErrors({ ...minimalProject(), schemaVersion: 1 })).toContain('project.schemaVersion must be 6');
    expect(validationErrors({ ...minimalProject(), schemaVersion: 4 })).toContain('project.schemaVersion must be 6');
  });

  it('validates tempo and its beat grid (#1513)', () => {
    const grid = { version: 1, bpm: 128, firstBeatSec: 0.5, beatsSec: [0.5, 0.969], barStride: 4, phaseOffsetBeats: 0.1, confidence: 0.8, source: 'auto' };
    const ok = validateProjectFile({ ...minimalProject(), tempo: { bpm: 100, clockSource: 'file', beatGrid: grid } });
    expect(ok.ok && ok.project.tempo.beatGrid).toEqual(grid);
    expect(validationErrors({ ...minimalProject(), tempo: undefined })).toContain('project.tempo must be an object');
    expect(validationErrors({ ...minimalProject(), tempo: { bpm: 5, clockSource: 'auto' } })).toContain('project.tempo.bpm must be 20–300');
    expect(validationErrors({ ...minimalProject(), tempo: { bpm: 120, clockSource: 'mic' } })[0]).toMatch(/clockSource/);
    expect(validationErrors({ ...minimalProject(), tempo: { bpm: 120, clockSource: 'auto', beatGrid: { ...grid, beatsSec: [2, 1] } } }))
      .toContain('project.tempo.beatGrid.beatsSec must be ascending');
    expect(validationErrors({ ...minimalProject(), tempo: { bpm: 120, clockSource: 'auto', extra: 1 } }).join()).toMatch(/extra/);
  });

  it('accepts compositor fields and render.hdr (#1512)', () => {
    const project: ProjectFile = {
      ...minimalProject(),
      chain: {
        v: 1,
        slots: [
          { shaderId: 'a', mode: 'parallel' },
          { shaderId: 'b', mode: 'parallel', b: 'screen', o: 0.5, m: '!s0~0.25', k: 0.3 },
          { shaderId: 'c', b: 'mask' },
        ],
      },
      render: { quality: 'ultra', hdr: { paperWhiteNits: 203, peakNits: 1000 } },
    };
    expect(validateProjectFile(project)).toEqual({ ok: true, project });
  });

  it('rejects malformed compositor fields and out-of-range HDR nits', () => {
    const errors = validationErrors({
      ...minimalProject(),
      chain: { v: 1, slots: [{ shaderId: 'a', b: 'lighten', o: 1.5, m: 's7', k: '0.2' }] },
      render: { hdr: { paperWhiteNits: 400, peakNits: 300 } },
    });
    const all = errors.join(' ');
    for (const field of ['.b ', '.o ', '.m ', '.k ', 'peakNits']) expect(all).toContain(field);
  });

  it('rejects missing required fields with useful messages', () => {
    const raw = minimalProject() as unknown as Record<string, unknown>;
    delete raw.chain;
    delete raw.createdAt;
    expect(validationErrors(raw)).toEqual(expect.arrayContaining([
      expect.stringContaining('createdAt'),
      expect.stringContaining('chain'),
    ]));
  });

  it('accepts modulation routes and rejects malformed ones (#1513)', () => {
    const project: ProjectFile = {
      ...minimalProject(),
      modulation: [
        { id: 'a', source: { kind: 'lfo', shape: 'sine', unit: 'beats', rate: 4 }, target: { slot: 0, param: 'p1' }, depth: 0.5, offset: 0, curve: 'smooth' },
        { id: 'b', source: { kind: 'sequencer', steps: Array(16).fill(0.5), stepBeats: 0.25 }, target: { slot: 2, param: 'opacity' }, depth: -1, offset: 0.2, curve: 'linear' },
      ],
    };
    expect(validateProjectFile(project)).toEqual({ ok: true, project });
    const errors = validationErrors({
      ...minimalProject(),
      modulation: [
        { ...project.modulation[0], target: { slot: 9, param: 'p1' } },
        { ...project.modulation[0], curve: 'cubic' },
        project.modulation[1],
        project.modulation[1],
      ],
    }).join(' ');
    expect(errors).toContain('modulation[0].target.slot');
    expect(errors).toContain('modulation[1].curve');
    expect(errors).toContain('duplicate');
    const raw = minimalProject() as unknown as Record<string, unknown>;
    delete raw.modulation;
    expect(validationErrors(raw)).toContain('project.modulation must be an array');
  });

  it('accepts the #1401 timeline additions: every SlotParams key, source events, keyframes', () => {
    const timeline = {
      exportVersion: 1,
      name: 'Set',
      savedAt: 1,
      chain: { v: 1, slots: [] },
      chainString: 'x',
      timeline: {
        hz: 20,
        durationMs: 2000,
        events: [
          { t: 0, slot: 0, kind: 'source', value: { type: 'video', url: 'https://cdn.example/v.mp4', seekSec: 4 } },
          { t: 0, slot: 1, kind: 'param', key: 'depthThreshold', value: 0.4 },
        ],
        keyframes: [{ t: 1000, slot: 1, key: 'zoomParam3', value: 0.9, ease: 'easeInOut' }],
      },
    };
    const result = validateProjectFile({ ...minimalProject(), timeline });
    expect(result.ok).toBe(true);
    expect(result.ok && result.project.timeline?.timeline?.keyframes).toHaveLength(1);
    expect(result.ok && result.project.timeline?.timeline?.events[0]).toMatchObject({ kind: 'source' });

    const keyframesOnly = { ...timeline, timeline: { ...timeline.timeline, events: [] } };
    expect(validateProjectFile({ ...minimalProject(), timeline: keyframesOnly }).ok).toBe(true);

    const bad = {
      ...timeline,
      timeline: {
        ...timeline.timeline,
        events: [{ t: 0, slot: 0, kind: 'source', value: { type: 'image', url: 'blob:https://app/1' } }],
        keyframes: [{ t: 0, slot: 0, key: 'zoomParam1', value: 1, ease: 'bounce' }],
      },
    };
    const errors = validationErrors({ ...minimalProject(), timeline: bad }).join(' ');
    expect(errors).toContain('no data:/blob: URLs');
    expect(errors).toContain('keyframes[0]');
  });

  it('rejects an extra top-level key', () => {
    expect(validationErrors({ ...minimalProject(), permission: 'granted' }))
      .toContain('project.permission is not allowed');
  });

  it('rejects malformed slots and unsafe media refs', () => {
    const errors = validationErrors({
      ...minimalProject(),
      chain: { v: 1, slots: [{ shaderId: 'known', params: { surprise: 1 } }] },
      source: { kind: 'image', ref: 'data:image/png;base64,AAAA' },
    });
    expect(errors.join(' ')).toContain('surprise');
    expect(errors.join(' ')).toContain('data/blob');
  });
});

describe('project file v5 outputs validation (#1676)', () => {
  it('accepts a valid outputs block as-is, with no warnings', () => {
    const outputs = [{
      id: 'stage-1', name: 'Left', enabled: true, pacingMaster: false,
      corners: [[0, 0], [1, 0], [1, 1], [0, 1]], colour: { gain: 1, gamma: 1, blackLevel: 0 },
      crop: { x: 0, y: 0, width: 1, height: 1 },
      blend: { left: 0, right: 0, top: 0, bottom: 0, curve: 2, gamma: 2.2, blackLift: 0 },
    }];
    const r = validateProjectFile({ ...minimalProject(), outputs });
    expect(r.ok && r.project.outputs).toEqual(outputs);
    expect(r.ok && r.warnings).toBeUndefined();
  });

  it('still rejects unknown top-level keys but never fails on a bad output entry', () => {
    expect(validationErrors({ ...minimalProject(), nope: 1 }).join()).toMatch(/nope/);
    const r = validateProjectFile({ ...minimalProject(), outputs: [{ id: 'a', corners: 7, colour: 'x' }, 'junk'] });
    expect(r.ok).toBe(true);
    expect(r.ok && r.warnings?.length).toBeGreaterThan(0);
    expect(r.ok && r.project.outputs.map((o) => o.id)).toEqual(['a']);
  });
});
