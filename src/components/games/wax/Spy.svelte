<script>
  // WaXSpy, the Console's third tab: remote calls from the sample in lib/wax/mock.js, replayed every so often while
  // it isn't paused. Start and Stop only say they aren't available in this prototype; clicking a row copies it.
  import { tick } from 'svelte';
  import { fade } from 'svelte/transition';
  import { spy, tickSpy, sampleSpy, clearSpy, spyArgs as preview, spyText as asText } from '../../../lib/wax/tools.svelte.js';
  import { notice } from '../../../lib/wax/ui.svelte.js';
  import { waxRequest } from '../../../lib/wax/exec.js';
  import { grow } from '../../../lib/wax/motion.js';
  import { Search, X, Pause, Play, Eraser, Radar, Circle, Square, ArrowDown } from '@lucide/svelte';

  // oncopy({ call }) is told when a row is copied.
  let { oncopy } = $props();
  async function run(code) {
    try {
      const out = await waxRequest(code, 15000, 'wax');
      notice(String(out));
    } catch (e) {
      notice(String(e?.message || e), { tone: 'bad' });
    }
  }

  const DIRS = [
    { id: 'all', label: 'All' },
    { id: 'out', label: 'Out' },
    { id: 'in', label: 'In' },
  ];

  const q = $derived(spy.query.trim().toLowerCase());
  const shown = $derived(spy.calls.filter((c) => (spy.dir === 'all' || c.dir === spy.dir) && (!q || `${c.remote} ${c.method} ${c.class} ${preview(c)}`.toLowerCase().includes(q))));
  const outs = $derived(spy.calls.filter((c) => c.dir === 'out').length);
  const ins = $derived(spy.calls.length - outs);

  let selected = $state(null);
  let list = $state();
  let atBottom = $state(true);

  // New calls arrive while the tab is showing and not paused.
  $effect(() => {
    const t = setInterval(tickSpy, 1600);
    return () => clearInterval(t);
  });
  $effect(() => {
    shown.length;
    if (atBottom) tick().then(() => list?.scrollTo({ top: list.scrollHeight }));
  });
  const onscroll = () => (atBottom = list.scrollHeight - list.scrollTop - list.clientHeight < 24);

  async function copy(c) {
    selected = c.id;
    try {
      await navigator.clipboard.writeText(asText(c));
      notice(`Copied ${c.method} on ${c.remote.split('.').at(-1)}`);
      oncopy?.({ call: c });
    } catch {
      notice("Couldn't copy to the clipboard", { tone: 'bad' });
    }
  }
</script>

