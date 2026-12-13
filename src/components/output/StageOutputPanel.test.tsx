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
});
