#!/usr/bin/env node
/**
 * generate_shader_coordinates.mjs — public/shader_coordinates.json, the only copy of the
 * 0-1000 coordinate map used by number-key navigation and the coordinate browser.
 *
 * Runs at the end of generate_shader_lists.js (so `npm run gen`, CI and the regenerate workflow
 * all get it). The catalog is public/shader-lists/*.json. A valid coordinate already in the
 * file is kept (they are curated; edit it there by hand, or set it to null for "no coordinate"); a new
 * shader gets one from its category and keywords. Ids that left the catalog are dropped.
 *
 * Bot-owned (scripts/lib/botOwnedFiles.mjs): pull requests do not commit it.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const COORDINATES_PATH = path.join(ROOT, 'public', 'shader_coordinates.json');
const LISTS_DIR = path.join(ROOT, 'public', 'shader-lists');

// 0-100 ambient/liquid, 100-250 organic, 250-400 interactive, 400-550 artistic,
// 550-700 visual effects, 700-850 retro/digital, 850-1000 extreme distortion.
const CATEGORY_BASE = {
  'liquid-effects': 50,
  generative: 150,
  simulation: 200,
  'lighting-effects': 250,
  'interactive-mouse': 300,
  artistic: 450,
  image: 500,
  'visual-effects': 600,
  geometric: 750,
  'retro-glitch': 780,
  distortion: 900,
};

const KEYWORDS = {
  fast: 50, rapid: 60, chaos: 70, glitch: 40, noise: 30, shake: 40, pulse: 20,
  slow: -30, ambient: -40, gentle: -25, calm: -30, smooth: -20, flow: -10,
  warp: 40, lens: 35, 'black-hole': 80, gravitational: 70, bend: 30, twist: 25, vortex: 40,
  swirl: 20, ripple: 15, displace: 20,
  crt: 20, vhs: 25, pixel: 15, mosaic: 10, ascii: 10, dither: 15, bayer: 15, oil: -20,
  watercolor: -25, charcoal: -15, paint: -10, ink: -5,
};

/** FNV-1a: a stable per-id spread of -10..9 around the category position. */
function spread(id) {
  let hash = 0x811c9dc5;
  for (let i = 0; i < id.length; i++) hash = Math.imul(hash ^ id.charCodeAt(i), 0x01000193) >>> 0;
  return (hash % 20) - 10;
}

export function assignCoordinate(shader, category) {
  const features = shader.features ?? [];
  const text = [shader.id, shader.name, shader.description, ...(shader.tags ?? []), ...features]
    .join(' ')
    .toLowerCase();
  let coordinate = CATEGORY_BASE[category] ?? 500;
  for (const [keyword, adjustment] of Object.entries(KEYWORDS)) {
    if (text.includes(keyword)) coordinate += adjustment;
  }
  if (category === 'generative' || features.includes('generative')) {
    if (/deep|abyss|ocean|space|cosmic/.test(text)) coordinate -= 50;
    else if (/particles|swarm|flock/.test(text)) coordinate += 30;
  }
  if (features.includes('depth-aware')) coordinate += 10;
  return Math.max(0, Math.min(1000, coordinate + spread(shader.id)));
}

/** id → { shader, category } for every catalog entry. */
export function readCatalog(listsDir = LISTS_DIR) {
  const catalog = new Map();
  for (const file of fs.readdirSync(listsDir).filter((f) => f.endsWith('.json')).sort()) {
    for (const shader of JSON.parse(fs.readFileSync(path.join(listsDir, file), 'utf8'))) {
      if (shader?.id) catalog.set(shader.id, { shader, category: path.basename(file, '.json') });
    }
  }
  return catalog;
}

export function buildCoordinates(catalog, previous = {}) {
  // Kept ids stay in file order so that, among equal coordinates, a number key still picks the
  // same shader; new ids follow them.
  const kept = Object.keys(previous).filter((id) => catalog.has(id));
  const added = [...catalog.keys()].filter((id) => !(id in previous)).sort();
  const entries = [...kept, ...added].map((id) => {
    const { shader, category } = catalog.get(id);
    let old = previous[id]?.coordinate;
    // Typing only reaches 0-1000, so anything else is reassigned.
    if (typeof old === 'number' && !(Number.isInteger(old) && old >= 0 && old <= 1000)) old = undefined;
    return [
      id,
      {
        coordinate: old === undefined ? assignCoordinate(shader, category) : old,
        name: shader.name ?? id,
        category,
        features: shader.features ?? [],
        tags: shader.tags ?? [],
      },
    ];
  });
  entries.sort((a, b) => (a[1].coordinate ?? Infinity) - (b[1].coordinate ?? Infinity));
  return Object.fromEntries(entries);
}

/** One line per shader: small to ship, readable in a diff. */
export function serializeCoordinates(map) {
  const lines = Object.entries(map).map(([id, data]) => `${JSON.stringify(id)}:${JSON.stringify(data)}`);
  return `{\n${lines.join(',\n')}\n}\n`;
}

function main() {
  const previous = fs.existsSync(COORDINATES_PATH)
    ? JSON.parse(fs.readFileSync(COORDINATES_PATH, 'utf8'))
    : {};
  const map = buildCoordinates(readCatalog(), previous);
  fs.writeFileSync(COORDINATES_PATH, serializeCoordinates(map));
  console.log(`shader coordinates: ${Object.keys(map).length} shaders → public/shader_coordinates.json`);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
