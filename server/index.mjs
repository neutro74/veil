// Shroud's Node side, for two jobs:
//  - the Wisp relay the page sends traffic through (/wisp/), plus accounts and Shroud's API behind it;
//  - a local static host for development and tests, with BASE_PATH to mimic a CDN subfolder.
import http from 'node:http';
import { createReadStream, statSync, existsSync, appendFileSync, mkdtempSync, copyFileSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { DatabaseSync } from 'node:sqlite';
import { join, extname, normalize, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { server as wisp, logging } from '@mercuryworkshop/wisp-js/server';
import { runJob } from '../scripts/wax/run-job.mjs';
import { waxMiddleware } from '../scripts/wax/service.mjs';
import { httpRelay, stats } from './http-relay.mjs';
import { resolveKey, mediaInfo, makeInvite, saveMedia, MAX_MEDIA } from './accounts.mjs';
import { linkReturn } from './link.mjs';
import { mirror, mirroredMedia } from './chat.mjs';

// A picture or clip of a mirrored Discord post, from Discord's own hosts only, into the media store: its id.
async function discordMedia(url) {
  const u = new URL(url);
  if (u.protocol !== 'https:' || !/^(cdn\.discordapp\.com|media\.discordapp\.net)$/.test(u.hostname)) return null;
  const r = await fetch(u, { signal: AbortSignal.timeout(20000) });
  if (!r.ok || Number(r.headers.get('content-length') || 0) > MAX_MEDIA) return null;
  const buf = Buffer.from(await r.arrayBuffer());
  return buf.length <= MAX_MEDIA ? saveMedia(null, buf).id : null;
}
import { onNetPolicy } from './netpolicy.mjs';
import { serveArt } from './art.mjs';
import { serveStream, serveDownload, servePic } from './youtube.mjs';
import { MEDIA_DIR, DATA_DIR, q } from './store.mjs';
import { timingSafeEqual } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { upgradeLive } from './live.mjs';
import { createCurtain } from './curtain.mjs';
import { setupFiltering } from './filtering.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const curtain = createCurtain({ root, dataDir: DATA_DIR });
const EMOTICONS = join(root, 'server', 'emoticons');
const PORT = Number(process.env.PORT || 8790);
const HOST = process.env.HOST || '127.0.0.1';
const TRUST_PROXY = process.env.TRUST_PROXY === '1';
const DIST = process.env.DIST || join(root, 'dist');
const SERVE_STATIC = process.env.STATIC !== '0';
const BASE_PATH = ('/' + (process.env.BASE_PATH || '').replace(/^\/|\/$/g, '') + '/').replace('//', '/');
const RELAY_KEY = process.env.RELAY_KEY || '';
const ORIGINS = (process.env.ORIGINS || '').split(',').map((s) => s.trim()).filter(Boolean);

logging.set_level(process.env.WISP_LOG === 'debug' ? logging.DEBUG : logging.WARN);
Object.assign(wisp.options, {
  allow_private_ips: false,
  allow_loopback_ips: false,
  allow_direct_ip: true,
  parse_real_ip: TRUST_PROXY,
  parse_real_ip_from: ['127.0.0.1', '::1'],
  stream_limit_total: 512,
  dns_result_order: 'ipv4first',
});
// UDP and blocked ports follow Site settings › Network.
onNetPolicy((p) => Object.assign(wisp.options, { allow_udp_streams: p.udp, port_whitelist: null, port_blacklist: p.blockedPorts.length ? p.blockedPorts : null }));
// Ad/tracker/malware filtering on the relay (off unless FILTER=1).
setupFiltering({ wisp });

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.json': 'application/json',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.webp': 'image/webp',
  '.wasm': 'application/wasm',
  '.woff2': 'font/woff2',
};

// A brotli copy beside a file (name + ".vbr", at least as new as the file) is sent instead when the browser
// takes br: the Roblox engine (WebClient.wasm, 104 MB) goes as 28 MB, which on this relay's ~1 MB/s upload is
// half a minute instead of two. Not ".br": the engine's loader asks for WebClient.wasm.br itself and wants it
// already decoded. The browser decodes it, so the page and its caches still see the plain file.
function brotliCopy(req, file, st) {
  if (!/\bbr\b/.test(String(req.headers['accept-encoding'] || ''))) return null;
  try {
    const bst = statSync(file + '.vbr');
    return bst.isFile() && bst.mtimeMs >= st.mtimeMs ? bst : null;
  } catch {
    return null;
  }
}

function sendFile(req, res, file) {
  let st;
  try {
    st = statSync(file);
    if (!st.isFile()) return false;
  } catch {
    return false;
  }
  const br = brotliCopy(req, file, st);
  res.writeHead(200, {
    'content-type': MIME[extname(file)] || 'application/octet-stream',
    'content-length': br ? br.size : st.size,
    ...(br ? { 'content-encoding': 'br' } : {}),
    vary: 'accept-encoding',
    'cache-control': 'no-cache',
    'access-control-allow-origin': '*',
    'access-control-expose-headers': 'content-length, content-range, accept-ranges',
    'cross-origin-resource-policy': 'cross-origin',
  });
  if (req.method === 'HEAD') res.end();
  else createReadStream(br ? file + '.vbr' : file).pipe(res);
  return true;
}

// The key arrives as /wisp/<key>/: a session token, the relay key, or 'pub' (sign-in only).
const keyOf = (url, pathKey) => (pathKey ? decodeURIComponent(pathKey) : url.searchParams.get('k') || '');

const relayOverHttp = httpRelay({ origins: ORIGINS });

const corsFor = (req) => ({ 'access-control-allow-origin': req.headers.origin || '*', vary: 'Origin' });

// The newest .ROBLOSECURITY in a Firefox profile, read from a temporary copy (Firefox keeps the file locked)
// that is deleted straight after.
function robloxTestCookie(profile) {
  const dir = mkdtempSync(join(tmpdir(), 'veil-rts-'));
  try {
    for (const f of ['cookies.sqlite', 'cookies.sqlite-wal']) if (existsSync(join(profile, f))) copyFileSync(join(profile, f), join(dir, f));
    const db = new DatabaseSync(join(dir, 'cookies.sqlite'), { readOnly: true });
    try {
      return db.prepare("SELECT value FROM moz_cookies WHERE host = '.roblox.com' AND name = '.ROBLOSECURITY' ORDER BY lastAccessed DESC LIMIT 1").get()?.value || '';
    } finally {
      db.close();
    }
  } catch {
    return '';
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

const MIRROR_CORS = { 'access-control-allow-origin': '*', 'access-control-expose-headers': '*' };
const PASS = ['content-type', 'content-length', 'content-range', 'accept-ranges', 'etag', 'last-modified', 'cache-control', 'expires', 'roblox-assetformat'];
async function mirrorRbxcdn(req, res, target) {
  const ctrl = new AbortController();
  req.on('close', () => ctrl.abort());
  try {
    const headers = { 'user-agent': 'Roblox/WinInet', accept: '*/*', 'accept-encoding': 'identity' };
    if (req.headers.range) headers.range = req.headers.range;
    const up = await fetch(target, { method: req.method, headers, redirect: 'follow', signal: ctrl.signal });
    // Readable cross-origin too: a published Veil runs on the CDN, and its player reaches this mirror from there.
    const out = { 'x-veil-mirror': '1', 'cross-origin-resource-policy': 'cross-origin', ...MIRROR_CORS };
    // fetch() unpacks a compressed body (Roblox's CDN gzips meshes even unasked), but Content-Length still
    // gives the packed size: passed on, the browser would stop reading there and hand the engine half a mesh.
    const packed = !!up.headers.get('content-encoding');
    for (const k of PASS) {
      const v = up.headers.get(k);
      if (v && !(packed && (k === 'content-length' || k === 'content-range' || k === 'accept-ranges'))) out[k] = v;
    }
    if (!out['cache-control']) out['cache-control'] = 'private, max-age=86400';
    res.writeHead(up.status, out);
    if (req.method === 'HEAD' || !up.body) return res.end();
    const reader = up.body.getReader();
    for (;;) {
      const { done, value } = await reader.read();
      if (done) break;
      if (!res.write(value)) await new Promise((r) => res.once('drain', r));
    }
    res.end();
  } catch {
    if (!res.headersSent) res.writeHead(502, { 'x-veil-mirror': '1' });
    res.end();
  }
}

const server = http.createServer((req, res) => {
  // Test instances (ROBLOX_PERF_LOG=1) log each request, relay keys hidden, to follow a device's test.
  if (process.env.ROBLOX_PERF_LOG === '1') {
    const t0 = Date.now();
    res.on('finish', () => console.log('req', req.method, (req.url || '').split('?')[0].replace(/^\/wisp\/[^/]+\//, '/wisp/<key>/').slice(0, 120), res.statusCode, `${Date.now() - t0}ms`, String(req.headers['x-forwarded-for'] || '').slice(0, 24)));
  }
  const url = new URL(req.url, 'http://x');

  // Decoy gate (server/curtain.mjs): when enabled and locked, answers with the decoy page.
  if (curtain.handle(req, res, url)) return;

  // Cross-origin WaX calls from the CDN build: answer the preflight and allow the POST.
  if (req.method === 'OPTIONS' && url.pathname.startsWith('/wax/')) {
    res.writeHead(204, { 'access-control-allow-origin': '*', 'access-control-allow-methods': 'POST, OPTIONS', 'access-control-allow-headers': 'content-type', 'access-control-max-age': '86400' });
    return res.end();
  }
  // WaX fallback runner: compile the editor's source into a job and patch the served a18 client.
  if (url.pathname.startsWith('/wax/') && url.pathname !== '/wax/run' && req.method === 'POST') return void waxMiddleware(req, res, () => { res.statusCode = 404; res.end('not found'); });
  if (url.pathname === '/wax/run' && req.method === 'POST') {
    const waxRoot = process.env.WAX_ROOT || '/home/davidc/wax';
    if (!existsSync(join(waxRoot, 'toolchain'))) {
      res.writeHead(503, { 'content-type': 'application/json', 'cache-control': 'no-store', 'access-control-allow-origin': '*' });
      return res.end(JSON.stringify({ ok: false, error: 'WaX run tools are not installed on this server' }));
    }
    let body = '';
    req.on('data', (c) => {
      body += c;
      if (body.length > 4_000_000) req.destroy();
    });
    req.on('end', () => {
      try {
        const out = runJob(JSON.parse(body || '{}').source);
        res.writeHead(200, { 'content-type': 'application/json', 'cache-control': 'no-store', 'access-control-allow-origin': '*' });
        res.end(JSON.stringify(out));
      } catch (e) {
        res.writeHead(500, { 'content-type': 'application/json', 'access-control-allow-origin': '*' });
        res.end(JSON.stringify({ ok: false, error: String((e && e.message) || e) }));
      }
    });
    return;
  }

  // Test instances only (ROBLOX_TEST_SESSION = a Firefox profile folder): hands the owner's Roblox session to
  // a signed-in Veil user, so a test device (a Chromebook) can play without signing in to Roblox. The cookie is
  // read from that profile at each request and never stored; nothing is served without a valid Veil session.
  const testSession = process.env.ROBLOX_TEST_SESSION && /^\/wisp\/([^/]+)\/roblox-test-session$/.exec(url.pathname);
  if (testSession && req.method === 'GET') {
    const auth = resolveKey(decodeURIComponent(testSession[1]));
    if (!auth || auth.kind === 'public' || auth.kind === 'open') {
      res.writeHead(401, { 'cache-control': 'no-store' });
      return res.end();
    }
    const cookie = robloxTestCookie(process.env.ROBLOX_TEST_SESSION);
    res.writeHead(cookie ? 200 : 404, { 'content-type': 'application/json', 'cache-control': 'no-store' });
    return res.end(JSON.stringify(cookie ? { cookie } : {}));
  }

  // Roblox's CDN for Veilblox's player (signed-in users only): the server fetches the public rbxcdn file
  // and sends it as a plain HTTPS download (readable from the CDN-hosted Veil too), so a slow device needn't run TLS in WebAssembly through
  // the relay for every asset while a game loads. Only *.rbxcdn.com; no cookies or user headers go on.
  const cdn = /^\/wisp\/([^/]+)\/rbxcdn\/([a-z0-9-]+(?:\.[a-z0-9-]+)*\.rbxcdn\.com)(\/.*)$/i.exec(url.pathname);
  if (cdn && req.method === 'OPTIONS') {
    res.writeHead(204, { ...MIRROR_CORS, 'access-control-allow-methods': 'GET, HEAD', 'access-control-allow-headers': 'range', 'access-control-max-age': '86400' });
    return res.end();
  }
  if (cdn && (req.method === 'GET' || req.method === 'HEAD')) {
    const auth = resolveKey(decodeURIComponent(cdn[1]));
    if (!auth || auth.kind === 'public' || auth.kind === 'open') {
      res.writeHead(401, MIRROR_CORS);
      return res.end();
    }
    mirrorRbxcdn(req, res, `https://${cdn[2].toLowerCase()}${cdn[3]}${url.search}`);
    return;
  }

  const h = /^\/wisp\/(?:([^/]+)\/)?h$/.exec(url.pathname);
  if (h) {
    const key = keyOf(url, h[1]);
    const auth = resolveKey(key);
    if (!auth) {
      res.writeHead(401, corsFor(req));
      return res.end();
    }
    return relayOverHttp(req, res, auth, key);
  }
  // Uploaded images (avatars, banners): public to anyone holding the unguessable address.
  const media = /^\/wisp\/media\/([a-f0-9]{32})$/.exec(url.pathname);
  if (media && (req.method === 'GET' || req.method === 'HEAD')) {
    const info = mediaInfo(media[1]);
    if (!info) {
      res.writeHead(404, corsFor(req));
      return res.end();
    }
    const head = { ...corsFor(req), 'content-type': info.type, 'accept-ranges': 'bytes', 'cache-control': 'public, max-age=31536000, immutable', 'cross-origin-resource-policy': 'cross-origin', 'x-content-type-options': 'nosniff' };
    // Videos (animated pictures and banners) are read in ranges.
    const range = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || '');
    if (range && (range[1] || range[2])) {
      let start = range[1] ? Number(range[1]) : info.size - Number(range[2]);
      let end = range[1] && range[2] ? Math.min(Number(range[2]), info.size - 1) : info.size - 1;
      if (start >= info.size || start > end) {
        res.writeHead(416, { ...head, 'content-range': `bytes */${info.size}` });
        return res.end();
      }
      res.writeHead(206, { ...head, 'content-range': `bytes ${start}-${end}/${info.size}`, 'content-length': end - start + 1 });
      if (req.method === 'HEAD') return res.end();
      return createReadStream(join(MEDIA_DIR, info.id), { start, end }).pipe(res);
    }
    res.writeHead(200, { ...head, 'content-length': info.size });
    if (req.method === 'HEAD') return res.end();
    return createReadStream(join(MEDIA_DIR, info.id)).pipe(res);
  }
  // YouTube: streams and downloads for signed-in people (the key is in the address, as a <video> can't send it),
  // pictures for anyone.
  const yts = /^\/wisp\/yt\/([^/]+)\/([\w-]{11})\/(\d+|download|audio)$/.exec(url.pathname);
  if (yts && (req.method === 'GET' || req.method === 'HEAD')) {
    const auth = resolveKey(decodeURIComponent(yts[1]));
    if (!auth?.user) {
      res.writeHead(401, corsFor(req));
      return res.end();
    }
    return void (yts[3] === 'download' ? serveDownload(yts[2], url.searchParams.get('q') ?? '720', req, res) : serveStream(yts[2], yts[3], req, res));
  }
  // Virtual machines' disk images (DATA_DIR/vm): read in ranges, by anyone, as the pages fetch only the blocks they use.
  // Content-addressed names, so cached for good.
  const vmf = /^\/wisp\/vm\/([A-Za-z0-9_-]{1,64}\.erofs)$/.exec(url.pathname);
  if (vmf && req.method === 'OPTIONS') {
    res.writeHead(204, { 'access-control-allow-origin': '*', 'access-control-allow-methods': 'GET, HEAD', 'access-control-allow-headers': 'range, if-range, cache-control', 'access-control-max-age': '86400' });
    return res.end();
  }
  if (vmf && (req.method === 'GET' || req.method === 'HEAD')) {
    const file = join(DATA_DIR, 'vm', vmf[1]);
    let size;
    try {
      size = statSync(file).size;
    } catch {
      res.writeHead(404, { 'access-control-allow-origin': '*' });
      return res.end();
    }
    const head = { 'access-control-allow-origin': '*', 'access-control-expose-headers': 'content-range, content-length, accept-ranges, etag', 'content-type': 'application/octet-stream', 'accept-ranges': 'bytes', 'cache-control': 'public, max-age=31536000, immutable', 'cross-origin-resource-policy': 'cross-origin', etag: `"${vmf[1]}"` };
    const range = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || '');
    if (range && (range[1] || range[2])) {
      const start = range[1] ? Number(range[1]) : Math.max(0, size - Number(range[2]));
      const end = range[1] && range[2] ? Math.min(Number(range[2]), size - 1) : size - 1;
      if (start >= size || start > end) {
        res.writeHead(416, { ...head, 'content-range': `bytes */${size}` });
        return res.end();
      }
      res.writeHead(206, { ...head, 'content-range': `bytes ${start}-${end}/${size}`, 'content-length': end - start + 1 });
      if (req.method === 'HEAD') return res.end();
      return createReadStream(file, { start, end }).pipe(res);
    }
    res.writeHead(200, { ...head, 'content-length': size });
    if (req.method === 'HEAD') return res.end();
    return createReadStream(file).pipe(res);
  }
  // Chat's Steam emoticons (server/emoticons, from tools/steam-emoticons.py): public, cached for a week.
  // …and the cloak's cover screenshots (server/covers, from tools/cloak-shots.mjs).
  const emo = /^\/wisp\/(emo|covers)\/([A-Za-z0-9_]{1,60}\.webp|index\.json)$/.exec(url.pathname);
  if (emo && req.method === 'GET') {
    const file = join(emo[1] === 'emo' ? EMOTICONS : join(root, 'server', 'covers'), emo[2]);
    if (!existsSync(file)) return void res.writeHead(404, { 'access-control-allow-origin': '*' }).end();
    res.writeHead(200, { 'content-type': emo[2].endsWith('.json') ? 'application/json' : 'image/webp', 'cache-control': 'public, max-age=604800', 'access-control-allow-origin': '*', 'cross-origin-resource-policy': 'cross-origin' });
    return void createReadStream(file).pipe(res);
  }
  const yti = /^\/wisp\/yti\/(.+)$/.exec(url.pathname);
  if (yti && req.method === 'GET') return void servePic(yti[1], url.search.slice(1) ? decodeURIComponent(url.search.slice(1)) : '', res);
  const art = /^\/wisp\/art\/(\d+)\/([\w.]+)$/.exec(url.pathname);
  if (art && req.method === 'GET') return void serveArt(art[1], art[2], req, res);
  const link = /^\/wisp\/link\/([a-z]+)\/return$/.exec(url.pathname);
  if (link && req.method === 'GET') return void linkReturn(link[1], url, res);
  // For the Discord bot on this machine. Only from this machine itself (not through Funnel, which adds
  // X-Forwarded-For), and only with the bot's key (BOT_KEY).
  if (url.pathname.startsWith('/wisp/internal/')) {
    const key = String(req.headers['x-bot-key'] ?? '');
    const want = process.env.BOT_KEY ?? '';
    const local = ['127.0.0.1', '::1', '::ffff:127.0.0.1'].includes(req.socket.remoteAddress) && !req.headers['x-forwarded-for'];
    if (!local || !want || key.length !== want.length || !timingSafeEqual(Buffer.from(key), Buffer.from(want))) return void res.writeHead(403).end();
    const reply = (code, body) => (res.writeHead(code, { 'content-type': 'application/json' }), res.end(JSON.stringify(body)));
    const linked = (discordId) =>
      q("SELECT u.id, u.username, u.display, u.role, l.verified FROM links l JOIN users u ON u.id = l.user WHERE l.kind = 'discord' AND l.ext_id = ? AND u.disabled = 0 ORDER BY l.verified DESC LIMIT 1").get(String(discordId));
    // Is a Discord account linked (and verified) to a Veil account?
    const who = /^\/wisp\/internal\/discord\/(\d{5,25})$/.exec(url.pathname);
    if (who && req.method === 'GET') {
      const row = linked(who[1]);
      return void reply(200, row ? { linked: true, verified: !!row.verified, username: row.username, display: row.display } : { linked: false });
    }
    const readJson = async (max) => {
      let raw = '';
      for await (const c of req) if ((raw += c).length > max) return null;
      try {
        return JSON.parse(raw);
      } catch {
        return null;
      }
    };
    // A new access token, made for a Veil admin whose Discord is verified as theirs.
    if (url.pathname === '/wisp/internal/invite' && req.method === 'POST') return void (async () => {
      const body = await readJson(4096);
      if (!body) return void reply(400, { error: 'bad request' });
      const row = /^\d{5,25}$/.test(String(body.discord)) ? linked(body.discord) : null;
      if (!row?.verified || row.role !== 'admin') return void reply(403, { error: 'not a Veil admin' });
      const inv = makeInvite({ role: 'member', maxUses: body.uses, expiresDays: body.days, note: body.note, by: row.id, via: 'from Discord' });
      reply(200, { code: inv.code, uses: inv.max_uses, expires: inv.expires, by: row.username });
    })().catch(() => res.headersSent || res.writeHead(500).end());
    // A post, edit or delete in a Discord channel that Veil's chat mirrors (chat.mjs mirror()).
    if (url.pathname === '/wisp/internal/mirror' && req.method === 'POST') return void (async () => {
      const body = await readJson(64 * 1024);
      if (!body) return void reply(400, { error: 'bad request' });
      const row = body.discord && /^\d{5,25}$/.test(String(body.discord)) ? linked(body.discord) : null;
      // Its pictures, copied here from Discord's CDN once (its links expire).
      let files = [];
      if (body.op !== 'delete' && Array.isArray(body.media) && body.media.length && !mirroredMedia(String(body.ext))) {
        files = (await Promise.all(body.media.slice(0, 10).map((u) => discordMedia(String(u)).catch(() => null)))).filter(Boolean);
      }
      try {
        reply(200, mirror({ ...body, files, author: row?.verified ? row.id : null }));
      } catch (e) {
        reply(e.status ?? 500, { error: e.message });
      }
    })().catch(() => res.headersSent || res.writeHead(500).end());
    return void res.writeHead(404).end();
  }
  // The newest published version, for the permanent link (launcher/index.html) and open copies of Shroud.
  // tools/release.sh writes it after each release.
  if (url.pathname === '/wisp/latest') {
    let body = '{}';
    try {
      body = readFileSync(join(DATA_DIR, 'latest.json'), 'utf8');
    } catch {}
    res.writeHead(200, { 'content-type': 'application/json', 'access-control-allow-origin': '*', 'cache-control': 'no-store' });
    return res.end(body);
  }
  // Roblox performance samples from the player's ?perf=1 overlay, for testing on real devices. Off
  // unless ROBLOX_PERF_LOG=1; appends one JSON line per sample to DATA_DIR/roblox-perf.log.
  if (url.pathname === '/wisp/roblox-perf' && req.method === 'POST' && process.env.ROBLOX_PERF_LOG === '1') {
    let body = '';
    req.on('data', (c) => { if ((body += c).length > 16384) req.destroy(); });
    req.on('end', () => {
      try {
        const line = JSON.stringify({ t: new Date().toISOString(), ...JSON.parse(body) });
        appendFileSync(join(DATA_DIR, 'roblox-perf.log'), line + '\n');
      } catch {}
      res.writeHead(204).end();
    });
    return;
  }
  if (url.pathname === '/health') {
    res.writeHead(200, { 'content-type': 'application/json' });
    return res.end(JSON.stringify({ ok: true, relay: '/wisp/', key: !!RELAY_KEY }));
  }
  // A folder asked for without its trailing slash (…/base, …/roblox-test): send the browser to the folder,
  // so the page's relative links resolve inside it.
  if (SERVE_STATIC && (req.method === 'GET' || req.method === 'HEAD') && !url.pathname.endsWith('/') && (url.pathname + '/' === BASE_PATH || (url.pathname.startsWith(BASE_PATH) && existsSync(join(DIST, decodeURIComponent(url.pathname.slice(BASE_PATH.length)), 'index.html'))))) {
    res.writeHead(301, { location: url.pathname + '/' + url.search });
    return res.end();
  }
  if (!SERVE_STATIC || (req.method !== 'GET' && req.method !== 'HEAD') || !url.pathname.startsWith(BASE_PATH)) {
    if (process.env.ROBLOX_PERF_LOG === '1') console.log('404', req.method, url.pathname);
    res.writeHead(404, { 'content-type': 'text/plain' });
    return res.end('Not found');
  }
  let path = decodeURIComponent(url.pathname.slice(BASE_PATH.length - 1));
  if (path.endsWith('/')) path += 'index.html';
  const file = normalize(join(DIST, path));
  if (file.startsWith(DIST) && sendFile(req, res, file)) return;
  if (process.env.ROBLOX_PERF_LOG === '1') console.log('404', req.method, url.pathname);
  res.writeHead(404, { 'content-type': 'text/plain' });
  res.end('Not found');
});

server.on('upgrade', (req, socket, head) => {
  const url = new URL(req.url, 'http://x');
  const live = /^\/wisp\/([^/]+)\/live$/.exec(url.pathname);
  if (live) {
    if (ORIGINS.length && !ORIGINS.includes(req.headers.origin)) return socket.destroy();
    return upgradeLive(req, socket, head, decodeURIComponent(live[1]));
  }
  const m = /^\/wisp\/(?:([^/]+)\/)?$/.exec(url.pathname);
  if (!m) return socket.destroy();
  if (ORIGINS.length && !ORIGINS.includes(req.headers.origin)) return socket.destroy();
  const auth = resolveKey(keyOf(url, m[1]));
  if (!auth || auth.kind === 'public') {
    socket.end('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
    return;
  }
  // wisp-js picks its protocol from a trailing slash, so the key has to go.
  req.url = '/wisp/';
  stats.sockets++;
  wisp.routeRequest(req, socket, head);
});

server.keepAliveTimeout = 65_000;
server.listen(PORT, HOST, () => {
  if (SERVE_STATIC && !existsSync(join(DIST, 'index.html'))) console.warn('shroud: dist/ is missing, run `npm run build`');
  const parts = [`relay ws://${HOST}:${PORT}/wisp/${RELAY_KEY ? ' (key required)' : ''}`];
  if (SERVE_STATIC) parts.push(`app http://${HOST}:${PORT}${BASE_PATH}`);
  console.log('shroud: ' + parts.join(', '));
});

for (const sig of ['SIGINT', 'SIGTERM']) process.on(sig, () => (server.close(), process.exit(0)));
