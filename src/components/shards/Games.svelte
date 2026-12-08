<script>
  import { tip } from '../../lib/tooltip.js';
  // The Games Shard: GameBox's games and Garry's Mod (Garry's Web), with Steam's art. Every game plays here,
  // never in a tab: Veil's player (public/play/) goes in a frame over the library, and its service worker
  // isolates that frame on its own (Document-Isolation-Policy) for engines that need threads.
  // Games admins add by address play here too, through the proxy.
  import { fade, fly } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { api, isAdmin, syncedDoc, mediaUrl, uploadImage } from '../../lib/account.svelte.js';
  import { toast } from '../../lib/state.svelte.js';
  import { GAMES, GARRYS_WEB, coverOf, heroOf, logoOf, playUrl, packSizes, formatBytes } from '../../lib/gamebox.js';
  import ProxyFrame from '../ui/ProxyFrame.svelte';
  import Modal from '../ui/Modal.svelte';
  import Veilblox from '../games/Veilblox.svelte';
  import { launch } from '../../lib/launch.svelte.js';
  import { BASE } from '../../lib/engines.js';
  import { Play, Heart, Plus, ChevronLeft, Maximize, RotateCw, ArrowUpRight, Pencil, Trash2, Upload } from '@lucide/svelte';

  const mine = syncedDoc('games', { fav: [], recent: [] });
  let sizes = $state({});
  packSizes().then((s) => (sizes = s));

  const FEATURED = ['roblox', 'mc-263', 'skate3', 'hl2', 'gmod', 'portal', 'terraria', 'deltarune'].map((id) => GAMES.find((g) => g.id === id));
  let hero = $state(0);
  let logoBroken = $state('');
  let paused = false;
  $effect(() => {
    const t = setInterval(() => !paused && (hero = (hero + 1) % FEATURED.length), 8000);
    return () => clearInterval(t);
  });
  const f = $derived(FEATURED[hero]);

  const recent = $derived(mine.data.recent.map((id) => GAMES.find((g) => g.id === id)).filter(Boolean).slice(0, 5));
  const favs = $derived(GAMES.filter((g) => mine.data.fav.includes(g.id)));
  const NEW = ['roblox', 'gmod-ext', 'rocketleague', 'webliero', 'papersplease', 'toasterball', 'mindustry', 'superflight', 'gstrike', 'baldi-birthday', 'mc-263', 'skate3']
    .map((id) => GAMES.find((g) => g.id === id))
    .filter(Boolean);

  // Veilblox (Roblox) opens here, in the Shard, and stays as you left it when you go back to the library.
  let roblox = $state(false);
  let robloxSeen = $state(false);
  function play(g) {
    mine.data.recent = [g.id, ...mine.data.recent.filter((x) => x !== g.id)].slice(0, 20);
    if (g.veilblox) {
      robloxSeen = roblox = true;
      return;
    }
    open(playUrl(g), g.title);
  }
  // Started from elsewhere in Veil (the Home widget).
  $effect(() => {
    const g = launch.id && GAMES.find((x) => x.id === launch.id);
    if (!g) return;
    launch.id = null;
    play(g);
  });

  // Veil's player in a frame. Its worker has to be active before the frame's first request, so that the
  // page arrives isolated; a frame that still arrives without isolation says so, and is retried in place.
  const PLAYER = new URL('play/', BASE);
  let game = $state(null); // { src, title, key, failed }
  let gameStage = $state();
  let worker = null;
  function playerWorker() {
    worker ??= (async () => {
      await navigator.serviceWorker.register(new URL('sw.js', PLAYER).href, { scope: PLAYER.pathname });
      // Every worker under the player (Garry's Web has its own) is brought up to date first: an old one would
      // answer the game's frame without the header that isolates it in Veil.
      const regs = (await navigator.serviceWorker.getRegistrations()).filter((r) => r.scope.startsWith(PLAYER.href));
      await Promise.race([
        Promise.all(
          regs.map(async (reg) => {
            await reg.update().catch(() => {});
            const w = reg.installing || reg.waiting;
            if (w) await new Promise((r) => w.addEventListener('statechange', () => w.state === 'activated' && r()));
          }),
        ),
        new Promise((r) => setTimeout(r, 5000)),
      ]);
    })();
    worker.then(() => (worker = null), () => (worker = null));
    return worker;
  }
  async function open(src, title) {
    sessionStorage.removeItem('veil.play.isolation');
    game = { src: null, title, key: 0, failed: '' };
    try {
      await playerWorker();
    } catch {}
    if (game?.title === title) game.src = src;
  }
  function closeGame() {
    if (document.fullscreenElement) document.exitFullscreen().catch(() => {});
    game = null;
  }
  function restart() {
    sessionStorage.removeItem('veil.play.isolation');
    game.failed = '';
    game.key++;
  }
  function onMessage(e) {
    const frame = gameStage?.querySelector('iframe');
    if (!game || !frame || e.source !== frame.contentWindow || e.origin !== location.origin) return;
    if (e.data?.veil === 'game-close') closeGame();
  }
  function fav(g, e) {
    e?.stopPropagation();
    mine.data.fav = mine.data.fav.includes(g.id) ? mine.data.fav.filter((x) => x !== g.id) : [...mine.data.fav, g.id];
  }
  const meta = (g) => [g.year, g.kind, g.port, g.gweb ? 'Garry’s Web' : sizes[g.id] ? formatBytes(sizes[g.id]) : null].filter(Boolean).join(' · ');

  /* ----- games admins added by address ----- */
  let extra = $state([]);
  async function loadExtra() {
    try {
      extra = (await api('GET', '/games')).games;
    } catch {}
  }
  $effect(() => {
    loadExtra();
  });
  let playing = $state(null);
  let loaded = $state(false);
  let reload = $state(0);
  let stage = $state();
  let editing = $state(null);
  let uploading = $state(false);
  async function save() {
    try {
      await api('POST', '/admin/games/save', editing);
      editing = null;
      loadExtra();
    } catch (e) {
      toast(e.message, { icon: 'alert' });
    }
  }
  async function remove(g) {
    await api('POST', '/admin/games/delete', { id: g.id });
    editing = null;
    loadExtra();
  }
  function pickCover() {
    const i = document.createElement('input');
    i.type = 'file';
    i.accept = 'image/*';
    i.onchange = async () => {
      if (!i.files?.[0]) return;
      uploading = true;
      try {
        editing.cover = await uploadImage(i.files[0], { width: 600, height: 900 });
      } catch (e) {
        toast(e.message, { icon: 'alert' });
      } finally {
        uploading = false;
      }
    };
    i.click();
  }
