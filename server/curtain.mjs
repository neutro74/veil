// Curtain: a decoy gate in front of the app. When enabled, visitors who have not unlocked
// get a plain "blocked by the network" page instead of Veil; typing the configured phrase
// (or entering it in the page's search box) sets a signed cookie and reloads into the app.
//
// The mechanism is adapted from Interstellar's Masqr (AGPL-3.0-or-later,
// https://github.com/UseInterstellar/Interstellar), rewritten for Veil's node:http server.
// The decoy pages under deploy/curtain are original to Veil.
import { createHash, createHmac, randomBytes, timingSafeEqual } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, realpathSync, statSync, writeFileSync } from 'node:fs';
import { extname, join, sep } from 'node:path';

const COOKIE = 'curtain';
const DAY = 24 * 60 * 60 * 1000;
const BODY_LIMIT = 4096;

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.ico': 'image/x-icon',
  '.woff2': 'font/woff2',
};

const DEFAULT_CONFIG = {
  enabled: false,
  trigger: '',
  searchTrigger: '',
  sessionDays: 30,
  secureCookie: true,
  decoy: 'blocked',
  search: 'https://www.google.com/search?q=',
  decoyOnly: false,
  hosts: {},
};

// Turns "https://WWW.Example.com:443/x" and "example.com." into "example.com"; null if it is not a hostname.
export function normaliseHost(value) {
  let raw = String(value ?? '').trim().toLowerCase();
  if (!raw || /[\s/@\\]/.test(raw)) return null;
  if (raw.includes('://')) {
    try { raw = new URL(raw).host; } catch { return null; }
  }
  if (raw.startsWith('[')) {
    const close = raw.indexOf(']');
    if (close < 0) return null;
    raw = raw.slice(1, close);
  } else {
    const colon = raw.lastIndexOf(':');
    if (colon >= 0) {
      if (!/^\d+$/.test(raw.slice(colon + 1))) return null;
      raw = raw.slice(0, colon);
    }
  }
  if (raw.endsWith('.')) raw = raw.slice(0, -1);
  if (raw.startsWith('www.')) raw = raw.slice(4);
  if (!raw || raw.length > 253) return null;
  if (!/^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)*[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/.test(raw)) return null;
  return raw;
}

function readJson(file, fallback) {
  try { return JSON.parse(readFileSync(file, 'utf8')); } catch { return fallback; }
}

function writeJson(file, value) {
  mkdirSync(join(file, '..'), { recursive: true });
  writeFileSync(file, JSON.stringify(value, null, 2), { mode: 0o600 });
}

