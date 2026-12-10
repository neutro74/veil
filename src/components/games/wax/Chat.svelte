<script>
  // Veil WaX's assistant, beside the editor. It always sees the open script, what's selected and the type
  // checker's problems; code in its answers can be applied to the script (as a change to review), inserted at
  // the cursor, or kept as a new script.
  import { tick } from 'svelte';
  import { fly, slide } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { markdown } from '../../../lib/markdown.js';
  import { chat } from '../../../lib/wax/ai.js';
  import { chats, lib } from '../../../lib/wax/store.svelte.js';
  import Code from './Code.svelte';
  import { ArrowUp, Square, Trash2, FileDiff, CornerDownLeft, FilePlus2, Copy, TriangleAlert, TextSelect } from '@lucide/svelte';

  let { script, problems = [], selection, onapply, oninsert, onnew } = $props();

  const items = $derived((script && chats[script.id]) || []);
  let text = $state('');
  let busy = $state(false);
  let log = $state();
  let input = $state();
  let ctrl = null;

  // The project context the assistant receives (counts only, for the chip).
  const ctx = $derived.by(() => {
    const d = lib?.data;
    if (!d) return null;
    const scripts = d.scripts ?? [];
    let deps = 0;
    for (const s of scripts) {
      deps += new Set([...String(s.code || '').matchAll(/require\s*\(\s*(['"])([^'"]+)\1\s*\)/g)].map((m) => m[2])).size;
    }
    return { scripts: scripts.length, folders: (d.folders ?? []).length, deps };
  });
  const errors = $derived(problems.filter((p) => p.severity === 'error'));
  const sel = $derived(selection?.());

  // Text and ```code``` parts of an answer.
  function parts(s) {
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
    return out;
  }

  export async function ask(q) {
    q = q.trim();
    if (!q || busy || !script) return;
    const list = (chats[script.id] ??= []);
    const history = list.filter((i) => i.done !== false).slice(-8).map((i) => ({ role: i.role, content: i.text }));
    list.push({ role: 'user', text: q });
    list.push({ role: 'assistant', text: '', done: false });
    const it = list[list.length - 1];
    text = '';
    busy = true;
    ctrl = new AbortController();
    await tick();
    log?.scrollTo({ top: log.scrollHeight, behavior: 'smooth' });
    const s = selection?.();
    try {
      await chat(
        { name: script.name, code: script.code, selection: s?.text, problems, history, question: q },
        (t) => {
          it.text = t;
          if (log && log.scrollHeight - log.scrollTop - log.clientHeight < 80) log.scrollTop = log.scrollHeight;
        },
        ctrl.signal,
      );
    } catch (e) {
      if (!ctrl.signal.aborted) it.error = e.message;
    }
    it.done = true;
    busy = false;
    ctrl = null;
  }

  const QUICK = [
    { label: 'Explain this script', q: 'Explain what this script does, step by step.' },
    { label: 'Fix the problems', q: 'Fix the problems the type checker reports, and anything else that is wrong.', when: () => errors.length },
    { label: 'Make it faster', q: 'Make this script more efficient and idiomatic Luau, keeping what it does.' },
    { label: 'Add types', q: 'Add Luau type annotations so it passes --!strict.' },
  ];

  function submit(e) {
    e?.preventDefault();
    if (busy) ctrl?.abort();
    else ask(text);
  }
</script>

<aside class="chat" transition:fly|global={{ x: 16, duration: 240, easing: cubicOut }}>
  <header>
    <b>Assistant</b>
    {#if ctx}<span class="ctx" title="Included in the assistant's project context">{ctx.scripts} scripts · {ctx.folders} folders · {ctx.deps} deps</span>{/if}
    <span class="grow"></span>
    {#if items.length}<button class="icon" onclick={() => items.splice(0)} aria-label="Clear"><Trash2 size={14} /></button>{/if}
  </header>

  <div class="log" bind:this={log}>
    {#if !items.length}
      <div class="empty">
        <p>Ask about <b>{script?.name}</b>, or describe a change. It sees the script, your selection and the checker's problems.</p>
        <div class="quick">
          {#each QUICK.filter((x) => !x.when || x.when()) as x (x.label)}
            <button onclick={() => ask(x.q)}>{x.label}</button>
          {/each}
        </div>
      </div>
    {/if}
    {#each items as it, i (i)}
      {#if it.role === 'user'}
        <div class="user">{it.text}</div>
      {:else}
        <div class="answer">
          {#each parts(it.text) as p}
            {#if p.code !== undefined}
              <div class="block">
                <Code code={p.code} />
                {#if p.done || it.done}
                  <div class="acts" transition:slide={{ duration: 160 }}>
                    <button onclick={() => onapply?.(p.code)}><FileDiff size={13} /> Apply</button>
                    <button onclick={() => oninsert?.(p.code)}><CornerDownLeft size={13} /> Insert</button>
                    <button onclick={() => onnew?.(p.code)}><FilePlus2 size={13} /> New script</button>
                    <button onclick={() => navigator.clipboard.writeText(p.code)} aria-label="Copy"><Copy size={13} /></button>
                  </div>
                {/if}
              </div>
            {:else}
              <div class="md">{@html markdown(p.text)}</div>
            {/if}
          {/each}
          {#if !it.done && !it.text}<span class="dots"><i></i><i></i><i></i></span>{/if}
          {#if it.error}<p class="err">{it.error}</p>{/if}
        </div>
      {/if}
    {/each}
  </div>

  <form class="box" onsubmit={submit}>
    <div class="ctx">
      <span class="chip">{script?.name}</span>
      {#if sel?.text}<span class="chip"><TextSelect size={11} /> {sel.text.split('\n').length} lines selected</span>{/if}
      {#if errors.length}<span class="chip warn"><TriangleAlert size={11} /> {errors.length} problem{errors.length === 1 ? '' : 's'}</span>{/if}
    </div>
    <textarea bind:this={input} bind:value={text} rows="2" placeholder="Ask, or describe a change" onkeydown={(e) => e.key === 'Enter' && !e.shiftKey && (e.preventDefault(), submit())}></textarea>
    <button class="send" class:on={busy || text.trim()} aria-label={busy ? 'Stop' : 'Send'}>{#if busy}<Square size={10} fill="currentColor" strokeWidth={0} />{:else}<ArrowUp size={15} />{/if}</button>
  </form>
</aside>

<style>
  .chat {
    width: 340px;
    flex: none;
    display: flex;
    flex-direction: column;
    min-height: 0;
    border-left: 1px solid var(--line);
  }
  .ctx {
    margin-left: 8px;
    padding: 2px 7px;
    border: 1px solid var(--line);
    border-radius: 999px;
    color: var(--muted);
    font-size: 11px;
    white-space: nowrap;
  }
  header {
    display: flex;
    align-items: center;
    height: 40px;
    padding: 0 8px 0 14px;
    flex: none;
    font-size: 13px;
  }
  header b {
    font-weight: 600;
  }
  .grow {
    flex: 1;
  }
  .icon {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 8px;
    color: var(--faint);
  }
  .icon:hover {
    background: var(--hover);
    color: var(--text);
  }
  .log {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 4px 14px 14px;
    display: flex;
    flex-direction: column;
    gap: 12px;
    font-size: 13px;
    line-height: 1.55;
  }
  .empty p {
    margin: 6px 0 12px;
    color: var(--muted);
  }
  .empty b {
    color: var(--text);
    font-weight: 500;
  }
  .quick {
    display: flex;
    flex-wrap: wrap;
    gap: 6px;
  }
  .quick button {
    padding: 5px 11px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--text);
    font-size: 12.5px;
  }
  .quick button:hover {
    background: var(--hover);
  }
  .user {
    align-self: flex-end;
    max-width: 88%;
    padding: 7px 11px;
    border-radius: 12px 12px 4px 12px;
    background: var(--surface2);
    white-space: pre-wrap;
  }
  .answer {
    display: flex;
    flex-direction: column;
    gap: 8px;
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
  .err {
    margin: 0;
    color: #ff8a8a;
  }
  .dots {
    display: flex;
    gap: 4px;
    padding: 6px 0;
  }
  .dots i {
    width: 5px;
    height: 5px;
    border-radius: 50%;
    background: var(--muted);
    animation: blink 1s infinite ease-in-out;
  }
  .dots i:nth-child(2) {
    animation-delay: 0.15s;
  }
  .dots i:nth-child(3) {
    animation-delay: 0.3s;
  }
  @keyframes blink {
    50% {
      opacity: 0.25;
    }
  }
  .box {
    position: relative;
    margin: 0 10px 10px;
    padding: 8px 40px 8px 10px;
    border-radius: 12px;
    border: 1px solid var(--line);
    background: var(--surface);
    flex: none;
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
  .chip {
    display: flex;
    align-items: center;
    gap: 4px;
    padding: 1px 7px;
    border-radius: 99px;
    background: var(--surface2);
    color: var(--muted);
    font-size: 11px;
  }
  .chip.warn {
    color: #ffb86b;
  }
  textarea {
    width: 100%;
    resize: none;
    border: 0;
    outline: none;
    background: transparent;
    color: var(--text);
    font: inherit;
    font-size: 13px;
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
  }
  .send.on {
    background: var(--text);
    color: var(--bg);
  }
</style>
