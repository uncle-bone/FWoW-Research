import { Component, useEffect, useState, type ReactNode } from 'react';

/** Short code for an error: the same problem in the same build gives the same code. */
export function errorCode(error: unknown): string {
  const text = error instanceof Error ? `${error.name}: ${error.message}\n${error.stack ?? ''}` : String(error);
  let hash = 0;
  for (let i = 0; i < text.length; i++) hash = (Math.imul(hash, 31) + text.charCodeAt(i)) | 0;
  return `E-${(hash >>> 0).toString(36).toUpperCase().padStart(7, '0')}`;
}

/** Shows a message instead of a blank page when something inside it cannot be drawn. */
export class ErrorBoundary extends Component<{ children: ReactNode }, { error: unknown; failed: boolean }> {
  state = { error: null as unknown, failed: false };
  static getDerivedStateFromError(error: unknown) {
    return { error, failed: true };
  }
  componentDidCatch(error: unknown) {
    console.error(errorCode(error), error);
  }
  render() {
    if (!this.state.failed) return this.props.children;
    return (
      <div className="card crash" role="alert">
        <h2>This page stopped working</h2>
        <p>Reloading usually fixes it, especially if the site was updated while this tab was open.</p>
        <p className="muted small">Error code <b className="report-number">{errorCode(this.state.error)}</b> · version {__APP_VERSION__}</p>
        <div className="home-actions">
          <button className="primary" onClick={() => location.reload()}>Reload page</button>
          <button className="secondary" onClick={() => { location.hash = '/'; location.reload(); }}>Go to start</button>
        </div>
      </div>
    );
  }
}

/** Errors outside drawing (clicks, timers, requests) leave the page up, so they get a small notice. */
export function ErrorNotice() {
  const [code, setCode] = useState<string | null>(null);
  useEffect(() => {
    // Browser extensions raise errors in the page too; only report our own scripts.
    const ours = (error: unknown) => error instanceof Error && Boolean(error.stack?.includes(location.origin));
    const show = (error: unknown) => {
      if (!ours(error)) return;
      console.error(errorCode(error), error);
      setCode(errorCode(error));
    };
    const onError = (event: ErrorEvent) => show(event.error);
    const onRejection = (event: PromiseRejectionEvent) => show(event.reason);
    window.addEventListener('error', onError);
    window.addEventListener('unhandledrejection', onRejection);
    return () => {
      window.removeEventListener('error', onError);
      window.removeEventListener('unhandledrejection', onRejection);
    };
  }, []);
  if (!code) return null;
  return (
    <div className="error-notice" role="alert">
      <span>Something went wrong. If the page looks off, reload it. <span className="muted">Code {code}</span></span>
      <button className="secondary" onClick={() => location.reload()}>Reload</button>
      <button className="report-close" aria-label="Close" onClick={() => setCode(null)}>×</button>
    </div>
  );
}
