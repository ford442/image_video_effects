/**
 * node --test scripts/build-shader-search-index.test.mjs
 * The search index is committed, so its text must depend on the catalog alone. No model here.
 */
import { it } from 'node:test';
import assert from 'node:assert/strict';
import { serializeIndex } from './build-shader-search-index.mjs';

const entry = (id) => ({ id, name: id, category: 'c', tags: [], description: 'a "quoted"\nline', hash: 'h', embedding: 'AA==' });
const head = { version: 1, model: 'm', count: 3, mean: 'AAAA' };

it('is the same text whatever order the entries come in', () => {
  const a = serializeIndex({ ...head, entries: ['b', 'a-1', 'B'].map(entry) });
  const b = serializeIndex({ ...head, entries: ['B', 'b', 'a-1'].map(entry) });
  assert.equal(a, b);
});

it('is valid JSON with one entry per line, sorted by code unit', () => {
  const text = serializeIndex({ ...head, entries: ['b', 'a-1', 'B'].map(entry) });
  const parsed = JSON.parse(text);
  assert.deepEqual(parsed, { ...head, entries: ['B', 'a-1', 'b'].map(entry) });
  assert.equal(text.trimEnd().split('\n').length, 3 + 2);
});
