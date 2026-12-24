// node --test scripts/pointer-orientation-probe.test.mjs
// GPU-less: the probe's measurement and verdict logic on synthetic frames, the include
// expander and the calibration file. The rendering itself runs in --calibrate.
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

import { expandIncludes } from './lib/minirenderCore.mjs';
import { CONTROL, PROBES, combine, measureProbe, staticFlipLines } from './pointer-orientation-probe.mjs';

const ROOT = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const FIXTURES = path.join(ROOT, 'scripts/fixtures/pointer_orientation');
const N = 64;

/** RGBA frame with a bright disc at storage uv (cx, cv); row 0 is storage v ~ 0. */
function frame(spots) {
  const d = new Float32Array(N * N * 4);
  for (let y = 0; y < N; y++) for (let x = 0; x < N; x++) {
    const u = (x + 0.5) / N, v = (y + 0.5) / N;
    let c = 0;
    for (const s of spots) if (Math.hypot(u - s.x, v - s.v) < (s.r ?? 0.06)) c += s.amp ?? 1;
    d.set([c, c, c, 1], (y * N + x) * 4);
  }
  return d;
}
const control = frame([{ x: CONTROL.x, v: CONTROL.y }]);
const [top, bottom] = PROBES;

test('a response at (x, 1 - y) is correct and at (x, y) is mirrored', () => {
  assert.equal(measureProbe(frame([{ x: top.x, v: 1 - top.y }]), control, N, N, top).label, 'correct');
  assert.equal(measureProbe(frame([{ x: top.x, v: top.y }]), control, N, N, top).label, 'mirrored');
  assert.equal(measureProbe(frame([{ x: bottom.x, v: 1 - bottom.y }]), control, N, N, bottom).label, 'correct');
  assert.equal(measureProbe(frame([{ x: bottom.x, v: bottom.y }]), control, N, N, bottom).label, 'mirrored');
});

test('no change is no response; a frame-wide change is global', () => {
  assert.equal(measureProbe(control, control, N, N, top).label, 'no response');
  const flat = control.map((v, i) => (i % 4 === 3 ? v : v + 0.2));
  assert.equal(measureProbe(flat, control, N, N, top).label, 'global');
});

test('the control spot sits on the centre row, so a flip cannot move it', () => {
  assert.equal(CONTROL.y, 0.5);
  for (const p of PROBES) assert.ok(Math.abs(p.y - 0.5) >= 0.25, 'probe rows are far from the centre');
});

test('combine needs both probes to agree', () => {
  const m = (label, share, vCentroid) => ({ label, share, vCentroid });
  assert.deepEqual(combine([m('correct', 1, 0.8), m('correct', 1, 0.2)]), { verdict: 'correct', strength: 'strong' });
  assert.deepEqual(combine([m('mirrored', 0, 0.2), m('mirrored', 0, 0.8)]), { verdict: 'mirrored', strength: 'strong' });
  assert.equal(combine([m('correct', 1, 0.8), m('mirrored', 0, 0.8)]).verdict, 'inconclusive');
  assert.equal(combine([m('no response', 0.5, null), m('global', 0.5, 0.5)]).verdict, 'no local response');
});

test('a frame-wide response that leans the same way twice is a weak verdict', () => {
  const m = (share, vCentroid) => ({ label: 'global', share, vCentroid });
  assert.deepEqual(combine([m(0.3, 0.42), m(0.2, 0.61)]), { verdict: 'mirrored', strength: 'weak' });
  assert.deepEqual(combine([m(0.7, 0.56), m(0.75, 0.42)]), { verdict: 'correct', strength: 'weak' });
  // Leans one way but the centroid does not move with the probe: not enough.
  assert.equal(combine([m(0.7, 0.5), m(0.75, 0.5)]).verdict, 'no local response');
});

test('staticFlipLines finds flip-like lines and skips comments', () => {
  const src = [
    'let m = vec2<f32>(u.zoom_config.y, 1.0 - u.zoom_config.z);',
    'let a = 1.0 - smoothstep(0.0, 1.0, x);',
    '// 1.0 - uv.y in a comment',
    'let p = genPointerUv();',
    'let q = 0.5 - smoothMouse.y;',
  ].join('\n');
  assert.deepEqual(staticFlipLines(src), [1, 4, 5]);
});

test('expandIncludes inlines nested includes and refuses a repeat', () => {
  const files = { 'a.wgsl': '#include "_b.wgsl"\nA', '_b.wgsl': '#include "_c.wgsl"\nB', '_c.wgsl': 'C' };
  const read = (_dir, name) => files[name] ?? null;
  assert.equal(expandIncludes(files['a.wgsl'], ['.'], read), 'C\nB\nA');
  assert.throws(() => expandIncludes('#include "_c.wgsl"\n#include "_c.wgsl"', ['.'], read), /twice/);
  assert.throws(() => expandIncludes('#include "../../etc/passwd"', ['.'], read), /only a _\*\.wgsl library/);
  assert.throws(() => expandIncludes('#include "other.wgsl"', ['.'], read), /only a _\*\.wgsl library/);
});

test('calibration cases are complete', () => {
  const { cases } = JSON.parse(fs.readFileSync(path.join(FIXTURES, 'calibration.json'), 'utf8'));
  assert.ok(cases.length >= 8);
  for (const c of cases) {
    for (const which of ['parent', 'fixed']) {
      const file = c[`${which}File`];
      if (file) assert.ok(fs.existsSync(path.join(FIXTURES, file)), `${c.id}: ${file} missing`);
      else assert.match(c[which], /^[0-9a-f]{40}$/, `${c.id}: ${which} must be a full sha`);
      assert.ok(c.expect[which].pointer, `${c.id}: no pointer expectation for ${which}`);
    }
    assert.equal(c.expect.parent.pointer, 'mirrored', `${c.id}: a parent is a known-bad case`);
    assert.equal(c.expect.fixed.pointer, 'correct', `${c.id}: a fixed version is a known-good case`);
  }
});
