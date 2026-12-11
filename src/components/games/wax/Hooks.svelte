<script>
  // Veil WaX's Hooks pane: the hooks installed in the running game (wax.hooks()), refreshed when it opens. Unhook
  // and Restore go through the game; Copy target copies the name. The sample list is only shown on request.
  import { onMount } from 'svelte';
  import { cubicOut } from 'svelte/easing';
  import { fade } from 'svelte/transition';
  import { hooks as hk, loadHooks, clearHooks } from '../../../lib/wax/tools.svelte.js';
  import { menu, notice } from '../../../lib/wax/ui.svelte.js';
  import { reduced, slideIn } from '../../../lib/wax/motion.js';
  import Code from './Code.svelte';
  import { executorReady } from '../../../lib/wax/exec.js';
  import { Link, Unlink, RotateCcw, Copy, Ellipsis, Eraser, Sparkles, Info, SquareFunction, Binary } from '@lucide/svelte';

  // onunhook/onrestore/oncopy({ hook }) are told as well as the toast.
  let { onrefresh, onunhook, onrestore, oncopy } = $props();
  onMount(() => onrefresh?.());

  const KINDS = [
    { id: 'all', label: 'All' },
    { id: 'function', label: 'Function' },
    { id: 'proto', label: 'Proto' },
  ];
  const list = $derived(hk.items.filter((h) => hk.kind === 'all' || h.kind === hk.kind));
  const sel = $derived(hk.items.find((h) => h.id === hk.selected) ?? null);
  const active = $derived(hk.items.filter((h) => h.active).length);

  const unavailable = (what) => notice(`${what} needs a running game`);
  function unhook(h) {
    if (onunhook) return onunhook({ hook: h });
    unavailable('Unhooking');
  }
  function restore(h) {
    if (onrestore) return onrestore({ hook: h });
    unavailable('Restoring');
  }
  async function copyTarget(h) {
    try {
      await navigator.clipboard.writeText(h.target);
      notice(`Copied ${h.target}`);
      oncopy?.({ hook: h });
    } catch {
      notice("Couldn't copy to the clipboard", { tone: 'bad' });
    }
  }

  function rowMenu(e, h) {
    hk.selected = h.id;
    menu(e, [
      h.active ? { label: 'Unhook', icon: Unlink, action: () => unhook(h) } : { label: 'Restore', icon: RotateCcw, action: () => restore(h) },
      { label: 'Copy target', icon: Copy, action: () => copyTarget(h) },
    ]);
  }
  function moreMenu(e) {
    menu(e, [hk.items.length ? { label: 'Clear sample', icon: Eraser, action: clearHooks } : { label: 'Show sample hooks', icon: Sparkles, action: loadHooks }], { anchor: e.currentTarget, align: 'right' });
  }

  let listEl = $state();
  function onkeydown(e) {
    if (!list.length) return;
    const at = list.findIndex((h) => h.id === hk.selected);
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      hk.selected = list[Math.max(0, Math.min(list.length - 1, at + (e.key === 'ArrowDown' ? 1 : -1)))].id;
      queueMicrotask(() => listEl?.querySelector('.active')?.scrollIntoView({ block: 'nearest' }));
    } else if (e.key === 'Escape') hk.selected = null;
  }

  function row(node) {
    if (reduced()) return { duration: 140, css: (t) => `opacity:${t}` };
    const h = parseFloat(getComputedStyle(node).height);
    return { duration: 220, easing: cubicOut, css: (t) => `opacity:${t};height:${t * h}px;overflow:hidden` };
  }
</script>

