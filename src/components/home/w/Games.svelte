<script>
  // Games: the one you played last in its Steam art, with Play; more of them when bigger.
  import { syncedDoc } from '../../../lib/account.svelte.js';
  import { GAMES, coverOf, heroOf, logoOf } from '../../../lib/gamebox.js';
  import { go } from '../../../lib/shards.js';
  import { launch } from '../../../lib/launch.svelte.js';
  import { Play } from '@lucide/svelte';

  let { size } = $props();
  const mine = syncedDoc('games', { fav: [], recent: [] });
  const recent = $derived((mine.data.recent ?? []).map((id) => GAMES.find((g) => g.id === id)).filter(Boolean));
  const list = $derived(recent.length ? recent : GAMES.slice(0, 5));
  const top = $derived(list[0]);
  function play(g, e) {
    e?.stopPropagation();
    mine.data.recent = [g.id, ...(mine.data.recent ?? []).filter((x) => x !== g.id)].slice(0, 20);
    // It plays in the Games Shard, like every game.
    launch.id = g.id;
    go('games');
  }
</script>

<!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
<div class="wg gm {size}" onclick={() => go('games')}>
  {#if top}
    {#key top.id}<img class="bg" src={size === 's' ? coverOf(top) : heroOf(top)} alt="" />{/key}
    <span class="shade"></span>
    <div class="foot">
      <span class="lbl">{recent.length ? 'Continue playing' : 'Games'}</span>
      {#if size === 's'}
        <b>{top.title}</b>
      {:else}
        {#if logoOf(top)}<img class="logo" src={logoOf(top)} alt={top.title} />{:else}<b class="name">{top.title}</b>{/if}
      {/if}
      <div class="row">
        <button class="play" onclick={(e) => play(top, e)}><Play size="1em" fill="currentColor" />{#if size !== 's'} Play{/if}</button>
        {#if size !== 's'}
          {#each list.slice(1, size === 'l' ? 6 : 4) as g (g.id)}
            <button class="mini" onclick={(e) => play(g, e)} aria-label="Play {g.title}"><img src={coverOf(g)} alt="" loading="lazy" /></button>
          {/each}
        {/if}
      </div>
    </div>
  {/if}
</div>

<style>
  .gm {
    padding: 0 !important;
    overflow: hidden;
    cursor: pointer;
    font-size: calc(var(--k) * 13px);
    color: #fff;
  }
  .bg {
    position: absolute;
    inset: 0;
    width: 100%;
    height: 100%;
    object-fit: cover;
    animation: drift 24s ease-in-out infinite alternate;
  }
  @keyframes drift {
    to {
      transform: scale(1.08) translateX(-2%);
    }
  }
  .shade {
    position: absolute;
    inset: 0;
    background: linear-gradient(to top, rgba(0, 0, 0, 0.82), rgba(0, 0, 0, 0) 65%);
  }
  .foot {
    position: absolute;
    left: calc(var(--k) * 14px);
    right: calc(var(--k) * 14px);
    bottom: calc(var(--k) * 14px);
    display: flex;
    flex-direction: column;
    gap: calc(var(--k) * 6px);
  }
  .lbl {
    font-size: calc(var(--k) * 11px);
    font-weight: 700;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    opacity: 0.75;
  }
  b {
    font-weight: 650;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .logo {
    max-width: 60%;
    max-height: calc(var(--k) * 54px);
    object-fit: contain;
    object-position: left bottom;
    filter: drop-shadow(0 2px 8px rgba(0, 0, 0, 0.6));
  }
  .row {
    display: flex;
    align-items: center;
    gap: calc(var(--k) * 6px);
  }
  .play {
    display: flex;
    align-items: center;
    gap: 6px;
    height: calc(var(--k) * 32px);
    padding: 0 calc(var(--k) * 14px);
    border-radius: 99px;
    background: #fff;
    color: #000;
    font-weight: 650;
    transition: transform 200ms var(--spring);
  }
  .s .play {
    width: calc(var(--k) * 32px);
    padding: 0;
    justify-content: center;
  }
  .play:active {
    transform: scale(0.94);
  }
  .mini {
    width: calc(var(--k) * 24px);
    height: calc(var(--k) * 34px);
    border-radius: 5px;
    overflow: hidden;
    box-shadow: 0 0 0 1px rgba(255, 255, 255, 0.2);
    transition: transform 220ms var(--spring);
  }
  .mini:hover {
    transform: translateY(-2px);
  }
  .mini img {
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
</style>
