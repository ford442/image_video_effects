import React from 'react';
import { render, screen, fireEvent } from '@testing-library/react';
import { describe, it, expect, vi, afterEach } from 'vitest';
import { ErrorBoundary } from './ErrorBoundary';
import { installChunkLoadRecovery, isChunkLoadError } from '../utils/chunkLoadRecovery';
import { allowConsoleErrors } from '../test-utils/consoleErrors';

// jsdom cannot reload; the recovery prompt tries to.
allowConsoleErrors(/Not implemented: navigation/);


let cleanupPrompt: (() => void) | undefined;

function Boom({ message }: { message: string }): React.ReactElement {
  throw new Error(message);
}

describe('ErrorBoundary', () => {
  afterEach(() => {
    vi.restoreAllMocks();
    cleanupPrompt?.();
  });

  it('renders a fallback for its area while siblings keep rendering', () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    render(
      <div>
        <span>sibling ok</span>
        <ErrorBoundary area="Graph Lab"><Boom message="kaboom" /></ErrorBoundary>
      </div>
    );
    expect(screen.getByText('sibling ok')).toBeTruthy();
    expect(screen.getByTestId('error-boundary-graph-lab').textContent).toContain('kaboom');
    expect(screen.getByText('Try again')).toBeTruthy();
  });

  it('offers reload for a failed lazy chunk', () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    render(
      <ErrorBoundary area="Renderer">
        <Boom message="Failed to fetch dynamically imported module: /assets/x.js" />
      </ErrorBoundary>
    );
    expect(screen.getByText('Reload')).toBeTruthy();
  });

  it('clears the error when resetKey changes', () => {
    vi.spyOn(console, 'error').mockImplementation(() => {});
    const { rerender } = render(
      <ErrorBoundary area="AI VJ" resetKey={1}><Boom message="x" /></ErrorBoundary>
    );
    rerender(<ErrorBoundary area="AI VJ" resetKey={2}><span>fine</span></ErrorBoundary>);
    expect(screen.getByText('fine')).toBeTruthy();
  });
});

describe('chunkLoadRecovery', () => {
  it('detects chunk errors only', () => {
    expect(isChunkLoadError(new TypeError('Failed to fetch dynamically imported module: a.js'))).toBe(true);
    expect(isChunkLoadError(new Error('Unable to preload CSS for /assets/a.css'))).toBe(true);
    expect(isChunkLoadError(new Error('null is not an object'))).toBe(false);
    expect(isChunkLoadError(undefined)).toBe(false);
  });

  it('shows a single reload prompt on vite:preloadError', () => {
    const uninstall = installChunkLoadRecovery(window);
    const ev = new Event('vite:preloadError', { cancelable: true });
    window.dispatchEvent(ev);
    window.dispatchEvent(new Event('vite:preloadError', { cancelable: true }));
    expect(ev.defaultPrevented).toBe(true);
    const prompts = screen.getAllByText('A new version is available. Reload to continue.');
    expect(prompts.length).toBe(1);
    cleanupPrompt = () => prompts.forEach((p) => p.parentElement?.remove());
    fireEvent.click(screen.getByText('Reload'), {}); // jsdom reload is a no-op
    uninstall();
  });
});
