<script>
  // The Apps Shard: a launcher of app icons (with the ones you used last), and the open app filling the Shard.
  // An app grows out of its icon when it opens and shrinks back into it when it closes.
  import { fade, fly } from 'svelte/transition';
  import { cubicOut, cubicInOut } from 'svelte/easing';
  import { ui } from '../../lib/state.svelte.js';
  import { account } from '../../lib/account.svelte.js';
  import { APPS, openApp } from '../../lib/shards.js';
  import { VIEWS } from '../../lib/apps.js';
  import { tip } from '../../lib/tooltip.js';
  import { ChevronLeft, Search, X } from '@lucide/svelte';
  import { discord, closeDiscord } from '../../lib/discord.svelte.js';
  import DiscordFrame from '../DiscordFrame.svelte';

  const list = $derived(Object.entries(APPS).filter(([id, a]) => VIEWS[id] && (!a.feature || account.features?.[a.feature] !== false)));
  let q = $state('');
  const shown = $derived(list.filter(([, a]) => !q || (a.title + ' ' + a.desc).toLowerCase().includes(q.trim().toLowerCase())));
  const current = $derived(ui.app && VIEWS[ui.app] ? ui.app : null);
  const View = $derived(current ? VIEWS[current] : null);

  // The apps you opened last, newest first.
  let recent = $state(JSON.parse(localStorage.getItem('shroud:apps-recent') || '[]'));
  $effect(() => {
    const c = current;
    if (!c) return;
    const next = [c, ...recent.filter((x) => x !== c)].slice(0, 4);
    if (next.join() === recent.join()) return;
    recent = next;
    localStorage.setItem('shroud:apps-recent', JSON.stringify(next));
  });
  const recentShown = $derived(recent.filter((id) => list.some(([x]) => x === id)));

  // Where the app grows from: the icon that opened it (the middle of the screen otherwise).
  let origin = '50% 50%';
  function launch(id, e) {
    const r = e.currentTarget.querySelector('.icon')?.getBoundingClientRect();
    const box = e.currentTarget.closest('.launcher')?.getBoundingClientRect();
    if (r && box) origin = `${r.left - box.left + r.width / 2}px ${r.top - box.top + r.height / 2}px`;
    openApp(id);
  }
  function grow(node, { out = false } = {}) {
    return {
      duration: out ? 380 : 520,
      easing: out ? cubicInOut : cubicOut,
      css: (t) => `transform-origin:${origin};transform:scale(${0.2 + 0.8 * t});opacity:${Math.min(1, t * 1.8)};border-radius:${(1 - t) * 48}px;`,
    };
  }
  function onKey(e) {
    if (current && e.key === 'Escape' && !e.defaultPrevented && !e.target.closest?.('input, textarea, [contenteditable], .cm-editor')) ui.app = null;
  }
</script>

<svelte:window onkeydown={(e) => ui.space === 'apps' && onKey(e)} />

