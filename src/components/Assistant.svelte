<script>
  import { fly, fade, slide } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { tick } from 'svelte';
  import { tip } from '../lib/tooltip.js';
  import { settings, ui, toast } from '../lib/state.svelte.js';
  import { chat, send, stop, reset, library, loadLibrary, openChat } from '../lib/ai.svelte.js';
  import { openApp } from '../lib/shards.js';
  import { scale } from 'svelte/transition';
  import { markdown } from '../lib/markdown.js';
  import { newTab } from '../lib/tabs.svelte.js';
  import DrawerHeader from './ui/DrawerHeader.svelte';
  import { Sparkles, SquarePen, ArrowUp, Square, Globe, Search, FileText, MousePointerClick, Keyboard, ArrowDownUp, ArrowLeft, AppWindow, Check, X, Copy, ChevronRight, Clock, Calculator, Ruler, CalendarDays, Dices, AlarmClock, CloudSun, Coins, BookOpen, BookmarkPlus, SquareX, Brain, History, Maximize2 } from '@lucide/svelte';

  const STEP_ICON = { open: Globe, search: Search, read_page: FileText, click: MousePointerClick, type: Keyboard, scroll: ArrowDownUp, back: ArrowLeft, list_tabs: AppWindow, switch_tab: AppWindow, close_tab: SquareX, bookmark_page: BookmarkPlus, get_time: Clock, calculate: Calculator, convert_units: Ruler, dates: CalendarDays, random: Dices, timer: AlarmClock, weather: CloudSun, currency: Coins, define: BookOpen, read_url: FileText, remember: Brain, forget: Brain };
  const IDEAS = ['Summarize this page', 'What’s the weather this week?', 'Find the latest news on…', 'What can you do?'];

  // page: the full Assistant page (shroud://ai), which has its own conversation list.
  let { page = false } = $props();
  let text = $state('');
  let recent = $state(false);
  let input = $state();
  let log = $state();
  let stick = true;

  function grow() {
    if (!input) return;
    input.style.height = 'auto';
    input.style.height = Math.min(input.scrollHeight, 180) + 'px';
  }

  async function submit(v = text) {
    if (chat.busy) return stop();
    if (!v.trim()) return;
    text = '';
    await tick();
    grow();
    stick = true;
    send(v);
  }

  function onKey(e) {
    if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) {
      e.preventDefault();
      submit();
    }
  }

  // Follows the answer as it streams, unless the reader has scrolled up.
  function onScroll() {
    stick = log.scrollHeight - log.scrollTop - log.clientHeight < 60;
  }
  $effect(() => {
    JSON.stringify(chat.items);
    if (stick && log) tick().then(() => log.scrollTo({ top: log.scrollHeight }));
  });

  $effect(() => {
    // After the drawer has finished opening, and without scrolling: focusing mid-glide made the drawer jump.
    if (page || ui.drawer === 'assistant') setTimeout(() => input?.focus({ preventScroll: true }), page ? 250 : 460);
  });
  $effect(() => {
    if (!library.loaded) loadLibrary();
  });

  function openLink(e) {
    const a = e.target.closest?.('a[data-link]');
    if (!a) return;
    e.preventDefault();
    newTab(a.dataset.link);
  }

  function greeting() {
    const h = new Date().getHours();
    const name = settings.ai.persona?.name?.trim();
    const part = h < 5 ? 'Up late' : h < 12 ? 'Good morning' : h < 18 ? 'Good afternoon' : 'Good evening';
    return name ? `${part}, ${name}` : `${part}. What's on your mind?`;
  }
  const secs = (ms) => Math.max(1, Math.round(ms / 1000));
  const answerOf = (it) => it.parts.filter((p) => p.kind === 'text').map((p) => p.text).join('\n\n');
  const waiting = (it) => !it.done && (!it.parts.length || it.parts[it.parts.length - 1].kind === 'step' && it.parts[it.parts.length - 1].status !== 'run');
</script>

<svelte:window onpointerdown={(e) => recent && !e.target.closest?.('.recent, .recent-btn') && (recent = false)} />

