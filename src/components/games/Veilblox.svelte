<script>
  // Veilblox: Roblox in the Games Shard. Its home (search, charts, friends, your account and avatar, servers) is
  // the Veilblox page in a frame that stays as it is the whole time; Play puts the game over it, in a frame of its
  // own, and leaving the game takes it away again, so you're back exactly where you were. Roblox's engine needs a
  // cross-origin isolated page for its threads: the player's service worker isolates its frame alone
  // (Document-Isolation-Policy, as Veil's virtual machines do), so the rest of Veil stays reachable meanwhile.
  // Nothing here ever opens a tab: if the frame can't be isolated, it is retried in place, then explained.
  import { fade } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { asset, wispUrl } from '../../lib/engines.js';
  import { account } from '../../lib/account.svelte.js';
  import { settings } from '../../lib/state.svelte.js';
  import { Maximize, LogOut } from '@lucide/svelte';
  import { newTab } from '../../lib/tabs.svelte.js';
  import { go } from '../../lib/shards.js';

  let { onclose } = $props();

  const ROOT = asset('games/roblox/');
  const PLAYER = asset('games/roblox/player/');
  let home = $state();
  let stage = $state();
  let game = $state(null); // { src, name, icon, status, progress, ready }
  let homeReady = $state(false);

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
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    game = null;
    requestAnimationFrame(() => home?.focus());
  }

  function onmessage(e) {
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

<svelte:window {onmessage} />

<div class="vb" in:fade={{ duration: 260 }}>
  <iframe bind:this={home} class="home" class:shown={homeReady} class:behind={game?.ready} src={ROOT} title="Veilblox" onload={() => (homeReady = true)} allow="clipboard-read; clipboard-write; fullscreen"></iframe>
  {#if !homeReady}<div class="wait" out:fade={{ duration: 300 }}><span class="spin"></span></div>{/if}

  {#if game}
    <div class="game" bind:this={stage} transition:fade={{ duration: 280, easing: cubicOut }}>
      {#if game.src}
        <iframe src={game.src} title={game.name} allow="fullscreen; gamepad; autoplay; microphone; clipboard-read; clipboard-write; cross-origin-isolated; screen-wake-lock; pointer-lock; keyboard-map" allowfullscreen></iframe>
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
        <button onclick={() => stage?.requestFullscreen?.().catch(() => {})} aria-label="Full screen"><Maximize size={14} /></button>
      </div>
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
  .corner:focus-within {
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
