<script>
  import * as waxAnalyzer from '../../lib/wax/analyzer.js';
  // Veilblox: Roblox in the Games Shard. Its home (search, charts, friends, your account and avatar, servers) is
  // the Veilblox page in a frame that stays as it is the whole time; Play puts the game over it, in a frame of its
  // own, and leaving the game takes it away again, so you're back exactly where you were. Roblox's engine needs a
  // cross-origin isolated page for its threads: the player's service worker isolates its frame alone
  // (Document-Isolation-Policy, as Veil's virtual machines do), so the rest of Veil stays reachable meanwhile.
  // Nothing here ever opens a tab: if the frame can't be isolated, it is retried in place, then explained.
  import { onMount } from 'svelte';
  import { fade } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { asset, wispUrl } from '../../lib/engines.js';
  import { account } from '../../lib/account.svelte.js';
  import { settings } from '../../lib/state.svelte.js';
  import { Maximize, LogOut } from '@lucide/svelte';
  import { newTab } from '../../lib/tabs.svelte.js';
  import { go } from '../../lib/shards.js';
  import Wax from './Wax.svelte';
  import VeilbloxMark from './VeilbloxMark.svelte';
  import { matchesKey, keyLabel } from '../../lib/wax/store.svelte.js';
  import { setExecutor } from '../../lib/wax/exec.js';
  import { setTransport as setExplorerTransport, onRingLine } from '../../lib/wax/explorer.js';
  import { push as pushLog } from '../../lib/wax/log.svelte.js';
  import { pushSpy, spy } from '../../lib/wax/tools.svelte.js';
  import * as analyzer from '../../lib/wax/analyzer.js';
  import * as waxFiles from '../../lib/wax/persist.js';

  let { onclose } = $props();

  const ROOT = asset('games/roblox/');
  const PLAYER = asset('games/roblox/player/');
  let home = $state();
  let stage = $state();
  let game = $state(null); // { src, name, icon, status, progress, ready }
  let homeReady = $state(false);

  // The WaX panel's bridge into the player frame. Run hands it a compiled envelope; the frame's engine
  // delivers it to the hidden TextBox the in-client bootstrap reads. Same origin, so this reaches the
  // engine's Module directly, and the frame's console carries the bootstrap's output back.
  let pendingQueries = new Map();
  let jobSeq = 0;
  function gameFrame() {
    return stage?.querySelector('iframe') ?? null;
  }
  // The game frame carries Document-Isolation-Policy so its workers get SharedArrayBuffer, which makes it
  // cross-origin to this page: touching `contentWindow.Module` is blocked. All outbound text goes through
  // postMessage instead; the player page pushes it into the engine's hidden TextBox.
  function sendText(text) {
    const f = gameFrame();
    if (!f?.contentWindow) return false;
    try {
      f.contentWindow.postMessage({ __wax: 'push', text: String(text) }, '*');
      return true;
    } catch {
      return false;
    }
  }
  // The Explorer's live channel: "WX:" commands go through the same hidden TextBox the jobs use.
  function pushExplorer(text) {
    startRing();
    return sendText(text);
  }
  setExplorerTransport(pushExplorer);
  // The console (WaX + Roblox) reads the engine's shared log ring; start it with the shard.
  onMount(startRing);
  const httpQLarge = new Map();
  const wsSockets = new Map();
  function pushRaw(text) {
    return sendText(text);
  }
  function pushRawRetry(text) {
    pushRaw(text);
    let n = 0;
    const timer = setInterval(() => { if (pushRaw(text) || ++n >= 20) clearInterval(timer); }, 50);
  }
  function onGameLog(line) {
    if (line.includes('WAXHTTPQ ')) handleHttpQ(line);
    else if (line.includes('WAXHTTP ')) handleHttp(line);
    const q = /WAXQ (\d+) (true|false) (\d+) (\d+) ?([\s\S]*)$/.exec(line);
    if (!q) return;
    const id = Number(q[1]);
    const p = pendingQueries.get(id);
    if (!p) return;
    p.parts[Number(q[3])] = q[5] ?? '';
    p.count = Math.max(p.count, Number(q[4]));
    if (Object.keys(p.parts).length < p.count) return;
    clearTimeout(p.timer);
    pendingQueries.delete(id);
    const text = Array.from({ length: p.count }, (_, i) => p.parts[i + 1] ?? '').join('');
    p.resolve(q[2] === 'true' ? text : 'Failed: ' + text);
  }
  // A response for Lua is one TextBox message: "R<id>:<hex json>". The TextBox can hold large strings.
  function replyToLua(id, resp) {
    const bytes = new TextEncoder().encode(JSON.stringify(resp));
    let hex = '';
    for (const x of bytes) hex += x.toString(16).padStart(2, '0');
    const push = () => sendText('R' + id + ':' + hex);
    push();
    let n = 0;
    const timer = setInterval(() => {
      if (push() || ++n >= 20) clearInterval(timer);
    }, 50);
  }
  // Host services (decompile/hash/typecheck) live in the app server, not the game origin.
  const WAX_HOST = String(import.meta.env.VITE_WAX_HOST || '').replace(/\/$/, '');
  const hexBytes = (h) => {
    const out = new Uint8Array(h.length >> 1);
    for (let i = 0; i < out.length; i++) out[i] = parseInt(h.substr(i * 2, 2), 16);
    return out;
  };
  async function waxServiceCall(op, body) {
    try {
      // loadstring(source) in the game: the client has no Luau compiler, so the page compiles (body: hex source).
      if (op === 'compile') {
        const src = new TextDecoder().decode(hexBytes(String(body ?? '')));
        try {
          return { StatusCode: 200, Body: JSON.stringify({ ok: true, hex: await waxAnalyzer.compile(src) }), Headers: {} };
        } catch (e) {
          return { StatusCode: 200, Body: JSON.stringify({ ok: false, error: String(e?.message || e) }), Headers: {} };
        }
      }
      // getcustomasset: the file's bytes as a data: URL (body: hex).
      if (op === 'asset') {
        const bytes = hexBytes(String(body ?? ''));
        const sig = (n) => Array.from(bytes.slice(0, n), (x) => x.toString(16).padStart(2, '0')).join('');
        const type = sig(4) === '89504e47' ? 'image/png' : sig(3) === 'ffd8ff' ? 'image/jpeg' : sig(4) === '47494638' ? 'image/gif' : sig(4) === '4f676753' ? 'audio/ogg' : sig(3) === '494433' ? 'audio/mpeg' : 'application/octet-stream';
        let bin = '';
        for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
        return { StatusCode: 200, Body: JSON.stringify({ ok: true, url: `data:${type};base64,${btoa(bin)}` }), Headers: {} };
      }
      if (op === 'decompile' || op === 'disassemble' || op === 'info' || op === 'diagnose' || op === 'hash' || op === 'crypt') {
        const root = WAX_HOST;
        const r = await fetch(root + '/wax/' + op, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ data: body }) });
        return { StatusCode: r.status, Body: await r.text(), Headers: {} };
      }
      if (op === 'typecheck') {
        try {
          const problems = await waxAnalyzer.check(String(body ?? ''), true);
          return { StatusCode: 200, Body: JSON.stringify({ ok: true, problems }), Headers: {} };
        } catch (e) {
          return { StatusCode: 0, Body: String(e?.message || e), Headers: {} };
        }
      }
      if (op === 'properties') {
        const root = WAX_HOST;
        const r = await fetch(root + '/wax/properties', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ class: body }) });
        return { StatusCode: r.status, Body: await r.text(), Headers: {} };
      }
      if (op === 'clipboard') {
        try { await navigator.clipboard.writeText(String(body ?? '')); return { StatusCode: 200, Body: '{"ok":true}', Headers: {} }; }
        catch (e) { return { StatusCode: 0, Body: String(e?.message || e), Headers: {} }; }
      }
      if (op === 'id') {
        let id = '';
        try { id = localStorage.getItem('wax:host-id') || ''; if (!id) { id = crypto.randomUUID(); localStorage.setItem('wax:host-id', id); } } catch { id = 'wax'; }
        let value = id;
        if (body === 'hwid') {
          let h = 2166136261;
          for (const c of (navigator.userAgent || '') + id) { h ^= c.charCodeAt(0); h = Math.imul(h, 16777619); }
          value = (h >>> 0).toString(16).padStart(8, '0') + id.replace(/-/g, '').slice(0, 24);
        } else if (body === 'pid') value = '0';
        return { StatusCode: 200, Body: JSON.stringify({ ok: true, body: value }), Headers: {} };
      }
      return { StatusCode: 404, Body: 'unknown wax service ' + op, Headers: {} };
    } catch (e) {
      return { StatusCode: 0, Body: String(e?.message || e), Headers: {} };
    }
  }
  function handleWs(op, body, id) {
    if (op === 'ws_open') {
      const sp = body.indexOf('|');
      const wid = body.slice(0, sp);
      const url = body.slice(sp + 1);
      let sock;
      try { sock = new WebSocket(url); sock.binaryType = 'arraybuffer'; }
      catch (e) { replyToLua(id, { StatusCode: 0, Body: String(e?.message || e), Headers: {} }); return; }
      const key = `${id}:${wid}`;
      wsSockets.set(key, sock);
      let opened = false;
      sock.onopen = () => { opened = true; replyToLua(id, { StatusCode: 200, Body: '{"ok":true}', Headers: {} }); };
      sock.onerror = () => { if (!opened) replyToLua(id, { StatusCode: 0, Body: 'websocket error', Headers: {} }); };
      sock.onclose = () => { wsSockets.delete(key); pushRawRetry('WSC' + wid + ':'); };
      sock.onmessage = (ev) => {
        try {
          const data = typeof ev.data === 'string' ? new TextEncoder().encode(ev.data) : new Uint8Array(ev.data);
          let hex = '';
          for (const b of data) hex += b.toString(16).padStart(2, '0');
          pushRawRetry('WS' + wid + ':' + hex);
        } catch {}
      };
      return;
    }
    if (op === 'ws_send') {
      const sp = body.indexOf('|');
      const wid = body.slice(0, sp);
      const sock = wsSockets.get(`${id}:${wid}`) || [...wsSockets.entries()].find(([k]) => k.endsWith(':' + wid))?.[1];
      if (!sock) { replyToLua(id, { StatusCode: 404, Body: 'socket not found', Headers: {} }); return; }
      try {
        const bin = Uint8Array.from(atob(body.slice(sp + 1) || ''), (c) => c.charCodeAt(0));
        sock.send(bin);
        replyToLua(id, { StatusCode: 200, Body: '{"ok":true}', Headers: {} });
      } catch (e) { replyToLua(id, { StatusCode: 0, Body: String(e?.message || e), Headers: {} }); }
      return;
    }
    if (op === 'ws_close') {
      for (const [k, sock] of wsSockets) if (k.endsWith(':' + body)) { try { sock.close(); } catch {} wsSockets.delete(k); }
      replyToLua(id, { StatusCode: 200, Body: '{"ok":true}', Headers: {} });
      return;
    }
    replyToLua(id, { StatusCode: 404, Body: 'unknown websocket op', Headers: {} });
  }
  // request(): the script warned WAXHTTP from Lua; perform the fetch here and reply through the TextBox.
  async function handleHttp(line) {
    const k = line.indexOf('WAXHTTP ');
    const rest = line.slice(k + 8);
    const sp = rest.indexOf(' ');
    if (sp < 0) return;
    const id = rest.slice(0, sp).trim();
    let opts;
    try {
      opts = JSON.parse(rest.slice(sp + 1));
    } catch {
      return;
    }
    let resp;
    try {
      if (String(opts.Url).startsWith('wax://')) {
        resp = await waxServiceCall(String(opts.Url).slice(6), opts.Method && opts.Method !== 'GET' ? opts.Body : '');
      } else {
        const r = await fetch(opts.Url, { method: opts.Method || 'GET', headers: opts.Headers || {}, body: opts.Method && opts.Method !== 'GET' ? opts.Body : undefined });
        resp = { StatusCode: r.status, Body: await r.text(), Headers: {} };
      }
    } catch (e) {
      resp = { StatusCode: 0, Body: String(e?.message || e), Headers: {} };
    }
    replyToLua(id, resp);
  }
  // WAXHTTPQ <id> <count> <op> announces a chunked request; WAXHTTPQ <id> <i> <hex> carries a piece.
  function handleHttpQ(line) {
    // Ring lines carry the engine's console prefix; parse after the marker.
    const k = line.indexOf('WAXHTTPQ ');
    if (k < 0) return;
    const parts = line.slice(k + 9).trim().split(/\s+/);
    if (parts.length < 3) return;
    const id = parts[0];
    const a = parts[1];
    const b = parts.slice(2).join(' ');
    let entry = httpQLarge.get(id);
    if (!entry) {
      entry = { n: Number(a) || 0, op: b, parts: {} };
      httpQLarge.set(id, entry);
      return;
    }
    entry.parts[Number(a)] = b;
    if (Object.keys(entry.parts).length < entry.n) return;
    httpQLarge.delete(id);
    const body = Array.from({ length: entry.n }, (_, i) => entry.parts[i + 1] ?? '').join('');
    if (entry.op.startsWith('ws_')) { handleWs(entry.op, body, id); return; }
    waxServiceCall(entry.op, body).then((resp) => {
      let lua = resp;
      // decompile returns JSON; Lua expects a table via hs:JSONDecode of the Body, so keep the body.
      if (resp.StatusCode === 200) {
        try { lua = JSON.parse(resp.Body); } catch {}
      }
      // The bootstrap decodes the R payload as JSON, so wrap the service object directly.
      replyToLua(id, { StatusCode: resp.StatusCode, Body: JSON.stringify(lua), Headers: {} });
    });
  }
  // One line from the engine's log ring: explorer replies, RemoteSpy, host-service calls, console output.
  function processRingLine(line) {
    if (onRingLine(line)) return;
    // Saved files: restore them when the executor boots, and store each change (lib/wax/persist.js).
    if (waxFiles.onLine(line)) return;
    if (line.includes('WAXBOOT')) waxFiles.onBoot();
    const out = /\bWAXSPYOUT (true|false)\b/.exec(line);
    if (out) {
      spy.outgoing = out[1] === 'true';
      return;
    }
    if (line.includes('WAXREMOTE ')) {
      const body = line.slice(line.indexOf('WAXREMOTE ') + 10);
      const m = /^(out|in) (.*?) (FireServer|InvokeServer|OnClientEvent|OnClientInvoke)(?: (.*))?$/.exec(body.trim());
      if (m) {
        pushLog(`${m[1] === 'out' ? '→' : '←'} ${m[2]} ${m[3]}(${m[4] || ''})`, m[1] === 'out' ? 'info' : 'print', 'spy');
        pushSpy({ time: new Date().toTimeString().slice(0, 8), dir: m[1], method: m[3], remote: m[2], class: (m[3] === 'FireServer' || m[3] === 'OnClientEvent') ? 'RemoteEvent' : 'RemoteFunction', args: m[4] ? m[4].split(' | ') : [], raw: true });
      }
    }
    onGameLog(line);
    // A Run's result and anything that stopped it, in the WaX console (the wire form is hidden below).
    const job = /\b(WAXRUN|WAXERR|WAXLOAD|WAXINITWAIT|WAXOUTW|WAXOUT|WAXCONSOLE) (.*)$/.exec(line);
    if (job) {
      const [, tag, rest] = job;
      if (tag === 'WAXRUN') {
        const ok = rest.startsWith('true');
        const value = rest.replace(/^(true|false) ?/, '');
        if (!ok) pushLog(`Script error: ${value}`, 'error', 'wax');
        else if (value && value !== 'nil') pushLog(`Script returned ${value}`, 'info', 'wax');
      } else if (tag === 'WAXOUT') pushLog(rest, 'print', 'wax');
      else if (tag === 'WAXOUTW') pushLog(rest, 'warn', 'wax');
      else if (tag === 'WAXCONSOLE') {
        const [, lvl, text] = /^(\S+) ?(.*)$/.exec(rest) || [, 'print', rest];
        pushLog(text, lvl === 'error' ? 'error' : lvl === 'warn' ? 'warn' : 'print', 'wax');
      }
      else if (tag === 'WAXLOAD') pushLog(`Script could not load: ${rest}`, 'error', 'wax');
      else if (tag === 'WAXINITWAIT') pushLog(`The game was not ready to run scripts (${rest}). Try again once it has loaded.`, 'warn', 'wax');
      else pushLog(`WaX: ${rest}`, 'error', 'wax');
      return;
    }
    // Internal transport lines are consumed above (WAXR explorer replies, WAXQ query chunks,
    // WAXHTTP bridge calls); the console shows the reassembled results, not the wire traffic.
    if (/\bWAX(RUN|QX?|R|HTTPQ?|BOOT|INIT|INITWAIT|LOAD|ERR|ORIG|MT|REMOTE|CUR|MENU|ENABLED|SPYOUT|FSW|FSD)\b/.test(line)) return;
    try {
      const level = /\bError\b|\bCritical\b/.test(line) ? 'error' : /\bWarning\b/.test(line) ? 'warn' : 'info';
      const source = /\bWAX[A-Z0-9_]*\b/.test(line) ? 'wax' : 'roblox';
      // Drop the engine's per-line prefix ("[6] 2026-…Z,34.34,1e12f10,6,Error [FLog::CreatorError] "): the
      // console has its own time column, and without the timestamp a message repeated every frame folds into one line.
      const text = line.replace(/^\[\d+\]\s+\d{4}-\d\d-\d\dT[\d:.]+Z,[\d.]+,[0-9a-f]+,\d+,(?:\w+\s+)?(?:\[FLog::\w+\]\s*)?/, '');
      pushLog(text, level, source);
    } catch {}
  }
  // The engine's Lua runs on a pthread worker, so its logs never reach the page console. The WaX engine's
  // glue copies each log into a shared-memory ring at 0x60000000; poll it on the main thread via HEAPU8.
  // The game frame relays its log ring by postMessage; it is cross-origin, so Module is unreachable.
  function startRing() {}
  async function sendToGame(msg) {
    if (!gameFrame()) throw new Error('The game is still starting.');
    if (msg.type === 'runSource') {
      const r = await fetch(WAX_HOST + '/wax/run', { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ source: msg.source }) });
      let out = {};
      try { out = await r.json(); } catch {}
      if (!r.ok || !out.ok) throw new Error(out.error || `the host could not build the job (${r.status})`);
      // The player's service worker caches the engine version's files, so a plain reload would
      // reuse the old rbxm/fsindex/checksum. Drop just those entries and keep the ~100 MB wasm
      // cached, then reload so the engine loads the patched module.
      try {
        for (const name of await caches.keys()) {
          if (!name.startsWith('webblox-engine-')) continue;
          const cache = await caches.open(name);
          for (const req of await cache.keys()) {
            if (/InExperience\.rbxm|WebClient\.fsindex\.txt|InExperience_checksum|InExperiencePatchConfig\.json/.test(req.url)) await cache.delete(req);
          }
        }
      } catch {}
      // The patched module runs on the next join; reload the game frame in place.
      setTimeout(() => {
        const frame = gameFrame();
        if (frame) frame.src = frame.src;
      }, 250);
      return true;
    }
    startRing();
    const hex = msg.type === 'run' ? msg.hex : await analyzer.compile(msg.lua);
    // Job kinds: J = Run in the WaX environment, Q = WaX query, L = Roblox console query.
    // Queries stream back in WAXQ chunks, so trees/scripts are not clipped by the log line limit.
    const id = ++jobSeq;
    const prefix = msg.type === 'run' ? 'J' : msg.mode === 'roblox' ? 'L' : 'Q';
    const push = () => sendText(prefix + id + ':' + hex);
    if (msg.type === 'run') {
      // Send now and for a few seconds: the bootstrap may not be listening the instant Run is pressed.
      push();
      let tries = 0;
      const timer = setInterval(() => {
        if (push() || ++tries >= 8) clearInterval(timer);
      }, 400);
      return true;
    }
    // A query resolves with the chunked return value (WAXQ), reassembled from the shared log ring.
    return new Promise((resolve) => {
      const timer = setTimeout(() => {
        pendingQueries.delete(id);
        resolve('Failed: timed out waiting for the game');
      }, msg.timeout || 15000);
      pendingQueries.set(id, { parts: {}, count: 0, resolve, timer });
      push();
      let tries = 0;
      const retry = setInterval(() => ++tries >= 3 && clearInterval(retry), 400);
    });
  }
  setExecutor(sendToGame);

  // Veil WaX (Beta), turned on in Veilblox's Settings (kept in "webblox:settings" on this origin). Its panel sits
  // in Veil's page over the game; its shortcut (Ctrl+Shift+X unless changed) toggles it, also while the game has
  // the keyboard.
  const waxOn = () => {
    try {
      return JSON.parse(localStorage.getItem('webblox:settings') || '{}').wax === true;
    } catch {
      return false;
    }
  };
  let waxEnabled = $state(waxOn());
  let waxOpen = $state(false);
  // Tell the game's WaX bootstrap the setting whenever it or the game changes: until it hears "on" it ignores
  // every script, Workspace, WaXSpy and console request. (The player also says so itself once WaX boots.)
  $effect(() => {
    waxEnabled;
    if (!game?.ready) return;
    try { gameFrame()?.contentWindow?.postMessage({ __wax: 'wax' }, '*'); } catch {}
  });
  let waxPanel = $state();
  function toggleWax() {
    waxEnabled = waxOn();
    if (!waxEnabled || !game?.ready) return void (waxOpen = false);
    waxOpen = !waxOpen;
    if (waxOpen) {
      // The game frame is isolated, so ask it (by postMessage) to drop pointer lock and blur its canvas;
      // otherwise it keeps the keyboard and the panel's editor never receives a key.
      try { gameFrame()?.contentWindow?.postMessage({ __wax: 'release' }, '*'); } catch {}
      setTimeout(() => waxPanel?.focusEditor?.(), 60);
    } else setTimeout(() => stage?.querySelector('iframe')?.focus(), 50);
  }
  const isWaxKey = (e) => matchesKey(e);
  function onkeydown(e) {
    if (isWaxKey(e) && game) (e.preventDefault(), toggleWax());
  }
  // The key while the game's frame has focus: only the key is read there, nothing in the frame is changed.
  function watchKeys(frame) {
    const listen = () => {
      try {
        frame.contentWindow?.addEventListener('keydown', (e) => isWaxKey(e) && (e.preventDefault(), e.stopImmediatePropagation(), toggleWax()), true);
      } catch {}
    };
    frame.addEventListener('load', listen);
    return { destroy: () => frame.removeEventListener('load', listen) };
  }

  // Veilblox reaches Roblox through Veil's relay with Veil's key, which it reads from this origin's storage when
  // its page loads. The home frame stays loaded the whole time, so signing in or changing the relay or key in
  // Settings reloads it (not during a game); Veil writes its settings a moment after they change.
  const relay = $derived((account.status, settings.wisp, settings.wispKey, wispUrl()));
  let loadedRelay = null;
  let reloadTimer;
  $effect(() => {
    const now = relay;
    if (loadedRelay === null) return void (loadedRelay = now);
    if (now === loadedRelay || game) return;
    clearTimeout(reloadTimer);
    reloadTimer = setTimeout(() => {
      loadedRelay = now;
      try {
        home?.contentWindow?.location.reload();
      } catch {}
    }, 600);
    return () => clearTimeout(reloadTimer);
  });

  // The player's worker answers even its frame's first request, so that it arrives isolated.
  let workerReady = null;
  function playerWorker() {
    workerReady ??= (async () => {
      const reg = await navigator.serviceWorker.register(PLAYER + 'sw.js', { scope: new URL(PLAYER).pathname });
      const w = reg.installing || reg.waiting;
      if (w && !reg.active) await new Promise((r) => w.addEventListener('statechange', () => w.state === 'activated' && r()));
    })();
    workerReady.catch(() => (workerReady = null));
    return workerReady;
  }

  // A fresh worker that hasn't taken over yet (or an old one still answering) is the usual reason a frame
  // arrives unisolated: update it, wait until one is active, and load the frame again.
  async function settleWorker() {
    const reg = await navigator.serviceWorker.getRegistration(new URL(PLAYER).pathname);
    await reg?.update().catch(() => {});
    const w = reg?.installing || reg?.waiting;
    if (w) await new Promise((r) => {
      const t = setTimeout(r, 4000);
      w.addEventListener('statechange', () => w.state === 'activated' && (clearTimeout(t), r()));
    });
  }

  function frameSrc(p, attempt) {
    const q = new URLSearchParams({ placeId: p.placeId || '0', veil: '1' });
    if (p.gameId) q.set('gameId', p.gameId);
    if (p.followUserId) q.set('followUserId', p.followUserId);
    if (p.accessCode) q.set('accessCode', p.accessCode);
    if (p.linkCode) q.set('linkCode', p.linkCode);
    // The performance overlay (roblox-test/ turns it on for this browser).
    if (localStorage.getItem('veilblox:perf') === '1') q.set('perf', '1');
    if (attempt) q.set('attempt', String(attempt));
    return PLAYER + '?' + q;
  }

  async function play(p) {
    if (game) return;
    game = { src: null, name: p.name || 'Roblox', icon: p.icon || '', status: 'Starting Roblox', progress: 0, ready: false, failed: '', attempt: 0, info: p };
    try {
      await playerWorker();
    } catch {
      if (game) game.failed = "Roblox's game player couldn't start its background worker in this browser. Service workers may be turned off (guest or private windows do this).";
      return;
    }
    if (game) game.src = frameSrc(p, 0);
  }

  async function retry() {
    if (!game) return;
    const p = game.info;
    game.failed = '';
    game.status = 'Starting Roblox';
    game.progress = 0;
    game.attempt++;
    game.src = null;
    try {
      await playerWorker();
      await settleWorker();
    } catch {}
    if (game) game.src = frameSrc(p, game.attempt);
  }

  function leave() {
    waxOpen = false;
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    game = null;
    requestAnimationFrame(() => home?.focus());
  }

  function onmessage(e) {
    // The isolated game frame relays its log-ring lines here (it cannot share `Module` with us).
    if (e.data?.__wax === 'wax-key' && gameFrame() && e.source === gameFrame().contentWindow) {
      toggleWax();
      return;
    }
    if (e.data?.__wax === 'lines' && gameFrame() && e.source === gameFrame().contentWindow) {
      for (const line of e.data.lines || []) { try { processRingLine(line); } catch {} }
      return;
    }
    if (e.origin !== location.origin || !e.data?.veil) return;
    const d = e.data;
    if (e.source === home?.contentWindow) {
      if (d.veil === 'roblox-play') play(d);
      else if (d.veil === 'roblox-close') onclose?.();
      // Roblox's own pages (creating an account, say) open in Veil's Browser, never a new tab.
      else if (d.veil === 'roblox-open' && /^https:\/\/([a-z0-9-]+\.)*roblox\.com\//.test(String(d.url))) {
        newTab(d.url);
        go('browse');
      }
      return;
    }
    if (!game || e.source !== stage?.querySelector('iframe')?.contentWindow) return;
    if (d.veil === 'game-status' && d.text) game.status = d.text;
    else if (d.veil === 'game-progress' && d.total) game.progress = Math.min(99, (d.done / d.total) * 100);
    else if (d.veil === 'game-ready' || d.veil === 'game-error') {
      game.ready = true;
      if (d.veil === 'game-ready') startRing();
      setTimeout(() => stage?.querySelector('iframe')?.focus(), 300);
    } else if (d.veil === 'game-exit') leave();
    else if (d.veil === 'roblox-signin') {
      // Signed out: sign in on Veilblox's home, which starts the game again afterwards.
      const replay = $state.snapshot(game.info);
      leave();
      home?.contentWindow?.postMessage({ veilblox: 'signin', replay }, location.origin);
    }
    else if (d.veil === 'game-noisolation') {
      if (game.attempt < 3) {
        game.status = 'Setting up';
        retry();
      } else game.failed = "Roblox needs its own isolated space in this tab and the browser didn't give it one. Try again; if it keeps happening, update the browser.";
    }
  }
