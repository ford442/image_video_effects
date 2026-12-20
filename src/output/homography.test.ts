import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import type { NagaValidator } from '../utils/nagaWasm';
import { OUTPUT_UNIFORM_FLOATS } from './outputConfig';
import {
  applyMat3,
  cornerPinInverse,
  IDENTITY_QUAD,
  invert3,
  isConvexQuad,
  squareToQuad,
  type Mat3,
  type Quad,
  type Vec2,
} from './homography';

const close = (a: Vec2 | null, b: Vec2) => {
  expect(a).not.toBeNull();
  expect(a?.[0]).toBeCloseTo(b[0], 9);
  expect(a?.[1]).toBeCloseTo(b[1], 9);
};

const SQUARE: Quad = IDENTITY_QUAD;
const KEYSTONE: Quad = [[0.1, 0.05], [0.92, 0.0], [1.0, 0.97], [0.02, 0.88]];
const TRAPEZOID: Quad = [[0.3, 0.1], [0.7, 0.1], [1, 0.9], [0, 0.9]];

describe('squareToQuad', () => {
  it('is the identity for the unit square', () => {
    const m = squareToQuad(SQUARE);
    expect(m).not.toBeNull();
    for (const p of [[0.25, 0.75], [0.5, 0.5], [1, 0]] as Vec2[]) close(applyMat3(m as Mat3, p), p);
  });

  it.each([['keystone', KEYSTONE], ['trapezoid', TRAPEZOID], ['affine', [[0.1, 0.1], [0.6, 0.2], [0.7, 0.7], [0.2, 0.6]] as Quad]])(
    'maps the unit square corners onto the %s quad',
    (_name, q) => {
      const m = squareToQuad(q as Quad);
      expect(m).not.toBeNull();
      const src: Vec2[] = [[0, 0], [1, 0], [1, 1], [0, 1]];
      src.forEach((p, i) => close(applyMat3(m as Mat3, p), (q as Quad)[i] as Vec2));
    },
  );

  it('keeps straight lines straight (projective, not bilinear)', () => {
    const m = squareToQuad(TRAPEZOID) as Mat3;
    const a = applyMat3(m, [0, 0.5]) as Vec2;
    const b = applyMat3(m, [1, 0.5]) as Vec2;
    const mid = applyMat3(m, [0.5, 0.5]) as Vec2;
    // mid lies on segment a–b
    const cross = (b[0] - a[0]) * (mid[1] - a[1]) - (b[1] - a[1]) * (mid[0] - a[0]);
    expect(Math.abs(cross)).toBeLessThan(1e-9);
    // …but not at its midpoint: perspective foreshortening.
    expect(mid[1]).not.toBeCloseTo((a[1] + b[1]) / 2 + 0.05, 3);
  });

  it('returns null for a collapsed quad', () => {
    expect(squareToQuad([[0, 0], [1, 0], [2, 0], [3, 0]])).toBeNull();
    expect(squareToQuad([[0.5, 0.5], [0.5, 0.5], [0.5, 0.5], [0.5, 0.5]])).toBeNull();
  });
});

describe('cornerPinInverse', () => {
  it('maps the output-space corners back to program UV', () => {
    const inv = cornerPinInverse(KEYSTONE) as Mat3;
    expect(inv).not.toBeNull();
    close(applyMat3(inv, KEYSTONE[0]), [0, 0]);
    close(applyMat3(inv, KEYSTONE[1]), [1, 0]);
    close(applyMat3(inv, KEYSTONE[2]), [1, 1]);
    close(applyMat3(inv, KEYSTONE[3]), [0, 1]);
  });

  it('has w > 0 everywhere inside the quad (the shader blacks out w <= 0)', () => {
    const inv = cornerPinInverse(TRAPEZOID) as Mat3;
    for (let i = 0; i <= 10; i++) {
      for (let j = 0; j <= 10; j++) {
        const fwd = squareToQuad(TRAPEZOID) as Mat3;
        const p = applyMat3(fwd, [i / 10, j / 10]) as Vec2;
        const w = inv[6] * p[0] + inv[7] * p[1] + inv[8];
        expect(w).toBeGreaterThan(0);
      }
    }
  });

  it('round-trips through invert3', () => {
    const m = squareToQuad(KEYSTONE) as Mat3;
    const back = invert3(invert3(m) as Mat3) as Mat3;
    m.forEach((v, i) => expect(back[i]).toBeCloseTo(v, 9));
  });
});

describe('isConvexQuad', () => {
  it('accepts real surfaces and rejects a bow-tie', () => {
    expect(isConvexQuad(SQUARE)).toBe(true);
    expect(isConvexQuad(KEYSTONE)).toBe(true);
    // Swap TR and BR: the classic mis-drag.
    expect(isConvexQuad([[0, 0], [1, 1], [1, 0], [0, 1]])).toBe(false);
    // A dart (one corner pushed inside).
    expect(isConvexQuad([[0, 0], [1, 0], [0.3, 0.3], [0, 1]])).toBe(false);
  });
});

