<script>
  // Ctrl+K: ask for a change where the cursor is. With a selection, the selection is rewritten; without one,
  // the answer is inserted at the cursor. The result shows in the editor as a change to accept or reject.
  import { fly } from 'svelte/transition';
  import { Sparkles, ArrowUp, Square } from '@lucide/svelte';

  let { at, busy = false, onsubmit, oncancel } = $props();
  let text = $state('');
  let input = $state();
  $effect(() => input?.focus());
</script>

<div class="ask" style:top="{Math.max(8, at.top - 46)}px" transition:fly|global={{ y: 6, duration: 160 }}>
  <Sparkles size={14} />
  <input
    bind:this={input}
    bind:value={text}
    placeholder={at.selection ? 'Change the selection…' : 'Write code here…'}
    disabled={busy}
    onkeydown={(e) => {
      e.stopPropagation();
      if (e.key === 'Enter' && text.trim()) onsubmit?.(text.trim());
      else if (e.key === 'Escape') oncancel?.();
    }}
  />
  {#if busy}
    <button onclick={oncancel} aria-label="Stop"><Square size={10} fill="currentColor" strokeWidth={0} /></button>
  {:else}
    <button class:on={text.trim()} onclick={() => text.trim() && onsubmit?.(text.trim())} aria-label="Ask"><ArrowUp size={14} /></button>
  {/if}
</div>

<style>
  .ask {
    position: absolute;
    left: 56px;
    right: 24px;
    max-width: 560px;
    z-index: 6;
    display: flex;
    align-items: center;
    gap: 8px;
    height: 38px;
    padding: 0 6px 0 12px;
    border-radius: 11px;
    border: 1px solid color-mix(in srgb, var(--text) 18%, transparent);
    background: var(--surface);
    box-shadow: 0 14px 40px -12px rgba(0, 0, 0, 0.7);
    color: var(--muted);
  }
  input {
    flex: 1;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font: inherit;
    font-size: 13px;
  }
  button {
    display: grid;
    place-items: center;
    width: 26px;
    height: 26px;
    border-radius: 50%;
    background: var(--surface2);
    color: var(--faint);
  }
  button.on {
    background: var(--text);
    color: var(--bg);
  }
</style>
