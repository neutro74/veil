import { defineConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { runJob } from './scripts/wax/run-job.mjs';
import { waxMiddleware } from './scripts/wax/service.mjs';

// The WaX fallback runner: build a job from the editor's source and patch the served a18 client.
function waxRun() {
  const middleware = (req, res, next) => {
    const path = (req.url || '').split('?')[0];
    if (req.method !== 'POST' || path !== '/wax/run') return next();
    let body = '';
    req.on('data', (c) => {
      body += c;
      if (body.length > 4_000_000) req.destroy();
    });
    req.on('end', () => {
      try {
        const out = runJob(JSON.parse(body || '{}').source);
        res.statusCode = 200;
        res.setHeader('content-type', 'application/json');
        res.setHeader('cache-control', 'no-store');
        res.end(JSON.stringify(out));
      } catch (e) {
        res.statusCode = 500;
        res.setHeader('content-type', 'application/json');
        res.end(JSON.stringify({ ok: false, error: String((e && e.message) || e) }));
      }
    });
  };
  return {
    name: 'wax-run',
    configureServer(server) {
      server.middlewares.use(middleware);
      server.middlewares.use(waxMiddleware);
    },
    configurePreviewServer(server) {
      server.middlewares.use(middleware);
      server.middlewares.use(waxMiddleware);
    },
  };
}

// Relative base and a single script, so the build runs from any folder, including a StaticDelivr subpath.
export default defineConfig({
  base: './',
  plugins: [svelte(), waxRun()],
  // Veil WaX's analyser worker (src/lib/wax/luau.worker.js) imports modules.
  worker: { format: 'es' },
  build: { minify: process.env.NOMIN ? false : undefined, sourcemap: !!process.env.NOMIN,
    outDir: 'dist',
    emptyOutDir: true,
    target: 'es2022',
    chunkSizeWarningLimit: 1200,
    rolldownOptions: { output: { codeSplitting: false } },
  },
});
