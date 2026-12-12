#!/usr/bin/env node
// Starts the local Veil test stack and opens it as one Veil window:
//   1. the local Veil server, which is also the Wisp relay (/wisp/), unless it is already up on 8802;
//   2. Chromium with the RTX 3050 flags in --app mode (no tab bar), on its own test profile;
//   3. a fresh (or reused) Veil session for the local test account waxtest;
//   4. the .ROBLOSECURITY of the Roblox alt A5_O1, read from Chromium's cookie jar and copied into
//      Veilblox's IndexedDB so Veilblox is already signed in.
//
// Nothing secret is printed or written: the Veil token is kept at ~/.cache/veil-test/veil.token (0600)
// and the Roblox cookie stays in memory until it is injected into the page.
//
// Environment overrides: VEIL_TEST_PORT (8802), VEIL_TEST_CDP_PORT (9333), VEIL_TEST_USER (waxtest),
// VEIL_ALT_USER (A5_O1), CHROMIUM_BIN (/usr/bin/chromium-browser).

import { spawn, execFileSync } from 'node:child_process';
import {
  closeSync,
  copyFileSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  openSync,
  readFileSync,
  rmSync,
  writeFileSync,
  chmodSync,
} from 'node:fs';
import { createDecipheriv, createHash, pbkdf2Sync, randomBytes } from 'node:crypto';
import { homedir, tmpdir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { DatabaseSync } from 'node:sqlite';

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '..', '..');
const CACHE = join(homedir(), '.cache', 'veil-test');
const SERVER_PORT = Number(process.env.VEIL_TEST_PORT || 8802);
const CDP_PORT = Number(process.env.VEIL_TEST_CDP_PORT || 9333);
const TEST_USER = process.env.VEIL_TEST_USER || 'waxtest';
const ALT_USER = process.env.VEIL_ALT_USER || 'A5_O1';
const CHROMIUM = process.env.CHROMIUM_BIN || '/usr/bin/chromium-browser';
const CHROME_PROFILE = join(CACHE, 'chromium');
const TOKEN_FILE = join(CACHE, 'veil.token');
const APP_URL = `http://127.0.0.1:${SERVER_PORT}/`;
const DATA_DIR = process.env.DATA_DIR || join(ROOT, 'data');

const GPU_ENV = {
  __NV_PRIME_RENDER_OFFLOAD: '1',
  __GLX_VENDOR_LIBRARY_NAME: 'nvidia',
  __EGL_VENDOR_LIBRARY_FILENAMES: '/usr/share/glvnd/egl_vendor.d/10_nvidia.json',
  VK_DRIVER_FILES: '/usr/share/vulkan/icd.d/nvidia_icd.x86_64.json',
};

mkdirSync(CACHE, { recursive: true, mode: 0o700 });
try {
  chmodSync(CACHE, 0o700);
} catch {}

const log = (...parts) => {
  const line = `[${new Date().toISOString()}] ${parts.join(' ')}`;
  try {
    console.log(line);
  } catch {}
  try {
    writeFileSync(join(CACHE, 'launch.log'), line + '\n', { flag: 'a' });
  } catch {}
};

