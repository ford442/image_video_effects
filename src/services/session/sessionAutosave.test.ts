import { CHECKPOINT_MS, contentKey, MAX_WAIT_MS, QUIET_MS, SessionAutosave, workKey, type AutosaveStatus } from './sessionAutosave';
import { chooseRestore, MAX_SNAPSHOTS, newestFirst, type SessionSnapshot, type SnapshotStorage } from './snapshots';
import { buildProjectFile, parseProjectFile, serializeProjectFile, type ProjectSource } from '../project';

function memoryStorage() {
  const map = new Map<string, SessionSnapshot>();
  const storage: SnapshotStorage & { puts: number; failNext: boolean } = {
    puts: 0,
    failNext: false,
    list: async () => [...map.values()],
    put: async (s) => {
      if (storage.failNext) { storage.failNext = false; throw new Error('QuotaExceededError'); }
      storage.puts += 1;
      map.set(s.id, s);
    },
    remove: async (id) => { map.delete(id); },
  };
  return storage;
}

const project = (p1: number, source: ProjectSource = { kind: 'image', ref: 'https://x.test/a.jpg' }) =>
  serializeProjectFile(buildProjectFile({
    chain: { v: 1, slots: [{ shaderId: 'liquid', params: { zoomParam1: p1 } }] },
    activeSlot: 0,
    source,
  }));

function setup(overrides: { settled?: () => boolean } = {}) {
  const storage = memoryStorage();
  const state = { contents: project(0.1) as string | null, statuses: [] as AutosaveStatus[] };
  const exportContents = vi.fn(() => state.contents);
  const autosave = new SessionAutosave({
    storage, sessionId: 'now', exportContents,
    isSettled: overrides.settled ?? (() => true),
    onStatus: (s) => state.statuses.push(s),
  });
  const change = (contents: string) => { state.contents = contents; autosave.markDirty(); };
  return { storage, state, autosave, change, exportContents };
}

describe('SessionAutosave (#1990)', () => {
  beforeEach(() => { vi.useFakeTimers(); });
  afterEach(() => { vi.useRealTimers(); });

  it('writes once after changes pause', async () => {
    const { storage, change } = setup();
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(QUIET_MS - 100);
    change(project(0.3));
    await vi.advanceTimersByTimeAsync(QUIET_MS - 100);
    expect(storage.puts).toBe(0);
    await vi.advanceTimersByTimeAsync(200);
    expect(storage.puts).toBe(1);
    expect(contentKey((await storage.list())[0]?.contents ?? '')).toBe(contentKey(project(0.3)));
  });

  it('does not wait forever while changes keep coming', async () => {
    const { storage, change } = setup();
    for (let t = 0; t <= MAX_WAIT_MS; t += 500) {
      change(project(t / 100_000));
      await vi.advanceTimersByTimeAsync(500);
    }
    expect(storage.puts).toBe(1);
  });

  it('writes nothing when only the export timestamps differ', async () => {
    const { storage, change } = setup();
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    await vi.advanceTimersByTimeAsync(1000);
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(MAX_WAIT_MS);
    expect(storage.puts).toBe(1);
  });

  it('saves nothing for a session that only booted, whatever image it picked', async () => {
    let settled = false;
    const { storage, change } = setup({ settled: () => settled });
    change(project(0.1, { kind: 'none' }));
    await vi.advanceTimersByTimeAsync(MAX_WAIT_MS);
    change(project(0.5));
    await vi.advanceTimersByTimeAsync(MAX_WAIT_MS);
    settled = true;
    change(project(0.5, { kind: 'image', ref: 'https://x.test/random.jpg' }));
    await vi.advanceTimersByTimeAsync(MAX_WAIT_MS);
    expect(storage.puts).toBe(0);
    change(project(0.6));
    await vi.advanceTimersByTimeAsync(MAX_WAIT_MS);
    expect(storage.puts).toBe(1);
  });

  it('saves a change made right after boot, but not boot itself', async () => {
    const { storage, autosave, change } = setup();
    autosave.begin(null);
    autosave.close();
    expect(storage.puts).toBe(0);
    change(project(0.6));
    autosave.close(); // before the debounce
    expect(storage.puts).toBe(1);
  });

  it('saves a change made before autosave had loaded', async () => {
    const { storage, state, autosave } = setup();
    state.contents = project(0.6);
    autosave.begin(project(0.1));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    expect(storage.puts).toBe(1);
  });

  it('updates its snapshot in place, starts a new one every few minutes, and keeps three', async () => {
    const { storage, change } = setup();
    for (let i = 0; i < 6; i++) {
      change(project(i / 10));
      await vi.advanceTimersByTimeAsync(QUIET_MS);
      change(project(i / 10 + 0.05));
      await vi.advanceTimersByTimeAsync(CHECKPOINT_MS);
    }
    const kept = newestFirst(await storage.list());
    expect(kept).toHaveLength(MAX_SNAPSHOTS);
    expect(kept.map((s) => s.id)).toEqual(['now:5', 'now:4', 'now:3']);
    expect(kept[0]?.contents).toContain('"zoomParam1": 0.55');
  });

  it('is clean only while the session matches the exported project', async () => {
    const { storage, change, autosave } = setup();
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    await autosave.markExported();
    expect((await storage.list())[0]?.clean).toBe(true);
    change(project(0.3));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    expect((await storage.list())[0]?.clean).toBe(false);
  });

  it('close() issues the write before returning', () => {
    const { storage, change, autosave } = setup();
    change(project(0.2));
    const put = vi.spyOn(storage, 'put');
    autosave.close();
    expect(put).toHaveBeenCalledWith(expect.objectContaining({ closedAt: expect.any(Number) }));
  });

  it('writes nothing while a restore is on probation, then carries on in a new snapshot', async () => {
    const { storage, change, autosave } = setup();
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    autosave.pause();
    change(project(0.9));
    await vi.advanceTimersByTimeAsync(MAX_WAIT_MS);
    autosave.close();
    expect(storage.puts).toBe(1);
    autosave.resume();
    await vi.advanceTimersByTimeAsync(0);
    const kept = await storage.list();
    expect(kept.map((s) => s.id).sort()).toEqual(['now:0', 'now:1']);
    expect(kept.find((s) => s.id === 'now:0')?.contents).toContain('"zoomParam1": 0.2');
  });

  it('reports a failed write and tries again on the next change', async () => {
    const { storage, state, change } = setup();
    storage.failNext = true;
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    expect(state.statuses.at(-1)?.error).toMatch(/Quota/);
    change(project(0.2));
    await vi.advanceTimersByTimeAsync(QUIET_MS);
    expect(state.statuses.at(-1)).toMatchObject({ error: null, lastSavedAt: expect.any(Number) });
  });

  it('contentKey sees a new image, workKey does not; both see a new video', () => {
    const [a, b] = ['a', 'b'].map((n) => project(0.1, { kind: 'image', ref: `https://x.test/${n}}.jpg` })) as [string, string];
    expect(contentKey(a)).not.toBe(contentKey(b));
    const video = (n: string) => workKey(project(0.1, { kind: 'video', ref: `https://x.test/${n}.mp4` }));
    expect(video('a')).not.toBe(video('b'));
    expect(workKey(project(0.1, { kind: 'none' }))).toBe(workKey(project(0.1)));
  });
});

