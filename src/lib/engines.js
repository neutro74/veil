// One interface over the two proxy engines. Each tab's iframe gets a handle with go() and decode().
// Every path is relative to where Shroud is hosted, so it works from a CDN subfolder (StaticDelivr) as well as a root.
import { settings, ui, toast } from './state.svelte.js';
import { getKey } from './authkey.js';
import { ASSETS, PREFIX, codec } from './assets.gen.js';

export const ENGINES = {
  scramjet: { id: 'scramjet', name: 'Scramjet', blurb: 'Newest and most compatible. Rewrites pages in your browser with a WebAssembly rewriter.' },
  uv: { id: 'uv', name: 'Ultraviolet', blurb: 'The proven classic. Service worker rewriting, quick on lighter sites.' },
};

// The folder index.html was served from, e.g. https://cdn.staticdelivr.com/gh/user/shroud/cdn/
export const BASE = new URL('./', document.baseURI);
export const asset = (path) => new URL(path, BASE).href;

export const TRANSPORTS = {
  libcurl: { name: 'libcurl', path: ASSETS.libcurl },
  epoxy: { name: 'Epoxy', path: ASSETS.epoxy },
  // Plain HTTPS requests instead of a WebSocket, for networks whose filters stall WebSockets.
  https: { name: 'HTTPS', path: ASSETS.httpTransport },
};

// Built in with VITE_WISP, so a CDN copy knows its relay; the setting overrides it.
const DEFAULT_WISP = import.meta.env.VITE_WISP || '';


