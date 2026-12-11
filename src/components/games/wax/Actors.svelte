<script>
  // Veil WaX's Actors pane: the Actor instances in the running game, with how many scripts each holds. This
  // client runs every actor in one shared Lua state, so there is nothing per actor to switch into; clicking a
  // row reveals the actor in the Workspace.
  import { onMount } from 'svelte';
  import { fade } from 'svelte/transition';
  import { waxRequest, executorReady } from '../../../lib/wax/exec.js';
  import { prefs } from '../../../lib/wax/store.svelte.js';
  import { workspace as ws } from '../../../lib/wax/panes.svelte.js';
  import { notice } from '../../../lib/wax/ui.svelte.js';
  import { Cpu, Info, Search, X, RefreshCw, LoaderCircle } from '@lucide/svelte';

  let actors = $state([]);
  let status = $state('idle'); // 'idle' | 'loading' | 'ready' | 'nogame' | 'failed'
  let error = $state('');
  let q = $state('');
  const shown = $derived(actors.filter((a) => !q || a.path.toLowerCase().includes(q.toLowerCase())));

  const LUA = `local out = {}
for _, d in ipairs(game:GetDescendants()) do
  if d:IsA("Actor") then
    local n = 0
    for _, s in ipairs(d:GetDescendants()) do if s:IsA("LuaSourceContainer") then n += 1 end end
    out[#out + 1] = { path = d:GetFullName(), name = d.Name, scripts = n }
    if #out >= 500 then break end
  end
end
return game:GetService("HttpService"):JSONEncode(out)`;

  async function load() {
    if (!executorReady()) return void (status = 'nogame');
    status = 'loading';
    try {
      const out = JSON.parse(String(await waxRequest(LUA, 15000, 'wax')));
      actors = Array.isArray(out) ? out : [];
      status = 'ready';
    } catch (e) {
      error = String(e?.message || e);
      status = 'failed';
    }
  }
  onMount(load);

  function reveal(a) {
    prefs.tools = 'workspace';
    ws.query = a.name;
    notice(`Showing ${a.name} in the Workspace`);
  }
</script>

<div class="actors" in:fade={{ duration: 180 }}>
  <header>
    <b>Actors</b>
    {#if status === 'ready'}<span class="muted">{actors.length} in this game</span>{/if}
    <span class="grow"></span>
    <button class="icon" onclick={load} disabled={status === 'loading'} aria-label="Refresh" title="Refresh">
      {#if status === 'loading'}<LoaderCircle size={13} class="spin" />{:else}<RefreshCw size={13} />{/if}
    </button>
  </header>
  {#if status === 'ready' && actors.length}
    <label class="search">
      <Search size={12} />
      <input bind:value={q} placeholder="Filter actors" spellcheck="false" aria-label="Filter actors" />
      {#if q}<button onclick={() => (q = '')} aria-label="Clear filter" title="Clear"><X size={12} /></button>{/if}
    </label>
  {/if}
  <div class="list" aria-label="Actors">
    {#if status === 'nogame'}
      <p class="empty">Start a game in Veilblox to list its actors.</p>
    {:else if status === 'failed'}
      <p class="empty">Couldn't read the game's actors: {error}</p>
    {:else if status === 'loading' && !actors.length}
      <p class="empty">Reading the game…</p>
    {:else if status === 'ready' && !actors.length}
      <p class="empty">This game has no actors. Its scripts all run in the main state.</p>
    {:else}
      {#each shown as a (a.path)}
        <button class="row" onclick={() => reveal(a)} title={a.path}>
          <Cpu size={14} />
          <span class="name">{a.name}<small>{a.path.split('.').slice(0, -1).join('.')}</small></span>
          <span class="cls">{a.scripts} script{a.scripts === 1 ? '' : 's'}</span>
        </button>
      {:else}
        <p class="empty">No actors match “{q}”</p>
      {/each}
    {/if}
  </div>
  {#if status === 'ready' && actors.length}
    <p class="note"><Info size={12} /> This client runs every actor in one shared Lua state, so scripts you run see all of them.</p>
  {/if}
</div>

<style>
  .actors {
    display: flex;
    flex-direction: column;
    gap: 8px;
    min-height: 0;
    height: 100%;
    padding: 10px;
    overflow: auto;
  }
  header {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  header b {
    font-size: 12.5px;
  }
  .grow {
    flex: 1;
  }
  .muted {
    color: var(--muted);
    font-size: 11.5px;
  }
  .icon {
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    border-radius: 7px;
    color: var(--faint);
  }
  .icon:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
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
    color: var(--muted);
  }
  .note {
    display: flex;
    align-items: center;
    gap: 6px;
    margin: 0;
    color: var(--faint);
    font-size: 11.5px;
    line-height: 1.35;
  }
  .list {
    display: flex;
    flex-direction: column;
    gap: 2px;
    flex: 1;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 8px;
    min-height: 32px;
    padding: 4px 8px;
    border-radius: 7px;
    color: var(--text);
    font-size: 12.5px;
    text-align: left;
  }
  .row:hover {
    background: var(--hover);
  }
  .row :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .name {
    display: flex;
    flex-direction: column;
    min-width: 0;
    overflow: hidden;
  }
  .name,
  .name small {
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .name small {
    overflow: hidden;
    color: var(--faint);
    font-size: 11px;
  }
  .cls {
    margin-left: auto;
    flex: none;
    color: var(--muted);
    font-size: 11.5px;
  }
  .empty {
    margin: 8px 2px;
    color: var(--muted);
    font-size: 12px;
    line-height: 1.45;
  }
</style>