describe('chooseRestore', () => {
  const snap = (id: string, savedAt: number, patch: Partial<SessionSnapshot> = {}): SessionSnapshot => ({
    id, sessionId: id, startedAt: savedAt, savedAt, contents: project(0.1), clean: false, ...patch,
  });
  const choose = (snapshots: SessionSnapshot[], alive: string[] = []) =>
    chooseRestore(snapshots, { sessionId: 'now', aliveSessions: new Set(alive), isValid: (c) => parseProjectFile(c).ok });

  it('offers the newest snapshot of a session that did not end cleanly', () => {
    expect(choose([snap('a', 1), snap('b', 2)]).offer?.id).toBe('b');
    expect(choose([]).offer).toBeNull();
  });

  it('offers nothing after a clean end, or once the last session was handled', () => {
    expect(choose([snap('a', 1), snap('b', 2, { clean: true })]).offer).toBeNull();
    expect(choose([snap('a', 1), snap('b', 2, { handled: true })]).offer).toBeNull();
  });

  it('ignores this session and those still open in another tab', () => {
    expect(choose([snap('a', 1), snap('now', 3), snap('b', 2)], ['b']).offer?.id).toBe('a');
  });

  it('passes over a snapshot whose restore never finished', () => {
    const choice = choose([snap('a', 1), snap('b', 2, { restoringBy: 'x' })]);
    expect(choice).toMatchObject({ offer: { id: 'a' }, skippedCrash: true });
    expect(choose([snap('b', 2, { restoringBy: 'x' })])).toMatchObject({ offer: null, skippedCrash: true });
    // ... unless another tab is in the middle of restoring it.
    expect(choose([snap('b', 2, { restoringBy: 'x' })], ['x'])).toMatchObject({ offer: null, skippedCrash: false });
  });

  it('rejects a corrupt snapshot through the project validator and falls back to an older one', () => {
    const choice = choose([
      snap('a', 1),
      snap('b', 2, { contents: project(0.1).replace('"activeSlot": 0', '"activeSlot": 99') }),
      snap('c', 3, { contents: '{"schemaVersion": 6, "chain"' }),
    ]);
    expect(choice.offer?.id).toBe('a');
    expect(choice.corrupt.map((s) => s.id)).toEqual(['c', 'b']);
  });
});
