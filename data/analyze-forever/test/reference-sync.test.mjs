import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { handOff, names, turnCalls } from '../scripts/reference-sync.mjs';

const line = (type, content, more) => JSON.stringify({ type, message: { content }, ...more });

test('a folder is found in every spelling, and not in a longer name', () => {
  for (const text of ['cd /b/repos/Site-one; ls', 'B:\\repos\\Site-one\\src\\a.ts', 'B:/repos/Site-one', '"b:/repos/site-one/x"']) {
    assert.ok(names(text, 'B:\\repos\\Site-one'), text);
    assert.ok(!names(text, 'B:\\repos\\Site'), text);
  }
});

test('only the tool calls since the last message of the user count', () => {
  const transcript = [
    line('user', 'first request'), line('assistant', [{ type: 'tool_use', input: { command: 'old' } }]),
    line('user', [{ type: 'text', text: 'second request' }]), line('assistant', [{ type: 'tool_use', input: { file_path: 'new' } }]),
    line('user', [{ type: 'tool_result', content: 'done' }]), line('user', [{ type: 'text', text: 'hook note' }], { isMeta: true }),
    'not json', line('assistant', [{ type: 'text', text: 'bye' }]),
  ].join('\n');
  assert.deepEqual(turnCalls(transcript), ['new']);
});

test('the hand-off names the place on both sides', () => {
  const text = handOff([{ root: '/site', update: 'reference', code: 'src/a.ts:1', reference: 'src/reference/b.ts:2', problem: 'Says 90%, does 80%.' }]);
  for (const part of ['/site', 'src/a.ts:1', 'src/reference/b.ts:2', 'Says 90%, does 80%.']) assert.ok(text.includes(part), part);
});

test('the hook points at the script', () => {
  const [{ hooks: [hook] }] = JSON.parse(readFileSync('.claude/settings.json', 'utf8')).hooks.Stop;
  assert.equal(hook.command, 'node');
  assert.deepEqual(hook.args, ['${CLAUDE_PROJECT_DIR}/scripts/reference-sync.mjs']);
});
