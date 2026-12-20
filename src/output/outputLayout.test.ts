import { MAX_OUTPUTS } from '../renderer/webgpu/outputs';
import {
  cloneEntry,
  defaultOutputEntry,
  entryToConfig,
  MAX_OUTPUT_ENTRIES,
  matchDisplay,
  sanitizeOutputEntries,
  sanitizeOutputEntry,
  withConfig,
} from './outputLayout';
import { defaultOutputConfig } from './outputConfig';

const good = {
  id: 'stage-1',
  name: 'Left projector',
  enabled: true,
  corners: [[0.02, 0.03], [0.98, 0.0], [1.0, 1.0], [0.0, 0.97]],
  colour: { gain: 1.1, gamma: 0.9, blackLevel: 0.02 },
  crop: { x: 0, y: 0, width: 0.6, height: 1 },
  blend: { left: 0, right: 0.3, top: 0, bottom: 0, curve: 2, gamma: 2.2, blackLift: 0 },
  pacingMaster: false,
  display: { label: 'DELL U2720Q', left: 1920, top: 0, width: 1920, height: 1080 },
};

describe('output layout entries', () => {
  it('keeps its output cap in step with the renderer', () => {
    expect(MAX_OUTPUT_ENTRIES).toBe(MAX_OUTPUTS);
  });

  it('accepts a full entry unchanged and defaults a minimal one', () => {
    expect(sanitizeOutputEntry(good)).toEqual({ entry: good, warnings: [] });
    const minimal = sanitizeOutputEntry({ id: 'wall-a' });
    expect(minimal.warnings).toEqual([]);
    expect(minimal.entry).toEqual(defaultOutputEntry('wall-a'));
  });

  it('repairs bad fields per output and warns, instead of dropping the entry', () => {
    const r = sanitizeOutputEntry({ ...good, name: 7, enabled: 'yes', corners: [[0, 0]], colour: { gain: 'bright' }, display: { left: 'x' } }, 'project.outputs[2]');
    expect(r.entry).toMatchObject({
      id: 'stage-1',
      name: 'stage-1',
      enabled: true,
      corners: defaultOutputConfig().corners,
      colour: { gain: 1, gamma: 1, blackLevel: 0 },
    });
    expect(r.entry?.display).toBeUndefined();
    expect(r.warnings.join('\n')).toMatch(/outputs\[2\]\.name/);
    expect(r.warnings.join('\n')).toMatch(/\.enabled/);
    expect(r.warnings.join('\n')).toMatch(/\.corners/);
    expect(r.warnings.join('\n')).toMatch(/\.colour/);
    expect(r.warnings.join('\n')).toMatch(/\.display/);
  });

  it('clamps off-range corners and colour like a live edit would', () => {
    const r = sanitizeOutputEntry({ id: 'a', corners: [[-50, 0], [1, 0], [1, 9], [0, 1]], colour: { gain: 99, gamma: 0, blackLevel: 3 } });
    expect(r.entry?.corners[0]?.[0]).toBe(-2);
    expect(r.entry?.corners[2]?.[1]).toBe(3);
    expect(r.entry?.colour).toEqual({ gain: 4, gamma: 0.2, blackLevel: 0.5 });
  });

  it('drops only an entry with no usable id', () => {
    expect(sanitizeOutputEntry({ name: 'x' }).entry).toBeNull();
    expect(sanitizeOutputEntry({ id: 'Bad Id!' }).entry).toBeNull();
    expect(sanitizeOutputEntry(null).entry).toBeNull();
    expect(sanitizeOutputEntry(null).warnings[0]).toMatch(/dropped/);
  });

  it('never throws on a whole outputs value and degrades per entry', () => {
    expect(sanitizeOutputEntries(undefined)).toEqual({ entries: [], warnings: [] });
    expect(sanitizeOutputEntries('nope').entries).toEqual([]);
    expect(sanitizeOutputEntries('nope').warnings[0]).toMatch(/must be an array/);
    const r = sanitizeOutputEntries([good, { id: 'stage-1', name: 'dup' }, 5, { id: 'stage-2', corners: 'x' }]);
    expect(r.entries.map((e) => e.id)).toEqual(['stage-1', 'stage-2']);
    expect(r.warnings.some((w) => /duplicate/.test(w))).toBe(true);
    expect(r.warnings.some((w) => /outputs\[2\]/.test(w))).toBe(true);
  });

  it('caps the list and keeps one pacing master (the first)', () => {
    const many = Array.from({ length: 12 }, (_, i) => ({ id: `s-${i}`, pacingMaster: i === 1 || i === 3 }));
    const r = sanitizeOutputEntries(many);
    expect(r.entries).toHaveLength(MAX_OUTPUT_ENTRIES);
    expect(r.entries.filter((e) => e.pacingMaster).map((e) => e.id)).toEqual(['s-1']);
    expect(r.warnings.some((w) => /second pacing master/.test(w))).toBe(true);
    expect(r.warnings.some((w) => /limit/.test(w))).toBe(true);
  });

  it('turns an entry into a clean renderer config and back (no pattern, no outline)', () => {
    const entry = sanitizeOutputEntry(good).entry!;
    const config = entryToConfig(entry);
    expect(config).toMatchObject({ testPattern: 'none', outline: false, corners: entry.corners, colour: entry.colour });
    const back = withConfig(entry, { ...config, testPattern: 'grid', outline: true });
    expect(back).toEqual(entry);
    const copy = cloneEntry(entry);
    expect(copy).toEqual(entry);
    expect(copy.corners).not.toBe(entry.corners);
    expect(copy.display).not.toBe(entry.display);
  });
});

