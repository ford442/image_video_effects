import assert from 'node:assert/strict';
import { test } from 'node:test';
import { audioProblems, boundaryJumps, wavFile } from './lib/audioChecks.mjs';

const RATE = 48_000;
const BLOCK = 512;
const N = BLOCK * 100;
const wave = (fn) => Float32Array.from({ length: N }, (_, i) => fn(i));
const sine = (hz, level) => (i) => level * Math.sin((2 * Math.PI * hz * i) / RATE);
const check = (samples, extra) => audioProblems({ left: samples, right: samples, blockFrames: BLOCK, ...extra });

test('clean sound passes: low, high, loud, and noise', () => {
  assert.deepEqual(check(wave(sine(55, 0.3))), []);
  assert.deepEqual(check(wave(sine(9000, 0.9))), []);
  let seed = 1;
  const random = () => { seed = (seed * 48271) % 2147483647; return seed / 2147483647; };
  assert.deepEqual(check(wave(() => 0.4 * (random() * 2 - 1))), []);
});

test('a level that ramps linearly over each block passes', () => {
  const level = (b) => 0.1 + 0.2 * ((b * 7) % 3 === 0 ? 1 : 0);
  const s = wave((i) => {
    const b = Math.floor(i / BLOCK);
    const t = ((i % BLOCK) + 1) / BLOCK;
    return (level(b) * (1 - t) + level(b + 1) * t) * Math.sin((2 * Math.PI * 220 * i) / RATE);
  });
  assert.deepEqual(check(s), []);
});

test('NaN and infinity', () => {
  const s = wave(sine(440, 0.2));
  s[700] = NaN;
  s[701] = Infinity;
  assert.match(check(s)[0], /2 samples are NaN or infinite, the first at frame 700/);
});

test('silence, unless it is allowed', () => {
  const s = wave(() => 0);
  assert.match(check(s)[0], /silent/);
  assert.deepEqual(check(s, { mustSound: false }), []);
});

test('one silent channel is fine', () => {
  assert.deepEqual(audioProblems({ left: wave(sine(440, 0.2)), right: wave(() => 0), blockFrames: BLOCK }), []);
});

test('DC offset', () => {
  assert.match(check(wave((i) => 0.05 + sine(440, 0.2)(i)))[0], /DC offset 0\.05/);
});

test('clipping', () => {
  assert.match(check(wave(sine(440, 1.2)))[0], /clips, peak 1\.2/);
});

test('a phase that restarts every block', () => {
  assert.match(check(wave((i) => sine(440, 0.2)(i % BLOCK)))[0], /jumps at block boundaries/);
});

test('a level that steps between blocks', () => {
  const s = wave((i) => (i < BLOCK * 50 ? 0.1 : 0.3) * Math.cos((2 * Math.PI * 220 * (i - BLOCK * 50)) / RATE));
  const [jump] = boundaryJumps(s, BLOCK);
  assert.equal(jump.frame, BLOCK * 50);
});

test('the same step in the middle of a block belongs to the sound', () => {
  assert.deepEqual(boundaryJumps(wave((i) => (i < BLOCK * 50 + 100 ? -0.2 : 0.2)), BLOCK), []);
});

test('wavFile writes a stereo 16-bit header and clamps', () => {
  const b = wavFile(Float32Array.of(2, 0), Float32Array.of(-1, NaN), 44_100);
  assert.equal(b.length, 52);
  assert.equal(b.toString('latin1', 0, 4), 'RIFF');
  assert.equal(b.readUInt32LE(24), 44_100);
  assert.deepEqual([44, 46, 48, 50].map((o) => b.readInt16LE(o)), [32767, -32767, 0, 0]);
});