<!-- Discord, once opened, stays loaded under everything and shows through its (see-through) app screen. -->
{#if discord.opened}
  <div class="keep" class:shown={current === 'discord'}><DiscordFrame /></div>
{/if}

{#if View}
  <div class="app" class:see={current === 'discord'} in:grow out:grow={{ out: true }}>
    <!-- Back to the apps: a small tab on the left edge, faint until the pointer comes near. -->
    <div class="edge-back">
      <button onclick={() => (ui.app = null)} use:tip={{ label: 'All apps', side: 'right' }}><ChevronLeft size={16} strokeWidth={2} /></button>
    </div>
    <View />
  </div>
{:else}
  <div class="launcher" in:fade={{ duration: 300, delay: 120 }} out:fade={{ duration: 180 }}>
    <div class="inner">
      {#if discord.opened && current !== 'discord'}
        <div class="running">
          <span>Discord is still running for notifications.</span>
          <button onclick={closeDiscord}>Close and free memory</button>
        </div>
      {/if}

      <label class="srch">
        <Search size={16} strokeWidth={1.8} />
        <input bind:value={q} placeholder="Search apps" spellcheck="false" />
        {#if q}<button onclick={() => (q = '')} aria-label="Clear" transition:fade={{ duration: 120 }}><X size={14} /></button>{/if}
      </label>

      {#if recentShown.length && !q}
        <section in:fly={{ y: 10, duration: 400, easing: cubicOut }}>
          <h2>Recent</h2>
          <div class="recent">
            {#each recentShown as id (id)}
              {@const a = APPS[id]}
              <button class="rc" onclick={(e) => launch(id, e)}>
                <span class="icon sm"><a.icon size={20} strokeWidth={1.6} /></span>
                <span class="rt"><b>{a.title}</b><em>{a.desc}</em></span>
              </button>
            {/each}
          </div>
        </section>
      {/if}

      <section>
        {#if !q}<h2>All apps</h2>{/if}
        <div class="grid">
          {#each shown as [id, a], i (id)}
            <button class="tile" style:--i={i} onclick={(e) => launch(id, e)}>
              <span class="icon"><a.icon size={30} strokeWidth={1.5} />{#if id === 'discord' && discord.unread}<i class="badge" in:fade>{discord.unread > 99 ? '99+' : discord.unread}</i>{/if}</span>
              <b>{a.title}</b>
            </button>
          {:else}
            <p class="none" in:fade>No app called “{q}”.</p>
          {/each}
        </div>
      </section>
    </div>
  </div>
{/if}

<style>
  .launcher {
    position: absolute;
    inset: 0;
    overflow-y: auto;
  }
  .inner {
    max-width: 860px;
    margin: 0 auto;
    padding: 9vh 32px 80px;
  }
  .running {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: center;
    gap: 10px;
    width: fit-content;
    max-width: 100%;
    margin: 0 auto 14px;
    padding: 8px 14px;
    border-radius: 12px;
    background: color-mix(in srgb, var(--text) 6%, transparent);
    color: var(--muted);
    font-size: 12.5px;
  }
  .running button {
    color: var(--text);
    font-weight: 600;
    text-decoration: underline;
    text-underline-offset: 2px;
  }
  .srch {
    display: flex;
    align-items: center;
    gap: 10px;
    width: min(420px, 100%);
    height: 44px;
    margin: 0 auto 44px;
    padding: 0 14px 0 16px;
    border-radius: 22px;
    background: color-mix(in srgb, var(--text) 6%, transparent);
    color: var(--faint);
    transition:
      background var(--t),
      box-shadow var(--t);
  }
  .srch:focus-within {
    background: color-mix(in srgb, var(--text) 9%, transparent);
    box-shadow: 0 0 0 1px color-mix(in srgb, var(--text) 18%, transparent);
  }
  .srch input {
    flex: 1;
    min-width: 0;
    background: none;
    border: 0;
    outline: none;
    color: var(--text);
    font-size: 14.5px;
  }
  .srch button {
    display: grid;
    place-items: center;
    width: 22px;
    height: 22px;
    border-radius: 50%;
    color: var(--muted);
  }
  section + section {
    margin-top: 40px;
  }
  h2 {
    margin: 0 0 14px 4px;
    font-size: 12px;
    font-weight: 600;
    color: var(--faint);
    text-transform: uppercase;
    letter-spacing: 0.06em;
  }
  .recent {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(190px, 1fr));
    gap: 10px;
  }
  .rc {
    display: flex;
    align-items: center;
    gap: 12px;
    padding: 10px;
    border-radius: 16px;
    text-align: left;
    transition: background var(--t);
  }
  .rc:hover {
    background: var(--hover);
  }
  .rt {
    display: flex;
    flex-direction: column;
    min-width: 0;
  }
  .rt b {
    font-size: 13.5px;
    font-weight: 600;
  }
  .rt em {
    font-style: normal;
    font-size: 12px;
    color: var(--muted);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(116px, 1fr));
    gap: 26px 8px;
  }
  .tile {
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 11px;
    padding: 6px 0;
    animation: rise 520ms var(--ease) both;
    animation-delay: calc(var(--i) * 40ms);
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(14px) scale(0.96);
    }
  }
  /* The app icon: a soft-lit monochrome tile with a line glyph. */
  .icon {
    position: relative;
    display: grid;
    place-items: center;
    width: 76px;
    height: 76px;
    border-radius: 24px;
    color: var(--text);
    background:
      radial-gradient(120% 90% at 30% 0%, color-mix(in srgb, var(--text) 16%, transparent), transparent 60%),
      color-mix(in srgb, var(--text) 7%, var(--bg));
    box-shadow:
      inset 0 1px 0 color-mix(in srgb, var(--text) 14%, transparent),
      0 10px 30px -14px rgba(0, 0, 0, 0.8);
    transition:
      transform 360ms var(--spring),
      box-shadow 300ms var(--ease);
  }
  .icon.sm {
    width: 44px;
    height: 44px;
    border-radius: 14px;
    flex: none;
  }
  .badge {
    position: absolute;
    top: -4px;
    right: -4px;
    min-width: 20px;
    height: 20px;
    padding: 0 6px;
    border-radius: 99px;
    background: var(--text);
    color: var(--bg);
    font: 700 11px/20px var(--font);
    font-style: normal;
    text-align: center;
    box-shadow: 0 0 0 3px var(--bg);
  }
  .tile:hover .icon {
    transform: translateY(-4px) scale(1.05);
    box-shadow:
      inset 0 1px 0 color-mix(in srgb, var(--text) 20%, transparent),
      0 18px 40px -16px rgba(0, 0, 0, 0.9),
      0 0 0 1px color-mix(in srgb, var(--text) 10%, transparent);
  }
  .tile:active .icon,
  .rc:active .icon {
    transform: scale(0.94);
  }
  .tile b {
    font-size: 13px;
    font-weight: 550;
    color: var(--muted);
    transition: color var(--t);
  }
  .tile:hover b {
    color: var(--text);
  }
  .none {
    grid-column: 1 / -1;
    text-align: center;
    color: var(--muted);
  }
  .app {
    position: absolute;
    inset: 0;
    z-index: 2;
    overflow: hidden;
    background: var(--bg);
  }
  .app.see {
    background: none;
    pointer-events: none;
  }
  .app.see .edge-back {
    pointer-events: auto;
  }
  .keep {
    position: absolute;
    inset: 0;
    z-index: 1;
    opacity: 0;
    visibility: hidden;
    transform: scale(0.97);
    transition:
      opacity 420ms var(--ease),
      transform 520ms var(--ease),
      visibility 0s 520ms;
  }
  .keep.shown {
    opacity: 1;
    visibility: visible;
    transform: none;
    transition:
      opacity 420ms var(--ease),
      transform 520ms var(--ease),
      visibility 0s;
  }
  .edge-back {
    position: absolute;
    left: 0;
    top: 50%;
    z-index: 40;
    width: 44px;
    height: 120px;
    margin-top: -60px;
    display: flex;
    align-items: center;
  }
  .edge-back button {
    display: grid;
    place-items: center;
    width: 22px;
    height: 56px;
    border-radius: 0 14px 14px 0;
    background: color-mix(in srgb, var(--surface2) 90%, transparent);
    color: var(--text);
    opacity: 0.18;
    transform: translateX(-6px);
    transition:
      opacity 240ms var(--ease),
      transform 320ms var(--spring),
      width 320ms var(--spring);
  }
  .edge-back:hover button {
    opacity: 1;
    transform: none;
    width: 30px;
  }
</style>
