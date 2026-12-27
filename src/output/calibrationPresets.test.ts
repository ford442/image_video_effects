import { CalibrationPresetStore, MAX_PRESETS, parsePresets, presetFilename, PRESETS_KEY, serializePresets } from './calibrationPresets';
import { CalibrationStore, CALIBRATIONS_KEY, LAYOUT_KEY } from './calibrationStore';
import { createMesh, nudgeMeshPoint } from './meshWarp';
import { defaultOutputConfig, nudgeCorner, type OutputConfig } from './outputConfig';
import { defaultOutputEntry, entryToConfig, withConfig, type OutputLayoutEntry } from './outputLayout';
import { StageController, type StageOutputBackend } from './stageController';

function memory() {
  const data = new Map<string, string>();
  return { data, getItem: (k: string) => data.get(k) ?? null, setItem: (k: string, v: string) => { data.set(k, v); } };
}

/** A control window with no real popups; every output's window counts as open. */
function session(storage: ReturnType<typeof memory>) {
  const backend = {
    attachOutput: vi.fn(async () => ({ ok: true })), detachOutput: vi.fn(), setOutputConfig: vi.fn(),
    setOutputSize: vi.fn(), getOutputStatus: () => [],
  } as unknown as StageOutputBackend;
  const win = {
    location: { href: 'http://app.test/', origin: 'http://app.test' },
    open: () => ({ closed: false, postMessage: vi.fn(), focus: vi.fn(), close() { this.closed = true; } }),
    addEventListener: vi.fn(), removeEventListener: vi.fn(),
  } as unknown as Window;
  const controller = new StageController({ win, getBackend: () => backend, store: new CalibrationStore(storage), pollMs: 60_000 });
  return { controller, presets: new CalibrationPresetStore(storage) };
}

/** Awkward fractions on purpose: the round trip has to be exact, not close. */
function tuned(k: number): OutputConfig {
  let config = nudgeCorner(defaultOutputConfig(), k, 1 / 1920 / 3, -7 / 1080);
  config = {
    ...config,
    crop: { x: k * 0.375, y: 0.1, width: 0.625, height: 1 / 3 },
    blend: { ...config.blend, [k === 0 ? 'right' : 'left']: 0.25 / 0.625, curve: 2.3, gamma: 2.05, blackLift: 0.015 },
    colour: { gain: 1.07, gamma: 0.93, blackLevel: 0.01 },
  };
  return { ...config, mesh: nudgeMeshPoint(createMesh(4, 3), 5, 1 / 1920, 11 / 1080) };
}

const entry = (id: string, k = 0): OutputLayoutEntry => withConfig(defaultOutputEntry(id), tuned(k));

