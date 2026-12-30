// The quality gate (NFR-DONE-4). The checks run together; only the bot tests wait, because they need the build.
import { spawn } from 'node:child_process';

const checks = {
  'App types': ['node_modules/typescript/bin/tsc', '--noEmit', '-p', '.'],
  'Worker types': ['node_modules/typescript/bin/tsc', '--noEmit', '-p', 'worker'],
  'Game version tests': ['--test', 'test/game-version.test.mjs'],
  'Worker tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/worker.test.mjs'],
  'Price and gear tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/prices.test.mjs'],
  'Weekly report tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/week.test.mjs', 'test/ask.test.mjs'],
  'Raid buff tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/raid-buffs.test.mjs'],
  'Pull list tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/pull-list.test.mjs'],
  'Rotation tests': ['--test', 'test/rotation.test.mjs'],
  'Saved log tests': ['--test', 'test/saved-logs.test.mjs'],
  'Elixir tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/elixirs.test.mjs'],
  'Reference tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/reference.test.mjs'],
  'Reference check tests': ['--test', 'test/reference-sync.test.mjs'],
  'Code map tests': ['--test', 'test/code-map.test.mjs'],
  'Seasonal tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/seasonal.test.mjs'],
  'Raid marker tests': ['--test', '--disable-warning=ExperimentalWarning', 'test/raid-markers.test.mjs'],
  'Build and size': ['scripts/bundle-size.mjs'],
  'Licence list': ['scripts/third-party.mjs', '--check'],
  'Secret scan': ['scripts/secret-scan.mjs'],
};
const afterBuild = { 'Bot tests': ['--test', 'test/bot.test.mjs'] };
const failed = [];
const run = ([name, args]) => new Promise((done) => {
  const start = Date.now();
  let output = '';
  const child = spawn(process.execPath, args);
  child.stdout.on('data', (data) => { output += data; });
  child.stderr.on('data', (data) => { output += data; });
  child.on('close', (code) => {
    console.log(`${code ? 'FAILED' : 'ok    '} ${name} (${((Date.now() - start) / 1000).toFixed(1)}s)`);
    for (const note of output.match(/^Note: .*$/gm) ?? []) console.log('       ' + note);
    if (code) failed.push(`\n--- ${name} ---\n${output}`);
    done(code);
  });
});
await Promise.all(Object.entries(checks).map(async ([name, args]) => {
  const code = await run([name, args]);
  if (name === 'Build and size' && !code) await Promise.all(Object.entries(afterBuild).map(run));
}));
console.log(failed.join('\n'));
if (failed.length) process.exitCode = 1;
