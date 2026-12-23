import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import pkg from './package.json' with { type: 'json' };

export default defineConfig({
  plugins: [react()],
  base: './',
  // Attached to problem reports so a report names the build it came from.
  define: { __APP_VERSION__: JSON.stringify(pkg.version) },
  server: {
    port: 5173,
    // Problem reports go to the local Worker when it runs (npm run dev:worker).
    proxy: { '/api/report': 'http://127.0.0.1:8787', '/api/ticket': 'http://127.0.0.1:8787' },
  },
});
