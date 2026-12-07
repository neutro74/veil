<script>
  // The assistant beside the Code and HTML editors: ask about the code, or ask for a change and apply it.
  // context(): what the model sees each time (the files, the last error). apply(answer): puts its code in place.
  import { fly, fade, slide } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { tick } from 'svelte';
  import { complete } from '../../lib/aiquick.js';
  import { markdown } from '../../lib/markdown.js';
  import { tip } from '../../lib/tooltip.js';
  import { toast } from '../../lib/state.svelte.js';
  import { Sparkles, ArrowUp, Square, X, Check, RotateCcw, Wand2 } from '@lucide/svelte';

  let { system, context, apply, actions = [], onclose, placeholder = 'Ask about your code, or describe a change' } = $props();

  let items = $state([]);
  let text = $state('');
  let busy = $state(false);
  let log = $state();
  let input = $state();
  let ctrl = null;

  export async function ask(q, { label = null } = {}) {
    q = q.trim();
    if (!q || busy) return;
    items.push({ role: 'user', text: label ?? q, prompt: q });
    items.push({ role: 'assistant', text: '', done: false, applied: false, truncated: false });
    const it = items[items.length - 1];
    busy = true;
    ctrl = new AbortController();
    await tick();
    log?.scrollTo({ top: log.scrollHeight, behavior: 'smooth' });
    try {
      const history = items.slice(0, -2).flatMap((x) => (x.role === 'user' ? [{ role: 'user', content: x.prompt }] : x.text ? [{ role: 'assistant', content: x.text }] : []));
      let cut = false;
      await complete(
        { system: `${system}\n\n${context()}`, messages: [...history.slice(-8), { role: 'user', content: q }], onTruncated: () => { cut = true; } },
        (t) => {
          it.text = t;
          if (log && log.scrollHeight - log.scrollTop - log.clientHeight < 80) log.scrollTop = log.scrollHeight;
        },
        ctrl.signal,
      );
      it.truncated = cut;
    } catch (e) {
      if (!ctrl.signal.aborted) it.text = it.text || `Couldn't answer: ${e.message}`;
    } finally {
      it.done = true;
      busy = false;
    }
  }

  // The model's own output limit is per answer. Carry the partial answer back and ask for the
  // continuation, so a large HTML or source file can finish instead of ending mid-block.
  async function continueItem(it) {
    if (busy || !it.truncated) return;
    const idx = items.indexOf(it);
    if (idx < 0) return;
    const prior = it.text;
    const history = items.slice(0, idx).flatMap((x) => (x.role === 'user' ? [{ role: 'user', content: x.prompt }] : x.text ? [{ role: 'assistant', content: x.text }] : []));
    busy = true;
    ctrl = new AbortController();
    it.done = false;
    it.truncated = false;
    let cut = false;
    try {
      await complete(
        {
          system: `${system}\n\n${context()}`,
          messages: [...history.slice(-8), { role: 'assistant', content: prior }, { role: 'user', content: 'Continue exactly where you stopped. Do not repeat text already written; output only the continuation.' }],
          onTruncated: () => { cut = true; },
        },
        (t) => {
          it.text = prior + t;
          if (log && log.scrollHeight - log.scrollTop - log.clientHeight < 80) log.scrollTop = log.scrollHeight;
        },
        ctrl.signal,
      );
    } catch (e) {
      if (!ctrl.signal.aborted) it.text = it.text || `Couldn't continue: ${e.message}`;
    } finally {
      it.truncated = cut;
      it.done = true;
      busy = false;
    }
  }
  function submit(e) {
    e?.preventDefault();
    if (busy) return ctrl?.abort();
    const q = text;
    text = '';
    ask(q);
  }
  const hasCode = (t) => /```[\w+-]*\n[\s\S]*?```/.test(t);
  function doApply(it) {
    try {
      apply(it.text);
      it.applied = true;
    } catch (e) {
      toast(e.message, { icon: 'alert' });
    }
  }
  $effect(() => {
    setTimeout(() => input?.focus({ preventScroll: true }), 300);
  });
</script>

