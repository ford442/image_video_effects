#!/usr/bin/env node
/**
 * verify-shader-coordinates.mjs — every catalog id has a coordinate (0-1000) or an explicit
 * null in public/shader_coordinates.json, and the file names nothing outside the catalog.
 */
import fs from 'node:fs';
import { COORDINATES_PATH, readCatalog } from './generate_shader_coordinates.mjs';

const catalog = readCatalog();
const map = JSON.parse(fs.readFileSync(COORDINATES_PATH, 'utf8'));
const errors = [];

for (const id of catalog.keys()) {
  const entry = map[id];
  if (!entry) errors.push(`${id}: no coordinate`);
  else if (entry.coordinate !== null && !(Number.isInteger(entry.coordinate) && entry.coordinate >= 0 && entry.coordinate <= 1000)) {
    errors.push(`${id}: coordinate must be an integer 0-1000 or null, got ${JSON.stringify(entry.coordinate)}`);
  }
}
for (const [id, entry] of Object.entries(map)) {
  if (!catalog.has(id)) errors.push(`${id}: not in the catalog`);
  if ('reason' in entry) errors.push(`${id}: "reason" does not belong in the runtime copy`);
}

if (errors.length) {
  console.error(`Shader coordinates: ${errors.length} problem(s). Run \`node scripts/generate_shader_lists.js\`.`);
  for (const error of errors.slice(0, 30)) console.error(`  ${error}`);
  process.exit(1);
}
console.log(`Shader coordinates cover all ${catalog.size} catalog shaders.`);