describe('rig presets', () => {
  it('save → reload → restore gives back the identical outputConfig of every output', () => {
    const storage = memory();
    const first = session(storage);
    first.controller.open();
    first.controller.open();
    first.controller.setConfig('stage-1', tuned(0));
    first.controller.setConfig('stage-2', tuned(1));
    const before = first.controller.list().map((s) => s.config);
    expect(before).toEqual([tuned(0), tuned(1)]);
    expect(first.presets.save(' Club wall ', first.controller.rig())).toBe(true);
    first.controller.dispose();

    // A new session where only the presets survived, and the outputs start untuned.
    storage.data.delete(LAYOUT_KEY);
    const second = session(storage);
    second.controller.open();
    second.controller.open();
    expect(second.controller.get('stage-1')?.config).toEqual(defaultOutputConfig());
    const preset = second.presets.load('Club wall');
    expect(second.controller.applyRig(preset?.outputs ?? [])).toEqual({ live: ['stage-1', 'stage-2'], parked: [], skipped: [] });
    expect(second.controller.list().map((s) => s.config)).toEqual(before);
    second.controller.dispose();
  });

  it('survives an export and an import on another machine, exactly', () => {
    const here = new CalibrationPresetStore(memory());
    here.save('Club wall', [entry('stage-1'), entry('stage-2', 1)]);
    const there = new CalibrationPresetStore(memory());
    expect(there.importPresets(here.exportPreset('Club wall') ?? '')).toEqual({ added: ['Club wall'], warnings: [] });
    expect(there.load('Club wall')).toEqual(here.load('Club wall'));
    expect(entryToConfig(there.load('Club wall')!.outputs[1]!)).toEqual(tuned(1));
    expect(here.exportPreset('Nowhere')).toBeNull();
  });

  it('never overwrites a rig on import, but does on an explicit save', () => {
    const store = new CalibrationPresetStore(memory());
    store.save('A', [entry('stage-1')]);
    const file = serializePresets([{ name: 'A', outputs: [entry('stage-1', 1)] }]);
    expect(store.importPresets(file).added).toEqual(['A (2)']);
    expect(store.importPresets(file).added).toEqual(['A (3)']);
    expect(store.load('A')?.outputs[0]).toEqual(entry('stage-1'));
    store.save('A', [entry('stage-1', 1)]);
    expect(store.load('A')?.outputs[0]).toEqual(entry('stage-1', 1));
    expect(store.list()).toEqual(['A', 'A (2)', 'A (3)']);
    expect(store.remove('A')).toBe(true);
    expect(store.list()).toEqual(['A (2)', 'A (3)']);
  });

  it('refuses files that are not presets, and repairs what it can', () => {
    const store = new CalibrationPresetStore(memory());
    expect(store.importPresets('{nope').error).toMatch(/JSON/);
    expect(store.importPresets('{"schemaVersion":6,"outputs":[]}').error).toMatch(/not a calibration preset/);
    expect(store.importPresets('{"format":"pixelocity-calibration","version":2,"presets":[]}').error).toMatch(/newer/);
    const parsed = parsePresets(JSON.stringify({
      format: 'pixelocity-calibration', version: 1,
      presets: [{ name: 'ok', outputs: [{ id: 'stage-1', corners: 'bad' }, { id: 'BAD ID' }] }, { outputs: [] }, { name: 'empty', outputs: [] }],
    }));
    if (!parsed.ok) throw new Error(parsed.error);
    expect(parsed.presets).toEqual([{ name: 'ok', outputs: [defaultOutputEntry('stage-1')] }]);
    expect(parsed.warnings).toHaveLength(4);
  });

  it('caps the store and survives blocked storage', () => {
    const storage = memory();
    const store = new CalibrationPresetStore(storage);
    storage.setItem(PRESETS_KEY, serializePresets(Array.from({ length: MAX_PRESETS }, (_, i) => ({ name: `p${i}`, outputs: [entry('stage-1')] }))));
    expect(store.save('one more', [entry('stage-1')])).toBe(false);
    expect(store.save('p3', [entry('stage-1', 1)])).toBe(true);
    expect(store.importPresets(serializePresets([{ name: 'x', outputs: [entry('stage-1')] }])).error).toMatch(/No presets/);
    const blocked = () => { throw new Error('blocked'); };
    const shut = new CalibrationPresetStore({ getItem: blocked, setItem: blocked });
    expect(shut.list()).toEqual([]);
    expect(shut.save('x', [entry('stage-1')])).toBe(false);
    expect(new CalibrationPresetStore(memory()).save('  ', [entry('stage-1')])).toBe(false);
    expect(new CalibrationPresetStore(memory()).save('x', [])).toBe(false);
  });

  it('keeps presets apart from the layout cache and the per-output calibrations', () => {
    const storage = memory();
    new CalibrationPresetStore(storage).save('A', [entry('stage-1')]);
    expect([...storage.data.keys()]).toEqual([PRESETS_KEY]);
    expect(PRESETS_KEY).not.toBe(CALIBRATIONS_KEY);
  });

  it('names the download after the venue', () => {
    expect(presetFilename('Club Wall (2)')).toBe('club-wall-2.calibration.json');
    expect(presetFilename('東京')).toBe('rig.calibration.json');
  });
});

describe('restoring a rig', () => {
  it('keeps an open output\'s test pattern, name and pacing, and leaves other outputs alone', () => {
    const { controller } = session(memory());
    controller.open();
    controller.open();
    controller.rename('stage-1', 'Left');
    controller.setPacingMaster('stage-1', true);
    controller.updateConfig('stage-1', (c) => ({ ...c, testPattern: 'align', outline: true }));
    controller.applyRig([{ ...entry('stage-1'), name: 'Other' }]);
    expect(controller.get('stage-1')).toMatchObject({ name: 'Left', pacingMaster: true });
    expect(controller.get('stage-1')?.config).toEqual({ ...tuned(0), testPattern: 'align', outline: true });
    expect(controller.get('stage-2')?.config).toEqual(defaultOutputConfig());
    controller.dispose();
  });

  it('parks outputs without a window in the layout, on the preset\'s display, ready to reopen', () => {
    const { controller } = session(memory());
    controller.open();
    controller.close('stage-1');
    const display = { label: 'Projector', left: 1920, top: 0, width: 1920, height: 1080 };
    const result = controller.applyRig([{ ...entry('stage-1'), display }, { ...entry('stage-2', 1), pacingMaster: true }]);
    expect(result).toEqual({ live: [], parked: ['stage-1', 'stage-2'], skipped: [] });
    expect(controller.savedOutputs()).toEqual([
      { ...entry('stage-1'), display },
      entry('stage-2', 1),
    ]);
    expect(controller.reopenSaved().opened).toEqual(['stage-1', 'stage-2']);
    expect(controller.get('stage-2')?.config).toEqual(tuned(1));
    controller.dispose();
  });

  it('says which outputs did not fit', () => {
    const { controller } = session(memory());
    controller.applyRig(Array.from({ length: 8 }, (_, i) => defaultOutputEntry(`wall-${i}`)));
    expect(controller.applyRig([entry('stage-1')])).toEqual({ live: [], parked: [], skipped: ['stage-1'] });
    controller.dispose();
  });
});
