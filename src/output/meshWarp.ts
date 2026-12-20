/**
 * meshWarp.ts — a control-point grid on top of the corner pin, for curved surfaces.
 *
 * The pin maps surface UV s to the output; the mesh adds an offset to that:
 *
 *     output(s) = pin(s) + offset(s)
 *
 * `offset` is a bicubic Catmull-Rom spline (piecewise Bezier patches that pass through the
 * control points) over a cols × rows grid evenly spaced in surface UV. All offsets zero is
 * exactly the corner pin, and the presenter then takes the plain corner-pin path. Otherwise
 * it draws the surface as a fine triangle mesh (`tessellate`): the inverse of a warped spline
 * would need an iterative solve per pixel, the forward direction is evaluated once per edit.
 *
 * Pure data and maths.
 */

import { IDENTITY_MAT3, squareToQuad, type Mat3, type Quad, type Vec2 } from './homography';
import { createMesh, tidy, type OutputMesh } from './meshGrid';

export * from './meshGrid';

/** Triangle-grid cells per surface axis (rounded up to a multiple of the control cells). */
const TESSELLATION = 64;
/** Floats per vertex: homogeneous output UV (x, y, w), surface UV (u, v). */
export const MESH_VERTEX_FLOATS = 5;

const catmullRom = (p0: number, p1: number, p2: number, p3: number, t: number): number =>
  0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t * t * t);

/** Control value at (i, j); one step outside the grid it continues in a straight line. */
function control(mesh: OutputMesh, i: number, j: number, axis: 0 | 1): number {
  if (i < 0) return 2 * control(mesh, 0, j, axis) - control(mesh, 1, j, axis);
  if (i >= mesh.cols) return 2 * control(mesh, mesh.cols - 1, j, axis) - control(mesh, mesh.cols - 2, j, axis);
  if (j < 0) return 2 * control(mesh, i, 0, axis) - control(mesh, i, 1, axis);
  if (j >= mesh.rows) return 2 * control(mesh, i, mesh.rows - 1, axis) - control(mesh, i, mesh.rows - 2, axis);
  return mesh.offsets[j * mesh.cols + i]?.[axis] ?? 0;
}

/** The spline's offset at surface UV (u, v). */
export function meshOffset(mesh: OutputMesh, u: number, v: number): Vec2 {
  const x = Math.min(1, Math.max(0, u)) * (mesh.cols - 1);
  const y = Math.min(1, Math.max(0, v)) * (mesh.rows - 1);
  const i = Math.min(Math.floor(x), mesh.cols - 2);
  const j = Math.min(Math.floor(y), mesh.rows - 2);
  const at = (axis: 0 | 1): number => {
    const row = (k: number) => catmullRom(
      control(mesh, i - 1, k, axis), control(mesh, i, k, axis),
      control(mesh, i + 1, k, axis), control(mesh, i + 2, k, axis), x - i,
    );
    return catmullRom(row(j - 1), row(j), row(j + 1), row(j + 2), y - j);
  };
  return [at(0), at(1)];
}

/** The same shape on another grid: offsets are read off the current spline. */
export function resampleMesh(mesh: OutputMesh, cols: number, rows: number): OutputMesh {
  const next = createMesh(cols, rows);
  next.offsets = next.offsets.map((_, k): Vec2 => {
    const [x, y] = meshOffset(mesh, (k % next.cols) / (next.cols - 1), Math.floor(k / next.cols) / (next.rows - 1));
    return [tidy(x), tidy(y)];
  });
  return next;
}

/** Surface UV of control point `index`. */
export const controlSurfaceUv = (mesh: OutputMesh, index: number): Vec2 => [
  (index % mesh.cols) / (mesh.cols - 1),
  Math.floor(index / mesh.cols) / (mesh.rows - 1),
];

const pinMatrix = (corners: Quad): Mat3 => squareToQuad(corners) ?? IDENTITY_MAT3;

