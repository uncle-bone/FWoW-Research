// Builds the site and measures the JavaScript a visitor downloads (NFR-PERF-3).
// The size is a guide, not a limit: going over it prints a note and never fails the build.
import { readdirSync, readFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { build } from 'vite';

const GUIDE_KB = 300;
await build({ logLevel: 'warn', build: { chunkSizeWarningLimit: 1000 } });
const dir = new URL('../dist/assets/', import.meta.url);
const total = readdirSync(dir).filter((name) => name.endsWith('.js'))
  .reduce((sum, name) => sum + gzipSync(readFileSync(new URL(name, dir))).length, 0) / 1000;
console.log(`Note: JavaScript is ${total.toFixed(0)} KB gzip, ${total > GUIDE_KB ? 'over' : 'within'} the ${GUIDE_KB} KB guide.`);
