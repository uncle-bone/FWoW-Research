import { defineConfig, type Plugin } from 'vite';
import react from '@vitejs/plugin-react';
import pkg from './package.json' with { type: 'json' };

/** Knowledge base pages are imported as text. */
const markdown: Plugin = {
  name: 'markdown', enforce: 'pre',
  transform: (text, id) => id.endsWith('.md') ? { code: 'export default ' + JSON.stringify(text), map: null } : undefined,
};

export default defineConfig({
  plugins: [react(), markdown],
  base: './',
  // Attached to problem reports so a report names the build it came from.
  define: { __APP_VERSION__: JSON.stringify(pkg.version) },
  server: {
    port: 5173,
    // Problem reports and questions go to the local Worker when it runs (npm run dev:worker).
    proxy: { '/api/ask': 'http://127.0.0.1:8787', '/api/report': 'http://127.0.0.1:8787', '/api/ticket': 'http://127.0.0.1:8787' },
  },
});
