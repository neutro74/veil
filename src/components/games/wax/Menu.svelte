<script>
  // The panel's menu (lib/wax/ui.svelte.js menu()): one level of submenus, arrow keys, kept inside the panel.
  import { waxUi, closeMenu } from '../../../lib/wax/ui.svelte.js';
  import { Check, ChevronRight } from '@lucide/svelte';

  let el = $state();
  let pos = $state({ x: 0, y: 0 });
  let sub = $state(null);
  let focus = $state(-1);
  const m = $derived(waxUi.menu);

  $effect(() => {
    if (!m || !el) return;
    sub = null;
    focus = -1;
    const box = waxUi.panel.getBoundingClientRect();
    const r = el.getBoundingClientRect();
    let x = m.align === 'right' ? m.x - r.width : m.x;
    let y = m.y;
    if (y + r.height > box.height - 6) y = Math.max(6, m.y - r.height - 8);
    pos = { x: Math.max(6, Math.min(x, box.width - r.width - 6)), y };
  });

  function run(item) {
    if (item.items) return;
    closeMenu();
    item.action?.();
  }
  // A submenu opens on whichever side has room, and is kept inside the panel vertically.
  function openSub(e, item) {
    const items = item.items.filter(Boolean);
    const box = waxUi.panel.getBoundingClientRect();
    const r = el.getBoundingClientRect();
    const h = Math.min(360, items.reduce((n, it) => n + (it.sep ? 9 : 30), 8));
    const top = Math.max(box.top + 6 - r.top, Math.min(e.currentTarget.offsetTop - 4, box.bottom - 6 - r.top - h));
    sub = { items, top, flip: r.right + 200 > box.right };
  }

  function onkeydown(e) {
    if (!m) return;
    const list = (sub?.items ?? m.items).map((it, i) => [it, i]).filter(([it]) => !it.sep);
    if (e.key === 'Escape') (e.preventDefault(), e.stopPropagation(), sub ? (sub = null) : closeMenu());
    else if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      const idx = list.findIndex(([, i]) => i === focus);
      const next = list[(idx + (e.key === 'ArrowDown' ? 1 : -1) + list.length) % list.length];
      focus = next?.[1] ?? -1;
    } else if (e.key === 'Enter' && focus >= 0) {
      e.preventDefault();
      run((sub?.items ?? m.items)[focus]);
    }
  }
</script>

<svelte:window onkeydowncapture={onkeydown} onpointerdown={(e) => m && !el?.contains(e.target) && closeMenu()} />

{#if m}
  {#key m.key}
    <div class="menu" class:long={!m.items.some((it) => it.items) && m.items.length > 12} bind:this={el} style:left="{pos.x}px" style:top="{pos.y}px" role="menu">
      {#each m.items as item, i}
        {#if item.sep}
          <hr />
        {:else}
          <button
            class="item"
            class:danger={item.danger}
            class:focus={focus === i && !sub}
            role="menuitem"
            onpointerenter={(e) => (item.items ? openSub(e, item) : (sub = null))}
            onclick={() => run(item)}
          >
            <span class="ic">{#if item.checked}<Check size={14} />{:else if item.icon}<item.icon size={14} strokeWidth={1.8} />{/if}</span>
            <span class="label">{item.label}</span>
            {#if item.hint}<span class="hint">{item.hint}</span>{/if}
            {#if item.items}<ChevronRight size={13} />{/if}
          </button>
        {/if}
      {/each}
      {#if sub}
        <div class="menu sub" class:flip={sub.flip} style:top="{sub.top}px">
          {#each sub.items as item, i}
            {#if item.sep}<hr />{:else}
              <button class="item" class:focus={focus === i} onclick={() => run(item)}>
                <span class="ic">{#if item.checked}<Check size={14} />{:else if item.icon}<item.icon size={14} strokeWidth={1.8} />{/if}</span>
                <span class="label">{item.label}</span>
              </button>
            {/if}
          {/each}
        </div>
      {/if}
    </div>
  {/key}
{/if}

<style>
  .menu {
    position: absolute;
    z-index: 50;
    min-width: 180px;
    padding: 4px;
    border-radius: 11px;
    border: 1px solid var(--line);
    background: var(--surface);
    box-shadow: 0 16px 40px -10px rgba(0, 0, 0, 0.7);
    animation: pop 140ms var(--ease);
  }
  .menu.sub {
    left: calc(100% - 2px);
    max-height: 360px;
    overflow-y: auto;
  }
  .menu.sub.flip {
    left: auto;
    right: calc(100% - 2px);
  }
  .menu.long {
    max-height: 360px;
    overflow-y: auto;
  }
  @keyframes pop {
    from {
      opacity: 0;
      transform: translateY(-3px) scale(0.98);
    }
  }
  .item {
    display: flex;
    align-items: center;
    gap: 8px;
    width: 100%;
    height: 30px;
    padding: 0 9px 0 7px;
    border-radius: 7px;
    color: var(--text);
    font-size: 12.5px;
    text-align: left;
    white-space: nowrap;
  }
  .item:hover,
  .item.focus {
    background: var(--hover);
  }
  .item.danger {
    color: #ff8a8a;
  }
  .ic {
    display: grid;
    place-items: center;
    width: 16px;
    color: var(--muted);
  }
  .label {
    flex: 1;
  }
  .hint {
    color: var(--faint);
    font-size: 11.5px;
  }
  hr {
    margin: 4px 6px;
    border: 0;
    border-top: 1px solid var(--line);
  }
</style>
