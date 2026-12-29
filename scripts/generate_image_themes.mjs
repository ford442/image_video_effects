#!/usr/bin/env node
/**
 * generate_image_themes.mjs — public/image_themes.json (gitignored), the prompt lines the AI VJ
 * reads, extracted from the authoring notes in docs/image-suggestions/image_suggestions.md.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const source = fs.readFileSync(path.join(ROOT, 'docs/image-suggestions/image_suggestions.md'), 'utf8');
const themes = [...source.matchAll(/- \*\*Prompt:\*\*\s*"(.*?)"/g)].map((m) => m[1]);
fs.writeFileSync(path.join(ROOT, 'public/image_themes.json'), `${JSON.stringify(themes)}\n`);
console.log(`image themes: ${themes.length} prompts → public/image_themes.json`);
