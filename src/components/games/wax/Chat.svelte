<script>
  // Veil WaX's agent, beside the editor. One conversation for the whole project: it reads and changes project
  // files, type-checks and runs them in the game, and reads the game itself. Each answer shows, in order, what it
  // said and the tools it used (click a step for its result), its plan while it works, and the files it changed,
  // which can be opened or undone one by one or all together.
  import { tick } from 'svelte';
  import { fade, slide } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { markdown } from '../../../lib/markdown.js';
  import { workLog, agent } from '../../../lib/wax/ai.js';
  import { chats, lib } from '../../../lib/wax/store.svelte.js';
  import { executorReady } from '../../../lib/wax/exec.js';
  import { undo as undoChange, find as findFile, open as openFile } from '../../../lib/wax/project.js';
  import { diffLines } from '../../../lib/wax/diff.js';
  import { notice } from '../../../lib/wax/ui.svelte.js';
  import { column, reduced, columnIn } from '../../../lib/wax/motion.js';
  import Code from './Code.svelte';
  import { ArrowUp, Square, SquarePen, FileDiff, CornerDownLeft, FilePlus2, Copy, TriangleAlert, TextSelect, LoaderCircle, Check, X, Circle, CircleDot, ChevronRight, Undo2, FilePen, FileX2, FileOutput, FileCode2, Gamepad2 } from '@lucide/svelte';

  let { script, problems = [], selection, onapply, oninsert, onnew } = $props();

  const KEY = '__agent';
  const items = $derived(chats[KEY] ?? []);
  let text = $state('');
  let busy = $state(false);
  let log = $state();
  let input = $state();
  let ctrl = null;
  let started = $state(0);
  let now = $state(Date.now());

  const files = $derived(lib?.data?.scripts?.length ?? 0);
  const errors = $derived(problems.filter((p) => p.severity === 'error'));
  const sel = $derived(selection?.());
  const live = $derived(busy || executorReady());

  // Text and ```code``` parts of a text part.
  function blocks(s) {
    const out = [];
    const re = /```[\w+-]*\n([\s\S]*?)(```|$)/g;
    let last = 0;
    let m;
    while ((m = re.exec(s))) {
      if (m.index > last) out.push({ text: s.slice(last, m.index) });
      out.push({ code: m[1].replace(/\n$/, ''), done: m[2] === '```' });
      last = re.lastIndex;
    }
    if (last < s.length) out.push({ text: s.slice(last) });
    return out.filter((b) => b.code !== undefined || b.text.trim());
  }

  // Keep the newest part in view unless the reader has scrolled up.
  let pinned = true;
  const onscroll = () => (pinned = log.scrollHeight - log.scrollTop - log.clientHeight < 60);
  const follow = () => tick().then(() => pinned && log && (log.scrollTop = log.scrollHeight));

  export async function ask(q) {
    q = q.trim();
    if (!q || busy) return;
    // Read back through the store, so pushes go through Svelte's proxy and the panel redraws.
    if (!chats[KEY]) chats[KEY] = [];
    const list = chats[KEY];
    // Earlier turns go back as text; an answer also carries its work log (steps, plan, files changed), so
    // "continue" picks up where it stopped instead of reading everything again.
    const done = list.filter((i) => i.done !== false).slice(-12);
    const history = done.map((i, n) => {
      if (i.role === 'user') return { role: 'user', content: i.text };
      const text = (i.parts ?? []).filter((p) => 'text' in p).map((p) => p.text).join('');
      const latest = n === done.length - 1;
      const log = i.log?.length || i.changes?.length || i.plan?.length ? '\n\n' + workLog(latest ? i.log ?? [] : (i.log ?? []).slice(-15), i) : '';
      return { role: 'assistant', content: (text + log).trim() || '(no reply)' };
    });
    list.push({ role: 'user', text: q });
    list.push({ role: 'assistant', parts: [], changes: [], plan: null, done: false });
    const turn = list[list.length - 1];
    text = '';
    busy = true;
    pinned = true;
    started = now = Date.now();
    const clock = setInterval(() => (now = Date.now()), 1000);
    ctrl = new AbortController();
    follow();
    const s = selection?.();
    try {
      await agent({ name: script?.name ?? '(no file open)', code: script?.code ?? '', selection: s?.text, problems, history, question: q }, turn, ctrl.signal, follow);
    } catch (e) {
      if (!ctrl.signal.aborted) turn.error = e.message;
    }
    if (ctrl.signal.aborted) turn.stopped = true;
    for (const p of turn.parts) if (p.step?.state === 'run') p.step.state = 'bad';
    turn.done = true;
    turn.took = Math.round((Date.now() - started) / 1000);
    clearInterval(clock);
    busy = false;
    ctrl = null;
    follow();
  }

  const QUICK = $derived(
    [
      errors.length && { label: `Fix the ${errors.length} problem${errors.length === 1 ? '' : 's'}`, q: 'Fix the problems the type checker reports in the open file, and anything else that is wrong with it.' },
      script && { label: 'Explain this file', q: `Explain what ${script.name} does, step by step.` },
      script && { label: 'Split it into modules', q: `Split ${script.name} into well-named modules in folders, connected with require(), and keep it working.` },
      { label: 'Build a player list GUI', q: 'Build a small, clean ScreenGui that lists the players in the server with their display names, updating as they join and leave. Put it in its own folder as modules.' },
      executorReady() && { label: "Map this game's remotes", q: 'Find the RemoteEvents and RemoteFunctions in this game, summarise what each probably does, and write the list to notes/remotes.md.' },
    ].filter(Boolean),
  );

  function submit(e) {
    e?.preventDefault();
    if (busy) ctrl?.abort();
    else ask(text);
  }
  function newChat() {
    if (busy) ctrl?.abort();
    chats[KEY] = [];
    input?.focus();
  }

  // The composer grows with its text, up to eight lines.
  $effect(() => {
    text;
    if (!input) return;
    input.style.height = 'auto';
    input.style.height = Math.min(input.scrollHeight, 8 * 19 + 4) + 'px';
  });

  const open = $state({});
  const toggle = (key) => (open[key] = !open[key]);

  const stats = (c) => {
    if (c.kind === 'create') return { add: c.after.split('\n').length, del: 0 };
    if (c.kind === 'delete') return { add: 0, del: c.before.split('\n').length };
    let add = 0;
    let del = 0;
    for (const h of diffLines(c.before ?? '', c.after ?? '')) {
      if (h.op === 'add') add += h.lines.length;
      else if (h.op === 'del') del += h.lines.length;
    }
    return { add, del };
  };
  const KIND = { create: { icon: FilePlus2, label: 'New' }, edit: { icon: FilePen, label: 'Edited' }, delete: { icon: FileX2, label: 'Deleted' }, move: { icon: FileOutput, label: 'Moved' } };
  function undoOne(turn, c) {
    undoChange(c);
    c.undone = true;
    notice(`Undid ${KIND[c.kind].label.toLowerCase()} ${c.path}`);
  }
  function undoAll(turn) {
    for (const c of [...turn.changes].reverse()) if (!c.undone) (undoChange(c), (c.undone = true));
    notice(`Undid ${turn.changes.length} change${turn.changes.length === 1 ? '' : 's'}`);
  }
  function show(c) {
    if (c.kind === 'delete' || c.undone || !findFile(c.path)) return;
    openFile(c.path);
  }
  const rise = (node, p) => (reduced() ? fade(node, { duration: 120 }) : { duration: 200, easing: cubicOut, css: (t) => `opacity:${t};transform:translateY(${(1 - t) * 6}px)` });
  const elapsed = (s) => (s < 60 ? `${s}s` : `${Math.floor(s / 60)}m ${s % 60}s`);