// A relay address the user typed, cleaned up: ws(s) only, always ending in a slash. Anything else is ignored.
export function cleanRelay(text) {
  const t = String(text || '').trim();
  if (!t) return '';
  try {
    const u = new URL(/^[a-z]+:\/\//i.test(t) ? t : 'wss://' + t);
    if (u.protocol === 'https:') u.protocol = 'wss:';
    if (u.protocol === 'http:') u.protocol = 'ws:';
    if (u.protocol !== 'wss:' && u.protocol !== 'ws:') return '';
    if (!/\.[a-z]{2,}$|^localhost$|^[\d.]+$/i.test(u.hostname)) return '';
    u.search = '';
    u.hash = '';
    if (!u.pathname.endsWith('/')) u.pathname += '/';
    return u.href;
  } catch {
    return '';
  }
}

// The session token from signing in is the relay key; a key typed into Settings still works for the admin.
export const relayKey = () => getKey() || settings.wispKey;

export function cleanRelayList(text) {
  return String(text || '')
    .split(/[\s,]+/)
    .map(cleanRelay)
    .filter(Boolean);
}

// Ordered relays: the configured one (or the built-in), then the fallbacks. Probes pick the first that answers.
export function relayCandidates() {
  const sameOrigin = `${location.protocol === 'https:' ? 'wss' : 'ws'}://${location.host}/wisp/`;
  const primary = cleanRelay(settings.wisp) || DEFAULT_WISP || sameOrigin;
  const list = [primary, ...cleanRelayList(settings.wispFallback)];
  return [...new Set(list.filter(Boolean).map((u) => u.replace(/\/?$/, '/')))];
}

// The relay the app is actually using: the last probe's winner, or the first candidate until one runs.
let activeRelay = '';
export const currentRelay = () => activeRelay || relayCandidates()[0];

function relayUrl(base, key = relayKey()) {
  if (!key) return base;
  // The key goes in the path: transports insist the relay URL ends with a slash, so no query string.
  const u = new URL(base);
  u.pathname = u.pathname.replace(/\/?$/, '/') + encodeURIComponent(key) + '/';
  return u.href;
}

// Opens a Wisp connection to one relay and resolves whether it answered. Closing it straight away is fine.
export function probeRelay(base, timeout = 2500) {
  return new Promise((resolve) => {
    let ws;
    let settled = false;
    const done = (ok) => {
      if (settled) return;
      settled = true;
      clearTimeout(t);
      try { ws?.close(); } catch {}
      resolve(ok);
    };
    const t = setTimeout(() => done(false), timeout);
    try { ws = new WebSocket(relayUrl(base)); } catch { return done(false); }
    ws.binaryType = 'arraybuffer';
    ws.onmessage = () => done(true);
    ws.onerror = () => done(false);
    ws.onclose = () => done(false);
  });
}

let picking = null;
let pickGen = 0;
// Probes candidates in order and pins the first that answers. `force` restarts a run (e.g. after a settings change).
export function pickRelay({ force = false } = {}) {
  if (picking && !force) return picking;
  const candidates = relayCandidates();
  const gen = ++pickGen;
  picking = (async () => {
    const results = [];
    for (const url of candidates) {
      const t0 = performance.now();
      const ok = await probeRelay(url);
      const ms = Math.round(performance.now() - t0);
      results.push({ url, ok, ms });
      if (ok) {
        if (gen === pickGen) activeRelay = url;
        return { url, results };
      }
    }
    if (gen === pickGen) activeRelay = candidates[0] || '';
    return { url: activeRelay, results };
  })().finally(() => { picking = null; });
  return picking;
}

// Probes every candidate (for the Settings health list); pickRelay stops at the first that answers.
export async function probeRelays() {
  const results = [];
  for (const url of relayCandidates()) {
    const t0 = performance.now();
    const ok = await probeRelay(url);
    results.push({ url, ok, ms: Math.round(performance.now() - t0) });
  }
  return results;
}

export function wispUrl(key = relayKey()) {
  return relayUrl(currentRelay(), key);
}

// Auto uses libcurl when the relay's WebSocket answers and HTTPS when the network stalls it. Both are
// checked at once: once HTTPS answers, the WebSocket gets a short grace period rather than a long timeout.
// A network that needed HTTPS last time starts on HTTPS straight away and is rechecked in the background.
let autoPick;
export function probeWebSocket(timeout = 4500) {
  return new Promise((resolve) => {
    let ws;
    const done = (ok) => {
      clearTimeout(t);
      try {
        ws?.close();
      } catch {}
      resolve(ok);
    };
    const t = setTimeout(() => done(false), timeout);
    try {
      ws = new WebSocket(wispUrl());
    } catch {
      return done(false);
    }
    ws.binaryType = 'arraybuffer';
    ws.onmessage = () => done(true);
    ws.onerror = () => done(false);
  });
}
export const relayHttpUrl = () => new URL('h', wispUrl().replace(/^ws/, 'http')).href;
export function probeHttp(timeout = 4500) {
  return fetch(relayHttpUrl(), { credentials: 'omit', cache: 'no-store', signal: AbortSignal.timeout(timeout) })
    .then((r) => r.status === 204)
    .catch(() => false);
}
const LAST_PICK = 'shroud:last-transport';
async function pickTransport() {
  const ws = probeWebSocket();
  const http = probeHttp();
  const first = await Promise.race([ws.then((ok) => (ok ? 'ws' : 'ws-failed')), http.then((ok) => (ok ? 'http' : 'http-failed'))]);
  if (first === 'ws') return 'libcurl';
  if (first === 'ws-failed') return (await http) ? 'https' : 'libcurl';
  if (first === 'http-failed') return 'libcurl';
  const grace = new Promise((r) => setTimeout(() => r(false), 900));
  return (await Promise.race([ws, grace])) ? 'libcurl' : 'https';
}
export function activeTransport() {
  if (settings.transport !== 'auto') return Promise.resolve(TRANSPORTS[settings.transport] ? settings.transport : 'libcurl');
  autoPick ??= (async () => {
    const memo = 'shroud:auto-transport:' + wispUrl();
    const saved = sessionStorage.getItem(memo);
    if (saved && TRANSPORTS[saved]) return saved;
    const remember = (pick) => {
      sessionStorage.setItem(memo, pick);
      localStorage.setItem(LAST_PICK, pick);
    };
    if (localStorage.getItem(LAST_PICK) === 'https') {
      // HTTPS works on every network, so start with it and see whether this one allows the faster WebSocket.
      sessionStorage.setItem(memo, 'https');
      probeWebSocket().then((ok) => localStorage.setItem(LAST_PICK, ok ? 'libcurl' : 'https'));
      return 'https';
    }
    const pick = await pickTransport();
    remember(pick);
    if (pick === 'https') toast('This network blocks WebSockets, so Veil is using its HTTPS relay', { icon: 'engine', duration: 5000 });
    return pick;
  })();
  return autoPick;
}

const scripts = new Map();
function loadScript(src) {
  if (!scripts.has(src)) {
    scripts.set(
      src,
      new Promise((resolve, reject) => {
        const s = document.createElement('script');
        s.src = src;
        s.onload = resolve;
        s.onerror = () => reject(new Error(`Could not load ${src}`));
        document.head.append(s);
      }),
    );
  }
  return scripts.get(src);
}

let swPromise;
export function serviceWorker() {
  swPromise ??= (async () => {
    if (!('serviceWorker' in navigator)) {
      throw new Error('This browser blocks service workers here (private window or an insecure address).');
    }
    const reg = await navigator.serviceWorker.register(asset('sw.js'), { scope: BASE.pathname, updateViaCache: 'none' });
    await navigator.serviceWorker.ready;
    return reg;
  })();
  swPromise.catch(() => (swPromise = null));
  return swPromise;
}

// One transport shared by Scramjet and Shroud's own requests (suggestions, icons).
let transportPromise;
export function transport() {
  transportPromise ??= (async () => {
    const t = TRANSPORTS[await activeTransport()];
    const mod = await import(/* @vite-ignore */ asset(t.path));
    const Transport = mod.default ?? mod.LibcurlClient ?? mod.EpoxyTransport;
    const tr = new Transport({ wisp: wispUrl(), key: relayKey() });
    if (!tr.ready && tr.init) await tr.init();
    if (settings.pageCache === false) return tr;
    const { withCache } = await import(/* @vite-ignore */ asset(ASSETS.cacheTransport));
    return withCache(tr);
  })();
  transportPromise.catch(() => (transportPromise = null));
  return transportPromise;
}

// A plain GET through the relay, for Shroud itself; the page has no server of its own on a CDN.
export async function relayFetch(url, { timeout = 6000, signal, accept = '*/*' } = {}) {
  const tr = await transport();
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeout);
  signal?.addEventListener('abort', () => ctrl.abort(), { once: true });
  try {
    // Transports never follow redirects themselves; Google's favicon service always redirects once.
    for (let hops = 0; ; hops++) {
      const r = await tr.request(new URL(url), 'GET', null, [['accept', accept], ['accept-language', navigator.language || 'en']], ctrl.signal);
      const headers = new Headers();
      for (const [k, v] of r.headers) headers.append(k, v);
      const location = headers.get('location');
      if (r.status >= 300 && r.status < 400 && location && hops < 5) {
        url = new URL(location, url).href;
        continue;
      }
      return new Response(r.status === 204 || r.status === 304 ? null : r.body, { status: r.status, statusText: r.statusText, headers });
    }
  } finally {
    clearTimeout(timer);
  }
}