</script>

{#snippet card(g, i)}
  <div class="card" style:--i={i}>
    <button class="cv" onclick={() => play(g)} aria-label="Play {g.title}">
      <span class="blank">{g.title}</span>
      <img src={coverOf(g)} alt="" loading="lazy" onerror={(e) => e.currentTarget.remove()} />
      <span class="shade"></span>
      <span class="pl"><Play size={18} fill="currentColor" /></span>
    </button>
    <button class="heart" class:on={mine.data.fav.includes(g.id)} onclick={(e) => fav(g, e)} aria-label="Favourite"><Heart size={14} fill={mine.data.fav.includes(g.id) ? 'currentColor' : 'none'} /></button>
    <div class="ti">
      <b>{g.title}</b>
      <span>{meta(g)}</span>
    </div>
  </div>
{/snippet}

<svelte:window onmessage={onMessage} />

{#if game}
  <div class="player" in:fade={{ duration: 260 }} out:fade={{ duration: 200 }}>
    <div class="stage" bind:this={gameStage}>
      {#if game.src}
        {#key game.key}
          <iframe src={game.src} title={game.title} allow="fullscreen; gamepad; autoplay; microphone; clipboard-read; clipboard-write; cross-origin-isolated; screen-wake-lock; pointer-lock; keyboard-map" allowfullscreen onload={(e) => e.currentTarget.focus()}></iframe>
        {/key}
      {:else}
        <div class="loading"><span class="spin"></span></div>
      {/if}
    </div>
    <div class="corner">
      <button onclick={closeGame}><ChevronLeft size={15} /> Games</button>
      <button onclick={restart} aria-label="Restart" use:tip={'Restart'}><RotateCw size={14} /></button>
      <button onclick={() => gameStage?.requestFullscreen?.()} aria-label="Full screen" use:tip={'Full screen'}><Maximize size={14} /></button>
    </div>
  </div>
{:else if playing}
  <div class="player" in:fade={{ duration: 260 }}>
    <div class="stage" bind:this={stage}>
      <ProxyFrame url={playing.url} reloadKey={reload} onload={() => setTimeout(() => (loaded = true), 300)} />
      {#if !loaded}<div class="loading" out:fade={{ duration: 400 }}><span class="spin"></span></div>{/if}
    </div>
    <div class="corner">
      <button onclick={() => (playing = null)}><ChevronLeft size={15} /> Games</button>
      <button onclick={() => ((loaded = false), reload++)} aria-label="Restart"><RotateCw size={14} /></button>
      <button onclick={() => stage?.requestFullscreen?.()} aria-label="Full screen"><Maximize size={14} /></button>
    </div>
  </div>
{:else}
  <div class="lib">
    <section class="hero" onpointerenter={() => (paused = true)} onpointerleave={() => (paused = false)} role="region" aria-label="Featured">
      {#key f.id}
        <img class="hbg" src={heroOf(f)} alt="" in:fade={{ duration: 900 }} out:fade={{ duration: 600 }} onerror={(e) => e.currentTarget.remove()} />
      {/key}
      <div class="hshade"></div>
      {#key f.id}
        <div class="hc" in:fly={{ y: 14, duration: 520, delay: 120, easing: cubicOut }}>
          {#if logoOf(f) && logoBroken !== f.id}
            <img class="logo" src={logoOf(f)} alt={f.title} onerror={() => (logoBroken = f.id)} />
          {:else}
            <h1 class="htitle">{f.title}</h1>
          {/if}
          <p>{f.about}</p>
          <div class="ha">
            <button class="playb" onclick={() => play(f)}><Play size={16} fill="currentColor" /> Play</button>
            {#if f.gweb}<button class="altb" onclick={() => open(GARRYS_WEB, 'Garry’s Web')} use:tip={'Open Garry’s Web'} aria-label="Open Garry’s Web"><ArrowUpRight size={18} strokeWidth={1.8} /></button>{/if}
            <span class="hm">{meta(f)}</span>
          </div>
        </div>
      {/key}
      <div class="pips">{#each FEATURED as _, i (i)}<button class:on={i === hero} onclick={() => (hero = i)} aria-label="Featured {i + 1}"></button>{/each}</div>
    </section>

    <div class="body">
      {#if favs.length}
        <h3>Favourites</h3>
        <div class="row">{#each favs as g, i (g.id)}{@render card(g, i)}{/each}</div>
      {/if}
      {#if recent.length}
        <h3>Jump back in</h3>
        <div class="row">{#each recent as g, i (g.id)}{@render card(g, i)}{/each}</div>
      {/if}
      <h3>New</h3>
      <div class="row">{#each NEW as g, i (g.id)}{@render card(g, i)}{/each}</div>
      <h3>Library</h3>
      <div class="grid">{#each GAMES as g, i (g.id)}{@render card(g, i)}{/each}</div>

      {#if extra.length || isAdmin()}
        <div class="more">
          <h3>More</h3>
          {#if isAdmin()}<button class="add" onclick={() => (editing = { title: '', url: '', description: '', tags: '', cover: null, featured: false })}><Plus size={14} /> Add a game</button>{/if}
        </div>
        <div class="grid">
          {#each extra as g, i (g.id)}
            <div class="card" style:--i={i}>
              <button class="cv" onclick={() => ((loaded = false), (playing = g), api('POST', '/games/played', { id: g.id }).catch(() => {}))} aria-label="Play {g.title}">
                {#if g.cover}<img src={mediaUrl(g.cover)} alt="" loading="lazy" />{:else}<span class="blank">{g.title}</span>{/if}
                <span class="shade"></span>
                <span class="pl"><Play size={18} fill="currentColor" /></span>
              </button>
              {#if isAdmin()}<button class="heart" onclick={() => (editing = { ...g, tags: g.tags.join(', ') })} aria-label="Edit"><Pencil size={13} /></button>{/if}
              <div class="ti"><b>{g.title}</b><span>{g.tags.join(' · ')}</span></div>
            </div>
          {/each}
        </div>
      {/if}
    </div>
  </div>
{/if}

{#if robloxSeen}
  <div class="vbwrap" class:off={!roblox} inert={!roblox}>
    <Veilblox onclose={() => (roblox = false)} />
  </div>
{/if}

{#if editing}
  <Modal onclose={() => (editing = null)} width={460} label="Game">
    <div class="dlg">
      <h3>{editing.id ? 'Edit game' : 'Add a game'}</h3>
      <div class="dl">
        <button class="cover" onclick={pickCover}>
          {#if editing.cover}<img src={mediaUrl(editing.cover)} alt="" />{:else}<span><Upload size={16} /> {uploading ? 'Uploading…' : 'Cover'}</span>{/if}
        </button>
        <div class="fs">
          <input class="field" bind:value={editing.title} placeholder="Title" maxlength="80" />
          <input class="field" bind:value={editing.url} placeholder="https://…" spellcheck="false" />
          <input class="field" bind:value={editing.tags} placeholder="Tags" />
        </div>
      </div>
      <div class="acts">
        {#if editing.id}<button class="btn danger" onclick={() => remove(editing)}><Trash2 size={14} /> Remove</button>{/if}
        <span class="grow"></span>
        <button class="btn" onclick={() => (editing = null)}>Cancel</button>
        <button class="btn primary" disabled={!editing.title.trim() || !editing.url.trim()} onclick={save}>Save</button>
      </div>
    </div>
  </Modal>
{/if}

<style>
  .lib {
    position: absolute;
    inset: 0;
    overflow-y: auto;
  }
  .hero {
    position: relative;
    height: min(56vh, 520px);
    overflow: hidden;
    isolation: isolate;
  }
  .hbg {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    object-fit: cover;
    z-index: -2;
    animation: drift 18s ease-in-out infinite alternate;
  }
  @keyframes drift {
    from {
      transform: scale(1.02);
    }
    to {
      transform: scale(1.08) translate(-1%, -1%);
    }
  }
  .hshade {
    position: absolute;
    inset: 0;
    z-index: -1;
    background:
      linear-gradient(to top, var(--bg) 0%, color-mix(in srgb, var(--bg) 60%, transparent) 30%, transparent 65%),
      linear-gradient(90deg, color-mix(in srgb, var(--bg) 85%, transparent) 0%, transparent 60%);
  }
  .hc {
    position: absolute;
    left: 48px;
    bottom: 56px;
    max-width: 420px;
  }
  .logo {
    display: block;
    max-width: 340px;
    max-height: 130px;
    object-fit: contain;
    object-position: left bottom;
    /* Every logo in white, so dark ones show on the banner and they all match. */
    filter: brightness(0) invert(1) drop-shadow(0 6px 24px rgba(0, 0, 0, 0.5));
  }
  .htitle {
    margin: 0 0 4px;
    max-width: 520px;
    font-size: clamp(36px, 5.4vw, 66px);
    font-weight: 800;
    line-height: 0.94;
    letter-spacing: -0.035em;
    text-wrap: balance;
    text-shadow: 0 6px 30px rgba(0, 0, 0, 0.6);
  }
  .hc p {
    margin: 16px 0 20px;
    color: color-mix(in srgb, var(--text) 80%, transparent);
    line-height: 1.5;
  }
  .ha {
    display: flex;
    align-items: center;
    gap: 16px;
  }
  .playb {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 44px;
    padding: 0 26px;
    border-radius: 14px;
    background: var(--text);
    color: var(--bg);
    font-weight: 650;
    font-size: 15px;
    transition: transform 260ms var(--spring);
  }
  .playb:hover {
    transform: scale(1.04);
  }
  .playb:active {
    transform: scale(0.96);
  }
  /* Garry's Web itself: a quiet round button beside Play. */
  .altb {
    display: grid;
    place-items: center;
    width: 44px;
    height: 44px;
    border-radius: 50%;
    background: color-mix(in srgb, var(--text) 10%, transparent);
    backdrop-filter: blur(14px);
    color: var(--text);
    transition:
      background var(--t),
      transform 260ms var(--spring);
  }
  .altb:hover {
    background: color-mix(in srgb, var(--text) 18%, transparent);
    transform: scale(1.06);
  }
  .altb:active {
    transform: scale(0.94);
  }
  .hm {
    color: var(--muted);
    font-size: 13px;
  }
  .pips {
    position: absolute;
    right: 40px;
    bottom: 40px;
    display: flex;
    gap: 6px;
  }
  .pips button {
    width: 16px;
    height: 3px;
    border-radius: 99px;
    background: color-mix(in srgb, var(--text) 25%, transparent);
    transition:
      width 360ms var(--glide),
      background 200ms;
  }
  .pips button.on {
    width: 32px;
    background: var(--text);
  }
  .body {
    padding: 8px 48px 60px;
  }
  h3 {
    margin: 28px 0 14px;
    font-size: 15px;
    font-weight: 650;
  }
  .more {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
  }
  .add {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--muted);
    font-size: 13px;
  }
  .add:hover {
    color: var(--text);
  }
  .row,
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(150px, 1fr));
    gap: 18px;
  }
  .row {
    grid-template-columns: repeat(auto-fill, minmax(120px, 1fr));
  }
  .card {
    position: relative;
    min-width: 0;
    animation: rise 520ms var(--ease) both;
    animation-delay: calc(var(--i) * 35ms);
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(14px);
    }
  }
  .cv {
    position: relative;
    display: block;
    width: 100%;
    aspect-ratio: 2 / 3;
    border-radius: 14px;
    overflow: hidden;
    background: var(--surface);
    box-shadow: 0 14px 30px -18px rgba(0, 0, 0, 0.8);
    transition:
      transform 420ms var(--spring),
      box-shadow 420ms var(--ease);
  }
  .cv img {
    position: relative;
    z-index: 1;
    width: 100%;
    height: 100%;
    object-fit: cover;
    transition: transform 600ms var(--ease);
  }
  .blank {
    z-index: 0;
  }
  .cv:hover {
    transform: translateY(-6px);
    box-shadow: 0 26px 44px -20px rgba(0, 0, 0, 0.9);
  }
  .cv:hover img {
    transform: scale(1.04);
  }
  .cv:active {
    transform: scale(0.97);
  }
  .shade {
    position: absolute;
    inset: 0;
    background: linear-gradient(to top, rgba(0, 0, 0, 0.55), transparent 50%);
    opacity: 0;
    transition: opacity 300ms var(--ease);
  }
  .pl {
    position: absolute;
    left: 50%;
    top: 50%;
    display: grid;
    place-items: center;
    width: 50px;
    height: 50px;
    margin: -25px 0 0 -25px;
    border-radius: 50%;
    background: var(--text);
    color: var(--bg);
    opacity: 0;
    transform: scale(0.7);
    transition:
      opacity 260ms var(--ease),
      transform 360ms var(--spring);
  }
  .cv:hover .shade,
  .cv:hover .pl {
    opacity: 1;
  }
  .cv:hover .pl {
    transform: none;
  }
  .ext {
    position: absolute;
    top: 10px;
    left: 10px;
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    border-radius: 8px;
    background: rgba(0, 0, 0, 0.5);
    color: #fff;
  }
  .blank {
    position: absolute;
    inset: 0;
    display: grid;
    place-items: center;
    padding: 14px;
    text-align: center;
    font-weight: 700;
    font-size: 16px;
  }
  .heart {
    position: absolute;
    top: 10px;
    right: 10px;
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 50%;
    background: rgba(0, 0, 0, 0.5);
    color: #fff;
    backdrop-filter: blur(8px);
    opacity: 0;
    transition:
      opacity 200ms,
      transform 260ms var(--spring);
  }
  .card:hover .heart,
  .heart.on {
    opacity: 1;
  }
  .heart:active {
    transform: scale(0.85);
  }
  .ti {
    display: flex;
    flex-direction: column;
    padding: 10px 2px 0;
    min-width: 0;
  }
  .ti b {
    font-weight: 600;
    font-size: 13.5px;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .ti span {
    font-size: 12px;
    color: var(--faint);
  }
  .vbwrap {
    position: absolute;
    inset: 0;
    z-index: 4;
    transition:
      opacity var(--t) var(--ease),
      visibility 0s;
  }
  .vbwrap.off {
    opacity: 0;
    visibility: hidden;
    transition:
      opacity var(--t) var(--ease),
      visibility 0s var(--t);
  }
  .player {
    position: absolute;
    inset: 0;
    background: #000;
  }
  .stage {
    position: absolute;
    inset: 0;
  }
  .stage iframe {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    border: 0;
    background: #000;
  }
  .loading {
    position: absolute;
    inset: 0;
    display: grid;
    place-items: center;
    background: var(--bg);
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
  .corner {
    position: absolute;
    top: 12px;
    left: 12px;
    display: flex;
    gap: 6px;
    opacity: 0.2;
    transition: opacity 260ms var(--ease);
  }
  .corner:hover {
    opacity: 1;
  }
  .corner button {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 32px;
    padding: 0 11px;
    border-radius: 99px;
    background: rgba(10, 10, 14, 0.7);
    color: #fff;
    backdrop-filter: blur(10px);
    font-size: 12.5px;
  }
  .dlg {
    display: flex;
    flex-direction: column;
    gap: 14px;
    padding: 22px;
  }
  .dlg h3 {
    margin: 0;
    font-size: 16px;
  }
  .dl {
    display: flex;
    gap: 14px;
  }
  .cover {
    width: 110px;
    aspect-ratio: 2 / 3;
    flex: none;
    border-radius: 12px;
    overflow: hidden;
    background: var(--surface2);
    color: var(--muted);
  }
  .cover span {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 6px;
    font-size: 12px;
  }
  .cover img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
  .fs {
    flex: 1;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }
  .fs .field {
    height: 38px;
    border-radius: 10px;
  }
  .acts {
    display: flex;
    gap: 8px;
  }
  .grow {
    flex: 1;
  }
  .btn:disabled {
    opacity: 0.45;
    pointer-events: none;
  }
</style>
