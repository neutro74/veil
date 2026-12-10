<script>
  // Veil WaX's Actors pane: the actors in the sample place. This client runs one shared Lua runtime, so the
  // list is read-only and says so; actor VMs are not exposed here.
  import { fade } from 'svelte/transition';
  import { ACTORS_SAMPLE } from '../../../lib/wax/mock.js';
  import { Cpu, Info, Search, X } from '@lucide/svelte';

  let { actors = ACTORS_SAMPLE } = $props();
  let q = $state('');
  const running = $derived(actors.filter((a) => a.state === 'running').length);
  const shown = $derived(actors.filter((a) => !q || `${a.name} ${a.className}`.toLowerCase().includes(q.toLowerCase())));
</script>

<div class="actors" in:fade={{ duration: 180 }}>
  <header>
    <b>Actors</b>
    <span class="muted">{shown.length} actors · {running} running</span>
  </header>
  <label class="search">
    <Search size={12} />
    <input bind:value={q} placeholder="Filter actors" spellcheck="false" aria-label="Filter actors" />
    {#if q}<button onclick={() => (q = '')} aria-label="Clear filter" title="Clear"><X size={12} /></button>{/if}
  </label>
  <p class="note"><Info size={12} /> Single shared runtime — actor VMs are not exposed by this client.</p>
  <div class="list" role="listbox" aria-label="Actors" tabindex="0">
    {#each shown as a (a.name)}
      <div class="row" role="option" aria-selected="false" tabindex="-1">
        <Cpu size={14} />
        <span class="name">{a.name}</span>
        <span class="cls">{a.className}</span>
        <span class="state" class:on={a.state === 'running'}>{a.state}</span>
      </div>
    {:else}
      <p class="empty">No actors match “{q}”</p>
    {/each}
  </div>
</div>

<style>
  .actors {
    display: flex;
    flex-direction: column;
    gap: 8px;
    min-height: 0;
    padding: 10px;
    overflow: auto;
  }
  header {
    display: flex;
    align-items: baseline;
    justify-content: space-between;
    gap: 8px;
  }
  header b {
    font-size: 12.5px;
  }
  .muted {
    color: var(--muted);
    font-size: 11.5px;
  }
  .search {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 28px;
    padding: 0 8px;
    border: 1px solid var(--line);
    border-radius: 8px;
    color: var(--muted);
  }
  .search input {
    flex: 1;
    min-width: 0;
    border: 0;
    outline: 0;
    background: transparent;
    color: var(--text);
    font-size: 12.5px;
  }
  .search button {
    display: grid;
    place-items: center;
    border: 0;
    background: transparent;
    color: var(--muted);
    cursor: pointer;
  }
  .note {
    display: flex;
    align-items: center;
    gap: 6px;
    margin: 0;
    padding: 7px 8px;
    border: 1px solid var(--line);
    border-radius: 8px;
    color: var(--muted);
    font-size: 11.5px;
    line-height: 1.35;
  }
  .list {
    display: flex;
    flex-direction: column;
    gap: 2px;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 28px;
    padding: 0 8px;
    border-radius: 7px;
    color: var(--text);
    font-size: 12.5px;
  }
  .row:hover {
    background: var(--surface2);
  }
  .name {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .cls {
    margin-left: auto;
    color: var(--muted);
    font-size: 11.5px;
  }
  .state {
    min-width: 44px;
    text-align: right;
    color: var(--muted);
    font-size: 11px;
    text-transform: uppercase;
    letter-spacing: 0.04em;
  }
  .state.on {
    color: var(--ok, #53c27a);
  }
  .empty {
    margin: 8px;
    color: var(--muted);
    font-size: 12px;
  }
</style>