function fail(message) {
  log('error:', message);
  try {
    execFileSync('notify-send', ['-u', 'critical', 'Veil test', message], { timeout: 4000 });
  } catch {}
  process.exit(1);
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function httpOk(url, timeout = 1200) {
  try {
    const res = await fetch(url, { signal: AbortSignal.timeout(timeout) });
    return res.ok;
  } catch {
    return false;
  }
}

async function veilHealth() {
  try {
    const res = await fetch(`http://127.0.0.1:${SERVER_PORT}/health`, { signal: AbortSignal.timeout(1200) });
    if (!res.ok) return null;
    const body = await res.json();
    return body?.ok ? body : null;
  } catch {
    return null;
  }
}

/* ---------- local Veil server (also the Wisp relay) ---------- */

async function ensureServer() {
  const health = await veilHealth();
  if (health) {
    log(`server already up on ${SERVER_PORT} (relay ${health.relay || '/wisp/'})`);
    return;
  }

  if (!existsSync(join(ROOT, 'dist', 'index.html'))) {
    fail(`dist/index.html is missing. Build local Veil first (npm run build with VITE_WISP=ws://127.0.0.1:${SERVER_PORT}/wisp/).`);
  }

  log(`starting local Veil server on ${SERVER_PORT} (static + Wisp relay)…`);
  const out = openSync(join(CACHE, 'server.log'), 'a');
  const child = spawn(process.execPath, ['--max-http-header-size=81920', 'server/index.mjs'], {
    cwd: ROOT,
    env: { ...process.env, PORT: String(SERVER_PORT), HOST: '127.0.0.1' },
    detached: true,
    stdio: ['ignore', out, out],
  });
  child.unref();
  closeSync(out);
  writeFileSync(join(CACHE, 'server.pid'), `${child.pid}\n`, { mode: 0o600 });

  for (let i = 0; i < 100; i++) {
    if (await veilHealth()) {
      log(`server up on ${SERVER_PORT}`);
      return;
    }
    if (child.exitCode !== null) break;
    await sleep(200);
  }
  fail(`the local Veil server did not come up; see ${join(CACHE, 'server.log')}`);
}

/* ---------- Veil test-account session ---------- */

function ensureVeilToken() {
  const dbPath = join(DATA_DIR, 'shroud.db');
  if (!existsSync(dbPath)) fail(`no local account database at ${dbPath}`);

  let db;
  try {
    db = new DatabaseSync(dbPath);
    db.exec('PRAGMA busy_timeout = 5000');
  } catch (err) {
    fail(`could not open ${dbPath}: ${err.message}`);
  }

  const user = db.prepare('SELECT id, username FROM users WHERE username = ? COLLATE NOCASE').get(TEST_USER);
  if (!user) {
    db.close();
    fail(`the local test account "${TEST_USER}" is not in ${dbPath}`);
  }

  if (existsSync(TOKEN_FILE)) {
    const token = readFileSync(TOKEN_FILE, 'utf8').trim();
    if (/^u\.[A-Za-z0-9_-]{24,}$/.test(token)) {
      const hash = createHash('sha256').update(token).digest('hex');
      const row = db.prepare('SELECT 1 AS ok FROM sessions WHERE hash = ? AND user = ?').get(hash, user.id);
      if (row) {
        db.close();
        log(`reusing Veil session for ${user.username}`);
        return token;
      }
    }
  }

  const token = 'u.' + randomBytes(24).toString('base64url');
  const now = Date.now();
  db.prepare('INSERT INTO sessions (hash, user, created, seen, agent) VALUES (?, ?, ?, ?, ?)').run(
    createHash('sha256').update(token).digest('hex'),
    user.id,
    now,
    now,
    'Veil test launcher',
  );
  db.close();
  writeFileSync(TOKEN_FILE, token, { mode: 0o600 });
  try {
    chmodSync(TOKEN_FILE, 0o600);
  } catch {}
  log(`created Veil session for ${user.username}`);
  return token;
}

/* ---------- Chromium's .ROBLOSECURITY ---------- */

function keyringPassword() {
  const lookups = [
    ['lookup', 'application', 'chromium'],
    ['lookup', 'application', 'chrome'],
    ['lookup', 'xdg:schema', 'chrome_libsecret_os_crypt_password_v2'],
    ['lookup', 'xdg:schema', 'chrome_libsecret_os_crypt_password_v1'],
  ];
  for (const args of lookups) {
    try {
      const out = execFileSync('secret-tool', args, {
        encoding: 'utf8',
        timeout: 5000,
        stdio: ['ignore', 'pipe', 'ignore'],
      }).trim();
      if (out) return out;
    } catch {}
  }
  return '';
}

function decryptCookie(encrypted, host, password) {
  const prefix = encrypted.subarray(0, 3).toString('latin1');
  if (prefix !== 'v10' && prefix !== 'v11') throw new Error(`unsupported cookie encryption ${JSON.stringify(prefix)}`);
  const key = pbkdf2Sync(password, 'saltysalt', 1, 16, 'sha1');
  const decipher = createDecipheriv('aes-128-cbc', key, Buffer.alloc(16, 0x20));
  let plain = Buffer.concat([decipher.update(encrypted.subarray(3)), decipher.final()]);
  // Chromium 80+ prefixes the cookie value with SHA-256(host_key).
  const hostHash = createHash('sha256').update(host).digest();
  if (plain.length >= 32 && plain.subarray(0, 32).equals(hostHash)) plain = plain.subarray(32);
  return plain.toString('utf8');
}

function cookieFromDatabase(dbPath, password) {
  let dir;
  try {
    dir = mkdtempSync(join(tmpdir(), 'veil-cookies-'));
    copyFileSync(dbPath, join(dir, 'Cookies'));
    for (const suffix of ['-wal', '-shm']) {
      if (existsSync(dbPath + suffix)) copyFileSync(dbPath + suffix, join(dir, 'Cookies' + suffix));
    }
    const db = new DatabaseSync(join(dir, 'Cookies'), { readOnly: true });
    const rows = db
      .prepare(
        "SELECT host_key, value, encrypted_value FROM cookies WHERE name = '.ROBLOSECURITY' AND host_key LIKE '%roblox.com' ORDER BY last_access_utc DESC",
      )
      .all();
    db.close();
    for (const row of rows) {
      try {
        const value = row.value || (row.encrypted_value && row.encrypted_value.length
          ? decryptCookie(Buffer.from(row.encrypted_value), row.host_key, password)
          : '');
        if (value) return { cookie: value, host: row.host_key };
      } catch (err) {
        log(`could not decrypt a cookie from ${dbPath}: ${err.message}`);
      }
    }
  } catch (err) {
    log(`could not read ${dbPath}: ${err.message}`);
  } finally {
    if (dir) {
      try {
        rmSync(dir, { recursive: true, force: true });
      } catch {}
    }
  }
  return null;
}

function cookieFromChromium() {
  const base = join(homedir(), '.config', 'chromium');
  if (!existsSync(base)) return null;

  const profiles = [];
  try {
    const state = JSON.parse(readFileSync(join(base, 'Local State'), 'utf8'));
    for (const name of Object.keys(state?.profile?.info_cache || {})) profiles.push(name);
  } catch {}
  for (const name of ['Default', 'Profile 1', 'Profile 2', 'Profile 3']) if (!profiles.includes(name)) profiles.push(name);

  let password;
  for (const profile of profiles) {
    const dbPath = join(base, profile, 'Cookies');
    if (!existsSync(dbPath)) continue;
    if (password === undefined) password = keyringPassword();
    if (!password) return null;
    const found = cookieFromDatabase(dbPath, password);
    if (found) {
      log(`read .ROBLOSECURITY from Chromium profile ${profile}`);
      return found;
    }
  }
  return null;
}

async function robloxIdentity(cookie) {
  try {
    const res = await fetch('https://users.roblox.com/v1/users/authenticated', {
      headers: { cookie: `.ROBLOSECURITY=${cookie}`, 'user-agent': 'Mozilla/5.0' },
      signal: AbortSignal.timeout(10000),
    });
    if (!res.ok) return { ok: false, status: res.status };
    const body = await res.json();
    return { ok: true, name: body.name, displayName: body.displayName, id: body.id };
  } catch (err) {
    return { ok: null, error: err.message };
  }
}

async function pickRobloxCookie() {
  const altFile = join(homedir(), 'wax', '.alt-session');
  const savedAlt = existsSync(altFile) ? readFileSync(altFile, 'utf8').trim() : '';
  const sources = [];

  const fromChromium = cookieFromChromium();
  if (fromChromium) sources.push({ ...fromChromium, source: 'Chromium' });
  if (savedAlt) sources.push({ cookie: savedAlt, source: '~/wax/.alt-session' });
  if (!sources.length) fail(`no .ROBLOSECURITY found for ${ALT_USER} (no Chromium cookie and no ~/wax/.alt-session)`);

  let unconfirmed = null;
  for (const candidate of sources) {
    if (savedAlt && candidate.cookie === savedAlt) {
      log(`Roblox cookie from ${candidate.source} (matches the saved ${ALT_USER} alt)`);
      return candidate.cookie;
    }
    const id = await robloxIdentity(candidate.cookie);
    if (id.ok && id.name) {
      if (String(id.name).toLowerCase() !== ALT_USER.toLowerCase()) {
        log(`skipping ${candidate.source}: signed in as ${id.name}, not ${ALT_USER}`);
        continue;
      }
      log(`Roblox cookie from ${candidate.source}, verified as ${id.name}`);
      return candidate.cookie;
    }
    if (id.ok === false) log(`skipping ${candidate.source}: Roblox rejected the cookie (HTTP ${id.status})`);
    if (id.ok === null) {
      log(`could not verify ${candidate.source} with Roblox (${id.error}); keeping it as a fallback`);
      unconfirmed ||= candidate;
    }
  }

  if (unconfirmed) {
    log(`using ${unconfirmed.source} without an identity check`);
    return unconfirmed.cookie;
  }
  fail(`no valid .ROBLOSECURITY for ${ALT_USER} in Chromium or ~/wax/.alt-session`);
}

/* ---------- Chromium app window ---------- */

function listenerPid(port) {
  try {
    const out = execFileSync('ss', ['-ltnp', `sport = :${port}`], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'ignore'],
      timeout: 3000,
    });
    const m = /pid=(\d+)/.exec(out);
    return m ? Number(m[1]) : null;
  } catch {
    return null;
  }
}

