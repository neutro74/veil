// The proxy engines strip COOP and COEP themselves, but not Document-Isolation-Policy. Left in, it puts a
// proxied frame in an agent cluster of its own, cut off from Veil's page and the site's other frames, which
// is what broke spawn.co's game frame and CoolMathGames for some people. This checks the built worker.
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const swPath = fileURLToPath(new URL('../public/sw.js', import.meta.url));
if (!existsSync(swPath)) {
  console.error('headers: public/sw.js is missing; run `npm run build` first.');
  process.exit(1);
}
const sw = readFileSync(swPath, 'utf8');
const needed = [
  'function unisolate(r)',
  "r.headers.has('document-isolation-policy')",
  "headers.delete('document-isolation-policy')",
  '$scramjetController.route(event).then(unisolate)',
  'uv.fetch(event).then(unisolate)',
];
const missing = needed.filter((s) => !sw.includes(s));
if (missing.length) {
  console.error('headers: the built service worker is missing the Document-Isolation-Policy fix:');
  for (const m of missing) console.error('  -', m);
  process.exit(1);
}
console.log('headers: Document-Isolation-Policy is stripped from Scramjet and Ultraviolet responses');
