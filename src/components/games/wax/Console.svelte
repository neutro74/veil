<script>
  // Veil WaX's Console, docked under the editor, with a tab for the panel's own messages and one for (sample)
  // Roblox game output. Click its bar to fold it away; drag its top edge to size it (it never takes more than
  // 60% of the column, so the editor keeps room). It follows new lines while you're at the bottom and stays
  // put while you're reading further up.
  import { tick, untrack } from 'svelte';
  import { fade } from 'svelte/transition';
  import { waxLog, tally, compact, clear, sample, asText, push } from '../../../lib/wax/log.svelte.js';
  import { spy, clearSpy, spyText } from '../../../lib/wax/tools.svelte.js';
  import Spy from './Spy.svelte';
  import { waxRequest } from '../../../lib/wax/exec.js';
  import { notice } from '../../../lib/wax/ui.svelte.js';
  import { slideIn, grow } from '../../../lib/wax/motion.js';
  import { Terminal, Gamepad2, ChevronUp, Copy, Eraser, ArrowDown, CircleX, TriangleAlert, Radar, ChevronRight, CornerDownLeft } from '@lucide/svelte';

  let { open = $bindable(false), height = $bindable(200), tab = $bindable('wax') } = $props();

  const TABS = [
    { id: 'wax', label: 'WaX Console', icon: Terminal, empty: 'WaX messages appear here', fill: 'Show sample messages', hint: 'Type a command (try help)' },
    { id: 'roblox', label: 'Roblox Console', icon: Gamepad2, empty: 'Start a game to see its console', fill: 'Show sample output', hint: 'Run Luau in the game' },
    { id: 'spy', label: 'WaXSpy', icon: Radar },
  ];

  let dock = $state();
  let list = $state();
  let atBottom = $state(true);
  let unseen = $state(0);
  let resizing = $state(false);

  const current = $derived(TABS.find((t) => t.id === tab) ?? TABS[0]);
  const isSpy = $derived(current.id === 'spy');
  const lines = $derived(isSpy ? [] : waxLog[current.id]);
  const size = (id) => (id === 'spy' ? spy.calls.length : waxLog[id].length);
  const count = (id, level) => tally[id]?.[level] ?? 0;
  const errors = $derived(count(current.id, 'error'));
  const warnings = $derived(count(current.id, 'warn'));

  function pick(id) {
    if (id !== tab) tab = id;
    open = true;
  }

  function tabKey(e) {
    const i = TABS.findIndex((t) => t.id === current.id);
    const j = e.key === 'ArrowRight' ? i + 1 : e.key === 'ArrowLeft' ? i - 1 : -1;
    if (j < 0 || j >= TABS.length || !['ArrowLeft', 'ArrowRight'].includes(e.key)) return;
    e.preventDefault();
    pick(TABS[j].id);
    e.currentTarget.parentElement.children[j]?.focus();
  }

  const maxHeight = () => Math.max(120, (dock?.parentElement?.clientHeight ?? 600) * 0.6);
  const shown = $derived(Math.round(Math.max(96, height)));

  function onscroll() {
    atBottom = list.scrollHeight - list.scrollTop - list.clientHeight < 24;
    if (atBottom) unseen = 0;
  }

  // Command boxes: a draft and a history per tab, for this visit only. Nothing typed here runs anywhere; the
  // WaX tab knows a few panel commands and everything else is echoed with a "not available" line.
  const drafts = $state({ wax: '', roblox: '', spy: '' });
  const history = { wax: [], roblox: [], spy: [] };
  const cursor = { wax: 0, roblox: 0, spy: 0 };
  let field = $state();

  const HELP = {
    wax: [
      'Commands: help, clear, sample, echo <text>',
      'Anything else runs as Luau in the WaX native environment (the WaX API and game are in scope).',
      'Use return <value> to print a result; wax.log(...) writes to this console.',
    ],
    roblox: [
      'Commands: help, clear, sample',
      'Anything else runs as Luau in the game console environment, like the in-game developer console command bar.',
      'Use return <value> to print a result; print(...) is the game console output.',
    ],
    spy: [
      'Commands: start, stop, clear, help',
      'Run remotespy.start() to log RemoteEvent/RemoteFunction calls; this tab fills from WAXREMOTE.',
      'Anything else runs as Luau in the WaX environment; return remotespy.dump() prints the full log.',
    ],
  };

  async function execute(code, channel) {
    try {
      const out = await waxRequest(code, 20000, channel === 'spy' ? 'wax' : channel);
      const text = String(out ?? '');
      if (text.startsWith('Failed:')) push(text.slice(7).trim() || 'Failed', 'error', channel);
      else if (text !== 'nil') push(text, 'print', channel);
    } catch (e) {
      push(String(e?.message || e), 'error', channel);
    }
  }

  async function submit() {
    const id = current.id;
    const text = drafts[id].trim();
    if (!text) return;
    const h = history[id];
    if (h.at(-1) !== text) h.push(text);
    cursor[id] = h.length;
    drafts[id] = '';
    atBottom = true;
    push(text, 'input', id);
    const [cmd, ...rest] = text.split(/\s+/);
    const c = cmd.toLowerCase();
    if (c === 'help') return HELP[id].forEach((t) => push(t, 'info', id));
    if (c === 'clear') return clear(id);
    if (c === 'sample') return sample(id);
    if (id === 'spy' && c === 'start') return execute('remotespy.start(); return "RemoteSpy on"', 'spy');
    if (id === 'spy' && c === 'stop') return execute('remotespy.stop(); return "RemoteSpy off"', 'spy');
    if (id === 'wax' && c === 'echo') return push(rest.join(' '), 'print', 'wax');
    await execute(text, id);
  }

  function fieldKey(e) {
    const id = current.id;
    const h = history[id];
    if (e.key === 'Enter') {
      e.preventDefault();
      submit();
    } else if (e.key === 'Escape' && drafts[id]) {
      e.stopPropagation();
      drafts[id] = '';
      cursor[id] = h.length;
    } else if ((e.key === 'ArrowUp' || e.key === 'ArrowDown') && h.length) {
      e.preventDefault();
      cursor[id] = Math.max(0, Math.min(h.length, cursor[id] + (e.key === 'ArrowUp' ? -1 : 1)));
      drafts[id] = h[cursor[id]] ?? '';
      tick().then(() => field?.setSelectionRange(drafts[id].length, drafts[id].length));
    }
  }

  function toBottom(smooth = false) {
    list?.scrollTo({ top: list.scrollHeight, behavior: smooth ? 'smooth' : 'instant' });
    unseen = 0;
  }

  // Follow new lines only when already at the bottom; otherwise count them for the "new lines" pill.
  // Switching tabs starts the new one at its latest line.
  let seen = { tab: null, n: 0 };
  $effect(() => {
    const n = lines.length;
    const t = current.id;
    const visible = open && list;
    untrack(() => {
      if (t !== seen.tab) {
        seen = { tab: t, n };
        unseen = 0;
        if (visible) tick().then(() => ((atBottom = true), toBottom()));
        return;
      }
      const added = n - seen.n;
      seen.n = n;
      if (!visible) return;
      if (added <= 0) unseen = 0;
      else if (atBottom) tick().then(() => toBottom());
      else unseen += added;
    });
  });

  // Opening lands at the latest line.
  $effect(() => {
    if (open && list) tick().then(() => ((atBottom = true), toBottom()));
  });

  async function copy() {
    const n = size(current.id);
    if (!n) return;
    try {
      await navigator.clipboard.writeText(isSpy ? spy.calls.map(spyText).join('\n') : asText(current.id));
      notice(`Copied ${n} ${isSpy ? 'call' : 'line'}${n === 1 ? '' : 's'}`);
    } catch {
      notice("Couldn't copy to the clipboard", { tone: 'bad' });
    }
  }

  function resize(e) {
    if (e.button !== 0) return;
    e.preventDefault();
    const y0 = e.clientY;
    const h0 = shown;
    const max = maxHeight();
    resizing = true;
    const move = (ev) => (height = Math.round(Math.max(96, Math.min(max, h0 + y0 - ev.clientY))));
    const up = () => {
      resizing = false;
      removeEventListener('pointermove', move);
      removeEventListener('pointerup', up);
      document.body.classList.remove('wax-dragging', 'wax-resizing-y');
    };
    document.body.classList.add('wax-dragging', 'wax-resizing-y');
    addEventListener('pointermove', move);
    addEventListener('pointerup', up);
  }

  // Keep the saved height inside the column when the panel gets shorter.
  $effect(() => {
    if (!open || !dock) return;
    const ro = new ResizeObserver(() => {
      const max = maxHeight();
      if (height > max) height = Math.round(max);
    });
    ro.observe(dock.parentElement);
    return () => ro.disconnect();
  });
