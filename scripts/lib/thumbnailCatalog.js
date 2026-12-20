/**
 * The shader catalog as the thumbnail tools see it: every entry of public/shader-lists/*.json,
 * deduplicated by id. Shared by generate-shader-thumbnails.js and thumbs-coverage-snapshot.js
 * (the snapshot must not load Playwright).
 */
const fs = require('fs');
const path = require('path');

const LISTS_DIR = path.join(__dirname, '..', '..', 'public', 'shader-lists');

/**
 * Most list entries carry no `category`; the list they live in is their
 * category. Without this, image effects were captured with a cleared input.
 */
function withListCategory(entry, listName) {
  return entry.category ? entry : { ...entry, category: listName };
}

function loadAllCatalogShaders(listsDir = LISTS_DIR) {
  const files = fs.readdirSync(listsDir).filter(f => f.endsWith('.json'));
  const byId = new Map();
  for (const file of files) {
    const list = JSON.parse(fs.readFileSync(path.join(listsDir, file), 'utf8'));
    if (!Array.isArray(list)) continue;
    const listName = path.basename(file, '.json');
    for (const entry of list) {
      if (entry && entry.id) byId.set(entry.id, withListCategory(entry, listName));
    }
  }
  return Array.from(byId.values());
}

module.exports = { LISTS_DIR, withListCategory, loadAllCatalogShaders };
