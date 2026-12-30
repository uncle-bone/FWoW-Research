import { useEffect, useRef } from 'react';

/** Public key of the CAPTCHA (Cloudflare Turnstile). Its secret lives only in the Worker. */
const SITE_KEY = '0x4AAAAAAG8C3SYWLxG_1bY3';
const SCRIPT = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

interface TurnstileApi {
  render(host: HTMLElement, options: Record<string, unknown>): string;
  remove(id: string): void;
}
declare global {
  interface Window { turnstile?: TurnstileApi }
}

let loading: Promise<TurnstileApi> | null = null;

/** Loaded when the form first opens, so the rest of the site never contacts Turnstile. */
function loadTurnstile() {
  loading ??= new Promise<TurnstileApi>((resolve, reject) => {
    const script = document.createElement('script');
    script.src = SCRIPT;
    script.onload = () => window.turnstile ? resolve(window.turnstile) : reject(new Error('Turnstile did not start'));
    script.onerror = () => { script.remove(); reject(new Error('Turnstile did not load')); };
    document.head.append(script);
  }).catch(error => { loading = null; throw error; });
  return loading;
}

/** A token works once: change `key` to get a new one after an attempt. */
export function Turnstile({ onToken, onError }: { onToken: (token: string | null) => void; onError: () => void }) {
  const host = useRef<HTMLDivElement>(null);
  const callbacks = useRef({ onToken, onError });
  callbacks.current = { onToken, onError };
  useEffect(() => {
    let live = true;
    let id: string | undefined;
    let api: TurnstileApi | undefined;
    loadTurnstile().then(loaded => {
      if (!live || !host.current) return;
      api = loaded;
      id = loaded.render(host.current, {
        sitekey: SITE_KEY, action: 'report', theme: 'dark', size: 'flexible',
        // The widget is in managed mode: Cloudflare decides who has to tick a box, and only they see it.
        appearance: 'interaction-only',
        callback: (token: string) => callbacks.current.onToken(token),
        'expired-callback': () => callbacks.current.onToken(null),
        'error-callback': () => { callbacks.current.onError(); return true; },
      });
    }).catch(() => live && callbacks.current.onError());
    return () => { live = false; if (id) api?.remove(id); };
  }, []);
  return <div className="report-captcha" ref={host} />;
}
