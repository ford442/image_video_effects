import React from 'react';
import { isChunkLoadError } from '../utils/chunkLoadRecovery';

export interface ErrorBoundaryProps {
  /** Short name shown in the fallback, e.g. "Renderer", "Graph Lab", "AI VJ". */
  area: string;
  children?: React.ReactNode;
  /** Changing this value clears a caught error (e.g. a new shader id). */
  resetKey?: unknown;
  /** Compact inline fallback instead of a panel-sized one. */
  compact?: boolean;
}

interface State {
  error: Error | null;
  prevResetKey: unknown;
}

/**
 * Keeps one failing area (renderer, Graph Lab, AI panels) from blanking the whole app.
 * A failed lazy chunk (stale HTML after a redeploy) gets a reload button instead of "retry".
 */
export class ErrorBoundary extends React.Component<ErrorBoundaryProps, State> {
  override state: State = { error: null, prevResetKey: this.props.resetKey };

  static getDerivedStateFromError(error: unknown): Partial<State> {
    return { error: error instanceof Error ? error : new Error(String(error)) };
  }

  static getDerivedStateFromProps(props: ErrorBoundaryProps, state: State): Partial<State> | null {
    if (props.resetKey !== state.prevResetKey) {
      return { error: null, prevResetKey: props.resetKey };
    }
    return null;
  }

  override componentDidCatch(error: unknown, info: React.ErrorInfo): void {
    console.error(`[ErrorBoundary:${this.props.area}]`, error, info.componentStack);
  }

  private retry = (): void => this.setState({ error: null });

  override render(): React.ReactNode {
    const { error } = this.state;
    if (!error) return this.props.children;
    const chunk = isChunkLoadError(error);
    return (
      <div
        role="alert"
        data-testid={`error-boundary-${this.props.area.toLowerCase().replace(/\s+/g, '-')}`}
        style={{
          padding: this.props.compact ? 8 : 16,
          margin: 8,
          border: '1px solid #ff6b6b',
          borderRadius: 6,
          background: 'rgba(40, 0, 0, 0.85)',
          color: '#ffd6d6',
          fontSize: 13,
        }}
      >
        <strong>{this.props.area} hit an error.</strong>
        <div style={{ margin: '6px 0', opacity: 0.85 }}>
          {chunk
            ? 'A new version of the app was deployed. Reload to get it.'
            : error.message || 'Unknown error'}
        </div>
        {chunk ? (
          <button type="button" onClick={() => window.location.reload()}>Reload</button>
        ) : (
          <button type="button" onClick={this.retry}>Try again</button>
        )}
      </div>
    );
  }
}
