#!/usr/bin/env node
/**
 * Tests for scripts/verify-naga-wasm.mjs and the naga_wasm ABI.
 *
 * Run: node --test scripts/verify-naga-wasm.test.mjs
 */

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { execFileSync } from 'node:child_process';
import { fileURLToPath, pathToFileURL } from 'node:url';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const CONTRACT = JSON.parse(fs.readFileSync(path.join(ROOT, 'src/contracts/wgsl_validation.json'), 'utf8'));
const SCRIPT = path.join(ROOT, 'scripts/verify-naga-wasm.mjs');

const VALID_WGSL = `
@group(0) @binding(2) var writeTexture: texture_storage_2d<rgba32float, write>;
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(1.0, 0.0, 0.0, 1.0));
}
`;

/** Runs the gate and returns { status, stdout } without throwing on exit 1. */
function runGate(args) {
  try {
    const stdout = execFileSync('node', [SCRIPT, ...args], { cwd: ROOT, encoding: 'utf8', stdio: 'pipe' });
    return { status: 0, stdout };
  } catch (err) {
    return { status: err.status, stdout: `${err.stdout ?? ''}${err.stderr ?? ''}` };
  }
}

function withTempDir(fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'naga-wasm-test-'));
  try {
    return fn(dir);
  } finally {
    fs.rmSync(dir, { recursive: true, force: true });
  }
}

/** A copy of the real contract with knownFailures swapped out. */
function contractWith(dir, ids) {
  const clone = { ...CONTRACT, knownFailures: { ...CONTRACT.knownFailures, ids } };
  const file = path.join(dir, 'contract.json');
  fs.writeFileSync(file, JSON.stringify(clone, null, 2));
  return file;
}

test('the committed artifact exists and is a real wasm module', () => {
  const wasm = fs.readFileSync(path.join(ROOT, CONTRACT.artifact));
  assert.ok(wasm.length > 400 * 1024, `artifact is only ${wasm.length} bytes — looks like a stub`);
  assert.deepEqual([...wasm.subarray(0, 4)], [0x00, 0x61, 0x73, 0x6d], 'missing \\0asm magic');
});

test('Cargo.toml naga pin matches the contract', () => {
  const toml = fs.readFileSync(path.join(ROOT, CONTRACT.crate, 'Cargo.toml'), 'utf8');
  const pinned = toml.match(/naga\s*=\s*\{\s*version\s*=\s*"([^"]+)"/);
  assert.ok(pinned, 'no pinned naga dependency in Cargo.toml');
  assert.equal(pinned[1], CONTRACT.nagaCratePin);
});

test('knownFailures has no hand-maintained count (the ratchet is ids.length)', () => {
  assert.equal('ratchet' in CONTRACT.knownFailures, false);
});

test('knownFailures ids are sorted and unique', () => {
  const ids = CONTRACT.knownFailures.ids;
  assert.deepEqual(ids, [...new Set(ids)], 'duplicate ids');
  assert.deepEqual(ids, [...ids].sort(), 'ids must be sorted so diffs stay readable');
});

test('every knownFailure id names a file that exists', () => {
  for (const id of CONTRACT.knownFailures.ids) {
    const file = path.join(ROOT, 'public/shaders', `${id}.wgsl`);
    assert.ok(fs.existsSync(file), `knownFailures lists ${id} but ${file} does not exist`);
  }
});

test('ABI: valid WGSL returns ok, invalid returns a placed diagnostic', async () => {
  const { createNagaValidator } = await import(pathToFileURL(path.join(ROOT, CONTRACT.loader)).href);
  const { validate } = await createNagaValidator({
    bytes: fs.readFileSync(path.join(ROOT, CONTRACT.artifact)),
  });

  assert.deepEqual(validate(VALID_WGSL), { ok: true });

  const bad = validate('@compute @workgroup_size(1,1,1) fn main() { let x: i32 = 1.5; }');
  assert.equal(bad.ok, false);
  assert.equal(bad.kind, 'parse');
  assert.match(bad.message, /expected to be `i32`/);
  assert.equal(bad.line, 1);
  assert.ok(bad.pos > 0, 'expected a column position');
});

test('ABI: the result buffer is not reused across calls', async () => {
  const { createNagaValidator } = await import(pathToFileURL(path.join(ROOT, CONTRACT.loader)).href);
  const { validate } = await createNagaValidator({
    bytes: fs.readFileSync(path.join(ROOT, CONTRACT.artifact)),
  });
  const first = validate('fn main() { let a: i32 = 1.5; }');
  const second = validate(VALID_WGSL);
  // `first` must still hold its own message after a second call overwrote the buffer.
  assert.equal(first.ok, false);
  assert.match(first.message, /i32/);
  assert.deepEqual(second, { ok: true });
});

