// The code map (.claude/skills/code-map) is what a new session reads instead of the code, so it must name every file.
import assert from 'node:assert/strict';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { test } from 'node:test';

const map = readFileSync('.claude/skills/code-map/SKILL.md', 'utf8').replaceAll('\r\n', '\n');
const sections = new Map([...map.matchAll(/^## `([\w/]+)\/`\n([\s\S]*?)(?=^## |$(?![\s\S]))/gm)].map(([, folder, text]) => [folder, text]));
/** The files a section lists: the names in front of the dash. */
const listed = (text) => [...text.matchAll(/^\* (.+?) - /gm)].flatMap(([, names]) => [...names.matchAll(/`([^`]+)`/g)].map(([, name]) => name));

const folders = ['src', 'worker', 'scripts', ...readdirSync('src', { withFileTypes: true }).filter((entry) => entry.isDirectory()).map((entry) => 'src/' + entry.name)];

test('the map names every source file, and only files that exist', () => {
  assert.deepEqual([...sections.keys()].sort(), folders.sort());
  for (const folder of folders) {
    const files = readdirSync(folder, { withFileTypes: true }).filter((entry) => entry.isFile() && /\.(tsx?|mjs|py|css)$/.test(entry.name)).map((entry) => entry.name);
    const names = listed(sections.get(folder));
    assert.deepEqual(files.filter((file) => !names.includes(file)), [], `not in the map: ${folder}`);
    assert.deepEqual(names.filter((name) => !existsSync(`${folder}/${name}`)), [], `in the map, but gone: ${folder}`);
  }
});

test('every path named in the map and in AGENTS.md exists', () => {
  const text = map + readFileSync('AGENTS.md', 'utf8');
  const paths = [...text.matchAll(/`((?:src|worker|scripts|test|docs|public|\.claude)\/[\w./-]*)`/g)].map(([, path]) => path);
  assert.deepEqual(paths.filter((path) => !existsSync(path)), []);
});