describe('matchDisplay', () => {
  const screens = [
    { label: 'Built-in', left: 0, top: 0, width: 1440, height: 900 },
    { label: 'DELL U2720Q', left: 1440, top: 0, width: 1920, height: 1080 },
    { label: '', left: 3360, top: 0, width: 1920, height: 1080 },
  ];
  it('matches by label, then by geometry, and otherwise degrades to null', () => {
    expect(matchDisplay({ label: 'DELL U2720Q', left: 9, top: 9, width: 1, height: 1 }, screens)).toBe(screens[1]);
    expect(matchDisplay({ label: '', left: 3360, top: 0, width: 1920, height: 1080 }, screens)).toBe(screens[2]);
    expect(matchDisplay({ label: 'Gone', left: 5, top: 5, width: 800, height: 600 }, screens)).toBeNull();
    expect(matchDisplay({ label: 'DELL U2720Q', left: 0, top: 0, width: 1, height: 1 }, null)).toBeNull();
    expect(matchDisplay(undefined, screens)).toBeNull();
  });
  it('uses geometry to break a label tie (two identical monitors)', () => {
    const twin = [
      { label: 'LED', left: 0, top: 0, width: 1920, height: 1080 },
      { label: 'LED', left: 1920, top: 0, width: 1920, height: 1080 },
    ];
    expect(matchDisplay({ label: 'LED', left: 1920, top: 0, width: 1920, height: 1080 }, twin)).toBe(twin[1]);
    expect(matchDisplay({ label: 'LED', left: 777, top: 0, width: 1920, height: 1080 }, twin)).toBeNull();
  });
});

describe('output mapping fields (v6)', () => {
  const base = { id: 'stage-1' };

  it('fills defaults silently when a field is absent', () => {
    const { entry, warnings } = sanitizeOutputEntry(base);
    expect(entry?.crop).toEqual({ x: 0, y: 0, width: 1, height: 1 });
    expect(warnings).toEqual([]);
  });

  it('keeps a good crop without a warning', () => {
    const crop = { x: 0.4, y: 0, width: 0.6, height: 1 };
    const { entry, warnings } = sanitizeOutputEntry({ ...base, crop });
    expect(entry?.crop).toEqual(crop);
    expect(warnings).toEqual([]);
  });

  it.each([['a string', 'left half'], ['out of range', { x: 0.5, width: 2 }], ['not numbers', { x: '0.5' }]])(
    'repairs a crop that is %s and says so', (_label, crop) => {
      const { entry, warnings } = sanitizeOutputEntry({ ...base, crop }, 'project.outputs[0]');
      expect(entry).not.toBeNull();
      expect(warnings.join()).toMatch(/project\.outputs\[0\]\.crop/);
    });

  it('keeps a partial blend silently and repairs a bad one with a warning', () => {
    const partial = sanitizeOutputEntry({ ...base, blend: { right: 0.25 } });
    expect(partial.entry?.blend).toMatchObject({ right: 0.25, left: 0, curve: 2 });
    expect(partial.warnings).toEqual([]);
    for (const blend of [true, { right: 3 }, { curve: 'soft' }]) {
      const bad = sanitizeOutputEntry({ ...base, blend }, 'project.outputs[0]');
      expect(bad.entry).not.toBeNull();
      expect(bad.warnings.join()).toMatch(/project\.outputs\[0\]\.blend/);
    }
  });

  it('keeps a good mesh, repairs bad points and ignores an unusable grid, each with a warning', () => {
    const mesh = { cols: 3, rows: 3, offsets: Array.from({ length: 9 }, (_, i) => [i * 0.01, 0]) };
    const good = sanitizeOutputEntry({ ...base, mesh });
    expect(good.entry?.mesh).toEqual(mesh);
    expect(good.warnings).toEqual([]);
    const points = sanitizeOutputEntry({ ...base, mesh: { ...mesh, offsets: [['x', 0], ...mesh.offsets.slice(1)] } }, 'project.outputs[0]');
    expect(points.entry?.mesh?.offsets[0]).toEqual([0, 0]);
    expect(points.warnings.join()).toMatch(/outputs\[0\]\.mesh has offsets/);
    for (const bad of [{ cols: 12, rows: 3, offsets: [] }, { ...mesh, offsets: [] }, 'mesh']) {
      const r = sanitizeOutputEntry({ ...base, mesh: bad }, 'project.outputs[0]');
      expect(r.entry).not.toBeNull();
      expect(r.entry).not.toHaveProperty('mesh');
      expect(r.warnings.join()).toMatch(/outputs\[0\]\.mesh is not/);
    }
  });

  it('copies the mesh, and a config without one removes it', () => {
    const entry = { ...defaultOutputEntry('stage-1'), mesh: { cols: 3, rows: 3, offsets: Array.from({ length: 9 }, () => [0.1, 0] as [number, number]) } };
    const copy = cloneEntry(entry);
    expect(copy.mesh).toEqual(entry.mesh);
    expect(copy.mesh?.offsets[0]).not.toBe(entry.mesh.offsets[0]);
    expect(entryToConfig(entry).mesh).toEqual(entry.mesh);
    expect(withConfig(entry, entryToConfig(defaultOutputEntry('stage-1')))).not.toHaveProperty('mesh');
  });
});
