import { createRef } from 'react';
import { fireEvent, render, screen, waitFor } from '@testing-library/react';
import type { RendererManager } from '../../renderer/RendererManager';
import { resetStageControllerForTests } from '../../output/stageController';
import { StageOutputPanel } from './StageOutputPanel';
import { defaultOutputEntry } from '../../output/outputLayout';
import { getOutputLayoutStore } from '../../output/outputLayoutStore';

function managerWithBackend(withBackend: boolean) {
  const ref = createRef<RendererManager | null>() as { current: RendererManager | null };
  const backend = {
    attachOutput: vi.fn(async () => ({ ok: true })),
    detachOutput: vi.fn(),
    setOutputConfig: vi.fn(),
    setOutputSize: vi.fn(),
    getOutputStatus: vi.fn(() => []),
  };
  ref.current = {
    getOutputBackend: () => (withBackend ? backend : null),
    onBackendReady: vi.fn(() => () => undefined),
  } as unknown as RendererManager;
  return { ref, backend };
}

describe('StageOutputPanel', () => {
  afterEach(() => {
    resetStageControllerForTests();
    localStorage.clear();
  });

  it('opens a stage window and shows its calibration card', () => {
    const { ref } = managerWithBackend(true);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    expect(ref.current?.onBackendReady).toHaveBeenCalled();
    fireEvent.click(screen.getByText('Open stage window'));
    expect(open).toHaveBeenCalledWith(expect.stringContaining('mode=stage&output=stage-1'), 'pixelocity-stage-stage-1', expect.any(String));
    expect(screen.getByText('stage-1')).toBeTruthy();
    expect(screen.getByLabelText('Test pattern')).toBeTruthy();
    expect(screen.getByLabelText(/Corner pin for stage-1/)).toBeTruthy();
    open.mockRestore();
  });

  it('explains that stage outputs need the WebGPU renderer', () => {
    const { ref } = managerWithBackend(false);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    expect(screen.getByRole('alert').textContent).toMatch(/WebGPU renderer/);
    expect((screen.getByText('Open stage window') as HTMLButtonElement).disabled).toBe(true);
  });

  it('lists saved outputs from the project file and reopens them (a missing display degrades with a note)', async () => {
    getOutputLayoutStore().replaceAll([
      { ...defaultOutputEntry('stage-1', 'Left'), display: { label: 'Gone', left: 4000, top: 0, width: 1920, height: 1080 } },
      { ...defaultOutputEntry('stage-2', 'Parked'), enabled: false },
    ], 'project');
    const { ref } = managerWithBackend(true);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    expect(screen.getByText('Saved outputs')).toBeTruthy();
    expect(screen.getByText(/Parked/).textContent).toMatch(/parked/);
    fireEvent.click(screen.getByText('Reopen outputs'));
    await waitFor(() => expect(open).toHaveBeenCalledTimes(1));
    expect(open.mock.calls[0]?.[0]).toContain('output=stage-1');
    expect(await screen.findByRole('status')).toBeTruthy();
    expect(screen.getByRole('status').textContent).toMatch(/placement is unavailable/);
    open.mockRestore();
  });

  it('offers the pacing master as an opt-in per output, off by default', () => {
    const { ref, backend } = managerWithBackend(true);
    const pacing = { setPacingMaster: vi.fn(), paceTick: vi.fn(), getPacingStatus: vi.fn(() => ({ mode: 'main', master: null, fallback: null, ticks: 0, fallbacks: 0, lastTickAgeMs: null })) };
    Object.assign(backend, pacing);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    fireEvent.click(screen.getByText('Open stage window'));
    const box = screen.getByLabelText('Pace the renderer from this output') as HTMLInputElement;
    expect(box.checked).toBe(false);
    expect(screen.queryByLabelText('Pacing status')).toBeNull();
    fireEvent.click(box);
    expect(box.checked).toBe(true);
    expect(screen.getByLabelText('Pacing status').textContent).toMatch(/waiting for the stage to go live/);
    // Not live yet, so the renderer is not handed to it.
    expect(pacing.setPacingMaster).toHaveBeenLastCalledWith(null);
    open.mockRestore();
  });

  it('types a program crop into an output and sends it to the renderer', () => {
    const { ref } = managerWithBackend(true);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    fireEvent.click(screen.getByText('Open stage window'));
    const field = screen.getByLabelText('Crop X') as HTMLInputElement;
    fireEvent.change(field, { target: { value: '0.4' } });
    fireEvent.keyDown(field, { key: 'Enter' });
    expect(getOutputLayoutStore().get('stage-1')?.crop).toEqual({ x: 0.4, y: 0, width: 0.6, height: 1 });
    fireEvent.click(screen.getByText('Whole program'));
    expect(getOutputLayoutStore().get('stage-1')?.crop).toEqual({ x: 0, y: 0, width: 1, height: 1 });
    open.mockRestore();
  });

  it('sets an edge-blend width and shows how much of the program it shares', () => {
    const { ref } = managerWithBackend(true);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    fireEvent.click(screen.getByText('Open stage window'));
    const set = (label: string, value: string) => {
      fireEvent.change(screen.getByLabelText(label), { target: { value } });
      fireEvent.keyDown(screen.getByLabelText(label), { key: 'Enter' });
    };
    set('Crop W', '0.625');
    set('Right', '0.4');
    expect(getOutputLayoutStore().get('stage-1')?.blend.right).toBe(0.4);
    expect(screen.getByText(/0\.250 of the program/)).toBeTruthy();
    open.mockRestore();
  });

  it('adds a warp mesh, shows its points to drag, resizes and removes it', () => {
    const { ref } = managerWithBackend(true);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    fireEvent.click(screen.getByText('Open stage window'));
    expect(screen.queryByLabelText('mesh point 1,1')).toBeNull();
    fireEvent.click(screen.getByText('Add mesh'));
    expect(screen.getAllByLabelText(/^mesh point/)).toHaveLength(9);
    expect(screen.queryByLabelText('top-left')).toBeNull();
    fireEvent.change(screen.getByLabelText('Mesh columns'), { target: { value: '5' } });
    expect(screen.getAllByLabelText(/^mesh point/)).toHaveLength(15);
    expect(getOutputLayoutStore().get('stage-1')?.mesh).toMatchObject({ cols: 5, rows: 3 });
    fireEvent.click(screen.getByLabelText('Edit mesh points'));
    expect(screen.getByLabelText('top-left')).toBeTruthy();
    fireEvent.click(screen.getByText('Remove mesh'));
    expect(getOutputLayoutStore().get('stage-1')?.mesh).toBeUndefined();
    expect(screen.getByText('Add mesh')).toBeTruthy();
    open.mockRestore();
  });

  it('saves the rig as a preset, restores it, and exports / imports it as a file', async () => {
    const { ref } = managerWithBackend(true);
    const stageWin = { closed: false, postMessage: vi.fn(), focus: vi.fn(), close: vi.fn() };
    const open = vi.spyOn(window, 'open').mockReturnValue(stageWin as unknown as Window);
    render(<StageOutputPanel rendererRef={ref} onClose={() => undefined} />);
    const button = (text: string) => screen.getByText(text) as HTMLButtonElement;
    fireEvent.change(screen.getByLabelText('Preset name'), { target: { value: 'Club' } });
    expect(button('Save rig').disabled).toBe(true); // nothing is open yet
    fireEvent.click(button('Open stage window'));
    const crop = screen.getByLabelText('Crop X');
    fireEvent.change(crop, { target: { value: '0.4' } });
    fireEvent.keyDown(crop, { key: 'Enter' });
    fireEvent.click(button('Save rig'));
    expect(screen.getByLabelText('Preset status').textContent).toBe('Saved "Club" (1 output).');

    fireEvent.click(button('Whole program'));
    expect(getOutputLayoutStore().get('stage-1')?.crop.x).toBe(0);
    fireEvent.click(button('Restore rig'));
    expect(getOutputLayoutStore().get('stage-1')?.crop.x).toBe(0.4);

    let blob: Blob | null = null;
    const create = vi.fn((b: Blob) => { blob = b; return 'blob:x'; });
    vi.stubGlobal('URL', Object.assign(URL, { createObjectURL: create, revokeObjectURL: vi.fn() }));
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => undefined);
    fireEvent.click(button('Export JSON'));
    expect(click).toHaveBeenCalledTimes(1);
    const input = screen.getByLabelText('Import preset file');
    const contents = localStorage.getItem('pixelocity.calibrationPresets.v1') ?? '';
    expect((blob as Blob | null)?.size).toBe(contents.length);
    fireEvent.change(input, { target: { files: [{ size: contents.length, text: async () => contents }] } });
    await waitFor(() => expect(screen.getByLabelText('Preset status').textContent).toMatch(/Imported "Club \(2\)"/));
    expect((screen.getByLabelText('Rig preset') as HTMLSelectElement).value).toBe('Club (2)');
    fireEvent.change(input, { target: { files: [{ size: 2, text: async () => '{}' }] } });
    await waitFor(() => expect(screen.getByLabelText('Preset status').textContent).toMatch(/not a calibration preset/));
    click.mockRestore();
    vi.unstubAllGlobals();
    open.mockRestore();
  });
});
