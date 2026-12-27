/**
 * audioOutGate.js — sound shaders and their `audioOutput` flag (src/contracts/bind_group2.json).
 * Run by scripts/verify-device-policy-sync.js; tested in src/renderer/webgpu/audioOut.test.ts.
 */
const fs = require('fs');
const path = require('path');
const { declaresAudioOut, stripComments, validateAudioOutWgsl } = require('../../src/renderer/webgpu/audioOutWgsl.ts');

const ROOT = path.join(__dirname, '../..');
const SHADERS = path.join(ROOT, 'public/shaders');

const loadAudioOutContract = () =>
  JSON.parse(fs.readFileSync(path.join(ROOT, 'src/contracts/bind_group2.json'), 'utf8'));

/** Inline #include lines, enough for static checks (the real expander is async and adds markers). */
function inlineIncludes(wgsl) {
  if (!wgsl.includes('#include')) return wgsl;
  // As the real one: a directive counts when it is alone on its line once comments are gone.
  const live = stripComments(wgsl).split('\n');
  return wgsl.split('\n').map((line, i) => {
    const name = /^[ \t]*#include[ \t]+"(_[^"/]+)"[ \t]*$/.exec(live[i] ?? '')?.[1];
    const file = name && path.join(SHADERS, name);
    return file && fs.existsSync(file) ? inlineIncludes(fs.readFileSync(file, 'utf8')) : line;
  }).join('\n');
}

/** Problems with one shader. `flagged`: a definition using it as its entry sets audioOutput. */
function checkSoundShader(name, wgsl, flagged, contract = loadAudioOutContract()) {
  const source = inlineIncludes(wgsl);
  if (!declaresAudioOut(source)) {
    return flagged ? [`${name}: the definition sets audioOutput but the WGSL declares no @group(2)`] : [];
  }
  const problems = validateAudioOutWgsl(source, contract).map((e) => `${name}: ${e}`);
  if (!flagged) problems.push(`${name}: makes sound, so its definition must set "audioOutput": true`);
  return problems;
}

function definitionFiles(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    return e.isDirectory() ? definitionFiles(p) : e.name.endsWith('.json') ? [p] : [];
  });
}

/** Check the whole catalog, in both directions. */
function audioFlagProblems() {
  const flagged = new Set();
  for (const file of definitionFiles(path.join(ROOT, 'shader_definitions'))) {
    let def;
    try { def = JSON.parse(fs.readFileSync(file, 'utf8')); } catch { continue; }
    if (def.audioOutput === true) flagged.add(path.basename(def.url ?? `${def.id}.wgsl`));
  }
  const problems = [...flagged]
    .filter((name) => !fs.existsSync(path.join(SHADERS, name)))
    .map((name) => `${name}: the definition sets audioOutput but the WGSL file is missing`);
  // Libraries that declare the bindings, themselves or through another library.
  const libraries = fs.readdirSync(SHADERS).filter((name) => /^_.*\.wgsl$/.test(name)
    && declaresAudioOut(inlineIncludes(fs.readFileSync(path.join(SHADERS, name), 'utf8'))));
  for (const name of fs.readdirSync(SHADERS)) {
    if (!name.endsWith('.wgsl') || name.startsWith('_')) continue;
    const wgsl = fs.readFileSync(path.join(SHADERS, name), 'utf8');
    // Cheap filter: expanding ~1500 files to find a handful is not worth it.
    if (!flagged.has(name) && !/@group\(\s*2\s*\)/.test(wgsl) && !libraries.some((lib) => wgsl.includes(`"${lib}"`))) continue;
    problems.push(...checkSoundShader(name, wgsl, flagged.has(name)));
  }
  return problems;
}

module.exports = { audioFlagProblems, checkSoundShader, inlineIncludes, loadAudioOutContract };
