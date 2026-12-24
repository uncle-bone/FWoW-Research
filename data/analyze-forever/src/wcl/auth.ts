// Warcraft Logs v2 OAuth: Authorization Code flow with PKCE.
// A public client needs no secret, so the whole flow runs in the browser.
// Docs: https://www.warcraftlogs.com/api/docs

// Each WCL flavor (www, classic, forever, sod, ...) is its own host with its
// own OAuth + API endpoints. Tokens are stored per host.
export type Host = string; // e.g. "www", "forever"
const base = (host: Host) => `https://${host}.warcraftlogs.com`;

const LS_TOKEN = (host: Host) => `af.wcl.token.${host}`;
const SS_HOST = 'af.wcl.host';
const LS_CLIENT = 'af.wcl.clientId';
const SS_VERIFIER = 'af.wcl.verifier';
const SS_STATE = 'af.wcl.state';
const SS_RETURN = 'af.wcl.return';

interface StoredToken {
  accessToken: string;
  expiresAt: number;
}

export function getClientId(): string {
  return localStorage.getItem(LS_CLIENT) || import.meta.env.VITE_WCL_CLIENT_ID || '';
}

export function setClientId(id: string) {
  localStorage.setItem(LS_CLIENT, id.trim());
}

export function redirectUri(): string {
  return window.location.origin + window.location.pathname;
}

export function getToken(host: Host = 'www'): string | null {
  const raw = localStorage.getItem(LS_TOKEN(host));
  if (!raw) return null;
  try {
    const t = JSON.parse(raw) as StoredToken;
    if (Date.now() > t.expiresAt - 60_000) return null;
    return t.accessToken;
  } catch {
    return null;
  }
}

export function signedInHosts(): Host[] {
  return Object.keys(localStorage)
    .filter((k) => k.startsWith('af.wcl.token.'))
    .map((k) => k.slice('af.wcl.token.'.length))
    .filter((h) => getToken(h));
}

/** Forgets a sign-in that Warcraft Logs no longer accepts. */
export function forgetToken(host: Host) {
  localStorage.removeItem(LS_TOKEN(host));
}

export function logout() {
  for (const k of Object.keys(localStorage)) if (k.startsWith('af.wcl.token.')) localStorage.removeItem(k);
}

function randomString(len = 64): string {
  // Two characters per random byte, so 32 of them carry 128 random bits.
  const bytes = crypto.getRandomValues(new Uint8Array(len / 2));
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
}

async function challengeFor(verifier: string): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(verifier));
  return btoa(String.fromCharCode(...new Uint8Array(digest)))
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
}

/** Redirects the browser to Warcraft Logs to sign in. */
export async function login(host: Host = 'www', returnHash = window.location.hash) {
  const clientId = getClientId();
  if (!clientId) throw new Error('Set a Warcraft Logs client ID first.');
  const verifier = randomString(96);
  const state = randomString(32);
  sessionStorage.setItem(SS_VERIFIER, verifier);
  sessionStorage.setItem(SS_STATE, state);
  sessionStorage.setItem(SS_RETURN, returnHash);
  sessionStorage.setItem(SS_HOST, host);
  const params = new URLSearchParams({
    client_id: clientId,
    response_type: 'code',
    redirect_uri: redirectUri(),
    code_challenge: await challengeFor(verifier),
    code_challenge_method: 'S256',
    state,
  });
  window.location.assign(`${base(host)}/oauth/authorize?${params}`);
}

/** Call once on startup: finishes the redirect if ?code= is in the URL. */
export async function handleRedirect(): Promise<void> {
  const url = new URL(window.location.href);
  const code = url.searchParams.get('code');
  if (!code) return;
  const state = url.searchParams.get('state');
  const verifier = sessionStorage.getItem(SS_VERIFIER);
  const returnHash = sessionStorage.getItem(SS_RETURN) || '';
  // Strip the query string either way so a reload does not retry.
  window.history.replaceState(null, '', redirectUri() + returnHash);
  if (!verifier || state !== sessionStorage.getItem(SS_STATE)) {
    throw new Error('Login state mismatch, please try again.');
  }
  const host = sessionStorage.getItem(SS_HOST) || 'www';
  const res = await fetch(`${base(host)}/oauth/token`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'authorization_code',
      client_id: getClientId(),
      code,
      redirect_uri: redirectUri(),
      code_verifier: verifier,
    }),
  });
  sessionStorage.removeItem(SS_VERIFIER);
  sessionStorage.removeItem(SS_STATE);
  if (!res.ok) throw new Error(`Token exchange failed (${res.status})`);
  const json = await res.json();
  const token: StoredToken = {
    accessToken: json.access_token,
    expiresAt: Date.now() + (json.expires_in ?? 3600) * 1000,
  };
  localStorage.setItem(LS_TOKEN(host), JSON.stringify(token));
}