test('ABI: survives a source large enough to grow the heap', async () => {
  const { createNagaValidator } = await import(pathToFileURL(path.join(ROOT, CONTRACT.loader)).href);
  const { validate } = await createNagaValidator({
    bytes: fs.readFileSync(path.join(ROOT, CONTRACT.artifact)),
  });
  const padding = `// ${'x'.repeat(64)}\n`.repeat(20000); // ~1.3 MB of comments
  assert.deepEqual(validate(padding + VALID_WGSL), { ok: true });
});

test('ABI: non-ASCII source is measured in bytes, not UTF-16 units', async () => {
  const { createNagaValidator } = await import(pathToFileURL(path.join(ROOT, CONTRACT.loader)).href);
  const { validate } = await createNagaValidator({
    bytes: fs.readFileSync(path.join(ROOT, CONTRACT.artifact)),
  });
  // The catalog's banner comments are full of box-drawing characters.
  assert.deepEqual(validate(`// ═══ emoji 🎨 ═══\n${VALID_WGSL}`), { ok: true });
});

test('ABI: glsl_to_wgsl translates GLSL 450 and the output validates', async () => {
  const { createNagaValidator } = await import(pathToFileURL(path.join(ROOT, CONTRACT.loader)).href);
  const { validate, glslToWgsl } = await createNagaValidator({
    bytes: fs.readFileSync(path.join(ROOT, CONTRACT.artifact)),
  });
  const glsl = `#version 450
layout(set = 0, binding = 0) uniform U { float iTime; };
layout(location = 0) out vec4 color;
void main() { color = vec4(sin(iTime), 0.0, 0.0, 1.0); }
`;
  const result = glslToWgsl(glsl, 'fragment');
  assert.equal(result.ok, true, result.message);
  assert.match(result.wgsl, /@fragment/);
  assert.match(result.wgsl, /sin\(/);
  assert.deepEqual(validate(result.wgsl), { ok: true });
});

test('ABI: glsl_to_wgsl reports a placed parse error', async () => {
  const { createNagaValidator } = await import(pathToFileURL(path.join(ROOT, CONTRACT.loader)).href);
  const { glslToWgsl } = await createNagaValidator({
    bytes: fs.readFileSync(path.join(ROOT, CONTRACT.artifact)),
  });
  const bad = glslToWgsl('#version 450\nvoid main() { float x = 1.0 }\n', 'fragment');
  assert.equal(bad.ok, false);
  assert.equal(bad.kind, 'parse');
  assert.equal(bad.wgsl, undefined);
  assert.equal(bad.line, 2);
  assert.ok(bad.pos > 0, 'expected a column position');
});

test('gate passes on a valid shader', () => {
  withTempDir((dir) => {
    const file = path.join(dir, 'zz-good.wgsl');
    fs.writeFileSync(file, VALID_WGSL);
    const { status, stdout } = runGate(['--contract', contractWith(dir, []), '--files', file]);
    assert.equal(status, 0, stdout);
    assert.match(stdout, /naga-wasm validation passed/);
  });
});

test('gate fails on an unlisted invalid shader', () => {
  withTempDir((dir) => {
    const file = path.join(dir, 'zz-bad.wgsl');
    fs.writeFileSync(file, '@compute @workgroup_size(1,1,1) fn main() { let x: i32 = 1.5; }');
    const { status, stdout } = runGate(['--contract', contractWith(dir, []), '--files', file]);
    assert.equal(status, 1, stdout);
    assert.match(stdout, /1 new/);
  });
});

test('a `_` library marked `@requires prelude` is validated after the prelude', () => {
  withTempDir((dir) => {
    const lib = 'fn libTime() -> f32 {\n  return u.config.x;\n}\n';
    const marked = path.join(dir, '_zz_marked.wgsl');
    fs.writeFileSync(marked, `//  @requires prelude\n${lib}`);
    const ok = runGate(['--contract', contractWith(dir, []), '--files', marked]);
    assert.equal(ok.status, 0, ok.stdout);

    // Without the marker the same library is validated alone and `u` is undefined.
    const unmarked = path.join(dir, '_zz_unmarked.wgsl');
    fs.writeFileSync(unmarked, lib);
    const bad = runGate(['--contract', contractWith(dir, []), '--files', unmarked]);
    assert.equal(bad.status, 1, bad.stdout);
  });
});

test('every _std module is valid after the modules it requires', () => {
  const dir = path.join(ROOT, 'public/shaders/_std');
  const modules = fs.readdirSync(dir).filter((n) => n.endsWith('.wgsl')).map((n) => path.join(dir, n));
  const { status, stdout } = runGate(['--files', ...modules]);
  assert.equal(status, 0, stdout);
});

test('gate tolerates a listed invalid shader but reports it', () => {
  withTempDir((dir) => {
    const file = path.join(dir, 'zz-bad.wgsl');
    fs.writeFileSync(file, '@compute @workgroup_size(1,1,1) fn main() { let x: i32 = 1.5; }');
    const { status, stdout } = runGate(['--contract', contractWith(dir, ['zz-bad']), '--files', file]);
    assert.equal(status, 0, stdout);
    assert.match(stdout, /1 known/);
    assert.match(stdout, /ratcheted, not blocking/);
  });
});

test('gate fails when a listed shader starts passing (ratchet must tighten)', () => {
  withTempDir((dir) => {
    const file = path.join(dir, 'zz-good.wgsl');
    fs.writeFileSync(file, VALID_WGSL);
    const { status, stdout } = runGate(['--contract', contractWith(dir, ['zz-good']), '--files', file]);
    assert.equal(status, 1, stdout);
    assert.match(stdout, /now pass naga but are still listed/);
    assert.match(stdout, /--all --fix/);
  });
});

test('--fix removes a now-passing id from the contract and exits 0', () => {
  withTempDir((dir) => {
    const good = path.join(dir, 'zz-good.wgsl');
    fs.writeFileSync(good, VALID_WGSL);
    const bad = path.join(dir, 'zz-bad.wgsl');
    fs.writeFileSync(bad, '@compute @workgroup_size(1,1,1) fn main() { let x: i32 = 1.5; }');
    const contractFile = contractWith(dir, ['zz-bad', 'zz-good']);
    const { status, stdout } = runGate(['--contract', contractFile, '--files', good, bad, '--fix']);
    assert.equal(status, 0, stdout);
    assert.match(stdout, /removed 1 now-passing id/);
    assert.deepEqual(JSON.parse(fs.readFileSync(contractFile, 'utf8')).knownFailures.ids, ['zz-bad']);
    // A second run is a no-op and stays green.
    assert.equal(runGate(['--contract', contractFile, '--files', good, bad]).status, 0);
  });
});

test('the whole catalog matches the recorded known-failure list exactly', () => {
  const { status, stdout } = runGate(['--all']);
  assert.equal(status, 0, stdout);
  const m = stdout.match(/(\d+) valid, (\d+) invalid \((\d+) known, (\d+) new\)/);
  assert.ok(m, `could not parse the summary line from:\n${stdout}`);
  assert.equal(Number(m[4]), 0, 'new naga failures in the catalog');
  assert.equal(
    Number(m[3]),
    CONTRACT.knownFailures.ids.length,
    'known-failure count drifted from the contract id list',
  );
});

const DEPTH_WGSL = (sampler) => `
@group(0) @binding(0) var mySampler: sampler;
@group(0) @binding(2) var writeTexture: texture_storage_2d<rgba32float, write>;
@group(0) @binding(4) var depthTex: texture_2d<f32>;
@group(0) @binding(5) var nf: sampler;
@compute @workgroup_size(16, 16, 1)
fn main(@builtin(global_invocation_id) gid: vec3<u32>) {
  // textureSampleLevel(depthTex, mySampler, ...) in a comment is ignored
  let d = textureSampleLevel(depthTex, ${sampler}, vec2<f32>(0.5), 0.0).r;
  textureStore(writeTexture, vec2<i32>(gid.xy), vec4<f32>(d));
}
`;

test('naga-reflect: depth sampled with the (renamed) filtering sampler is blocked', () => {
  withTempDir((dir) => {
    const bad = path.join(dir, 'depth-filtering.wgsl');
    fs.writeFileSync(bad, DEPTH_WGSL('mySampler'));
    const r = runGate(['--files', bad, '--contract', contractWith(dir, [])]);
    assert.equal(r.status, 1, r.stdout);
    assert.match(r.stdout, /depth-filtering\.wgsl:9 samples depthTex .* filtering sampler mySampler/);
  });
});

test('naga-reflect: depth sampled with the non-filtering sampler passes', () => {
  withTempDir((dir) => {
    const good = path.join(dir, 'depth-nonfiltering.wgsl');
    fs.writeFileSync(good, DEPTH_WGSL('nf'));
    const r = runGate(['--files', good, '--contract', contractWith(dir, [])]);
    assert.equal(r.status, 0, r.stdout);
  });
});