</script>

<svelte:window {onmessage} {onkeydown} onstorage={(e) => e.key === 'webblox:settings' && ((waxEnabled = waxOn()), waxEnabled || (waxOpen = false))} />

<div class="vb" in:fade={{ duration: 260 }}>
  <iframe bind:this={home} class="home" class:shown={homeReady} class:behind={game?.ready} src={ROOT} title="Veilblox" onload={() => (homeReady = true)} allow="clipboard-read; clipboard-write; fullscreen"></iframe>
  {#if !homeReady}<div class="wait" out:fade={{ duration: 300 }}><span class="spin"></span></div>{/if}

  {#if game}
    <div class="game" bind:this={stage} transition:fade={{ duration: 280, easing: cubicOut }}>
      {#if game.src}
        <iframe use:watchKeys src={game.src} title={game.name} allow="fullscreen; gamepad; autoplay; microphone; clipboard-read; clipboard-write; cross-origin-isolated; screen-wake-lock; keyboard-map"></iframe>
      {/if}
      {#if !game.ready}
        <div class="loader" out:fade={{ duration: 420 }}>
          {#if game.icon}<div class="art" style:background-image="url({JSON.stringify(game.icon)})"></div>{/if}
          <div class="card">
            {#if game.icon}<img class="icon" src={game.icon} alt="" />{/if}
            <h2>{game.name}</h2>
            {#if game.failed}
              <p class="fail">{game.failed}</p>
              <div class="actions">
                <button class="primary" onclick={() => ((game.attempt = 0), retry())}>Try again</button>
                <button onclick={leave}>Back</button>
              </div>
            {:else}
              <div class="track" class:waiting={!game.progress}><span style:width="{game.progress}%"></span></div>
              <p>{game.status}</p>
            {/if}
          </div>
        </div>
      {/if}
      <div class="corner">
        <button onclick={leave}><LogOut size={14} /> Leave</button>
        {#if waxEnabled && game.ready}<button class:on={waxOpen} onclick={toggleWax} title="Veil WaX ({keyLabel()})"><VeilbloxMark size={14} /> WaX</button>{/if}
        <button onclick={() => stage?.requestFullscreen?.().catch(() => {})} aria-label="Full screen"><Maximize size={14} /></button>
      </div>
      {#if waxOpen}<Wax bind:this={waxPanel} onclose={toggleWax} />{/if}
    </div>
  {/if}
</div>

<style>
  .vb {
    position: absolute;
    inset: 0;
    background: var(--bg);
  }
  /* Nothing behind a running game is drawn: a slow device needs every cycle for the game. */
  .home.behind {
    visibility: hidden;
  }
  .home {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    border: 0;
    background: transparent;
    opacity: 0;
    transition: opacity var(--t-slow) var(--ease);
  }
  .home.shown {
    opacity: 1;
  }
  .wait {
    position: absolute;
    inset: 0;
    display: grid;
    place-items: center;
  }
  .game {
    position: absolute;
    inset: 0;
    z-index: 2;
    background: #000;
  }
  .game iframe {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    border: 0;
  }
  .loader {
    position: absolute;
    inset: 0;
    display: grid;
    place-items: center;
    overflow: hidden;
    background: var(--bg);
  }
  .art {
    position: absolute;
    inset: -40px;
    background-size: cover;
    background-position: center;
    filter: blur(48px) saturate(1.2);
    opacity: 0.32;
    transform: scale(1.1);
    animation: drift 16s ease-in-out infinite alternate;
  }
  @keyframes drift {
    to {
      transform: scale(1.2) translate(-2%, -1%);
    }
  }
  .loader .card {
    position: relative;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 14px;
    width: min(340px, 80vw);
    text-align: center;
    animation: rise 520ms var(--glide) both;
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(12px);
    }
  }
  .icon {
    width: 112px;
    height: 112px;
    border-radius: 24px;
    object-fit: cover;
    box-shadow: 0 18px 50px -12px rgba(0, 0, 0, 0.7);
  }
  h2 {
    margin: 2px 0 0;
    font-size: 19px;
    font-weight: 600;
    letter-spacing: -0.015em;
  }
  .track {
    position: relative;
    width: 100%;
    height: 3px;
    border-radius: 99px;
    overflow: hidden;
    background: color-mix(in srgb, var(--text) 12%, transparent);
  }
  .track span {
    position: absolute;
    inset: 0 auto 0 0;
    border-radius: inherit;
    background: var(--text);
    transition: width 400ms var(--ease);
  }
  .track.waiting span {
    width: 28% !important;
    animation: sweep 1.3s var(--ease) infinite;
  }
  @keyframes sweep {
    from {
      transform: translateX(-100%);
    }
    to {
      transform: translateX(360%);
    }
  }
  .loader .fail {
    max-width: 34ch;
    color: var(--text);
    line-height: 1.5;
  }
  .actions {
    display: flex;
    gap: 8px;
    justify-content: center;
    margin-top: 4px;
  }
  .actions button {
    padding: 8px 16px;
    border-radius: 999px;
    border: 1px solid var(--line);
    background: var(--surface);
    color: var(--text);
    font: inherit;
    font-size: 13px;
    cursor: pointer;
    transition: background 0.18s, transform 0.18s;
  }
  .actions button:hover { transform: translateY(-1px); }
  .actions .primary {
    background: var(--text);
    color: var(--bg);
    border-color: transparent;
  }
  .loader p {
    margin: 0;
    min-height: 20px;
    color: var(--muted);
    font-size: 12.5px;
  }
  .corner {
    position: absolute;
    top: 12px;
    left: 50%;
    z-index: 3;
    display: flex;
    gap: 6px;
    transform: translateX(-50%);
    opacity: 0.18;
    transition: opacity 260ms var(--ease);
  }
  .corner:hover,
  .corner:focus-within,
  .corner:has(.on) {
    opacity: 1;
  }
  .corner button {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 30px;
    padding: 0 11px;
    border-radius: 99px;
    background: rgba(10, 10, 14, 0.72);
    color: #fff;
    backdrop-filter: blur(10px);
    font-size: 12.5px;
  }
  .spin {
    width: 22px;
    height: 22px;
    border-radius: 50%;
    border: 2px solid color-mix(in srgb, var(--text) 20%, transparent);
    border-top-color: var(--text);
    animation: spin 800ms linear infinite;
  }
  @keyframes spin {
    to {
      transform: rotate(1turn);
    }
  }
</style>
