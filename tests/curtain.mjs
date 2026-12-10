// Checks the Curtain decoy gate: lock, unlock, search, tampering, traversal and pass-through.
import http from 'node:http';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { createCurtain } from '../server/curtain.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');

process.env.CURTAIN = '1';
process.env.CURTAIN_TRIGGER = 'letmein';
process.env.CURTAIN_SEARCH_TRIGGER = 'letmein';
process.env.CURTAIN_SECRET = 'test-secret';

const curtain = createCurtain({ root, dataDir: join(root, 'run', 'curtain-test'), decoyDir: join(root, 'deploy', 'curtain') });
const server = http.createServer((req, res) => {
  const url = new URL(req.url, 'http://x');
  if (curtain.handle(req, res, url)) return;
  res.writeHead(200, { 'content-type': 'text/plain' });
  res.end('APP');
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const base = `http://127.0.0.1:${server.address().port}`;
const get = (p, headers = {}) => fetch(base + p, { headers, redirect: 'manual' });
const post = (p, body, headers = {}) => fetch(base + p, { method: 'POST', body, headers, redirect: 'manual' });

let pass = 0;
let fail = 0;
const ok = (name, cond, extra = '') => {
  if (cond) { pass++; console.log('ok  ', name); }
  else { fail++; console.log('FAIL', name, extra); }
};

let r = await get('/');
let t = await r.text();
ok('locked GET / serves decoy', r.status === 200 && /This site has been blocked/.test(t) && /__curtain\.js/.test(t));

r = await get('/__curtain.js');
t = await r.text();
ok('script exposes only length', r.status === 200 && /n = 7/.test(t) && !/letmein/.test(t), t.slice(0, 80));

r = await get('/some/missing/page');
ok('locked unknown path serves 404 decoy', r.status === 404 && /available/.test(await r.text()));

r = await post('/__curtain/unlock', 'trigger=wrong');
ok('wrong trigger -> 401', r.status === 401);

r = await post('/__curtain/unlock', 'trigger=letmein');
const cookie = (r.headers.get('set-cookie') || '').split(';')[0];
ok('right trigger -> 200 + cookie', r.status === 200 && /^curtain=/.test(cookie), String(r.status));

r = await get('/', { cookie });
ok('unlocked -> app', r.status === 200 && (await r.text()) === 'APP');

r = await get('/wisp/anything');
ok('relay path is not gated', (await r.text()) === 'APP');
r = await get('/health');
ok('health is not gated', (await r.text()) === 'APP');
r = await get('/engine/a18wax/WebClient.wasm');
ok('engine path is not gated', (await r.text()) === 'APP');
r = await post('/wax/decompile', '{}');
ok('wax path is not gated', (await r.text()) === 'APP');

r = await post('/__curtain/search', 'q=letmein');
ok('search trigger -> 303 + cookie', r.status === 303 && /^curtain=/.test((r.headers.get('set-cookie') || '').split(';')[0]), String(r.status));

r = await get('/__curtain/asset/blocked/../../server/index.mjs');
ok('traversal blocked', r.status === 404, String(r.status));

r = await post('/', 'x=1');
ok('locked non-GET is 404', r.status === 404);

r = await get('/', { cookie: cookie.replace(/.$/, 'x') });
ok('tampered cookie rejected', /This site has been blocked/.test(await r.text()));

server.close();
console.log(`\n${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
