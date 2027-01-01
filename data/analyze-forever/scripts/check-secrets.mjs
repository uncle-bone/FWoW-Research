// Says which secrets the live Worker still needs (NFR-DONE-1). Reads their names only; Cloudflare never shows the values.
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const REQUIRED = ['TURNSTILE_SECRET', 'DISCORD_WEBHOOK_URL', 'WCL_CLIENT_ID', 'WCL_CLIENT_SECRET', 'DISCORD_BOT_TOKEN', 'DISCORD_CHANNEL_ID', 'CLAUDE_FIRE_URL', 'CLAUDE_FIRE_TOKEN'];
/** Without these Claude investigates a report but cannot start a fix. */
const OPTIONAL = ['CLAUDE_FIX_URL', 'CLAUDE_FIX_TOKEN'];

const list = spawnSync(process.execPath, ['node_modules/wrangler/bin/wrangler.js', 'secret', 'list', '--format', 'json'], { encoding: 'utf8' });
if (list.status !== 0) {
  console.error('The secrets could not be listed. Is Wrangler signed in?\n' + list.stderr);
  process.exit(1);
}
const names = new Set(JSON.parse(list.stdout.slice(list.stdout.indexOf('['))).map((secret) => secret.name));
if (names.has('ASK_LOCAL')) {
  console.error('ASK_LOCAL is set on the live Worker. It is for local runs only: remove it with `npx wrangler secret delete ASK_LOCAL`.');
  process.exit(1);
}
const ASK = ['CLAUDE_ASK_URL', 'CLAUDE_ASK_TOKEN', 'ACCESS_TEAM', 'ACCESS_AUD', 'ASK_EMAILS'].filter((name) => !names.has(name));
if (ASK.length) console.log(`Note: questions about the weekly report are off. Not set: ${ASK.join(', ')}.`);
const missing = REQUIRED.filter((name) => !names.has(name));
if (!/^VITE_WCL_CLIENT_ID=\S+/m.test(readFileSync('.env.production', 'utf8'))) missing.push('VITE_WCL_CLIENT_ID (.env.production)');
for (const name of OPTIONAL) if (!names.has(name)) console.log(`Note: ${name} is not set, so approved fixes do not start by themselves.`);
if (missing.length) {
  console.error('Missing: ' + missing.join(', '));
  process.exit(1);
}
console.log('All required secrets are set.');