function isOurAppWindow(pid) {
  if (!pid) return false;
  try {
    const cmd = readFileSync(`/proc/${pid}/cmdline`, 'utf8').split('\0').join(' ');
    return (
      cmd.includes('chromium') &&
      cmd.includes(`--remote-debugging-port=${CDP_PORT}`) &&
      cmd.includes(`--app=${APP_URL}`)
    );
  } catch {
    return false;
  }
}

async function stopListener(port, pid) {
  if (!pid) return;
  try {
    process.kill(pid, 'SIGTERM');
  } catch {
    return;
  }
  for (let i = 0; i < 40; i++) {
    if (!listenerPid(port)) return;
    await sleep(150);
  }
  try {
    process.kill(pid, 'SIGKILL');
  } catch {}
  for (let i = 0; i < 20; i++) {
    if (!listenerPid(port)) return;
    await sleep(150);
  }
}

async function ensureChromium() {
  const pid = listenerPid(CDP_PORT);
  if (pid && isOurAppWindow(pid)) {
    log(`reusing the open Veil app window (pid ${pid})`);
    return;
  }
  if (pid) {
    log(`closing an old test Chromium on ${CDP_PORT} (not in app mode)`);
    await stopListener(CDP_PORT, pid);
  }
  if (await httpOk(`http://127.0.0.1:${CDP_PORT}/json/version`)) {
    fail(`port ${CDP_PORT} is already used by another browser`);
  }

  if (!existsSync(CHROMIUM)) fail(`Chromium not found at ${CHROMIUM}`);
  mkdirSync(CHROME_PROFILE, { recursive: true, mode: 0o700 });

  const args = [
    '--ozone-platform=x11',
    '--enable-unsafe-webgpu',
    '--enable-features=Vulkan,VulkanFromANGLE,DefaultANGLEVulkan',
    '--use-angle=vulkan',
    '--ignore-gpu-blocklist',
    '--disable-dev-shm-usage',
    `--remote-debugging-port=${CDP_PORT}`,
    `--user-data-dir=${CHROME_PROFILE}`,
    '--no-first-run',
    '--no-default-browser-check',
    '--noerrdialogs',
    '--window-size=1400,860',
    '--window-position=60,40',
    '--class=veil-test',
    `--app=${APP_URL}`,
  ];

  log('starting Chromium on the RTX 3050 in app mode…');
  const out = openSync(join(CACHE, 'chromium.log'), 'a');
  const child = spawn(CHROMIUM, args, {
    env: { ...process.env, ...GPU_ENV },
    detached: true,
    stdio: ['ignore', out, out],
  });
  child.unref();
  closeSync(out);
  writeFileSync(join(CACHE, 'chromium.pid'), `${child.pid}\n`, { mode: 0o600 });

  for (let i = 0; i < 160; i++) {
    if (await httpOk(`http://127.0.0.1:${CDP_PORT}/json/version`)) {
      log('Chromium is up');
      return;
    }
    if (child.exitCode !== null) break;
    await sleep(250);
  }
  fail(`Chromium did not start; see ${join(CACHE, 'chromium.log')}`);
}