// ── Goldens (#1676) ─────────────────────────────────────────────────────────
//
// Hand-derived numbers and an independent reference solver, so a regression in the closed form
// (or a "harmless" refactor of the corner order / sign convention) cannot pass by agreeing with
// itself. The pixel-level check of the same maps on a real GPU is
// tests/stage-output-b2.swiftshader.spec.ts.

/** Reference: solve the 8×8 DLT system for the four corner correspondences by Gaussian elimination. */
function referenceSquareToQuad(q: Quad): Mat3 {
  const src: Vec2[] = [[0, 0], [1, 0], [1, 1], [0, 1]];
  const a: number[][] = [];
  const b: number[] = [];
  src.forEach(([x, y], i) => {
    const [X, Y] = q[i] as Vec2;
    a.push([x, y, 1, 0, 0, 0, -x * X, -y * X]);
    b.push(X);
    a.push([0, 0, 0, x, y, 1, -x * Y, -y * Y]);
    b.push(Y);
  });
  const n = 8;
  for (let col = 0; col < n; col++) {
    let piv = col;
    for (let r = col + 1; r < n; r++) if (Math.abs(a[r]![col]!) > Math.abs(a[piv]![col]!)) piv = r;
    [a[col], a[piv]] = [a[piv]!, a[col]!];
    [b[col], b[piv]] = [b[piv]!, b[col]!];
    for (let r = col + 1; r < n; r++) {
      const f = a[r]![col]! / a[col]![col]!;
      for (let c = col; c < n; c++) a[r]![c]! -= f * a[col]![c]!;
      b[r]! -= f * b[col]!;
    }
  }
  const h = new Array<number>(n).fill(0);
  for (let r = n - 1; r >= 0; r--) {
    let sum = b[r]!;
    for (let c = r + 1; c < n; c++) sum -= a[r]![c]! * h[c]!;
    h[r] = sum / a[r]![r]!;
  }
  return [h[0]!, h[1]!, h[2]!, h[3]!, h[4]!, h[5]!, h[6]!, h[7]!, 1];
}

const expectMat = (m: Mat3 | null, want: readonly number[], digits = 9) => {
  expect(m).not.toBeNull();
  want.forEach((v, i) => expect(m![i], `m[${i}]`).toBeCloseTo(v, digits));
};

