// Stands in for the Claude Code task behind questions about the weekly report (docs/ask.md) in local runs. The real one
// sends its plans to the live site and cannot reach this computer. This gives the same prompt to the claude command,
// with no tools, and sends the plan to the local Worker (npm run dev:worker).
import { spawn } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';

const PORT = 8799, WORKER = 'http://127.0.0.1:8787/api/plan';
const task = readFileSync(new URL('../worker/claude-ask-task.md', import.meta.url), 'utf8');
const PROMPT = task.slice(0, task.indexOf('## Sending the plan')) + `Reply with the JSON file's text only, without a code block. ${task.slice(task.indexOf('The file holds'), task.indexOf('The reply is'))}`;

function claude(text) {
  return new Promise((done, fail) => {
    const run = spawn('claude', ['-p', '--model', 'claude-haiku-5-5', '--effort', 'low', '--tools', '', '--strict-mcp-config', '--setting-sources', '', '--no-session-persistence', '--system-prompt', PROMPT], { stdio: ['pipe', 'pipe', 'inherit'] });
    let out = '';
    run.stdout.on('data', (part) => out += part);
    run.on('error', fail);
    run.on('close', () => done(out));
    run.stdin.end(`<routine-fire-payload>\n${text}\n</routine-fire-payload>`);
  });
}

createServer(async (request, response) => {
  // Any website open in a browser here could reach this address, but not with this header. It is CLAUDE_ASK_TOKEN in .dev.vars.example.
  if (request.headers.authorization !== 'Bearer local') return response.writeHead(401).end();
  let body = '';
  for await (const part of request) body += part;
  response.setHeader('Content-Type', 'application/json').end(JSON.stringify({ type: 'routine_fire' }));
  try {
    const out = await claude(JSON.parse(body).text);
    const sent = await fetch(WORKER, { method: 'POST', body: out.slice(out.indexOf('{'), out.lastIndexOf('}') + 1) });
    console.log(sent.status, await sent.text());
  } catch (error) {
    console.error('No plan:', error.message);
  }
}).listen(PORT, '127.0.0.1', () => console.log(`Waiting for questions on http://127.0.0.1:${PORT}`));