/* ---------- DevTools protocol ---------- */

class CDP {
  constructor(ws) {
    this.ws = ws;
    this.next = 1;
    this.pending = new Map();
    ws.onmessage = (event) => {
      const msg = JSON.parse(event.data);
      const waiter = this.pending.get(msg.id);
      if (!waiter) return;
      this.pending.delete(msg.id);
      waiter(msg);
    };
  }

  static async connect() {
    for (let i = 0; i < 80; i++) {
      try {
        const targets = await (await fetch(`http://127.0.0.1:${CDP_PORT}/json/list`, { signal: AbortSignal.timeout(1500) })).json();
        const page = targets.find((t) => t.type === 'page' && t.webSocketDebuggerUrl) || targets.find((t) => t.webSocketDebuggerUrl);
        if (page) {
          const ws = new WebSocket(page.webSocketDebuggerUrl);
          await new Promise((resolve, reject) => {
            ws.onopen = resolve;
            ws.onerror = reject;
          });
          return new CDP(ws);
        }
      } catch {}
      await sleep(250);
    }
    throw new Error('no page target on the Chromium debugging port');
  }

  send(method, params = {}) {
    return new Promise((resolve, reject) => {
      const id = this.next++;
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`${method} timed out`));
      }, 30000);
      this.pending.set(id, (msg) => {
        clearTimeout(timer);
        if (msg.error) reject(new Error(`${method}: ${msg.error.message}`));
        else resolve(msg.result);
      });
      this.ws.send(JSON.stringify({ id, method, params }));
    });
  }

  close() {
    try {
      this.ws.close();
    } catch {}
  }
}

