import { useState } from 'react';
import type { Host } from '../wcl/auth';
import { getClientId, login } from '../wcl/auth';

/** Why a page could not load, with a sign-in button when that is the reason. Sign-in returns to this page. */
export function LoadError({ message, signInTo }: { message: string; signInTo?: Host | null }) {
  const [failed, setFailed] = useState<string | null>(null);
  return (
    <div className="error" role="alert">
      {failed ?? message}{' '}
      {signInTo && getClientId() && (
        <button className="secondary" onClick={() => login(signInTo).catch((e) => setFailed(String(e.message ?? e)))}>
          Sign in with Warcraft Logs
        </button>
      )}
    </div>
  );
}