<div class="ai" class:page>
  {#if !page}
    <DrawerHeader title="Assistant" icon={Sparkles} keys="Alt+A">
      <span class="rw">
        <button class="icon-btn recent-btn" class:on={recent} use:tip={'Recent chats'} onclick={() => (recent = !recent)}><History size={15} strokeWidth={1.8} /></button>
        {#if recent}
          <div class="recent" transition:scale={{ start: 0.95, duration: 180 }}>
            {#each library.chats.slice(0, 12) as c (c.id)}
              <button class:on={c.id === chat.id} onclick={() => ((recent = false), openChat(c.id))}>{c.title}</button>
            {:else}
              <p>No saved chats yet.</p>
            {/each}
            <button class="all" onclick={() => ((recent = false), openApp('ai'))}>All chats</button>
          </div>
        {/if}
      </span>
      <button class="icon-btn" use:tip={'Open full page'} onclick={() => ((ui.drawer = null), openApp('ai'))}><Maximize2 size={14} strokeWidth={1.8} /></button>
      {#if chat.items.length}
        <button class="icon-btn" use:tip={'New chat'} onclick={reset} transition:fade={{ duration: 150 }}><SquarePen size={15} strokeWidth={1.8} /></button>
      {/if}
    </DrawerHeader>
  {/if}

  <!-- svelte-ignore a11y_click_events_have_key_events, a11y_no_static_element_interactions -->
  <div class="log" bind:this={log} onscroll={onScroll} onclick={openLink}>
    {#if !chat.items.length}
      <div class="empty" in:fade={{ duration: 300 }}>
        <span class="orb"><Sparkles size={22} strokeWidth={1.6} /></span>
        <h3>{page ? greeting() : 'Ask anything'}</h3>
        <p>{settings.ai.browse ? 'It can read your current page, search, and click around your tabs for you.' : 'Browser control is off in settings.'}</p>
        <div class="ideas">
          {#each IDEAS as idea, i (idea)}
            <button class="idea" style:--i={i} onclick={() => (idea.endsWith('…') ? ((text = idea.slice(0, -1)), input?.focus()) : submit(idea))}>{idea}</button>
          {/each}
        </div>
      </div>
    {/if}

    {#each chat.items as it, i (i)}
      {#if it.role === 'user'}
        <div class="u" in:fly={{ y: 8, duration: 280, easing: cubicOut }}>{it.text}</div>
      {:else}
        <div class="a" in:fade={{ duration: 200 }}>
          {#each it.parts as p, j (j)}
            {#if p.kind === 'think'}
              {#if settings.ai.showThinking !== false}
                <details class="think" in:slide={{ duration: 220 }}>
                  <summary class:live={p.live}><ChevronRight size={13} strokeWidth={2} />{p.live ? 'Thinking' : `Thought for ${secs(p.ms)}s`}</summary>
                  <div class="tt">{p.text}</div>
                </details>
              {/if}
            {:else if p.kind === 'step'}
              {@const I = STEP_ICON[p.name] ?? Globe}
              <div class="step {p.status}" in:fly={{ x: -6, duration: 240, easing: cubicOut }}>
                <span class="si">
                  {#if p.status === 'run'}<span class="spin"></span>{/if}
                  <I size={13} strokeWidth={1.9} />
                </span>
                <span class="sl">{p.label}</span>
                {#if p.status === 'ok'}<span class="mark" in:fade><Check size={12} strokeWidth={2.4} /></span>{:else if p.status === 'err'}<span class="mark" in:fade><X size={12} strokeWidth={2.4} /></span>{/if}
              </div>
            {:else}
              <div class="md">{@html markdown(p.text)}</div>
            {/if}
          {/each}
          {#if waiting(it)}
            <div class="dots" in:fade={{ duration: 150 }}><i></i><i></i><i></i></div>
          {/if}
          {#if it.error}<div class="err" in:fade>{it.error}</div>{/if}
          {#if it.done && it.truncated}<div class="err" in:fade>Output limit reached; the answer is incomplete.</div>{/if}
          {#if it.done && answerOf(it)}
            <div class="foot" in:fade={{ duration: 200 }}>
              <button
                class="mini"
                use:tip={'Copy answer'}
                onclick={() => navigator.clipboard.writeText(answerOf(it)).then(() => toast('Copied', { icon: 'check' }))}><Copy size={12} strokeWidth={1.9} /></button>
              {#if it.usage}<span class="usage">{(it.usage.in + it.usage.out).toLocaleString()} tokens</span>{/if}
            </div>
          {/if}
        </div>
      {/if}
    {/each}
  </div>

  <form class="composer" onsubmit={(e) => (e.preventDefault(), submit())}>
    <textarea
      bind:this={input}
      bind:value={text}
      oninput={grow}
      onkeydown={onKey}
      rows="1"
      placeholder={chat.busy ? 'Working…' : 'Message the assistant'}
      spellcheck="true"
    ></textarea>
    <button class="go" class:busy={chat.busy} disabled={!chat.busy && !text.trim()} use:tip={chat.busy ? 'Stop' : { label: 'Send', keys: 'Enter' }}>
      {#key chat.busy}
        <span class="gi" in:fly={{ y: chat.busy ? 8 : -8, duration: 220, easing: cubicOut }}>
          {#if chat.busy}<Square size={12} strokeWidth={0} fill="currentColor" />{:else}<ArrowUp size={16} strokeWidth={2.2} />{/if}
        </span>
      {/key}
    </button>
  </form>
</div>

<style>
  .ai {
    display: flex;
    flex-direction: column;
    height: 100%;
    min-height: 0;
  }
  /* The full page: one centred column, larger type, a roomy composer and suggestion cards. */
  .page .log {
    padding: 28px max(28px, calc((100% - 760px) / 2)) 24px;
    gap: 22px;
    font-size: 15px;
  }
  .page .u {
    font-size: 15px;
    padding: 11px 16px;
    border-radius: 20px 20px 6px 20px;
    box-shadow: none;
    background: color-mix(in srgb, var(--text) 8%, transparent);
  }
  .page :global(.md) {
    font-size: 15px;
    line-height: 1.7;
  }
  .page .composer {
    width: min(760px, calc(100% - 56px));
    margin: 0 auto 26px;
    padding: 12px 12px 12px 20px;
    border-radius: 24px;
    border: 0;
    background: color-mix(in srgb, var(--text) 6%, transparent);
    box-shadow: 0 20px 50px -30px rgba(0, 0, 0, 0.9);
  }
  .page .composer:focus-within {
    background: color-mix(in srgb, var(--text) 8%, transparent);
    box-shadow:
      0 0 0 1px color-mix(in srgb, var(--text) 16%, transparent),
      0 20px 50px -30px rgba(0, 0, 0, 0.9);
  }
  .page textarea {
    font-size: 15px;
    padding: 7px 0;
  }
  .page .go {
    width: 38px;
    height: 38px;
    border-radius: 50%;
  }
  .page .empty {
    gap: 10px;
    padding-bottom: 8vh;
  }
  .page .orb {
    width: 60px;
    height: 60px;
    border-radius: 20px;
  }
  .page .empty h3 {
    font-size: 30px;
    font-weight: 650;
    letter-spacing: -0.02em;
  }
  .page .empty p {
    font-size: 14px;
    max-width: 420px;
    margin-bottom: 22px;
  }
  .page .ideas {
    grid-template-columns: 1fr 1fr;
    max-width: 560px;
    gap: 10px;
  }
  .page .idea {
    padding: 16px 18px;
    border-radius: 18px;
    font-size: 14px;
    box-shadow: none;
    background: color-mix(in srgb, var(--text) 5%, transparent);
  }
  .page .idea:hover {
    background: color-mix(in srgb, var(--text) 9%, transparent);
    transform: translateY(-2px);
  }
  .rw {
    position: relative;
  }
  .recent {
    position: absolute;
    right: 0;
    top: 34px;
    z-index: 50;
    width: 250px;
    max-height: 360px;
    overflow: auto;
    padding: 5px;
    border-radius: 12px;
    background: var(--surface);
    border: 1px solid var(--line);
    box-shadow: 0 16px 40px -12px rgba(0, 0, 0, 0.6);
    transform-origin: top right;
  }
  .recent button {
    display: block;
    width: 100%;
    padding: 7px 9px;
    border-radius: 8px;
    text-align: left;
    color: var(--muted);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .recent button:hover,
  .recent button.on {
    background: var(--hover);
    color: var(--text);
  }
  .recent .all {
    margin-top: 4px;
    border-top: 1px solid var(--line);
    border-radius: 0 0 8px 8px;
    color: var(--text);
    font-weight: 550;
  }
  .recent p {
    margin: 8px;
    color: var(--faint);
  }
  .log {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 4px 16px 16px;
    display: flex;
    flex-direction: column;
    gap: 14px;
  }
  .empty {
    margin: auto 0;
    display: grid;
    justify-items: center;
    text-align: center;
    gap: 6px;
    padding: 20px 8px 40px;
  }
  .orb {
    display: grid;
    place-items: center;
    width: 52px;
    height: 52px;
    border-radius: 16px;
    color: var(--text);
    background: var(--hover);
    box-shadow: 0 0 0 1px var(--line) inset;
    margin-bottom: 6px;
    animation: float 4s ease-in-out infinite;
  }
  @keyframes float {
    50% {
      transform: translateY(-4px);
    }
  }
  .empty h3 {
    margin: 0;
    font-size: 16px;
    font-weight: 650;
  }
  .empty p {
    margin: 0 0 12px;
    color: var(--muted);
    font-size: 12.5px;
    max-width: 280px;
  }
  .ideas {
    display: grid;
    gap: 6px;
    width: 100%;
    max-width: 300px;
  }
  .idea {
    padding: 9px 12px;
    border-radius: 10px;
    text-align: left;
    font-size: 12.5px;
    color: var(--muted);
    box-shadow: 0 0 0 1px var(--line) inset;
    transition:
      background var(--t-fast),
      color var(--t-fast),
      transform var(--t) var(--spring);
    animation: rise 360ms var(--glide) both;
    animation-delay: calc(80ms + var(--i) * 50ms);
  }
  .idea:hover {
    background: var(--hover);
    color: var(--text);
  }
  .idea:active {
    transform: scale(0.98);
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(6px);
    }
  }
  .u {
    align-self: flex-end;
    max-width: 86%;
    padding: 9px 13px;
    border-radius: 14px 14px 4px 14px;
    background: var(--hover);
    box-shadow: 0 0 0 1px var(--line) inset;
    font-size: 13px;
    line-height: 1.5;
    white-space: pre-wrap;
    word-break: break-word;
  }
  .a {
    display: grid;
    gap: 8px;
    font-size: 13px;
    line-height: 1.6;
    min-width: 0;
  }
  .think summary {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    cursor: pointer;
    color: var(--faint);
    font-size: 12px;
    list-style: none;
    user-select: none;
  }
  .think summary::-webkit-details-marker {
    display: none;
  }
  .think summary :global(svg) {
    transition: transform var(--t) var(--ease);
  }
  .think[open] summary :global(svg) {
    transform: rotate(90deg);
  }
  .think summary.live {
    background: linear-gradient(90deg, var(--faint) 30%, var(--text) 50%, var(--faint) 70%) 0 0 / 300% 100%;
    -webkit-background-clip: text;
    background-clip: text;
    color: transparent;
    animation: shimmer 1.6s linear infinite;
  }
  .think summary.live :global(svg) {
    color: var(--faint);
  }
  @keyframes shimmer {
    from {
      background-position: 100% 0;
    }
    to {
      background-position: 0 0;
    }
  }
  .tt {
    margin: 6px 0 2px 6px;
    padding-left: 10px;
    border-left: 2px solid var(--line);
    color: var(--faint);
    font-size: 12px;
    white-space: pre-wrap;
    max-height: 220px;
    overflow-y: auto;
  }
  .step {
    display: flex;
    align-items: center;
    gap: 9px;
    font-size: 12.5px;
    color: var(--muted);
  }
  .si {
    position: relative;
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    border-radius: 8px;
    background: var(--hover);
    flex: none;
  }
  .spin {
    position: absolute;
    inset: -1px;
    border-radius: 9px;
    border: 1.5px solid transparent;
    border-top-color: var(--accent);
    border-right-color: var(--accent);
    animation: turn 0.8s linear infinite;
  }
  @keyframes turn {
    to {
      transform: rotate(360deg);
    }
  }
  .step.run .sl {
    color: var(--text);
  }
  .sl {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .mark {
    display: grid;
    color: var(--faint);
  }
  .step.err .mark {
    color: #ef6b6b;
  }
  .dots {
    display: flex;
    gap: 4px;
    padding: 6px 0;
  }
  .dots i {
    width: 6px;
    height: 6px;
    border-radius: 50%;
    background: var(--faint);
    animation: bounce 1.1s var(--ease) infinite;
  }
  .dots i:nth-child(2) {
    animation-delay: 0.15s;
  }
  .dots i:nth-child(3) {
    animation-delay: 0.3s;
  }
  @keyframes bounce {
    0%,
    60%,
    100% {
      opacity: 0.35;
      transform: none;
    }
    30% {
      opacity: 1;
      transform: translateY(-4px);
    }
  }
  .err {
    padding: 8px 11px;
    border-radius: 10px;
    background: rgba(239, 107, 107, 0.1);
    color: #ef6b6b;
    font-size: 12.5px;
  }
  .foot {
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .mini {
    display: grid;
    place-items: center;
    width: 24px;
    height: 24px;
    border-radius: 7px;
    color: var(--faint);
    transition:
      background var(--t-fast),
      color var(--t-fast);
  }
  .mini:hover {
    background: var(--hover);
    color: var(--text);
  }
  .usage {
    font-size: 11px;
    color: var(--faint);
  }
  .md {
    min-width: 0;
    word-break: break-word;
  }
  .md :global(p),
  .md :global(ul),
  .md :global(ol),
  .md :global(pre),
  .md :global(blockquote) {
    margin: 0 0 8px;
  }
  .md :global(:last-child) {
    margin-bottom: 0;
  }
  .md :global(ul),
  .md :global(ol) {
    padding-left: 20px;
  }
  .md :global(li) {
    margin: 2px 0;
  }
  .md :global(h3),
  .md :global(h4) {
    margin: 12px 0 6px;
    font-size: 13.5px;
    font-weight: 650;
  }
  .md :global(a) {
    color: var(--text);
    text-decoration: underline;
    text-decoration-color: var(--faint);
    text-underline-offset: 2px;
  }
  .md :global(a:hover) {
    text-decoration-color: var(--text);
  }
  .md :global(code) {
    font-family: var(--mono);
    font-size: 11.5px;
    padding: 1px 5px;
    border-radius: 5px;
    background: var(--hover);
  }
  .md :global(pre) {
    padding: 10px 12px;
    border-radius: 10px;
    background: var(--hover);
    overflow-x: auto;
  }
  .md :global(pre code) {
    padding: 0;
    background: none;
  }
  .md :global(blockquote) {
    padding-left: 10px;
    border-left: 2px solid var(--line);
    color: var(--muted);
  }
  .md :global(.tbl) {
    margin: 0 0 8px;
    overflow-x: auto;
    border: 1px solid var(--line);
    border-radius: 10px;
  }
  .md :global(table) {
    width: 100%;
    border-collapse: collapse;
    font-size: 12px;
    font-variant-numeric: tabular-nums;
  }
  .md :global(th),
  .md :global(td) {
    padding: 6px 10px;
    text-align: left;
    white-space: nowrap;
  }
  .md :global(th) {
    font-weight: 600;
    color: var(--muted);
    background: var(--hover);
  }
  .md :global(tr + tr td),
  .md :global(tbody tr:first-child td) {
    border-top: 1px solid var(--line);
  }
  .md :global(hr) {
    border: 0;
    border-top: 1px solid var(--line);
    margin: 10px 0;
  }
  .composer {
    position: relative;
    margin: 0 12px 12px;
    display: flex;
    align-items: flex-end;
    gap: 8px;
    padding: 8px 8px 8px 13px;
    border-radius: 14px;
    background: var(--surface);
    border: 1px solid var(--line);
    transition:
      border-color var(--t),
      box-shadow var(--t);
  }
  .composer:focus-within {
    border-color: color-mix(in srgb, var(--text) 26%, transparent);
    box-shadow: 0 0 0 4px color-mix(in srgb, var(--text) 6%, transparent);
  }
  textarea {
    flex: 1;
    min-width: 0;
    resize: none;
    border: 0;
    outline: 0;
    background: none;
    color: var(--text);
    font: inherit;
    font-size: 13px;
    line-height: 1.5;
    padding: 4px 0;
    max-height: 180px;
  }
  textarea::placeholder {
    color: var(--faint);
  }
  .go {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 9px;
    flex: none;
    overflow: hidden;
    background: var(--text);
    color: var(--bg, #000);
    transition:
      opacity var(--t),
      transform var(--t) var(--spring),
      background var(--t);
  }
  .go:disabled {
    opacity: 0.25;
  }
  .go:not(:disabled):active {
    transform: scale(0.9);
  }
  .gi {
    display: grid;
  }
</style>
