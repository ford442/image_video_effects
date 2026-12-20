import { renderHook } from '@testing-library/react';
import { useProjectFile, type UseProjectFileOptions } from './useProjectFile';
import { defaultOutputEntry } from '../output/outputLayout';
import { OutputLayoutStore, resetOutputLayoutStoreForTests } from '../output/outputLayoutStore';
import { parseProjectFile } from '../services/project';

function options(): UseProjectFileOptions {
  return {
    modes: [], slotParams: [], activeSlot: 0, inputSource: 'webcam', imageManifest: [], selectedVideo: '', videoList: [],
    renderQualityMode: 'balanced', bindings: [], timeline: null, recorderState: 'idle', availableModes: [],
    applySharedChain: vi.fn(), setActiveSlot: vi.fn(), setInputSource: vi.fn(), setSelectedVideo: vi.fn(),
    loadImage: vi.fn(async () => undefined), setBindings: vi.fn(), setTimeline: vi.fn(),
  };
}

describe('useProjectFile: stage outputs (#1676)', () => {
  let layout: OutputLayoutStore;
  beforeEach(() => {
    layout = new OutputLayoutStore(null);
    resetOutputLayoutStoreForTests(layout);
  });
  afterEach(() => resetOutputLayoutStoreForTests(null));

  it('exports the session layout and a fresh session imports it (the file wins over what it had)', async () => {
    layout.upsert({ ...defaultOutputEntry('stage-1', 'Left'), colour: { gain: 1.3, gamma: 1, blackLevel: 0 } });
    const { result } = renderHook(() => useProjectFile(options()));
    const { contents } = result.current.exportProject();
    const parsed = parseProjectFile(contents);
    expect(parsed.ok && parsed.project.outputs.map((o) => o.name)).toEqual(['Left']);

    // Another machine / session: a different local calibration is replaced.
    const other = new OutputLayoutStore(null);
    other.upsert(defaultOutputEntry('stage-7', 'Local'));
    resetOutputLayoutStoreForTests(other);
    const imported = await renderHook(() => useProjectFile(options())).result.current.importProject(contents);
    expect(imported.ok).toBe(true);
    expect(other.snapshot().map((e) => [e.id, e.name, e.colour.gain])).toEqual([['stage-1', 'Left', 1.3]]);
  });

  it('a v4 file (no word on outputs) leaves the session layout alone and says it was upgraded', async () => {
    layout.upsert(defaultOutputEntry('stage-1', 'Calibrated last night'));
    const { result } = renderHook(() => useProjectFile(options()));
    const v5 = JSON.parse(result.current.exportProject().contents);
    const { outputs: _outputs, ...v4 } = v5;
    const outcome = await result.current.importProject(JSON.stringify({ ...v4, schemaVersion: 4 }));
    expect(outcome.ok).toBe(true);
    expect(outcome.warnings[0]).toBe('Upgraded project schema v4 to v6');
    expect(layout.snapshot().map((e) => e.name)).toEqual(['Calibrated last night']);
  });

  it('a v5 file still replaces the session layout after the v6 bump', async () => {
    layout.upsert(defaultOutputEntry('stage-1', 'From the file'));
    const { result } = renderHook(() => useProjectFile(options()));
    const doc = JSON.parse(result.current.exportProject().contents);
    layout.replaceAll([defaultOutputEntry('stage-7', 'Local')]);
    const outcome = await result.current.importProject(JSON.stringify({ ...doc, schemaVersion: 5 }));
    expect(outcome.warnings[0]).toBe('Upgraded project schema v5 to v6');
    expect(layout.snapshot().map((e) => e.name)).toEqual(['From the file']);
  });

  it('surfaces warnings for damaged outputs without failing the import', async () => {
    const { result } = renderHook(() => useProjectFile(options()));
    const doc = JSON.parse(result.current.exportProject().contents);
    doc.outputs = [{ id: 'stage-1', corners: 'broken' }, { name: 'no id' }];
    const outcome = await result.current.importProject(JSON.stringify(doc));
    expect(outcome.ok).toBe(true);
    expect(outcome.warnings.join('\n')).toMatch(/outputs\[0\]\.corners/);
    expect(outcome.warnings.join('\n')).toMatch(/outputs\[1\]\.id/);
    expect(layout.snapshot().map((e) => e.id)).toEqual(['stage-1']);
  });
});