</script>

<section class="dock" class:open class:resizing bind:this={dock} aria-label="Console">
  {#if open}
    <div class="grip" role="separator" aria-orientation="horizontal" aria-label="Resize console" onpointerdown={resize}></div>
  {/if}

  <div class="bar">
    <button class="toggle" onclick={() => (open = !open)} aria-expanded={open} aria-controls="wax-console" title={open ? 'Hide console' : 'Show console'}>
      <Terminal size={13} />
      <span class="label">Console</span>
    </button>
    <div class="tabs" role="tablist" aria-label="Console">
      {#each TABS as t (t.id)}
        {@const n = size(t.id)}
        <button
          role="tab"
          class="tab"
          class:on={t.id === current.id}
          aria-selected={t.id === current.id}
          aria-controls="wax-console"
          tabindex={t.id === current.id ? 0 : -1}
          onclick={() => pick(t.id)}
          onkeydown={tabKey}
        >
          {t.label}
          {#if n}<span class="count" title={String(n)} transition:grow={{ duration: 180 }}>{compact(n)}</span>{/if}
          {#if t.id !== current.id && count(t.id, 'error')}<span class="dot" title="Has errors" transition:fade={{ duration: 160 }}></span>{/if}
        </button>
      {/each}
    </div>
    <button class="fill" onclick={() => (open = !open)} aria-hidden="true" tabindex="-1">
      {#if errors}<span class="tally err" transition:grow={{ duration: 200 }}><CircleX size={12} /> {compact(errors)}</span>{/if}
      {#if warnings}<span class="tally warn" transition:grow={{ duration: 200 }}><TriangleAlert size={12} /> {compact(warnings)}</span>{/if}
    </button>
    {#if open}
      <div class="acts" transition:grow={{ duration: 220 }}>
        <button onclick={copy} disabled={!size(current.id)} aria-label="Copy {current.label}" title="Copy"><Copy size={13} /></button>
        <button onclick={() => (isSpy ? clearSpy() : clear(current.id))} disabled={!size(current.id)} aria-label="Clear {current.label}" title="Clear"><Eraser size={13} /></button>
      </div>
    {/if}
    <button class="chev" onclick={() => (open = !open)} aria-label={open ? 'Hide console' : 'Show console'} tabindex="-1"><ChevronUp size={14} /></button>
  </div>

  {#if open}
    <div class="body" id="wax-console" role="tabpanel" aria-label={current.label} style:height="{shown}px" transition:slideIn={{ duration: 340 }}>
      {#if isSpy}
        <div class="spyhost" in:fade={{ duration: 180 }}><Spy /></div>
      {:else}
        <div class="lines" bind:this={list} {onscroll} role="log" aria-live="polite">
          {#each lines as l (l.id)}
            <div class="line {l.level}" in:fade={{ duration: 180 }}>
              <span class="time">{l.time}</span>
              <span class="text">{l.text}</span>
              {#if l.repeat > 1}<span class="rep" title="Repeated {l.repeat} times">×{compact(l.repeat)}</span>{/if}
            </div>
          {:else}
            {#key current.id}
              <div class="empty" in:fade={{ duration: 200 }}>
                <current.icon size={18} />
                <p>{current.empty}</p>
                <button onclick={() => sample(current.id)}>{current.fill}</button>
              </div>
            {/key}
          {/each}
        </div>
        {#if unseen && !atBottom}
          <button class="latest" onclick={() => toBottom(true)} transition:fade={{ duration: 180 }}><ArrowDown size={12} /> {unseen} new</button>
        {/if}
        <form class="cmd" onsubmit={(e) => (e.preventDefault(), submit())}>
          <ChevronRight size={13} />
          <input
            bind:this={field}
            bind:value={drafts[current.id]}
            onkeydown={fieldKey}
            placeholder={current.hint}
            aria-label="{current.label} command"
            spellcheck="false"
            autocomplete="off"
          />
          {#if drafts[current.id].trim()}
            <button type="submit" aria-label="Send" title="Send (Enter)" transition:grow={{ duration: 180 }}><CornerDownLeft size={12} /></button>
          {/if}
        </form>
      {/if}
    </div>
  {/if}
</section>

<style>
  .dock {
    position: relative;
    container-type: inline-size;
    flex: none;
    display: flex;
    flex-direction: column;
    min-height: 0;
    border-top: 1px solid var(--line);
    background: var(--surface);
  }
  .grip {
    position: absolute;
    z-index: 3;
    top: -4px;
    left: 0;
    right: 0;
    height: 8px;
    cursor: ns-resize;
  }
  .grip::after {
    content: '';
    position: absolute;
    left: 0;
    right: 0;
    top: 3px;
    height: 2px;
    background: var(--accent);
    opacity: 0;
    transition: opacity var(--t-fast) var(--ease);
  }
  .grip:hover::after,
  .resizing .grip::after {
    opacity: 0.5;
  }
  :global(body.wax-resizing-y) {
    cursor: ns-resize;
  }
  .bar {
    display: flex;
    align-items: center;
    height: 30px;
    padding-right: 4px;
    flex: none;
  }
  .toggle {
    flex: none;
    display: flex;
    align-items: center;
    gap: 7px;
    height: 100%;
    padding: 0 10px 0 12px;
    color: var(--muted);
    font-size: 12px;
    text-align: left;
    transition: color var(--t-fast) var(--ease);
  }
  .bar:hover .toggle,
  .open .toggle {
    color: var(--text);
  }
  /* The tab strip is what gives way when the bar is narrow (it scrolls sideways); the error/warning tallies
     beside it never shrink, so they can't slide under the Copy/Clear buttons. */
  .tabs {
    display: flex;
    gap: 2px;
    min-width: 0;
    flex: 0 1 auto;
    overflow-x: auto;
    scrollbar-width: none;
  }
  .tabs::-webkit-scrollbar {
    display: none;
  }
  .tab {
    position: relative;
    display: flex;
    align-items: center;
    gap: 6px;
    height: 22px;
    padding: 0 9px;
    border-radius: 7px;
    color: var(--faint);
    font-size: 12px;
    white-space: nowrap;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .tab:hover {
    background: var(--hover);
    color: var(--text);
  }
  .tab.on .count {
    background: var(--bg);
  }
  .tab.on {
    background: var(--surface2);
    color: var(--text);
  }
  .tab:focus-visible {
    outline: 2px solid var(--accent);
    outline-offset: -2px;
  }
  .dot {
    position: absolute;
    top: 3px;
    right: 3px;
    width: 5px;
    height: 5px;
    border-radius: 50%;
    background: #ff7b7b;
  }
  .fill {
    flex: 1 0 auto;
    min-width: max-content;
    align-self: stretch;
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 0 10px;
    cursor: default;
  }
  .count {
    padding: 0 6px;
    border-radius: 99px;
    background: var(--surface2);
    color: var(--faint);
    font-size: 10.5px;
    line-height: 16px;
    font-variant-numeric: tabular-nums;
    min-width: 2.4em;
    text-align: center;
  }
  .tally {
    display: flex;
    align-items: center;
    gap: 3px;
    flex: none;
    font-size: 11px;
    font-variant-numeric: tabular-nums;
    white-space: nowrap;
  }
  .tally.err {
    color: #ff7b7b;
  }
  .tally.warn {
    color: #ffb86b;
  }
  .acts {
    display: flex;
    gap: 2px;
  }
  .acts button,
  .chev {
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    border-radius: 7px;
    color: var(--faint);
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .acts button:hover:not(:disabled),
  .chev:hover {
    background: var(--hover);
    color: var(--text);
  }
  .acts button:disabled {
    opacity: 0.4;
    cursor: default;
  }
  .chev :global(svg) {
    transition: transform var(--t) var(--glide);
  }
  .open .chev :global(svg) {
    transform: rotate(180deg);
  }
  .body {
    position: relative;
    display: flex;
    flex-direction: column;
    min-height: 0;
    flex: none;
    border-top: 1px solid var(--line);
    background: var(--bg);
  }
  .lines {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 6px 0 8px;
    font-family: var(--mono);
    font-size: 12px;
    line-height: 1.55;
  }
  .line {
    display: flex;
    gap: 10px;
    padding: 0 12px;
    color: var(--muted);
  }
  .line:hover {
    background: var(--hover);
  }
  .time {
    flex: none;
    color: var(--faint);
    user-select: none;
  }
  .text {
    min-width: 0;
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }
  .rep {
    flex: none;
    align-self: flex-start;
    margin-left: auto;
    padding: 0 6px;
    border-radius: 99px;
    background: var(--surface2);
    color: var(--faint);
    font-size: 10.5px;
    font-variant-numeric: tabular-nums;
    user-select: none;
  }
  .line.error .rep {
    color: #ff7b7b;
  }
  .line.warn .rep {
    color: #ffb86b;
  }
  .line.info .text {
    color: var(--faint);
  }
  .line.warn .text {
    color: #ffb86b;
  }
  .line.error {
    background: color-mix(in srgb, #ff7b7b 6%, transparent);
  }
  .line.error .text {
    color: #ff7b7b;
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
  .spyhost {
    flex: 1;
    min-height: 0;
  }
  .cmd {
    flex: none;
    display: flex;
    align-items: center;
    gap: 6px;
    height: 32px;
    padding: 0 6px 0 12px;
    border-top: 1px solid var(--line);
    color: var(--faint);
    transition: color var(--t-fast) var(--ease);
  }
  .cmd:focus-within {
    color: var(--accent);
  }
  .cmd input {
    flex: 1;
    min-width: 0;
    height: 100%;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font-family: var(--mono);
    font-size: 12px;
  }
  .cmd input::placeholder {
    color: var(--faint);
  }
  .cmd button {
    display: grid;
    place-items: center;
    width: 22px;
    height: 22px;
    border-radius: 6px;
    color: var(--muted);
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .cmd button:hover {
    background: var(--hover);
    color: var(--text);
  }
  .line.input .text {
    color: var(--text);
  }
  .line.input .text::before {
    content: '> ';
    color: var(--accent);
  }
  .latest {
    position: absolute;
    right: 12px;
    bottom: 42px;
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
  @container (max-width: 600px) {
    .label {
      display: none;
    }
  }
  @container (max-width: 480px) {
    .count {
      display: none;
    }
  }
  @media (prefers-reduced-motion: reduce) {
    .chev :global(svg) {
      transition: none;
    }
  }
</style>
