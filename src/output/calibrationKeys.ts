/**
 * calibrationKeys.ts — keyboard calibration, shared by the control panel and
 * keys forwarded from a stage window.
 *
 *   1–4 / Tab (Shift+Tab)  select a corner (TL, TR, BR, BL)
 *   arrows                 move it 1 output pixel (Shift ×10, Alt ×0.25)
 *   t                      next test pattern
 *   o                      outline on / off
 *   m                      mesh points on / off (adds a 3×3 mesh if there is none);
 *                          then Tab steps through the points and arrows move one.
 *                          1–4 go back to the corners.
 */

import { createMesh, nudgeMeshPoint } from './meshWarp';
import { nudgeCorner, TEST_PATTERNS, type OutputConfig } from './outputConfig';

export interface CalibrationKeyState {
  config: OutputConfig;
  selected: number;
  /** Arrows and Tab act on the mesh's control points instead of the corners. */
  meshEdit?: boolean;
  meshSelected?: number;
}

export interface KeyMods {
  shift?: boolean;
  alt?: boolean;
}

/** The new state, or null when the key means nothing to calibration. */
export function applyCalibrationKey(
  state: CalibrationKeyState,
  key: string,
  mods: KeyMods,
  outputSize: { width: number; height: number },
): CalibrationKeyState | null {
  const selected = ((state.selected % 4) + 4) % 4;
  const mesh = state.meshEdit ? state.config.mesh : undefined;
  const points = mesh ? mesh.cols * mesh.rows : 0;
  const point = mesh ? Math.min(points - 1, Math.max(0, state.meshSelected ?? 0)) : 0;
  if (key === 'm' || key === 'M') {
    if (mesh) return { ...state, meshEdit: false };
    const next = state.config.mesh ?? createMesh();
    return {
      ...state,
      config: state.config.mesh ? state.config : { ...state.config, mesh: next },
      meshEdit: true,
      // Start on the middle point: a new mesh bends there first.
      meshSelected: Math.floor(next.rows / 2) * next.cols + Math.floor(next.cols / 2),
    };
  }
  if (key === 'Tab') {
    if (mesh) return { ...state, meshSelected: (point + (mods.shift ? points - 1 : 1)) % points };
    return { ...state, selected: (selected + (mods.shift ? 3 : 1)) % 4 };
  }
  if (key === '1' || key === '2' || key === '3' || key === '4') {
    return { ...state, selected: Number(key) - 1, ...(state.meshEdit ? { meshEdit: false } : {}) };
  }
  if (key === 't' || key === 'T') {
    const i = TEST_PATTERNS.indexOf(state.config.testPattern);
    const next = TEST_PATTERNS[(i + 1) % TEST_PATTERNS.length] ?? 'none';
    return { ...state, config: { ...state.config, testPattern: next } };
  }
  if (key === 'o' || key === 'O') return { ...state, config: { ...state.config, outline: !state.config.outline } };
  const px = mods.shift ? 10 : mods.alt ? 0.25 : 1;
  const sx = px / Math.max(1, outputSize.width);
  const sy = px / Math.max(1, outputSize.height);
  const delta: Record<string, [number, number]> = {
    ArrowLeft: [-sx, 0],
    ArrowRight: [sx, 0],
    ArrowUp: [0, -sy],
    ArrowDown: [0, sy],
  };
  const d = delta[key];
  if (!d) return null;
  if (mesh) return { ...state, meshSelected: point, config: { ...state.config, mesh: nudgeMeshPoint(mesh, point, d[0], d[1]) } };
  return { ...state, selected, config: nudgeCorner(state.config, selected, d[0], d[1]) };
}