describe('homography goldens', () => {
  it('golden matrix: an axis-aligned inset is a pure scale + offset', () => {
    const inset: Quad = [[0.1, 0.2], [0.9, 0.2], [0.9, 0.8], [0.1, 0.8]];
    expectMat(squareToQuad(inset), [0.8, 0, 0.1, 0, 0.6, 0.2, 0, 0, 1]);
    // Output → program is the exact inverse of that scale + offset (w normalised to 1).
    expectMat(cornerPinInverse(inset), [1.25, 0, -0.125, 0, 1 / 0.6, -0.2 / 0.6, 0, 0, 1]);
  });

  it('golden matrix: a symmetric keystone (hand-derived from Heckbert)', () => {
    const keystone: Quad = [[0.2, 0], [0.8, 0], [1, 1], [0, 1]];
    expectMat(squareToQuad(keystone), [0.6, -0.2, 0.2, 0, 0.6, 0, 0, -0.4, 1]);
    // The square's centre lands on the intersection of the quad's diagonals: (0.5, 0.375).
    close(applyMat3(squareToQuad(keystone) as Mat3, [0.5, 0.5]), [0.5, 0.375]);
    // …and that point maps back through the pin the shader uses.
    close(applyMat3(cornerPinInverse(keystone) as Mat3, [0.5, 0.375]), [0.5, 0.5]);
    // Edge midpoints along the axis of symmetry stay put on the edges.
    close(applyMat3(squareToQuad(keystone) as Mat3, [0.5, 0]), [0.5, 0]);
    close(applyMat3(squareToQuad(keystone) as Mat3, [0.5, 1]), [0.5, 1]);
  });

  it('matches an independent 8×8 solver on a set of ordinary and awkward quads', () => {
    const quads: Quad[] = [
      KEYSTONE,
      TRAPEZOID,
      [[0.1, 0.05], [0.95, 0.15], [0.85, 0.9], [0.05, 0.8]],
      [[-0.2, -0.1], [1.3, 0.05], [1.1, 1.2], [0.0, 0.95]], // corners off-screen (a surface bigger than the output)
      [[0.5, 0], [1, 0.5], [0.5, 1], [0, 0.5]], // a rotated square
      [[0, 0.2], [1, 0], [1, 1], [0, 0.8]], // opposite sides parallel in one axis only
    ];
    for (const q of quads) {
      const got = squareToQuad(q);
      const want = referenceSquareToQuad(q);
      expectMat(got, want, 8);
      // The four corners land on the four points, in the documented order TL, TR, BR, BL.
      ([[0, 0], [1, 0], [1, 1], [0, 1]] as Vec2[]).forEach((c, i) => close(applyMat3(got as Mat3, c), q[i] as Vec2));
    }
  });

  it('the pin the shader evaluates is the inverse of the pin the operator drags, on a grid of points', () => {
    for (const q of [KEYSTONE, TRAPEZOID, [[0.1, 0.05], [0.95, 0.15], [0.85, 0.9], [0.05, 0.8]] as Quad]) {
      const fwd = squareToQuad(q) as Mat3;
      const inv = cornerPinInverse(q) as Mat3;
      for (let i = 0; i <= 8; i++) {
        for (let j = 0; j <= 8; j++) {
          const uv: Vec2 = [i / 8, j / 8];
          const out = applyMat3(fwd, uv) as Vec2;
          close(applyMat3(inv, out), uv);
        }
      }
    }
  });

  it('is projective, not affine: parallel program lines converge, equal steps are not equal on screen', () => {
    const keystone: Quad = [[0.2, 0], [0.8, 0], [1, 1], [0, 1]];
    const f = squareToQuad(keystone) as Mat3;
    // Vertical program lines x = 0 and x = 1 converge toward the top (the quad is narrower there).
    const topWidth = (applyMat3(f, [1, 0]) as Vec2)[0] - (applyMat3(f, [0, 0]) as Vec2)[0];
    const bottomWidth = (applyMat3(f, [1, 1]) as Vec2)[0] - (applyMat3(f, [0, 1]) as Vec2)[0];
    expect(topWidth).toBeCloseTo(0.6, 9);
    expect(bottomWidth).toBeCloseTo(1, 9);
    // A bilinear map would put program y = 0.5 at output y = 0.5; the projective one is at 0.375.
    expect((applyMat3(f, [0.5, 0.5]) as Vec2)[1]).toBeCloseTo(0.375, 9);
  });

  it('classifies degenerate and folded pins the way the panel and shader rely on', () => {
    expect(squareToQuad([[0, 0], [1, 0], [2, 0], [3, 0]])).toBeNull(); // all collinear
    expect(squareToQuad([[0.5, 0.5], [0.5, 0.5], [0.5, 0.5], [0.5, 0.5]])).toBeNull(); // a point
    expect(cornerPinInverse([[0, 0], [1, 0], [2, 0], [3, 0]])).toBeNull();
    expect(isConvexQuad([[0, 0], [1, 1], [1, 0], [0, 1]])).toBe(false); // bow-tie: TR/BR swapped
    expect(isConvexQuad([[0, 0], [0, 1], [1, 1], [1, 0]])).toBe(true); // reversed winding is still a plain quad
    // w > 0 on the quad's whole interior, for every golden quad (the shader blacks out w <= 0).
    for (const q of [KEYSTONE, TRAPEZOID, [[-0.2, -0.1], [1.3, 0.05], [1.1, 1.2], [0, 0.95]] as Quad]) {
      const inv = cornerPinInverse(q) as Mat3;
      for (let i = 1; i < 8; i++) {
        for (let j = 1; j < 8; j++) {
          // A point inside the quad: bilinear blend of its corners.
          const u = i / 8;
          const v = j / 8;
          const p: Vec2 = [
            (1 - v) * ((1 - u) * q[0][0] + u * q[1][0]) + v * ((1 - u) * q[3][0] + u * q[2][0]),
            (1 - v) * ((1 - u) * q[0][1] + u * q[1][1]) + v * ((1 - u) * q[3][1] + u * q[2][1]),
          ];
          expect(inv[6] * p[0] + inv[7] * p[1] + inv[8]).toBeGreaterThan(0);
        }
      }
    }
  });
});

describe('_output/corner_pin.wgsl', () => {
  let naga: NagaValidator;
  const ROOT = path.resolve(__dirname, '../..');
  beforeAll(async () => {
    const loader = (await import(pathToFileURL(path.join(ROOT, 'public/wasm/naga_wasm.js')).href)) as {
      createNagaValidator(o: { bytes: BufferSource }): Promise<NagaValidator>;
    };
    naga = await loader.createNagaValidator({ bytes: fs.readFileSync(path.join(ROOT, 'public/wasm/naga_wasm.wasm')) });
  });

  it('validates under naga', () => {
    const src = fs.readFileSync(path.join(ROOT, 'public/shaders/_output/corner_pin.wgsl'), 'utf8');
    const r = naga.validate(src);
    expect(r.ok, r.message).toBe(true);
  });

  it('declares the OutputParams packOutputUniform writes', () => {
    const src = fs.readFileSync(path.join(ROOT, 'public/shaders/_output/corner_pin.wgsl'), 'utf8');
    const body = /struct OutputParams \{([\s\S]*?)\};/.exec(src)?.[1] ?? '';
    expect(body.match(/vec4<f32>/g)?.length).toBe(OUTPUT_UNIFORM_FLOATS / 4);
  });
});
