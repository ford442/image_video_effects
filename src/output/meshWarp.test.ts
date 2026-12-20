import { applyMat3, IDENTITY_QUAD, squareToQuad, type Mat3, type Quad } from './homography';
import {
  createMesh,
  isFlatMesh,
  MESH_VERTEX_FLOATS,
  meshFolds,
  meshOffset,
  nudgeMeshPoint,
  resampleMesh,
  sanitizeMesh,
  setMeshPoint,
  tessellate,
  warpPoint,
  type OutputMesh,
} from './meshWarp';

const PIN: Quad = [[0.1, 0.05], [0.95, 0], [0.9, 1], [0.05, 0.85]];

const bent = (cols: number, rows: number): OutputMesh => ({
  cols,
  rows,
  offsets: createMesh(cols, rows).offsets.map((_, k) => [0.01 * ((k % 3) - 1), 0.02 * ((k % 2) - 0.5)]),
});

describe('mesh data', () => {
  it('starts flat, with 3×3 to 9×9 points', () => {
    expect(createMesh(5, 4)).toMatchObject({ cols: 5, rows: 4 });
    expect(createMesh(5, 4).offsets).toHaveLength(20);
    expect([createMesh(1, 40).cols, createMesh(1, 40).rows]).toEqual([3, 9]);
    expect(isFlatMesh(createMesh())).toBe(true);
    expect(isFlatMesh(undefined)).toBe(true);
    expect(isFlatMesh(nudgeMeshPoint(createMesh(), 4, 0.001, 0))).toBe(false);
  });

  it('nudging a point there and back is exactly flat again', () => {
    const there = nudgeMeshPoint(createMesh(), 4, 1 / 1920, 10 / 1080);
    expect(isFlatMesh(nudgeMeshPoint(there, 4, -1 / 1920, -10 / 1080))).toBe(true);
  });

  it('rejects an unusable grid and zeroes unusable points', () => {
    for (const raw of [null, 'mesh', { cols: 2, rows: 3, offsets: [] }, { cols: 3, rows: 3, offsets: [[0, 0]] }, { cols: 3.5, rows: 3, offsets: [] }]) {
      expect(sanitizeMesh(raw)).toBeUndefined();
    }
    const raw = { cols: 3, rows: 3, offsets: [...createMesh().offsets] as unknown[] };
    raw.offsets[0] = ['a', 0];
    raw.offsets[1] = [9, -9];
    expect(sanitizeMesh(raw)?.offsets.slice(0, 2)).toEqual([[0, 0], [1, -1]]);
  });
});

describe('spline', () => {
  it('passes through its control points', () => {
    const mesh = bent(5, 4);
    mesh.offsets.forEach((offset, k) => {
      const got = meshOffset(mesh, (k % 5) / 4, Math.floor(k / 5) / 3);
      expect(got[0]).toBeCloseTo(offset[0], 12);
      expect(got[1]).toBeCloseTo(offset[1], 12);
    });
  });

  it('reproduces a straight-line offset field exactly (also at the edges)', () => {
    const mesh = createMesh(4, 5);
    mesh.offsets = mesh.offsets.map((_, k) => {
      const u = (k % 4) / 3;
      const v = Math.floor(k / 4) / 4;
      return [0.1 * u - 0.05 * v, 0.02 + 0.03 * v];
    });
    for (const [u, v] of [[0.03, 0.97], [0.5, 0.5], [0.99, 0.01], [0.21, 0.64]] as const) {
      expect(meshOffset(mesh, u, v)[0]).toBeCloseTo(0.1 * u - 0.05 * v, 12);
      expect(meshOffset(mesh, u, v)[1]).toBeCloseTo(0.02 + 0.03 * v, 12);
    }
  });

  it('keeps its shape when the grid is refined, at the new points', () => {
    const mesh = bent(3, 3);
    const fine = resampleMesh(mesh, 5, 5);
    expect([fine.cols, fine.rows]).toEqual([5, 5]);
    for (const [u, v] of [[0, 0], [0.25, 0.5], [0.75, 0.75], [1, 1]] as const) {
      expect(meshOffset(fine, u, v)[0]).toBeCloseTo(meshOffset(mesh, u, v)[0], 8);
      expect(meshOffset(fine, u, v)[1]).toBeCloseTo(meshOffset(mesh, u, v)[1], 8);
    }
  });
});

describe('warp on top of the pin', () => {
  it('a flat mesh is the corner pin', () => {
    const h = squareToQuad(PIN) as Mat3;
    for (const [u, v] of [[0, 0], [0.3, 0.8], [1, 1]] as const) {
      const want = applyMat3(h, [u, v]) as readonly [number, number];
      expect(warpPoint(PIN, createMesh(), u, v)?.[0]).toBeCloseTo(want[0], 12);
      expect(warpPoint(PIN, createMesh(), u, v)?.[1]).toBeCloseTo(want[1], 12);
    }
  });

  it('puts a control point where it is dragged, and the pin still carries it', () => {
    const mesh = setMeshPoint(PIN, createMesh(), 4, 0.6, 0.4);
    expect(warpPoint(PIN, mesh, 0.5, 0.5)).toEqual([expect.closeTo(0.6, 8), expect.closeTo(0.4, 8)]);
    // Moving the whole pin moves the warped point with it: offsets are relative.
    const shifted = PIN.map(([x, y]) => [x + 0.1, y]) as unknown as Quad;
    expect(warpPoint(shifted, mesh, 0.5, 0.5)?.[0]).toBeCloseTo(0.7, 8);
  });

  it('tessellates with vertices on the control points and homogeneous positions', () => {
    const mesh = bent(4, 3);
    const { vertices, indices } = tessellate(PIN, mesh);
    const count = vertices.length / MESH_VERTEX_FLOATS;
    expect(indices.length % 6).toBe(0);
    expect(indices.every((i) => i < count)).toBe(true);
    let onControls = 0;
    for (let k = 0; k < vertices.length; k += MESH_VERTEX_FLOATS) {
      const [x, y, w, u, v] = vertices.subarray(k, k + MESH_VERTEX_FLOATS) as unknown as [number, number, number, number, number];
      const want = warpPoint(PIN, mesh, u, v) as readonly [number, number];
      expect(x / w).toBeCloseTo(want[0], 5);
      expect(y / w).toBeCloseTo(want[1], 5);
      if (Math.abs(u * 3 - Math.round(u * 3)) < 1e-6 && Math.abs(v * 2 - Math.round(v * 2)) < 1e-6) onControls++;
    }
    expect(onControls).toBe(12);
    // Largest grid still fits 16-bit indices.
    expect(tessellate(PIN, createMesh(8, 9)).vertices.length / MESH_VERTEX_FLOATS).toBeLessThan(65536);
  });

  it('notices a fold', () => {
    expect(meshFolds(IDENTITY_QUAD, createMesh())).toBe(false);
    expect(meshFolds(PIN, bent(3, 3))).toBe(false);
    expect(meshFolds(IDENTITY_QUAD, nudgeMeshPoint(createMesh(), 4, 0.9, 0))).toBe(true);
  });
});
