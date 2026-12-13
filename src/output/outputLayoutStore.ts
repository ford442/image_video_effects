/**
 * outputLayoutStore.ts — the session's stage output layout (what `project.outputs[]` saves).
 *
 * Tiny and dependency-light on purpose: the project export / import (main bundle) reads and
 * writes it without loading the stage chunk, and the stage controller (lazy) keeps it in step
 * with the windows it manages.
 *
 *   - Source of truth for a session: this store. It starts from the localStorage cache
 *     (CalibrationStore), so a reload brings the last calibration back, and every change
 *     writes through to the cache.
 *   - A loaded project replaces it (`replaceAll(..., 'project')`): the file wins, and the
 *     cache is rewritten to match. A file that predates v5 says nothing about outputs and
 *     never reaches this store (importProject leaves `plan.outputs` undefined).
 */

import { CalibrationStore } from './calibrationStore';
import { cloneEntry, MAX_OUTPUT_ENTRIES, sanitizeOutputEntries, sanitizeOutputEntry, type OutputLayoutEntry } from './outputLayout';

export type LayoutChangeSource = 'edit' | 'project';
export type LayoutListener = (entries: OutputLayoutEntry[], source: LayoutChangeSource) => void;

/** Where entries are cached between sessions (CalibrationStore, or a stub in tests). */
export interface LayoutCache {
  loadLayoutEntries(): OutputLayoutEntry[];
  saveLayoutEntries(entries: readonly OutputLayoutEntry[]): void;
}

export class OutputLayoutStore {
  private entries: Map<string, OutputLayoutEntry> | null = null;
  private readonly listeners = new Set<LayoutListener>();

  constructor(private readonly cache: LayoutCache | null = null) {}

  private map(): Map<string, OutputLayoutEntry> {
    if (!this.entries) {
      this.entries = new Map();
      for (const e of this.cache?.loadLayoutEntries() ?? []) this.entries.set(e.id, e);
    }
    return this.entries;
  }

  /** Copies, in insertion order. */
  snapshot(): OutputLayoutEntry[] {
    return [...this.map().values()].map(cloneEntry);
  }

  get(id: string): OutputLayoutEntry | null {
    const e = this.map().get(id);
    return e ? cloneEntry(e) : null;
  }

  /** Add or replace one entry. False when it is unusable or the output cap is reached. */
  upsert(entry: OutputLayoutEntry): boolean {
    const clean = sanitizeOutputEntry(entry).entry;
    const map = this.map();
    if (!clean || (!map.has(clean.id) && map.size >= MAX_OUTPUT_ENTRIES)) return false;
    // At most one pacing master: the newest claim wins.
    if (clean.pacingMaster) {
      for (const [id, e] of map) if (id !== clean.id && e.pacingMaster) map.set(id, { ...e, pacingMaster: false });
    }
    map.set(clean.id, clean);
    this.commit('edit');
    return true;
  }

  /** Change one entry in place; false when it does not exist. */
  update(id: string, fn: (entry: OutputLayoutEntry) => OutputLayoutEntry): boolean {
    const cur = this.map().get(id);
    if (!cur) return false;
    return this.upsert({ ...fn(cloneEntry(cur)), id });
  }

  remove(id: string): void {
    if (this.map().delete(id)) this.commit('edit');
  }

  /** A loaded project's outputs replace the session layout (already sanitised by validation). */
  replaceAll(entries: readonly OutputLayoutEntry[], source: LayoutChangeSource = 'project'): void {
    const { entries: clean } = sanitizeOutputEntries(entries);
    this.entries = new Map(clean.map((e) => [e.id, e]));
    this.commit(source);
  }

  subscribe(listener: LayoutListener): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  private commit(source: LayoutChangeSource): void {
    const snap = this.snapshot();
    this.cache?.saveLayoutEntries(snap);
    for (const l of this.listeners) l(snap, source);
  }
}

let singleton: OutputLayoutStore | null = null;

/** The control window's layout store, cached in localStorage. */
export function getOutputLayoutStore(): OutputLayoutStore {
  if (!singleton) singleton = new OutputLayoutStore(new CalibrationStore());
  return singleton;
}

/** Tests only. */
export function resetOutputLayoutStoreForTests(store: OutputLayoutStore | null = null): void {
  singleton = store;
}
