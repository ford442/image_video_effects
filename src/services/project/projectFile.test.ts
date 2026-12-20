import type { SharedChain } from '../layerChainShare';
import { buildProjectFile, serializeProjectFile } from './exportProject';
import { createProjectApplyPlan, parseProjectFile } from './importProject';
import type { ProjectFile } from './types';

function parsedProject(serialized: string): { project: ProjectFile; migrationReason?: string } {
  const parsed = parseProjectFile(serialized);
  if (!parsed.ok) throw new Error(parsed.errors.join('; '));
  return parsed;
}

const chain: SharedChain = {
  v: 1,
  slots: [
    { shaderId: 'known-a', params: { zoomParam1: 0.2 }, enabled: false, mode: 'parallel' },
    { shaderId: null },
    { shaderId: 'known-b', params: { ambient: 0.8 }, mode: 'parallel', b: 'screen', o: 0.5, m: '!s0~0.25' },
  ],
};

describe('project file export/import', () => {
  it('round-trips every supported project field', () => {
    const project = buildProjectFile({
      chain,
      activeSlot: 2,
      source: { kind: 'video', ref: 'videos/demo.mp4' },
      quality: 'balanced',
      hdr: { paperWhiteNits: 240, peakNits: 1600 },
      audioMappings: [{
        trigger: { source: 'midi-cc', id: 'ch1/cc7' },
        action: { type: 'setSlotParam', slot: 2, param: 'zoomParam1' },
      }],
      modulation: [{
        id: 'lfo-1', source: { kind: 'lfo', shape: 'tri', unit: 'beats', rate: 2 },
        target: { slot: 2, param: 'opacity' }, depth: -0.5, offset: 0, curve: 'exp',
      }],
      createdAt: '2026-10-11T00:00:00.000Z',
      appVersion: 'test-version',
    });
    expect(project.schemaVersion).toBe(6);
    expect(project.outputs).toEqual([]);
    expect(project.tempo).toEqual({ bpm: 120, clockSource: 'auto' });
    expect(project.modulation).toHaveLength(1);

    const parsed = parseProjectFile(serializeProjectFile(project));
    expect(parsed.ok).toBe(true);
    expect(parsedProject(serializeProjectFile(project)).project).toEqual(project);
  });

  it('turns an unknown shader into an empty slot and reports it', () => {
    const project = buildProjectFile({
      chain,
      activeSlot: 0,
      source: { kind: 'none' },
    });
    const plan = createProjectApplyPlan(project, {
      knownShaderIds: new Set(['known-a']),
    });

    expect(plan.chain.slots[0]).toEqual(chain.slots[0]);
    expect(plan.chain.slots[2]).toEqual({ shaderId: null });
    expect(plan.warnings.join(' ')).toContain('known-b');
  });

  it('carries modulation routes into the plan and drops routes on emptied slots (#1513)', () => {
    const route = (id: string, slot: number) => ({
      id, source: { kind: 'audio' as const, band: 'bass' as const }, target: { slot, param: 'p1' as const }, depth: 1, offset: 0, curve: 'linear' as const,
    });
    const project = buildProjectFile({
      chain, activeSlot: 0, source: { kind: 'none' }, modulation: [route('keep', 0), route('unknown', 2), route('empty', 1)],
    });
    const plan = createProjectApplyPlan(project, { knownShaderIds: new Set(['known-a']) });
    expect(plan.modulation.map((r) => r.id)).toEqual(['keep']);
    expect(plan.warnings.join(' ')).toContain('"unknown"');
    expect(plan.warnings.join(' ')).toContain('"empty"');
  });

  it('turns unavailable media into none with a relink warning', () => {
    const project = buildProjectFile({
      chain,
      activeSlot: 0,
      source: { kind: 'video', ref: 'missing-video' },
    });
    const plan = createProjectApplyPlan(project, {
      knownShaderIds: new Set(['known-a', 'known-b']),
      isMediaRefAvailable: () => false,
    });

    expect(plan.source).toEqual({ kind: 'none' });
    expect(plan.warnings.join(' ')).toMatch(/relink/i);
  });

  it('never serializes permission state, device handles, or media bytes', () => {
    const stateWithRuntimeOnlyValues = {
      chain,
      activeSlot: 0,
      source: {
        kind: 'image',
        ref: 'data:image/png;base64,MediaStream-permission',
        permission: 'granted',
        deviceHandle: { label: 'MediaStream' },
      },
      permission: 'granted',
    } as any;

    const serialized = serializeProjectFile(buildProjectFile(stateWithRuntimeOnlyValues));
    expect(serialized).not.toContain('MediaStream');
    expect(serialized).not.toContain('permission');
    expect(serialized).not.toContain('data:');
    expect(JSON.parse(serialized).source).toEqual({ kind: 'none' });
  });

  it('parses legacy exports before producing an apply plan', () => {
    const parsed = parsedProject(JSON.stringify(chain));
    expect(parsed.migrationReason).toMatch(/legacy/i);
    const planned = createProjectApplyPlan(parsed.project, { knownShaderIds: new Set(['known-a', 'known-b']) }).chain;
    expect(planned.slots).toHaveLength(6);
    expect(planned.slots.slice(0, chain.slots.length)).toEqual(chain.slots);
    expect(planned.slots.slice(chain.slots.length)).toEqual([
      { shaderId: null },
      { shaderId: null },
      { shaderId: null },
    ]);
  });
});

