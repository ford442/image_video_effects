/**
 * indexedDbSnapshots.ts — session snapshots in IndexedDB. Not localStorage: a snapshot with a
 * recorded set in it can be tens of megabytes.
 *
 * The connection stays open so that a `put` made in `pagehide` issues its request at once; the
 * explicit commit lets it finish after the page is gone.
 */
import type { SessionSnapshot, SnapshotStorage } from './snapshots';

const DB_NAME = 'pixelocity-session';
const STORE = 'snapshots';

function openDb(factory: IDBFactory): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = factory.open(DB_NAME, 1);
    req.onupgradeneeded = () => req.result.createObjectStore(STORE, { keyPath: 'id' });
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error ?? new Error('IndexedDB could not be opened'));
    req.onblocked = () => reject(new Error('IndexedDB is blocked by another tab'));
  });
}

/** Rejects when IndexedDB is missing or refused (some private modes). */
export async function openIndexedDbSnapshots(factory: IDBFactory = indexedDB): Promise<SnapshotStorage> {
  const db = await openDb(factory);
  db.onversionchange = () => db.close();

  const run = <T>(mode: IDBTransactionMode, request: (store: IDBObjectStore) => IDBRequest<T>): Promise<T> =>
    new Promise((resolve, reject) => {
      const tx = db.transaction(STORE, mode);
      const req = request(tx.objectStore(STORE));
      tx.oncomplete = () => resolve(req.result);
      tx.onerror = tx.onabort = () => reject(tx.error ?? req.error ?? new Error('IndexedDB write failed'));
      tx.commit?.();
    });

  return {
    list: () => run('readonly', (s) => s.getAll() as IDBRequest<SessionSnapshot[]>),
    put: async (snapshot) => { await run('readwrite', (s) => s.put(snapshot)); },
    remove: async (id) => { await run('readwrite', (s) => s.delete(id)); },
  };
}