function parseCookies(header = '') {
  const out = {};
  for (const part of String(header).split(';')) {
    const i = part.indexOf('=');
    if (i < 0) continue;
    const name = part.slice(0, i).trim();
    if (name) out[name] = part.slice(i + 1).trim();
  }
  return out;
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    let size = 0;
    const chunks = [];
    req.on('data', (c) => {
      size += c.length;
      if (size > BODY_LIMIT) { reject(Object.assign(new Error('body too large'), { status: 413 })); req.destroy(); return; }
      chunks.push(c);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function formBody(text, type = '') {
  if (/application\/json/i.test(type)) {
    try { return JSON.parse(text || '{}'); } catch { return {}; }
  }
  return Object.fromEntries(new URLSearchParams(text || ''));
}

// Resolves a file inside `base`, refusing traversal and non-files.
function safeFile(base, relative) {
  let rel;
  try { rel = decodeURIComponent(String(relative || '')); } catch { return null; }
  const parts = rel.replace(/^\/+/, '').split(/[\\/]+/).filter(Boolean);
  if (!parts.length || parts.some((p) => p === '.' || p === '..')) return null;
  let realBase;
  let resolved;
  try {
    realBase = realpathSync(base);
    resolved = realpathSync(join(base, ...parts));
  } catch {
    return null;
  }
  if (resolved !== realBase && !resolved.startsWith(`${realBase}${sep}`)) return null;
  try { if (!statSync(resolved).isFile()) return null; } catch { return null; }
  return resolved;
}

function triggerScript(length) {
  return `(() => {
  const n = ${Number(length) || 0};
  if (!Number.isInteger(n) || n < 1) return;
  let typed = '', timer = null, sending = false;
  const submit = async () => {
    if (sending || typed.length !== n) return;
    const trigger = typed;
    typed = '';
    sending = true;
    try {
      const r = await fetch('/__curtain/unlock', {
        method: 'POST',
        credentials: 'same-origin',
        headers: { 'content-type': 'application/x-www-form-urlencoded;charset=UTF-8' },
        body: new URLSearchParams({ trigger }),
      });
      if (r.ok) location.reload();
    } catch {} finally { sending = false; }
  };
  addEventListener('keydown', (event) => {
    if (sending || event.isComposing || event.repeat || event.ctrlKey || event.metaKey || event.altKey) return;
    if (event.key === 'Escape') { typed = ''; clearTimeout(timer); return; }
    if (event.key === 'Backspace') { typed = typed.slice(0, -1); clearTimeout(timer); return; }
    if (event.key.length !== 1) return;
    typed += event.key;
    if (typed.length > n) typed = typed.slice(-n);
    clearTimeout(timer);
    if (typed.length === n) timer = setTimeout(submit, 350);
  }, true);
})();`;
}

// Builds the gate. `handle(req, res, url)` returns true when it answered the request.
export function createCurtain({ root, dataDir = join(root, 'data'), decoyDir = join(root, 'deploy', 'curtain') } = {}) {
  const configFile = process.env.CURTAIN_CONFIG || join(root, 'curtain.json');
  let cfg = { ...DEFAULT_CONFIG, ...(existsSync(configFile) ? readJson(configFile, {}) : {}) };

  if (process.env.CURTAIN === '1') cfg.enabled = true;
  if (process.env.CURTAIN_TRIGGER) cfg.trigger = process.env.CURTAIN_TRIGGER;
  if (process.env.CURTAIN_SEARCH_TRIGGER) cfg.searchTrigger = process.env.CURTAIN_SEARCH_TRIGGER;
  if (process.env.CURTAIN_DECOY) cfg.decoy = process.env.CURTAIN_DECOY;
  if (process.env.CURTAIN_DAYS) cfg.sessionDays = Number(process.env.CURTAIN_DAYS) || cfg.sessionDays;
  cfg.enabled = cfg.enabled === true || cfg.enabled === 'true' || cfg.enabled === 1;

  const hosts = cfg.hosts && typeof cfg.hosts === 'object' ? cfg.hosts : {};
  const knownTrigger = (host) => {
    const entry = host && hosts[host];
    if (entry && typeof entry.trigger === 'string') return entry.trigger;
    return typeof cfg.trigger === 'string' ? cfg.trigger : '';
  };
  const searchTriggerFor = (host) => {
    const entry = host && hosts[host];
    if (entry && typeof entry.searchTrigger === 'string') return entry.searchTrigger;
    return typeof cfg.searchTrigger === 'string' ? cfg.searchTrigger : '';
  };
  if (cfg.enabled && !knownTrigger(null) && !Object.keys(hosts).some((h) => typeof hosts[h]?.trigger === 'string' && hosts[h].trigger.trim())) {
    console.warn('curtain: enabled without a trigger, so the gate stays off');
    cfg.enabled = false;
  }

  const sessionMs = Math.max(1, Number(cfg.sessionDays) || 30) * DAY;
  const secretFile = join(dataDir, 'curtain-secret.json');
  let secret = String(process.env.CURTAIN_SECRET || '');
  if (!secret && existsSync(secretFile)) secret = String(readJson(secretFile, {}).secret || '');
  if (!secret) {
    secret = randomBytes(32).toString('hex');
    try { writeJson(secretFile, { secret }); } catch {}
  }

  // Decoy names are single folder names; anything else falls back to the default.
  const decoyName = (value) => {
    const name = String(value ?? '').trim().replace(/^\/+|\/+$/g, '');
    return /^[a-z0-9][a-z0-9-]*$/i.test(name) ? name : '';
  };
  const folderFor = (host) => {
    const entry = host && hosts[host];
    if (entry && typeof entry.decoy === 'string') {
      const named = decoyName(entry.decoy);
      if (named) return named;
    }
    if (host && existsSync(join(decoyDir, host, 'index.html'))) return host;
    return decoyName(cfg.decoy) || 'blocked';
  };
  const listed = (host) => !!(host && (hosts[host] || existsSync(join(decoyDir, host, 'index.html'))));

  const sha = (value) => createHash('sha256').update(String(value ?? '').trim()).digest();
  const matches = (a, b) => {
    const text = String(a ?? '').trim();
    const want = String(b ?? '').trim();
    if (!text || !want) return false;
    return timingSafeEqual(sha(text), sha(want));
  };
  const sign = (payload) => createHmac('sha256', secret).update(payload).digest('base64url');

  const authorized = (req) => {
    const parts = String(parseCookies(req.headers.cookie)[COOKIE] || '').split('.');
    if (parts.length !== 3) return false;
    const [expires, nonce, signature] = parts;
    const expected = Buffer.from(sign(`${expires}.${nonce}`));
    const actual = Buffer.from(signature);
    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) return false;
    return Number(expires) > Date.now();
  };

  const setSession = (req, res) => {
    const payload = `${Date.now() + sessionMs}.${randomBytes(12).toString('base64url')}`;
    const proto = String(req.headers['x-forwarded-proto'] || '').split(',')[0].trim();
    const secure = cfg.secureCookie !== false && (req.socket?.encrypted || proto === 'https');
    res.setHeader('Set-Cookie', `${COOKIE}=${payload}.${sign(payload)}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${Math.floor(sessionMs / 1000)}${secure ? '; Secure' : ''}`);
  };

  const sendDecoyFile = (req, res, file, status = 200) => {
    let text = readFileSync(file, 'utf8');
    if (extname(file).toLowerCase() === '.html' && !/src=["']\/__curtain\.js["']/.test(text)) {
      const tag = '<script src="/__curtain.js" defer></script>';
      text = /<\/body\s*>/i.test(text) ? text.replace(/<\/body\s*>/i, `${tag}</body>`) : `${text}${tag}`;
    }
    res.writeHead(status, {
      'content-type': MIME[extname(file).toLowerCase()] || 'application/octet-stream',
      'cache-control': 'no-store',
      'content-length': Buffer.byteLength(text),
    });
    res.end(req.method === 'HEAD' ? undefined : text);
  };

  const serveDecoy = (req, res, url) => {
    const host = normaliseHost(req.headers.host);
    const base = join(decoyDir, folderFor(host));
    const index = safeFile(base, 'index.html');
    if (url.pathname === '/' || url.pathname === '') {
      if (index) return sendDecoyFile(req, res, index, 200);
    }
    const notFound = safeFile(base, '404.html');
    if (notFound) return sendDecoyFile(req, res, notFound, 404);
    if (index) return sendDecoyFile(req, res, index, 200);
    res.writeHead(404, { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store' });
    res.end('Not Found');
  };

  const handleUnlock = async (req, res) => {
    res.setHeader('cache-control', 'no-store');
    let body;
    try { body = formBody(await readBody(req), req.headers['content-type']); }
    catch (e) { res.writeHead(e.status || 400, { 'content-type': 'application/json' }); return res.end(JSON.stringify({ ok: false, error: 'bad request' })); }
    const host = normaliseHost(req.headers.host);
    const trigger = typeof body.trigger === 'string' ? body.trigger : typeof body.password === 'string' ? body.password : '';
    if (!matches(trigger, knownTrigger(host))) {
      res.writeHead(401, { 'content-type': 'application/json' });
      return res.end(JSON.stringify({ ok: false, error: 'Invalid request' }));
    }
    setSession(req, res);
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ ok: true }));
  };

  const handleSearch = async (req, res) => {
    res.setHeader('cache-control', 'no-store');
    let body;
    try { body = formBody(await readBody(req), req.headers['content-type']); }
    catch { body = {}; }
    const host = normaliseHost(req.headers.host);
    const query = typeof body.q === 'string' ? body.q : '';
    if (matches(query, searchTriggerFor(host))) {
      setSession(req, res);
      res.writeHead(303, { location: '/' });
      return res.end();
    }
    const target = /^https:\/\//i.test(String(cfg.search || '')) ? String(cfg.search) : '';
    res.writeHead(303, { location: query && target ? `${target}${encodeURIComponent(query)}` : '/' });
    res.end();
  };

  function handle(req, res, url) {
    if (!cfg.enabled) return false;
    const path = url.pathname;
    if (path === '/health') return false;
    // Shared services stay reachable: the relay has its own key auth, and the engine/WaX API are used
    // by the CDN build too. Only the Pi-hosted app shell is gated.
    if (path === '/wisp' || path.startsWith('/wisp/')) return false;
    if (path === '/engine' || path.startsWith('/engine/')) return false;
    if (path.startsWith('/wax/')) return false;

    if (path === '/__curtain.js') {
      const host = normaliseHost(req.headers.host);
      const length = knownTrigger(host).trim().length;
      res.writeHead(200, { 'content-type': 'application/javascript; charset=utf-8', 'cache-control': 'no-store' });
      res.end(req.method === 'HEAD' ? undefined : triggerScript(length));
      return true;
    }
    if (path === '/__curtain/unlock') {
      if (req.method !== 'POST') { res.writeHead(405, { allow: 'POST' }); res.end(); }
      else void handleUnlock(req, res);
      return true;
    }
    if (path === '/__curtain/search') {
      if (req.method !== 'POST') { res.writeHead(405, { allow: 'POST' }); res.end(); }
      else void handleSearch(req, res);
      return true;
    }
    if (path.startsWith('/__curtain/asset/')) {
      const rest = path.slice('/__curtain/asset/'.length);
      const slash = rest.indexOf('/');
      const decoy = slash < 0 ? rest : rest.slice(0, slash);
      const rel = slash < 0 ? '' : rest.slice(slash);
      if (!/^[a-z0-9][a-z0-9-]*$/i.test(decoy)) { res.writeHead(404); res.end(); return true; }
      const file = safeFile(join(decoyDir, decoy), rel || '/');
      if (!file) { res.writeHead(404, { 'content-type': 'text/plain' }); res.end('Not Found'); return true; }
      res.writeHead(200, { 'content-type': MIME[extname(file).toLowerCase()] || 'application/octet-stream', 'cache-control': 'public, max-age=3600' });
      res.end(req.method === 'HEAD' ? undefined : readFileSync(file));
      return true;
    }

    if (authorized(req)) return false;
    const host = normaliseHost(req.headers.host);
    if (!knownTrigger(host) && !searchTriggerFor(host)) return false;
    if (cfg.decoyOnly && !listed(host)) return false;

    if (req.method === 'GET' || req.method === 'HEAD') { serveDecoy(req, res, url); return true; }
    res.writeHead(404, { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store' });
    res.end('Not Found');
    return true;
  }

  if (cfg.enabled) console.log(`curtain: gate on (decoy ${cfg.decoy || 'blocked'}, session ${cfg.sessionDays || 30} days)`);
  return { handle, authorized, folderFor, normaliseHost, config: cfg };
}