describe('project file v5 stage outputs (#1676)', () => {
  const outputs = [
    {
      id: 'stage-1', name: 'Left projector', enabled: true,
      corners: [[0.02, 0.03], [0.98, 0], [1, 1], [0, 0.97]] as never,
      colour: { gain: 1.1, gamma: 0.9, blackLevel: 0.02 },
      crop: { x: 0, y: 0, width: 0.6, height: 1 },
      blend: { left: 0, right: 0.4, top: 0, bottom: 0, curve: 2, gamma: 1.8, blackLift: 0.05 },
      mesh: { cols: 3, rows: 3, offsets: [[0, 0], [0, -0.02], [0, 0], [0, 0], [0.01, 0.015], [0, 0], [0, 0], [0, 0.02], [0, 0]] as never },
      pacingMaster: true,
      display: { label: 'DELL U2720Q', left: 1920, top: 0, width: 1920, height: 1080 },
    },
    {
      id: 'wall', name: 'LED wall', enabled: false,
      corners: [[0, 0], [1, 0], [1, 1], [0, 1]] as never,
      colour: { gain: 1, gamma: 1, blackLevel: 0 },
      crop: { x: 0.4, y: 0, width: 0.6, height: 1 },
      blend: { left: 0.4, right: 0, top: 0, bottom: 0, curve: 2, gamma: 2.2, blackLift: 0 },
      pacingMaster: false,
    },
  ];
  const base = { chain: { v: 1 as const, slots: [{ shaderId: 'known-a' }] }, activeSlot: 0, source: { kind: 'none' as const }, createdAt: '2026-12-01T00:00:00.000Z' };

  it('round-trips outputs through export → serialize → parse → apply plan', () => {
    const project = buildProjectFile({ ...base, outputs });
    expect(project.outputs).toEqual(outputs);
    const parsed = parsedProject(serializeProjectFile(project));
    expect(parsed.project.outputs).toEqual(outputs);
    const plan = createProjectApplyPlan(parsed.project, { knownShaderIds: new Set(['known-a']) });
    expect(plan.outputs).toEqual(outputs);
    // The plan owns its copies.
    expect(plan.outputs?.[0]).not.toBe(parsed.project.outputs[0]);
    expect(plan.outputs?.[0]?.corners).not.toBe(parsed.project.outputs[0]?.corners);
  });

  it('matches the published JSON contract', async () => {
    const { default: Ajv } = await import('ajv/dist/2020');
    const schema = (await import('../../contracts/project_file.json')).default;
    const ajv = new Ajv({ strict: false, validateFormats: false, allErrors: true });
    const validate = ajv.compile(schema);
    const project = buildProjectFile({ ...base, outputs });
    expect(validate(JSON.parse(serializeProjectFile(project))), JSON.stringify(validate.errors)).toBe(true);
    // The contract requires `outputs` and bounds an entry.
    const { outputs: _dropped, ...withoutOutputs } = project;
    expect(validate(withoutOutputs)).toBe(false);
    expect(validate({ ...project, outputs: [{ ...outputs[0], extra: 1 }] })).toBe(false);
    expect(validate({ ...project, outputs: [{ ...outputs[0], id: 'Not Valid' }] })).toBe(false);
  });

  it('never carries a calibration pattern or outline into the file', () => {
    const polluted = [{ ...outputs[0]!, testPattern: 'grid', outline: true }] as never;
    const serialized = serializeProjectFile(buildProjectFile({ ...base, outputs: polluted }));
    expect(serialized).not.toMatch(/testPattern|outline/);
  });

  it('loads a file whose outputs are damaged: bad entries are repaired or dropped with warnings', () => {
    const doc = JSON.parse(serializeProjectFile(buildProjectFile({ ...base, outputs })));
    doc.outputs = [
      { ...outputs[0], corners: 'nope', display: { label: 'Unplugged', left: 'a' } },
      { id: 'NOT VALID' },
      outputs[1],
      { ...outputs[1], name: 'duplicate id' },
    ];
    const parsed = parseProjectFile(JSON.stringify(doc));
    expect(parsed.ok).toBe(true);
    if (!parsed.ok) return;
    expect(parsed.project.outputs.map((o) => o.id)).toEqual(['stage-1', 'wall']);
    expect(parsed.project.outputs[0]?.display).toBeUndefined();
    expect(parsed.warnings?.length).toBeGreaterThanOrEqual(3);
    // The rest of the project is untouched.
    expect(parsed.project.chain.slots[0]?.shaderId).toBe('known-a');
  });

  it('an `outputs` value of the wrong type, or a missing one, never blocks the load', () => {
    const doc = JSON.parse(serializeProjectFile(buildProjectFile({ ...base })));
    doc.outputs = { not: 'an array' };
    const bad = parseProjectFile(JSON.stringify(doc));
    expect(bad.ok && bad.project.outputs).toEqual([]);
    expect(bad.ok && bad.warnings?.[0]).toMatch(/must be an array/);
    delete doc.outputs;
    const missing = parseProjectFile(JSON.stringify(doc));
    expect(missing.ok && missing.project.outputs).toEqual([]);
  });

  it('a display that is unknown on this machine is kept in the file (it is only a hint)', () => {
    const project = buildProjectFile({ ...base, outputs: [outputs[0]!] });
    const parsed = parsedProject(serializeProjectFile(project));
    expect(parsed.project.outputs[0]?.display?.label).toBe('DELL U2720Q');
  });
});
