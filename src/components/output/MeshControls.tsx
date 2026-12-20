/**
 * MeshControls — the warp grid on top of the corner pin, for curved surfaces
 * (docs/STAGE_OUTPUTS.md).
 */
import { createMesh, isFlatMesh, MESH_MAX, MESH_MIN, meshFolds, resampleMesh } from '../../output/meshWarp';
import type { StageController, StageInfo } from '../../output/stageController';

const SIZES = Array.from({ length: MESH_MAX - MESH_MIN + 1 }, (_, i) => MESH_MIN + i);

export function MeshControls({ stage, controller }: { stage: StageInfo; controller: StageController }) {
    const { mesh, corners } = stage.config;
    const resize = (cols: number, rows: number) =>
        controller.updateConfig(stage.id, (c) => (c.mesh ? { ...c, mesh: resampleMesh(c.mesh, cols, rows) } : c));
    return (
        <fieldset style={{ border: '1px solid #2a2a38', borderRadius: 4, padding: 6 }}>
            <legend title="A grid of control points on top of the corner pin, for curved surfaces. Set the corners first.">Warp mesh</legend>
            {!mesh ? (
                <button onClick={() => {
                    controller.updateConfig(stage.id, (c) => ({ ...c, mesh: createMesh() }));
                    controller.setMeshEdit(stage.id, true);
                }}>Add mesh</button>
            ) : (
                <>
                    <div style={{ display: 'flex', gap: 8 }}>
                        <label>
                            Columns{' '}
                            <select aria-label="Mesh columns" value={mesh.cols} onChange={(e) => resize(Number(e.target.value), mesh.rows)}>
                                {SIZES.map((n) => <option key={n} value={n}>{n}</option>)}
                            </select>
                        </label>
                        <label>
                            Rows{' '}
                            <select aria-label="Mesh rows" value={mesh.rows} onChange={(e) => resize(mesh.cols, Number(e.target.value))}>
                                {SIZES.map((n) => <option key={n} value={n}>{n}</option>)}
                            </select>
                        </label>
                    </div>
                    <label style={{ display: 'block', marginTop: 4 }}>
                        <input type="checkbox" aria-label="Edit mesh points" checked={stage.meshEdit}
                            onChange={(e) => controller.setMeshEdit(stage.id, e.target.checked)} /> Edit mesh points
                    </label>
                    <div style={{ display: 'flex', gap: 6, marginTop: 4 }}>
                        <button disabled={isFlatMesh(mesh)}
                            onClick={() => controller.updateConfig(stage.id, (c) => ({ ...c, mesh: createMesh(mesh.cols, mesh.rows) }))}>
                            Flatten
                        </button>
                        <button onClick={() => controller.updateConfig(stage.id, ({ mesh: _gone, ...c }) => c)}>Remove mesh</button>
                    </div>
                    {meshFolds(corners, mesh)
                        ? <div style={{ color: '#ff8a8a' }}>The mesh folds over itself: part of the picture is drawn twice.</div>
                        : null}
                </>
            )}
        </fieldset>
    );
}
