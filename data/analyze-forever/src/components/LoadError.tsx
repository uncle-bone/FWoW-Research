import { useState } from 'react';
import type { Host } from '../wcl/auth';
import { getClientId, login } from '../wcl/auth';

/** Why a page could not load, with a way on: sign-in when that is the reason (it returns to this page), or else another try. */
export function LoadError({ message, signInTo, onRetry = () => location.reload() }: { message: string; signInTo?: Host | null; onRetry?: () => void }) {
  const [failed, setFailed] = useState<string | null>(null);
  return (
    <div className="error" role="alert">
      {failed ?? message}{' '}
      {signInTo && getClientId() && (
        <button className="secondary" onClick={() => login(signInTo).catch((e) => setFailed(String(e.message ?? e)))}>
          Sign in with Warcraft Logs
        </button>
      )}
      {!signInTo && <button className="secondary" onClick={onRetry}>Try again</button>}
    </div>
  );
}
