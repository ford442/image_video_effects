import { CalibrationStore, LAYOUT_KEY } from './calibrationStore';
import { defaultOutputEntry } from './outputLayout';
import { OutputLayoutStore } from './outputLayoutStore';

function memory(initial: Record<string, string> = {}) {
  const data = new Map(Object.entries(initial));
  const cache = new CalibrationStore({ getItem: (k) => data.get(k) ?? null, setItem: (k, v) => { data.set(k, v); } });
  return { data, cache };
}
const cached = (data: Map<string, string>) => JSON.parse(data.get(LAYOUT_KEY) ?? '{}') as Record<string, Record<string, unknown>>;

describe('OutputLayoutStore', () => {
  it('starts from the localStorage cache, including an old record that only had a config', () => {
    const { cache } = memory({
      [LAYOUT_KEY]: JSON.stringify({
        'stage-1': { corners: [[0.1, 0], [1, 0], [1, 1], [0, 1]], testPattern: 'grid', outline: true, colour: { gain: 1.2, gamma: 1, blackLevel: 0 } },
        'stage-2': { name: 'Wall', enabled: false, corners: [[0, 0], [1, 0], [1, 1], [0, 1]], display: { label: 'LED', left: 0, top: 0, width: 1920, height: 1080 } },
        'bad id': { corners: 3 },
      }),
    });
    const store = new OutputLayoutStore(cache);
    const [a, b, ...rest] = store.snapshot();
    expect(rest).toEqual([]);
    expect(a).toMatchObject({ id: 'stage-1', name: 'stage-1', enabled: true, pacingMaster: false });
    expect(a?.corners[0]?.[0]).toBeCloseTo(0.1);
    expect(a?.colour.gain).toBeCloseTo(1.2);
    expect(b).toMatchObject({ id: 'stage-2', name: 'Wall', enabled: false, display: { label: 'LED' } });
  });

  it('writes every change through to the cache and notifies', () => {
    const { cache, data } = memory();
    const store = new OutputLayoutStore(cache);
    const seen: string[] = [];
    store.subscribe((e, source) => seen.push(`${source}:${e.map((x) => x.id).join(',')}`));
    store.upsert({ ...defaultOutputEntry('stage-1', 'Left'), enabled: false });
    store.update('stage-1', (e) => ({ ...e, corners: [[0.05, 0], [1, 0], [1, 1], [0, 1]] }));
    expect(cached(data)['stage-1']).toMatchObject({ name: 'Left', enabled: false, pacingMaster: false });
    expect(store.get('stage-1')?.corners[0]?.[0]).toBe(0.05);
    store.remove('stage-1');
    expect(cached(data)).toEqual({});
    expect(seen).toEqual(['edit:stage-1', 'edit:stage-1', 'edit:']);
  });

  it('a loaded project replaces the session layout and the cache: the file wins', () => {
    const { cache, data } = memory();
    const store = new OutputLayoutStore(cache);
    store.upsert(defaultOutputEntry('stage-1'));
    store.upsert(defaultOutputEntry('stage-2'));
    const seen: string[] = [];
    store.subscribe((_e, source) => seen.push(source));
    store.replaceAll([{ ...defaultOutputEntry('stage-9', 'From file'), colour: { gain: 2, gamma: 1, blackLevel: 0 } }], 'project');
    expect(store.snapshot().map((e) => e.id)).toEqual(['stage-9']);
    expect(Object.keys(cached(data))).toEqual(['stage-9']);
    expect(seen).toEqual(['project']);
  });

  it('keeps one pacing master: the newest claim wins', () => {
    const store = new OutputLayoutStore(null);
    store.upsert({ ...defaultOutputEntry('a'), pacingMaster: true });
    store.upsert({ ...defaultOutputEntry('b'), pacingMaster: true });
    expect(store.snapshot().map((e) => [e.id, e.pacingMaster])).toEqual([['a', false], ['b', true]]);
  });

  it('refuses a ninth output and an entry with a bad id; storage failures are harmless', () => {
    const store = new OutputLayoutStore(new CalibrationStore({ getItem: () => { throw new Error('blocked'); }, setItem: () => { throw new Error('full'); } }));
    for (let i = 0; i < 8; i++) expect(store.upsert(defaultOutputEntry(`s-${i}`))).toBe(true);
    expect(store.upsert(defaultOutputEntry('s-8'))).toBe(false);
    expect(store.upsert(defaultOutputEntry('s-3', 'renamed'))).toBe(true);
    expect(store.upsert({ ...defaultOutputEntry('x'), id: 'Bad Id' })).toBe(false);
    expect(store.snapshot()).toHaveLength(8);
  });

  it('hands out copies', () => {
    const store = new OutputLayoutStore(null);
    store.upsert(defaultOutputEntry('a'));
    const snap = store.snapshot();
    snap[0]!.name = 'mutated';
    expect(store.get('a')?.name).toBe('a');
  });
});