let scramjet;
async function scramjetController() {
  scramjet ??= (async () => {
    const reg = await serviceWorker();
    await loadScript(asset(ASSETS.scramjet));
    await loadScript(asset(ASSETS.controllerApi));
    const controller = new window.$scramjetController.Controller({
      serviceworker: reg.active,
      transport: await transport(),
      config: {
        prefix: BASE.pathname + PREFIX.scramjet,
        scramjetPath: asset(ASSETS.scramjet),
        injectPath: asset(ASSETS.controllerInject),
        wasmPath: asset(ASSETS.scramjetWasm),
        virtualWasmPath: 'w.js',
        codec,
      },
      // Source map bookkeeping only helps debugging and costs memory on every script.
      scramjetConfig: { flags: { sourcemaps: false }, maskedfiles: ['inject.js', 'w.js'] },
    });
    await controller.wait();
    return controller;
  })();
  scramjet.catch(() => (scramjet = null));
  return scramjet;
}

const UV_PREFIX = BASE.pathname + PREFIX.uv;
const BAREMUX_ADAPTER = asset(ASSETS.baremuxAdapter);

const adapterOptions = async () => ({ wisp: wispUrl(), key: relayKey(), transport: await activeTransport(), cache: settings.pageCache !== false });

let bareMux;
async function uvReady() {
  bareMux ??= (async () => {
    await serviceWorker();
    const { BareMuxConnection } = await import(/* @vite-ignore */ asset(ASSETS.baremux));
    const conn = new BareMuxConnection(asset(ASSETS.baremuxWorker));
    await conn.setTransport(BAREMUX_ADAPTER, [await adapterOptions()]);
    return conn;
  })();
  bareMux.catch(() => (bareMux = null));
  return bareMux;
}