<div class="spy">
  <div class="tools">
    <label class="find">
      <Search size={12} />
      <input bind:value={spy.query} placeholder="Filter remotes" spellcheck="false" onkeydown={(e) => e.key === 'Escape' && ((spy.query = ''), e.stopPropagation())} aria-label="Filter remote calls" />
      {#if spy.query}<button onclick={() => (spy.query = '')} aria-label="Clear filter" transition:grow={{ duration: 180 }}><X size={11} /></button>{/if}
    </label>
    <div class="seg" role="tablist" aria-label="Direction">
      {#each DIRS as d (d.id)}
        <button role="tab" class:on={spy.dir === d.id} aria-selected={spy.dir === d.id} onclick={() => (spy.dir = d.id)}>{d.label}</button>
      {/each}
    </div>
    <span class="sum">{outs} out · {ins} in</span>
    <span class="grow"></span>
    {#if spy.paused}<span class="paused" transition:grow={{ duration: 200 }}>Paused</span>{/if}
    <button class="btn" onclick={() => (spy.paused = !spy.paused)} disabled={!spy.calls.length && !spy.paused} title={spy.paused ? 'Resume' : 'Pause'} aria-label={spy.paused ? 'Resume' : 'Pause'}>
      {#if spy.paused}<Play size={12} />{:else}<Pause size={12} />{/if}
    </button>
    <button class="btn" onclick={() => run('remotespy.start(); return "RemoteSpy on"')} title="Start" aria-label="Start"><Circle size={12} /></button>
    <button class="btn" onclick={() => run('remotespy.stop(); return "RemoteSpy off"')} title="Stop" aria-label="Stop"><Square size={11} /></button>
    <button class="btn" onclick={clearSpy} disabled={!spy.calls.length} title="Clear" aria-label="Clear calls"><Eraser size={12} /></button>
  </div>

  <div class="rows" bind:this={list} {onscroll} role="log" aria-live="off">
    {#each shown as c (c.id)}
      <button class="call" class:sel={selected === c.id} onclick={() => copy(c)} title="Click to copy" in:fade={{ duration: 180 }}>
        <span class="time">{c.time}</span>
        <span class="dir {c.dir}">{c.dir === 'out' ? 'OUT' : 'IN'}</span>
        <span class="method">{c.method}</span>
        <span class="remote" title={c.remote}><span class="path">{c.remote.split('.').slice(0, -1).join('.')}.</span><span class="leaf">{c.remote.split('.').at(-1)}</span></span>
        <span class="cls">{c.class}</span>
        <span class="args">{preview(c) || '()'}</span>
      </button>
    {:else}
      {#if spy.calls.length}
        <p class="hint" in:fade={{ duration: 160 }}>No calls match</p>
      {:else}
        <div class="empty" in:fade={{ duration: 200 }}>
          <Radar size={18} />
          <p>No remote calls yet</p>
          <button onclick={sampleSpy}>Show sample calls</button>
        </div>
      {/if}
    {/each}
  </div>
  {#if !atBottom && shown.length}
    <button class="latest" onclick={() => list.scrollTo({ top: list.scrollHeight, behavior: 'smooth' })} transition:fade={{ duration: 180 }}><ArrowDown size={12} /> Latest</button>
  {/if}
</div>

<style>
  .spy {
    position: relative;
    height: 100%;
    display: flex;
    flex-direction: column;
    container-type: inline-size;
  }
  .tools {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 34px;
    padding: 0 8px 0 10px;
    border-bottom: 1px solid var(--line);
    flex: none;
  }
  .find {
    display: flex;
    align-items: center;
    gap: 5px;
    width: 180px;
    min-width: 90px;
    flex-shrink: 1;
    height: 24px;
    padding: 0 7px;
    border-radius: 7px;
    background: var(--surface2);
    color: var(--faint);
  }
  .find input {
    flex: 1;
    min-width: 0;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font: inherit;
    font-size: 12px;
  }
  .find button {
    display: grid;
    color: var(--faint);
  }
  .seg {
    display: flex;
    gap: 2px;
    padding: 2px;
    border-radius: 7px;
    background: var(--surface2);
    flex: none;
  }
  .seg button {
    height: 20px;
    padding: 0 8px;
    border-radius: 5px;
    color: var(--faint);
    font-size: 11.5px;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .seg button:hover {
    color: var(--text);
  }
  .seg button.on {
    background: var(--raised);
    color: var(--text);
  }
  .sum {
    color: var(--faint);
    font-size: 11.5px;
    white-space: nowrap;
    font-variant-numeric: tabular-nums;
  }
  .grow {
    flex: 1;
  }
  .paused {
    padding: 0 7px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--muted);
    font-size: 11px;
    line-height: 18px;
    white-space: nowrap;
  }
  .btn {
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    border-radius: 7px;
    color: var(--faint);
    flex: none;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease),
      opacity var(--t-fast) var(--ease);
  }
  .btn:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
  }
  .btn:disabled {
    opacity: 0.4;
    cursor: default;
  }
  .rows {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 4px 0 8px;
    font-family: var(--mono);
    font-size: 12px;
    line-height: 1.55;
  }
  .call {
    display: grid;
    grid-template-columns: auto 34px auto minmax(80px, 1.4fr) auto minmax(60px, 1fr);
    align-items: center;
    gap: 10px;
    width: 100%;
    padding: 1px 12px;
    color: var(--muted);
    font: inherit;
    text-align: left;
    transition: background var(--t-fast) var(--ease);
  }
  .call:hover {
    background: var(--hover);
  }
  .call.sel {
    background: var(--accent-soft);
  }
  .call > span {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .time {
    color: var(--faint);
  }
  .dir {
    justify-self: start;
    padding: 0 5px;
    border-radius: 5px;
    font-size: 10.5px;
    font-weight: 600;
    line-height: 16px;
    letter-spacing: 0.02em;
  }
  .dir.out {
    background: color-mix(in srgb, #ffb86b 16%, transparent);
    color: #ffb86b;
  }
  .dir.in {
    background: color-mix(in srgb, #7ab8ff 16%, transparent);
    color: #7ab8ff;
  }
  .method {
    color: var(--text);
  }
  .call > .remote {
    display: flex;
    color: var(--text);
  }
  .remote .path {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    color: var(--faint);
  }
  .remote .leaf {
    flex: none;
  }
  .cls {
    color: var(--faint);
  }
  .args {
    color: #c3c7e8;
  }
  .hint {
    margin: 8px 12px;
    color: var(--faint);
    font-family: var(--font);
  }
  .empty {
    height: 100%;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 8px;
    color: var(--faint);
    font-family: var(--font);
  }
  .empty p {
    margin: 0;
    color: var(--muted);
    font-size: 12.5px;
  }
  .empty button {
    height: 26px;
    padding: 0 11px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--muted);
    font-size: 12px;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .empty button:hover {
    background: var(--hover);
    color: var(--text);
  }
  .latest {
    position: absolute;
    right: 12px;
    bottom: 10px;
    display: flex;
    align-items: center;
    gap: 5px;
    height: 24px;
    padding: 0 10px;
    border-radius: 99px;
    border: 1px solid var(--line);
    background: var(--raised);
    color: var(--text);
    font-size: 11.5px;
    box-shadow: 0 8px 20px -8px rgba(0, 0, 0, 0.6);
  }
  @container (max-width: 560px) {
    .call {
      grid-template-columns: auto 34px auto minmax(60px, 1fr) minmax(40px, 0.8fr);
    }
    .cls,
    .sum {
      display: none;
    }
  }
</style>
