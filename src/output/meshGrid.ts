/**
 * meshGrid.ts — the warp mesh as data: what a project file and a stored calibration hold.
 *
 * Kept apart from the warp maths (meshWarp.ts) because project import / export runs in the
 * main bundle and only needs to read, repair and copy a mesh.
 */

import type { Vec2 } from './homography';

export interface OutputMesh {
  cols: number;
  rows: number;
  /** Per control point, row by row from the top: offset from the pinned position, output UV. */
  offsets: Vec2[];
}

export const MESH_MIN = 3;
export const MESH_MAX = 9;
export const MESH_OFFSET_LIMIT = 1;

const isDim = (v: unknown): v is number => Number.isInteger(v) && (v as number) >= MESH_MIN && (v as number) <= MESH_MAX;
/** Rounded so that nudging there and back is exactly zero again. */
export const tidy = (v: number) => Math.round(Math.min(MESH_OFFSET_LIMIT, Math.max(-MESH_OFFSET_LIMIT, v)) * 1e9) / 1e9 + 0;

export function createMesh(cols = MESH_MIN, rows = MESH_MIN): OutputMesh {
  const dim = (v: number) => Math.min(MESH_MAX, Math.max(MESH_MIN, Math.round(v) || MESH_MIN));
  const c = dim(cols);
  const r = dim(rows);
  return { cols: c, rows: r, offsets: Array.from({ length: c * r }, (): Vec2 => [0, 0]) };
}

/** A usable mesh, or undefined when the grid itself is unusable; bad points become zero. */
export function sanitizeMesh(raw: unknown): OutputMesh | undefined {
  if (typeof raw !== 'object' || raw === null) return undefined;
  const { cols, rows, offsets } = raw as Record<string, unknown>;
  if (!isDim(cols) || !isDim(rows) || !Array.isArray(offsets) || offsets.length !== cols * rows) return undefined;
  return {
    cols,
    rows,
    offsets: offsets.map((o: unknown): Vec2 => (
      Array.isArray(o) && o.length === 2 && Number.isFinite(o[0]) && Number.isFinite(o[1])
        ? [tidy(o[0] as number), tidy(o[1] as number)]
        : [0, 0]
    )),
  };
}

export const isFlatMesh = (mesh: OutputMesh | undefined): boolean =>
  !mesh || mesh.offsets.every((o) => o[0] === 0 && o[1] === 0);

export const cloneMesh = (mesh: OutputMesh): OutputMesh => ({
  cols: mesh.cols,
  rows: mesh.rows,
  offsets: mesh.offsets.map((o): Vec2 => [o[0], o[1]]),
});