<div class="wxp">
  <div class="wxp-top">
    <div class="wxp-seg" role="tablist" aria-label="Hook kind">
      {#each KINDS as k (k.id)}
        <button role="tab" class:on={hk.kind === k.id} aria-selected={hk.kind === k.id} onclick={() => (hk.kind = k.id)} disabled={!hk.items.length}>{k.label}</button>
      {/each}
    </div>
    <span class="wxp-grow"></span>
    <button class="wxp-icon" onclick={moreMenu} aria-label="More" title="More"><Ellipsis size={15} /></button>
  </div>

  <div class="wxp-sub">
    {#if hk.items.length}{active} active · {hk.items.length - active} off{:else}{executorReady() ? 'In this game' : 'No game running'}{/if}
  </div>

  {#if !hk.items.length}
    <div class="wxp-empty" in:fade={{ duration: 220 }}>
      <span class="wxp-glyph"><Link size={18} /></span>
      <p>No hooks installed</p>
      <small>{executorReady() ? 'Scripts you run that call hookfunction or hookmetamethod show up here.' : 'Start a game in Veilblox to see the hooks your scripts install.'}</small>
      <div class="wxp-actions">
        {#if executorReady()}<button class="wxp-pill" onclick={() => onrefresh?.()}>Refresh</button>{/if}
        <button class="wxp-pill" onclick={loadHooks}>Show sample hooks</button>
      </div>
    </div>
  {:else}
    <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
    <div class="wxp-list" bind:this={listEl} role="listbox" aria-label="Hooks" tabindex="0" {onkeydown} in:fade={{ duration: 180 }}>
      {#each list as h (h.id)}
        <!-- svelte-ignore a11y_click_events_have_key_events -->
        <div
          class="wxp-row hook"
          class:active={hk.selected === h.id}
          class:off={!h.active}
          role="option"
          tabindex="-1"
          aria-selected={hk.selected === h.id}
          onclick={() => (hk.selected = hk.selected === h.id ? null : h.id)}
          oncontextmenu={(e) => rowMenu(e, h)}
          transition:row
        >
          <div class="line1">
            {#if h.kind === 'proto'}<Binary size={13} />{:else}<SquareFunction size={13} />{/if}
            <span class="wxp-name" title={h.target}>{h.target}</span>
            <span class="wxp-chip" class:info={h.kind === 'function'} class:warn={h.kind === 'proto'}>{h.kind === 'proto' ? 'Proto' : 'Function'}</span>
          </div>
          <div class="line2">
            <span class="dot" class:on={h.active} title={h.active ? 'Active' : 'Off'}></span>
            <span class="preview wxp-mono">{h.hook.split('\n')[0]}{h.hook.includes('\n') ? ' …' : ''}</span>
            <span class="wxp-meta">{h.installedAt}</span>
          </div>
        </div>
      {:else}
        <p class="wxp-hint" in:fade={{ duration: 160 }}>No {hk.kind} hooks</p>
      {/each}
    </div>

    {#if sel}
      <section class="detail" transition:slideIn={{ duration: 320 }}>
        <header>
          <b title={sel.target}>{sel.target}</b>
          {#if sel.active}
            <button class="wxp-pill" onclick={() => unhook(sel)}><Unlink size={12} /> Unhook</button>
          {:else}
            <button class="wxp-pill" onclick={() => restore(sel)}><RotateCcw size={12} /> Restore</button>
          {/if}
          <button class="wxp-icon sm" onclick={() => copyTarget(sel)} aria-label="Copy target" title="Copy target"><Copy size={13} /></button>
        </header>
        {#key sel.id}
          <div class="code" in:fade={{ duration: 180 }}><Code code={sel.hook} /></div>
        {/key}
        <div class="meta">{sel.kind === 'proto' ? 'Proto' : 'Function'} hook · installed {sel.installedAt} · {sel.active ? 'active' : 'off'}</div>
      </section>
    {/if}
  {/if}

  <p class="wxp-note"><Info size={13} /> <span>Proto hooks need a prepared hook function.</span></p>
</div>

<style>
  .hook {
    flex-direction: column;
    align-items: stretch;
    gap: 2px;
    padding: 6px 10px;
    margin-bottom: 2px;
  }
  .line1,
  .line2 {
    display: flex;
    align-items: center;
    gap: 7px;
    min-width: 0;
  }
  .line1 > :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .line2 {
    padding-left: 3px;
  }
  .hook.off .wxp-name {
    color: var(--faint);
  }
  .dot {
    flex: none;
    width: 6px;
    height: 6px;
    margin-right: 4px;
    border-radius: 50%;
    background: var(--faint);
    opacity: 0.6;
  }
  .dot.on {
    background: #5fd38d;
    opacity: 1;
  }
  .preview {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    color: var(--faint);
    font-size: 11.5px;
  }
  .detail {
    flex: none;
    display: flex;
    flex-direction: column;
    max-height: 45%;
    border-top: 1px solid var(--line);
  }
  .detail header {
    display: flex;
    align-items: center;
    gap: 4px;
    height: 38px;
    padding: 0 6px 0 14px;
    flex: none;
  }
  .detail b {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-weight: 600;
    font-size: 12.5px;
  }
  .code {
    flex: 1;
    min-height: 0;
    overflow: auto;
    border-top: 1px solid var(--line);
    background: var(--bg);
  }
  .meta {
    flex: none;
    padding: 6px 14px;
    border-top: 1px solid var(--line);
    color: var(--faint);
    font-size: 11.5px;
  }
</style>