</script>

<aside class="chat" transition:column|global={{ x: 16 }}>
  <div class="inner">
    <header>
      <b>Agent</b>
      <span class="scope" title="The agent sees and can change every project file{live ? ', and the running game' : ''}">
        {files} file{files === 1 ? '' : 's'}
        {#if executorReady()}<i class="dot"></i> game{/if}
      </span>
      <span class="grow"></span>
      <button class="icon" onclick={newChat} disabled={!items.length} aria-label="New conversation" title="New conversation"><SquarePen size={14} /></button>
    </header>

    <div class="log" bind:this={log} {onscroll}>
      {#if !items.length}
        <div class="empty" in:fade={{ duration: 200 }}>
          <h3>What should we work on?</h3>
          <p>The agent can plan, write and edit files across your project, type-check, run code in the game and read the game's scripts.</p>
          <div class="quick">
            {#each QUICK as x (x.label)}
              <button onclick={() => ask(x.q)}>{x.label}</button>
            {/each}
          </div>
        </div>
      {/if}

      {#each items as it, i (i)}
        {#if it.role === 'user'}
          <div class="user" in:rise>{it.text}</div>
        {:else}
          <div class="turn" in:rise>
            {#if it.plan?.length}
              {@const doneN = it.plan.filter((s) => s.status === 'done').length}
              <div class="plan">
                <div class="plan-head"><span>Plan</span><span class="muted">{doneN}/{it.plan.length}</span></div>
                <ol>
                  {#each it.plan as st, k (k)}
                    <li class={st.status}>
                      {#if st.status === 'done'}<Check size={12} />{:else if st.status === 'active'}<CircleDot size={12} />{:else}<Circle size={12} />{/if}
                      <span>{st.title}</span>
                    </li>
                  {/each}
                </ol>
              </div>
            {/if}

            {#each it.parts ?? [] as p, k (k)}
              {#if p.step}
                {@const st = p.step}
                {@const key = `${i}:${k}`}
                <div class="step {st.state}" in:slide={{ duration: 160, easing: cubicOut }}>
                  <button class="step-row" onclick={() => st.result && toggle(key)} disabled={!st.result} aria-expanded={!!open[key]}>
                    <span class="st-icon">{#if st.state === 'run'}<LoaderCircle size={12} class="spin" />{:else if st.state === 'ok'}<Check size={12} />{:else}<X size={12} />{/if}</span>
                    <span class="st-label">{st.label}</span>
                    {#if st.detail}<span class="st-detail">{st.detail}</span>{/if}
                    {#if st.result}<ChevronRight size={12} class="chev {open[key] ? 'on' : ''}" />{/if}
                  </button>
                  {#if open[key] && st.result}
                    <pre class="result" transition:slide={{ duration: 160 }}>{st.result}</pre>
                  {/if}
                </div>
              {:else}
                {#each blocks(p.text) as b}
                  {#if b.code !== undefined}
                    <div class="block">
                      <Code code={b.code} />
                      {#if b.done || it.done}
                        <div class="acts">
                          <button onclick={() => onapply?.(b.code)} title="Replace the open file, as a change to review"><FileDiff size={13} /> Apply</button>
                          <button onclick={() => oninsert?.(b.code)} title="Insert at the cursor"><CornerDownLeft size={13} /> Insert</button>
                          <button onclick={() => onnew?.(b.code)} title="Keep as a new file"><FilePlus2 size={13} /> New file</button>
                          <button onclick={() => navigator.clipboard.writeText(b.code).then(() => notice('Copied'))} aria-label="Copy" title="Copy"><Copy size={13} /></button>
                        </div>
                      {/if}
                    </div>
                  {:else}
                    <div class="md">{@html markdown(b.text)}</div>
                  {/if}
                {/each}
              {/if}
            {/each}

            {#if !it.done && !(it.parts ?? []).some((p) => p.step?.state === 'run')}
              <div class="working" in:fade={{ duration: 160 }}><span class="shimmer">{(it.parts ?? []).length ? 'Working' : 'Thinking'}</span><span class="muted">{elapsed(Math.max(0, Math.round((now - started) / 1000)))}</span></div>
            {/if}

            {#if it.changes?.length}
              {@const left = it.changes.filter((c) => !c.undone).length}
              <div class="changes" in:rise>
                <div class="ch-head">
                  <span>{it.done ? 'Changed' : 'Changing'} {it.changes.length} file{it.changes.length === 1 ? '' : 's'}</span>
                  <span class="grow"></span>
                  {#if it.done && left}<button class="link" onclick={() => undoAll(it)}><Undo2 size={12} /> Undo all</button>{/if}
                </div>
                {#each it.changes as c (c.id)}
                  {@const n = stats(c)}
                  {@const K = KIND[c.kind]}
                  <div class="ch-row" class:undone={c.undone}>
                    <button class="ch-file" onclick={() => show(c)} title={c.kind === 'move' ? `${c.from} → ${c.path}` : c.path}>
                      <K.icon size={13} />
                      <span class="ch-path">{c.path}</span>
                    </button>
                    {#if c.undone}<span class="muted">undone</span>
                    {:else}
                      <span class="ch-n">{#if n.add}<em class="add">+{n.add}</em>{/if}{#if n.del}<em class="del">−{n.del}</em>{/if}</span>
                      {#if it.done}<button class="icon sm" onclick={() => undoOne(it, c)} aria-label="Undo" title="Undo this change"><Undo2 size={12} /></button>{/if}
                    {/if}
                  </div>
                {/each}
              </div>
            {/if}

            {#if it.error}<p class="err"><TriangleAlert size={13} /> {it.error}</p>{/if}
            {#if it.done && (it.stopped || it.took > 4)}<p class="meta">{it.stopped ? 'Stopped' : 'Worked'} for {elapsed(it.took ?? 0)}</p>{/if}
          </div>
        {/if}
      {/each}
    </div>

    <form class="box" onsubmit={submit}>
      <div class="ctx">
        {#if script}<span class="chip"><FileCode2 size={11} /> {script.name}</span>{/if}
        {#if sel?.text}<span class="chip"><TextSelect size={11} /> {sel.text.split('\n').length} line{sel.text.split('\n').length === 1 ? '' : 's'}</span>{/if}
        {#if errors.length}<span class="chip warn"><TriangleAlert size={11} /> {errors.length}</span>{/if}
        {#if executorReady()}<span class="chip"><Gamepad2 size={11} /> Game</span>{/if}
      </div>
      <textarea bind:this={input} bind:value={text} rows="1" placeholder={busy ? 'Working… press Stop to interrupt' : 'Ask, or describe what to build'} onkeydown={(e) => e.key === 'Enter' && !e.shiftKey && !e.isComposing && (e.preventDefault(), submit())}></textarea>
      <button class="send" class:on={busy || text.trim()} class:stop={busy} aria-label={busy ? 'Stop' : 'Send'} title={busy ? 'Stop' : 'Send (Enter)'}>{#if busy}<Square size={9} fill="currentColor" strokeWidth={0} />{:else}<ArrowUp size={15} />{/if}</button>
    </form>
  </div>
</aside>

<style>
  .chat {
    flex: none;
    display: flex;
    min-height: 0;
    overflow: hidden;
    border-left: 1px solid var(--line);
  }
  /* Fixed width inside, so the column is clipped rather than reflowed while it slides open or shut. */
  .inner {
    width: 360px;
    flex: none;
    display: flex;
    flex-direction: column;
    min-height: 0;
  }
  header {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 40px;
    padding: 0 8px 0 14px;
    flex: none;
    font-size: 13px;
  }
  header b {
    font-weight: 600;
  }
  .scope {
    display: flex;
    align-items: center;
    gap: 5px;
    color: var(--faint);
    font-size: 11.5px;
  }
  .dot {
    width: 6px;
    height: 6px;
    margin-left: 4px;
    border-radius: 50%;
    background: #6fd39a;
  }
  .grow {
    flex: 1;
  }
  .muted {
    color: var(--faint);
  }
  .icon {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 8px;
    color: var(--faint);
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .icon.sm {
    width: 22px;
    height: 22px;
    border-radius: 6px;
  }
  .icon:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
  }
  .icon:disabled {
    opacity: 0.35;
  }
  .log {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 6px 14px 16px;
    display: flex;
    flex-direction: column;
    gap: 14px;
    font-size: 13px;
    line-height: 1.55;
    scrollbar-width: thin;
  }
  .empty {
    margin: auto 0;
    padding: 0 2px 24px;
  }
  .empty h3 {
    margin: 0 0 6px;
    font-size: 15px;
    font-weight: 600;
  }
  .empty p {
    margin: 0 0 14px;
    color: var(--muted);
    font-size: 12.5px;
  }
  .quick {
    display: flex;
    flex-direction: column;
    gap: 4px;
  }
  .quick button {
    padding: 7px 10px;
    border-radius: 9px;
    border: 1px solid var(--line);
    color: var(--text);
    font-size: 12.5px;
    text-align: left;
    transition:
      background var(--t-fast) var(--ease),
      border-color var(--t-fast) var(--ease);
  }
  .quick button:hover {
    background: var(--hover);
    border-color: color-mix(in srgb, var(--text) 16%, transparent);
  }
  .user {
    align-self: flex-end;
    max-width: 88%;
    padding: 7px 11px;
    border-radius: 12px 12px 4px 12px;
    background: var(--surface2);
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }
  .turn {
    display: flex;
    flex-direction: column;
    gap: 6px;
    min-width: 0;
  }
  .md {
    overflow-wrap: anywhere;
  }
  .md :global(p) {
    margin: 0 0 6px;
  }
  .md :global(p:last-child) {
    margin: 0;
  }
  .md :global(code) {
    font-family: var(--mono);
    font-size: 12px;
    padding: 1px 4px;
    border-radius: 4px;
    background: var(--surface2);
  }
  .md :global(ul),
  .md :global(ol) {
    margin: 0 0 6px;
    padding-left: 18px;
  }
  .md :global(h1),
  .md :global(h2),
  .md :global(h3) {
    margin: 6px 0 4px;
    font-size: 13px;
    font-weight: 600;
  }

  .plan {
    border: 1px solid var(--line);
    border-radius: 10px;
    padding: 8px 10px;
  }
  .plan-head {
    display: flex;
    justify-content: space-between;
    margin-bottom: 4px;
    font-size: 11.5px;
    font-weight: 600;
    color: var(--muted);
  }
  .plan ol {
    list-style: none;
    margin: 0;
    padding: 0;
    display: flex;
    flex-direction: column;
    gap: 3px;
    font-size: 12.5px;
  }
  .plan li {
    display: flex;
    gap: 7px;
    align-items: flex-start;
    color: var(--muted);
    transition: color var(--t) var(--ease);
  }
  .plan li :global(svg) {
    flex: none;
    margin-top: 4px;
  }
  .plan li.active {
    color: var(--text);
  }
  .plan li.done {
    color: var(--faint);
  }
  .plan li.done span {
    text-decoration: line-through;
    text-decoration-color: color-mix(in srgb, var(--faint) 60%, transparent);
  }
  .plan li.done :global(svg) {
    color: #6fd39a;
  }

  .step {
    min-width: 0;
  }
  .step-row {
    display: flex;
    align-items: center;
    gap: 7px;
    width: 100%;
    min-width: 0;
    padding: 2px 4px;
    margin: 0 -4px;
    border-radius: 6px;
    font-size: 12px;
    color: var(--muted);
    text-align: left;
  }
  .step-row:not(:disabled):hover {
    background: var(--hover);
    color: var(--text);
  }
  .step-row:disabled {
    cursor: default;
  }
  .st-icon {
    display: grid;
    place-items: center;
    flex: none;
    width: 14px;
  }
  .step.ok .st-icon {
    color: #6fd39a;
  }
  .step.bad .st-icon,
  .step.bad .st-detail {
    color: #ff8a8a;
  }
  .st-label {
    flex: none;
    max-width: 70%;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .st-detail {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    color: var(--faint);
  }
  .step-row :global(.chev) {
    flex: none;
    margin-left: auto;
    color: var(--faint);
    transition: transform var(--t-fast) var(--ease);
  }
  .step-row :global(.chev.on) {
    transform: rotate(90deg);
  }
  .result {
    margin: 4px 0 4px 21px;
    max-height: 220px;
    overflow: auto;
    padding: 7px 9px;
    border-radius: 8px;
    background: color-mix(in srgb, var(--bg) 70%, transparent);
    border: 1px solid var(--line);
    font-family: var(--mono);
    font-size: 11px;
    line-height: 1.5;
    color: var(--muted);
    white-space: pre-wrap;
    overflow-wrap: anywhere;
  }

  .block {
    border-radius: 10px;
    border: 1px solid var(--line);
    background: color-mix(in srgb, var(--bg) 70%, transparent);
    overflow: hidden;
  }
  .acts {
    display: flex;
    gap: 2px;
    padding: 4px;
    border-top: 1px solid var(--line);
  }
  .acts button {
    display: flex;
    align-items: center;
    gap: 5px;
    height: 26px;
    padding: 0 8px;
    border-radius: 7px;
    color: var(--muted);
    font-size: 12px;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .acts button:first-child {
    color: var(--text);
  }
  .acts button:hover {
    background: var(--hover);
    color: var(--text);
  }
  .acts button:last-child {
    margin-left: auto;
  }

  .working {
    display: flex;
    align-items: baseline;
    gap: 8px;
    font-size: 12px;
  }
  .shimmer {
    background: linear-gradient(90deg, var(--faint) 0%, var(--text) 50%, var(--faint) 100%);
    background-size: 200% 100%;
    -webkit-background-clip: text;
    background-clip: text;
    color: transparent;
    animation: shimmer 1.6s linear infinite;
  }
  @keyframes shimmer {
    from {
      background-position: 100% 0;
    }
    to {
      background-position: -100% 0;
    }
  }

  .changes {
    margin-top: 2px;
    border: 1px solid var(--line);
    border-radius: 10px;
    overflow: hidden;
  }
  .ch-head {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 30px;
    padding: 0 6px 0 10px;
    border-bottom: 1px solid var(--line);
    font-size: 11.5px;
    font-weight: 600;
    color: var(--muted);
  }
  .link {
    display: flex;
    align-items: center;
    gap: 4px;
    height: 22px;
    padding: 0 7px;
    border-radius: 6px;
    color: var(--muted);
    font-weight: 500;
  }
  .link:hover {
    background: var(--hover);
    color: var(--text);
  }
  .ch-row {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 30px;
    padding: 0 6px 0 4px;
    font-size: 12px;
    transition: opacity var(--t) var(--ease);
  }
  .ch-row + .ch-row {
    border-top: 1px solid color-mix(in srgb, var(--line) 60%, transparent);
  }
  .ch-row.undone {
    opacity: 0.5;
  }
  .ch-row.undone .ch-path {
    text-decoration: line-through;
  }
  .ch-file {
    display: flex;
    align-items: center;
    gap: 7px;
    flex: 1;
    min-width: 0;
    height: 24px;
    padding: 0 6px;
    border-radius: 6px;
    color: var(--text);
    text-align: left;
  }
  .ch-file :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .ch-file:hover {
    background: var(--hover);
  }
  .ch-path {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-family: var(--mono);
    font-size: 11.5px;
  }
  .ch-n {
    display: flex;
    gap: 5px;
    font-family: var(--mono);
    font-size: 11px;
    font-style: normal;
  }
  .ch-n em {
    font-style: normal;
  }
  .add {
    color: #6fd39a;
  }
  .del {
    color: #ff8a8a;
  }
  .err {
    display: flex;
    gap: 6px;
    align-items: flex-start;
    margin: 0;
    color: #ff8a8a;
    font-size: 12.5px;
  }
  .err :global(svg) {
    flex: none;
    margin-top: 3px;
  }
  .meta {
    margin: 0;
    color: var(--faint);
    font-size: 11px;
  }

  .box {
    position: relative;
    margin: 0 10px 10px;
    padding: 7px 40px 7px 10px;
    border-radius: 12px;
    border: 1px solid var(--line);
    background: var(--surface);
    flex: none;
    transition: border-color var(--t-fast) var(--ease);
  }
  .box:focus-within {
    border-color: color-mix(in srgb, var(--text) 22%, transparent);
  }
  .ctx {
    display: flex;
    flex-wrap: wrap;
    gap: 4px;
    margin-bottom: 4px;
  }
  .ctx:empty {
    display: none;
  }
  .chip {
    display: flex;
    align-items: center;
    gap: 4px;
    max-width: 160px;
    padding: 1px 7px;
    border-radius: 99px;
    background: var(--surface2);
    color: var(--muted);
    font-size: 11px;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .chip :global(svg) {
    flex: none;
  }
  .chip.warn {
    color: #ffb86b;
  }
  textarea {
    display: block;
    width: 100%;
    resize: none;
    border: 0;
    outline: none;
    background: transparent;
    color: var(--text);
    font: inherit;
    font-size: 13px;
    line-height: 19px;
    min-height: 23px;
    padding: 2px 0;
  }
  .send {
    position: absolute;
    right: 8px;
    bottom: 8px;
    display: grid;
    place-items: center;
    width: 26px;
    height: 26px;
    border-radius: 50%;
    background: var(--surface2);
    color: var(--faint);
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease),
      transform var(--t-fast) var(--ease);
  }
  .send.on {
    background: var(--text);
    color: var(--bg);
  }
  .send:active {
    transform: scale(0.92);
  }
</style>