// Warms up the selected engine so the first navigation is quick, and reports status to the UI.
export async function prepare(engine = settings.engine) {
  ui.engineStatus = 'starting';
  ui.engineError = '';
  try {
    await pickRelay();
    if (engine === 'uv') await uvReady();
    else await scramjetController();
    ui.engineStatus = 'ready';
  } catch (e) {
    console.error(e);
    ui.engineStatus = 'error';
    ui.engineError = e.message || String(e);
    throw e;
  }
}

// Relay or transport changed: rebuild the shared transport and hand it to both engines.
export async function setTransport() {
  activeRelay = '';
  await pickRelay({ force: true });
  transportPromise = null;
  autoPick = null;
  aiTransport = null;
  if (scramjet) {
    const c = await scramjet;
    c.setTransport(await transport());
  }
  if (bareMux) {
    const conn = await bareMux;
    await conn.setTransport(BAREMUX_ADAPTER, [await adapterOptions()]);
  }
}

export async function attach(iframe, engine) {
  if (engine === 'uv') {
    await uvReady();
    return {
      engine,
      go: (url) => (iframe.src = UV_PREFIX + codec.encode(url)),
      decode(href) {
        const u = new URL(href);
        if (!u.pathname.startsWith(UV_PREFIX)) return null;
        return codec.decode(u.pathname.slice(UV_PREFIX.length) + u.search) + u.hash;
      },
    };
  }
  const controller = await scramjetController();
  const frame = controller.createFrame(iframe);
  return {
    engine,
    go: (url) => frame.go(url),
    // The controller keeps every frame it creates in a permanent array, and its only lookup is that array.
    // Drop the frame when the tab/app is destroyed, or each closed tab leaves a fetch handler and its
    // context behind for the life of the page.
    dispose() {
      const i = controller.frames?.indexOf(frame) ?? -1;
      if (i >= 0) controller.frames.splice(i, 1);
    },
    decode(href) {
      const u = new URL(href);
      if (!u.pathname.startsWith(frame.prefix)) return null;
      try {
        return window.$scramjet.unrewriteUrl(href, frame.context);
      } catch {
        return codec.decode(u.pathname.slice(frame.prefix.length)) + u.hash;
      }
    },
  };
}

// Pages' cached scripts, styles and images (scripts/templates/cache-transport.js).
export async function clearPageCache() {
  await caches.delete('shroud-pages');
}

// The assistant (server/ai.mjs), always over the HTTPS relay so it works on networks that block WebSockets.
// Resolves to a stream of JSON lines: {r} reasoning, {c} answer text, {u} token usage.
let aiTransport;
// Shroud's API over the HTTPS relay; signed out, it goes through the public sign-in door ('pub').
const apiClients = new Map();
export async function apiTransport() {
  const key = getKey() || 'pub';
  let c = apiClients.get(key);
  if (!c) {
    c = import(/* @vite-ignore */ asset(ASSETS.httpTransport)).then((m) => new m.default({ wisp: wispUrl(key), key }));
    c.catch(() => apiClients.delete(key));
    apiClients.set(key, c);
  }
  return c;
}

function relayClient() {
  aiTransport ??= import(/* @vite-ignore */ asset(ASSETS.httpTransport)).then((m) => new m.default({ wisp: wispUrl(), key: relayKey() }));
  aiTransport.catch(() => (aiTransport = null));
  return aiTransport;
}

export async function aiStream(payload, signal) {
  const t = await relayClient();
  const r = await t.request(new URL('shroud-ai:chat'), 'POST', JSON.stringify(payload), [['content-type', 'application/json']], signal);
  if (r.status !== 200) throw new Error((r.body ? await new Response(r.body).text() : '') || `The assistant answered ${r.status}`);
  return r.body;
}

// Only the engines' own cookie stores: the origin may be shared with other sites on the same CDN.
export async function clearSiteData() {
  for (const name of ['__scramjet_controller', '__op']) indexedDB.deleteDatabase(name);
}

export function switchEngine(id) {
  if (id === settings.engine || !ENGINES[id]) return;
  settings.engine = id;
  prepare(id)
    .then(() => toast(`Now using ${ENGINES[id].name}`, { icon: 'engine' }))
    .catch((e) => toast(`${ENGINES[id].name} failed to start: ${e.message}`, { icon: 'alert', duration: 6000 }));
}