async function evaluate(cdp, expression, { awaitPromise = false } = {}) {
  const result = await cdp.send('Runtime.evaluate', { expression, awaitPromise, returnByValue: true });
  if (result?.exceptionDetails) {
    const details = result.exceptionDetails;
    throw new Error(details.exception?.description || details.text || 'evaluate failed');
  }
  return result?.result?.value;
}

/* ---------- sign in ---------- */

async function signIn(token, robloxCookie) {
  const cdp = await CDP.connect();
  try {
    await cdp.send('Page.enable');
    await cdp.send('Runtime.enable');

    // A same-origin page, so localStorage and IndexedDB are available before the app boots.
    // Wait until the navigation has actually committed: injecting into the old document while a
    // navigation is in flight makes the async setup die with "Uncaught".
    await cdp.send('Page.navigate', { url: `${APP_URL}games/roblox/player/__clear__` });
    let landed = false;
    for (let i = 0; i < 60; i++) {
      try {
        if (String(await evaluate(cdp, 'location.href')).includes('/__clear__')) {
          landed = true;
          break;
        }
      } catch {}
      await sleep(100);
    }
    if (!landed) throw new Error('could not reach a same-origin page');
    for (let i = 0; i < 40; i++) {
      try {
        if ((await evaluate(cdp, 'document.readyState')) === 'complete') break;
      } catch {}
      await sleep(100);
    }

    const setup = `(async () => {
      localStorage.setItem('shroud:auth', ${JSON.stringify(token)});
      let settings = {};
      try { settings = JSON.parse(localStorage.getItem('webblox:settings') || '{}'); } catch {}
      localStorage.setItem('webblox:settings', JSON.stringify({ ...settings, wax: true, renderer: 'auto' }));
      const cookie = {
        name: '.ROBLOSECURITY',
        value: ${JSON.stringify(robloxCookie)},
        domain: 'roblox.com',
        hostOnly: false,
        path: '/',
        expires: null,
        secure: true,
        httpOnly: true,
        sameSite: 'lax',
        created: Date.now(),
      };
      const db = await new Promise((resolve, reject) => {
        const req = indexedDB.open('webblox', 1);
        req.onupgradeneeded = () => { try { req.result.createObjectStore('kv'); } catch {} };
        req.onsuccess = () => resolve(req.result);
        req.onerror = () => reject(req.error);
      });
      await new Promise((resolve, reject) => {
        const tx = db.transaction('kv', 'readwrite');
        tx.objectStore('kv').put({ cookies: [cookie], meta: {}, savedAt: Date.now() }, 'cookies');
        tx.oncomplete = resolve;
        tx.onerror = tx.onabort = () => reject(tx.error);
      });
      return 'ok';
    })()`;
    const stored = await evaluate(cdp, setup, { awaitPromise: true });
    if (stored !== 'ok') throw new Error(`storage setup returned ${JSON.stringify(stored)}`);

    await cdp.send('Page.navigate', { url: APP_URL });
    await cdp.send('Page.bringToFront');

    let greeting = '';
    for (let i = 0; i < 40; i++) {
      await sleep(300);
      try {
        greeting = await evaluate(cdp, 'document.body ? document.body.innerText : ""');
      } catch {}
      if (new RegExp(TEST_USER.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), 'i').test(greeting) || /wax test/i.test(greeting)) break;
    }

    const state = await evaluate(
      cdp,
      `(async () => {
        const auth = !!localStorage.getItem('shroud:auth');
        const db = await new Promise((resolve, reject) => {
          const req = indexedDB.open('webblox', 1);
          req.onsuccess = () => resolve(req.result);
          req.onerror = () => reject(req.error);
        });
        const record = await new Promise((resolve, reject) => {
          const req = db.transaction('kv', 'readonly').objectStore('kv').get('cookies');
          req.onsuccess = () => resolve(req.result);
          req.onerror = () => reject(req.error);
        });
        const text = document.body ? document.body.innerText : '';
        const lines = text.split(String.fromCharCode(10)).map((line) => line.trim()).filter(Boolean);
        return JSON.stringify({
          veilSession: auth,
          robloxCookie: !!(record && (record.cookies || []).some((c) => c.name === '.ROBLOSECURITY' && c.value)),
          greeting: lines.find((line) => /good (morning|afternoon|evening)/i.test(line)) || lines.slice(0, 2).join(' '),
        });
      })()`,
      { awaitPromise: true },
    );
    const parsed = JSON.parse(state || '{}');
    if (!parsed.veilSession) throw new Error('the Veil session did not stick');
    if (!parsed.robloxCookie) throw new Error('the Roblox cookie did not land in Veilblox');
    log(`signed in: Veil ${TEST_USER}, Roblox ${ALT_USER}${parsed.greeting ? ` — "${parsed.greeting}"` : ''}`);
  } finally {
    cdp.close();
  }
}

/* ---------- main ---------- */

try {
  log(`opening local Veil test window at ${APP_URL}`);
  await ensureServer();
  const token = ensureVeilToken();
  const robloxCookie = await pickRobloxCookie();
  await ensureChromium();
  await signIn(token, robloxCookie);
  log('ready');
} catch (err) {
  fail(err?.message || String(err));
}