/** Where surface UV (u, v) lands on the output; null behind the projector. */
export function warpPoint(corners: Quad, mesh: OutputMesh | undefined, u: number, v: number): Vec2 | null {
  const m = pinMatrix(corners);
  const w = m[6] * u + m[7] * v + m[8];
  if (w <= 1e-9) return null;
  const [ox, oy] = mesh ? meshOffset(mesh, u, v) : [0, 0];
  return [(m[0] * u + m[1] * v + m[2]) / w + ox, (m[3] * u + m[4] * v + m[5]) / w + oy];
}

/** Move control point `index` by (dx, dy) in output UV. */
export function nudgeMeshPoint(mesh: OutputMesh, index: number, dx: number, dy: number): OutputMesh {
  return {
    ...mesh,
    offsets: mesh.offsets.map((o, i): Vec2 => (i === index ? [tidy(o[0] + dx), tidy(o[1] + dy)] : o)),
  };
}

/** Put control point `index` at an absolute output position. */
export function setMeshPoint(corners: Quad, mesh: OutputMesh, index: number, x: number, y: number): OutputMesh {
  const [u, v] = controlSurfaceUv(mesh, index);
  const pinned = warpPoint(corners, undefined, u, v);
  if (!pinned || !mesh.offsets[index]) return mesh;
  return { ...mesh, offsets: mesh.offsets.map((o, i): Vec2 => (i === index ? [tidy(x - pinned[0]), tidy(y - pinned[1])] : o)) };
}

export interface MeshGeometry {
  /** MESH_VERTEX_FLOATS per vertex. */
  vertices: Float32Array<ArrayBuffer>;
  indices: Uint16Array<ArrayBuffer>;
}

/**
 * The warped surface as triangles. Positions stay homogeneous, (pin numerator + offset × w, w),
 * so the rasteriser interpolates surface UV in perspective and a flat mesh is the pin exactly.
 */
export function tessellate(corners: Quad, mesh: OutputMesh): MeshGeometry {
  const cells = (n: number) => (n - 1) * Math.ceil(TESSELLATION / (n - 1));
  const nx = cells(mesh.cols);
  const ny = cells(mesh.rows);
  const m = pinMatrix(corners);
  const vertices = new Float32Array((nx + 1) * (ny + 1) * MESH_VERTEX_FLOATS);
  let o = 0;
  for (let j = 0; j <= ny; j++) {
    const v = j / ny;
    for (let i = 0; i <= nx; i++) {
      const u = i / nx;
      const w = m[6] * u + m[7] * v + m[8];
      const [ox, oy] = meshOffset(mesh, u, v);
      vertices[o++] = m[0] * u + m[1] * v + m[2] + ox * w;
      vertices[o++] = m[3] * u + m[4] * v + m[5] + oy * w;
      vertices[o++] = w;
      vertices[o++] = u;
      vertices[o++] = v;
    }
  }
  const indices = new Uint16Array(nx * ny * 6);
  let k = 0;
  for (let j = 0; j < ny; j++) {
    for (let i = 0; i < nx; i++) {
      const a = j * (nx + 1) + i;
      const b = a + nx + 1;
      indices.set([a, a + 1, b + 1, a, b + 1, b], k);
      k += 6;
    }
  }
  return { vertices, indices };
}

/** True when part of the warped surface turns over onto itself. */
export function meshFolds(corners: Quad, mesh: OutputMesh): boolean {
  const n = 32;
  const points: (Vec2 | null)[] = [];
  for (let j = 0; j <= n; j++) for (let i = 0; i <= n; i++) points.push(warpPoint(corners, mesh, i / n, j / n));
  let positive = false;
  let negative = false;
  const turn = (a: Vec2 | null | undefined, b: Vec2 | null | undefined, c: Vec2 | null | undefined) => {
    if (!a || !b || !c) return;
    const area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0]);
    if (area > 1e-10) positive = true;
    if (area < -1e-10) negative = true;
  };
  for (let j = 0; j < n; j++) {
    for (let i = 0; i < n; i++) {
      const a = j * (n + 1) + i;
      turn(points[a], points[a + 1], points[a + n + 2]);
      turn(points[a], points[a + n + 2], points[a + n + 1]);
    }
  }
  return positive && negative;
}