<aside class="assist" transition:fly={{ x: 30, duration: 320, easing: cubicOut, opacity: 0 }}>
  <header>
    <Sparkles size={15} /> <b>Assistant</b>
    <span class="grow"></span>
    {#if items.length}<button use:tip={'New conversation'} onclick={() => ((items = []), ctrl?.abort())}><RotateCcw size={14} /></button>{/if}
    <button use:tip={'Close'} onclick={onclose}><X size={15} /></button>
  </header>

  <div class="log" bind:this={log}>
    {#if !items.length}
      <div class="intro" in:fade={{ duration: 250 }}>
        <span class="orb"><Wand2 size={20} strokeWidth={1.6} /></span>
        <p>It sees your code, and can change it for you.</p>
        <div class="acts">
          {#each actions as a, i (a.label)}
            <button style:--i={i} onclick={() => ask(a.prompt(), { label: a.label })}><a.icon size={14} /> {a.label}</button>
          {/each}
        </div>
      </div>
    {/if}
    {#each items as it, i (i)}
      {#if it.role === 'user'}
        <div class="u" in:fly={{ y: 8, duration: 260, easing: cubicOut }}>{it.text}</div>
      {:else}
        <div class="a" in:fade={{ duration: 200 }}>
          {#if it.text}<div class="md">{@html markdown(it.text)}</div>{:else}<div class="dots"><i></i><i></i><i></i></div>{/if}
          {#if it.done && hasCode(it.text) && !it.truncated}
            <div class="ap" transition:slide={{ duration: 200 }}>
              {#if it.applied}
                <span class="did"><Check size={14} /> Applied</span>
              {:else}
                <button class="apply" onclick={() => doApply(it)}><Check size={14} /> Apply to your code</button>
              {/if}
            </div>
          {/if}
          {#if it.done && it.truncated}
            <div class="cut" transition:slide={{ duration: 200 }}>
              <span>Output limit reached. The answer is incomplete.</span>
              <button type="button" onclick={() => continueItem(it)} disabled={busy}>Continue</button>
            </div>
          {/if}
        </div>
      {/if}
    {/each}
  </div>

  <form class="box" onsubmit={submit}>
    <textarea bind:this={input} bind:value={text} rows="2" {placeholder} onkeydown={(e) => e.key === 'Enter' && !e.shiftKey && (e.preventDefault(), submit())}></textarea>
    <button class:on={busy || text.trim()} use:tip={busy ? 'Stop' : 'Send'}>{#if busy}<Square size={11} fill="currentColor" strokeWidth={0} />{:else}<ArrowUp size={15} />{/if}</button>
  </form>
</aside>

<style>
  .assist {
    width: 360px;
    flex: none;
    display: flex;
    flex-direction: column;
    min-height: 0;
    background: color-mix(in srgb, var(--text) 2.5%, var(--bg));
  }
  header {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 48px;
    padding: 0 10px 0 16px;
    flex: none;
    color: var(--muted);
  }
  header b {
    color: var(--text);
    font-weight: 600;
  }
  .grow {
    flex: 1;
  }
  header button {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 8px;
    color: var(--faint);
  }
  header button:hover {
    background: var(--hover);
    color: var(--text);
  }
  .log {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    display: flex;
    flex-direction: column;
    gap: 14px;
    padding: 6px 16px 16px;
  }
  .intro {
    margin: auto 0;
    display: flex;
    flex-direction: column;
    align-items: center;
    gap: 10px;
    text-align: center;
    color: var(--muted);
    font-size: 13px;
  }
  .orb {
    display: grid;
    place-items: center;
    width: 48px;
    height: 48px;
    border-radius: 16px;
    background: color-mix(in srgb, var(--text) 7%, transparent);
    color: var(--text);
  }
  .intro p {
    margin: 0 0 6px;
  }
  .acts {
    display: flex;
    flex-direction: column;
    gap: 6px;
    width: 100%;
  }
  .acts button {
    display: flex;
    align-items: center;
    gap: 9px;
    height: 38px;
    padding: 0 14px;
    border-radius: 12px;
    background: color-mix(in srgb, var(--text) 5%, transparent);
    color: var(--text);
    font-size: 13px;
    text-align: left;
    animation: rise 380ms var(--ease) both;
    animation-delay: calc(var(--i) * 50ms);
    transition: background var(--t);
  }
  .acts button:hover {
    background: color-mix(in srgb, var(--text) 10%, transparent);
  }
  @keyframes rise {
    from {
      opacity: 0;
      transform: translateY(6px);
    }
  }
  .u {
    align-self: flex-end;
    max-width: 88%;
    padding: 9px 13px;
    border-radius: 16px 16px 5px 16px;
    background: color-mix(in srgb, var(--text) 8%, transparent);
    font-size: 13px;
    white-space: pre-wrap;
  }
  .a {
    font-size: 13px;
    line-height: 1.6;
  }
  .md :global(pre) {
    max-height: 320px;
    overflow: auto;
    font-size: 12px;
  }
  .cut {
    display: flex;
    align-items: center;
    gap: 10px;
    margin-top: 8px;
    padding: 8px 10px;
    border: 1px solid color-mix(in srgb, var(--text) 12%, transparent);
    border-radius: 8px;
    color: var(--muted);
    font-size: 12.5px;
  }
  .cut button {
    margin-left: auto;
    padding: 5px 9px;
    border-radius: 6px;
    background: var(--text);
    color: var(--bg);
    font: inherit;
    font-weight: 600;
  }
  .cut button:disabled { opacity: .5; }
  .ap {
    margin-top: 8px;
  }
  .apply {
    display: flex;
    align-items: center;
    gap: 7px;
    height: 32px;
    padding: 0 13px;
    border-radius: 10px;
    background: var(--text);
    color: var(--bg);
    font-weight: 600;
    font-size: 12.5px;
    transition: transform 200ms var(--spring);
  }
  .apply:active {
    transform: scale(0.96);
  }
  .did {
    display: flex;
    align-items: center;
    gap: 6px;
    color: var(--muted);
    font-size: 12.5px;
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
    animation: blink 1s infinite;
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
    display: flex;
    align-items: flex-end;
    gap: 6px;
    margin: 0 12px 12px;
    padding: 8px 8px 8px 14px;
    border-radius: 18px;
    background: color-mix(in srgb, var(--text) 6%, transparent);
    transition: box-shadow var(--t);
  }
  .box:focus-within {
    box-shadow: 0 0 0 1px color-mix(in srgb, var(--text) 18%, transparent);
  }
  textarea {
    flex: 1;
    min-width: 0;
    resize: none;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font: 13px/1.5 var(--font);
    padding: 4px 0;
  }
  textarea::placeholder {
    color: var(--faint);
  }
  .box button {
    display: grid;
    place-items: center;
    width: 32px;
    height: 32px;
    flex: none;
    border-radius: 50%;
    color: var(--faint);
    transition:
      background var(--t),
      color var(--t);
  }
  .box button.on {
    background: var(--text);
    color: var(--bg);
  }
</style>
