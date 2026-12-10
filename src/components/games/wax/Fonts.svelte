<script>
  // Veil WaX's drawing fonts: glyph atlases (lib/wax/atlas.js format) with an A–Z preview. The list starts as the
  // sample in lib/wax/mock.js and changes only on this page; dropping a file only says it isn't available here.
  import { cubicOut } from 'svelte/easing';
  import { fade } from 'svelte/transition';
  import { fonts as ft, loadFonts } from '../../../lib/wax/tools.svelte.js';
  import { parseAtlas } from '../../../lib/wax/atlas.js';
  import { menu, notice } from '../../../lib/wax/ui.svelte.js';
  import { reduced, slideIn, grow } from '../../../lib/wax/motion.js';
  import { Type, Plus, Ellipsis, Sparkles, Eraser, Check, Trash2, Upload, X, CircleX, CircleCheck } from '@lucide/svelte';

  // onactivate/onremove/onimport({ font }) are told after the change.
  let { onactivate, onremove, onimport } = $props();

  const LETTERS = [...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'];
  const sel = $derived(ft.items.find((f) => f.name === ft.selected) ?? null);
  const active = $derived(ft.items.find((f) => f.active) ?? null);
  const glyphOf = (font, ch) => font.glyphs.find((g) => g.char === ch);

  // The import box checks what's typed as it goes.
  const parsed = $derived.by(() => {
    if (!ft.draft.trim()) return null;
    try {
      return { ok: true, ...parseAtlas(ft.draft) };
    } catch (e) {
      return { ok: false, error: e.message };
    }
  });
  const draftName = $derived(ft.name.trim() || ft.draft.match(/^#\s*(.+)$/m)?.[1].trim() || 'Untitled font');
  const taken = $derived(ft.items.some((f) => f.name === draftName));

  function add() {
    if (!parsed?.ok || taken) return;
    const font = { name: draftName, data: ft.draft, height: parsed.height, advance: parsed.advance, glyphs: parsed.glyphs, active: false };
    ft.items.push(font);
    Object.assign(ft, { selected: font.name, importing: false, draft: '', name: '' });
    notice(`Added ${font.name}`);
    onimport?.({ font });
  }
  function activate(f) {
    for (const x of ft.items) x.active = x === f;
    notice(`${f.name} is the active drawing font`);
    onactivate?.({ font: f });
  }
  function removeFont(f) {
    const i = ft.items.indexOf(f);
    ft.items.splice(i, 1);
    if (ft.selected === f.name) ft.selected = ft.items[Math.min(i, ft.items.length - 1)]?.name ?? null;
    notice(`Removed ${f.name}`);
    onremove?.({ font: f });
  }
  function moreMenu(e) {
    menu(e, [{ label: 'Import font…', icon: Upload, action: () => (ft.importing = true) }, { sep: true }, ft.items.length ? { label: 'Clear sample', icon: Eraser, danger: true, action: () => Object.assign(ft, { items: [], selected: null }) } : { label: 'Show sample fonts', icon: Sparkles, action: loadFonts }], {
      anchor: e.currentTarget,
      align: 'right',
    });
  }
  function rowMenu(e, f) {
    ft.selected = f.name;
    menu(e, [{ label: 'Set active', icon: Check, action: () => activate(f), checked: f.active }, { sep: true }, { label: 'Remove', icon: Trash2, danger: true, action: () => removeFont(f) }]);
  }

  let over = $state(false);
  function drop(e) {
    e.preventDefault();
    over = false;
    notice('Reading dropped files is not available in this prototype. Paste the atlas text instead.');
  }
  const EXAMPLE = '# Blocks 3x3\nheight 3\nA 010 111 101\nB 110 111 110\nC 011 100 011';

  function row(node) {
    if (reduced()) return { duration: 140, css: (t) => `opacity:${t}` };
    const h = parseFloat(getComputedStyle(node).height);
    return { duration: 220, easing: cubicOut, css: (t) => `opacity:${t};height:${t * h}px;overflow:hidden` };
  }
</script>

<div class="wxp">
  <div class="wxp-top">
    <span class="title">Drawing fonts</span>
    <span class="wxp-grow"></span>
    <button class="wxp-icon" class:on={ft.importing} onclick={() => (ft.importing = !ft.importing)} aria-label="Import font" aria-pressed={ft.importing} title="Import font"><Plus size={15} /></button>
    <button class="wxp-icon" onclick={moreMenu} aria-label="More" title="More"><Ellipsis size={15} /></button>
  </div>

  {#if ft.importing}
    <section class="import" transition:slideIn={{ duration: 320 }}>
      <input class="field" bind:value={ft.name} placeholder={draftName === 'Untitled font' ? 'Font name' : draftName} spellcheck="false" aria-label="Font name" />
      <!-- svelte-ignore a11y_no_static_element_interactions -->
      <div class="drop" class:over ondragover={(e) => (e.preventDefault(), (over = true))} ondragleave={() => (over = false)} ondrop={drop}>
        <textarea bind:value={ft.draft} rows="5" spellcheck="false" placeholder={'Paste a glyph atlas, e.g.\nheight 7\nA 01110 10001 10001 11111 10001 10001 10001'} aria-label="Glyph atlas"></textarea>
        <span class="dz"><Upload size={12} /> Drop an atlas file here</span>
      </div>
      <div class="state">
        {#if !parsed}
          <button class="link" onclick={() => (ft.draft = EXAMPLE)}>Use an example</button>
        {:else if parsed.ok}
          <span class="ok" in:fade={{ duration: 160 }}><CircleCheck size={12} /> {parsed.glyphs.length} glyphs · height {parsed.height} · advance {parsed.advance}</span>
        {:else}
          <span class="bad" in:fade={{ duration: 160 }}><CircleX size={12} /> {parsed.error}</span>
        {/if}
        <span class="wxp-grow"></span>
        <button class="wxp-pill" onclick={() => Object.assign(ft, { importing: false, draft: '', name: '' })}>Cancel</button>
        <button class="wxp-pill strong" onclick={add} disabled={!parsed?.ok || taken} title={taken ? `There's already a font called ${draftName}` : ''}>Add</button>
      </div>
    </section>
  {/if}

  {#if !ft.items.length}
    <div class="wxp-empty" in:fade={{ duration: 220 }}>
      <span class="wxp-glyph"><Type size={18} /></span>
      <p>No drawing fonts</p>
      <small>Import a glyph atlas, or show the sample fonts.</small>
      <div class="wxp-actions">
        <button class="wxp-pill" onclick={() => (ft.importing = true)}>Import font</button>
        <button class="wxp-pill" onclick={loadFonts}>Show sample fonts</button>
      </div>
    </div>
  {:else}
    <div class="wxp-list fonts" role="listbox" aria-label="Fonts" in:fade={{ duration: 180 }}>
      {#each ft.items as f (f.name)}
        <!-- svelte-ignore a11y_click_events_have_key_events -->
        <div class="wxp-row" class:active={ft.selected === f.name} role="option" tabindex="-1" aria-selected={ft.selected === f.name} onclick={() => (ft.selected = f.name)} oncontextmenu={(e) => rowMenu(e, f)} transition:row>
          <Type size={13} />
          <span class="wxp-name">{f.name}</span>
          {#if f.active}<span class="wxp-chip ok" transition:grow={{ duration: 200 }}>Active</span>{/if}
          <span class="wxp-meta">{f.glyphs.length} glyphs</span>
        </div>
      {/each}
    </div>

    {#if sel}
      {#key sel.name}
        <section class="detail" in:fade={{ duration: 200 }}>
          <div class="metrics">
            <div><span>Height</span><b>{sel.height}</b></div>
            <div><span>Advance</span><b>{sel.advance}</b></div>
            <div><span>Glyphs</span><b>{sel.glyphs.length}</b></div>
          </div>
          <div class="grid" style:--h={sel.height}>
            {#each LETTERS as ch}
              {@const g = glyphOf(sel, ch)}
              <div class="cell" class:missing={!g} title={g ? `${ch} · ${g.width}×${sel.height}` : `${ch} is missing`}>
                {#if g}
                  <svg viewBox="0 0 {g.width} {sel.height}" style:aspect-ratio="{g.width} / {sel.height}" shape-rendering="crispEdges" aria-hidden="true">
                    {#each g.rows as r, y}
                      {#each [...r] as bit, x}{#if bit === '1'}<rect {x} {y} width="1" height="1" />{/if}{/each}
                    {/each}
                  </svg>
                {:else}
                  <span>{ch}</span>
                {/if}
              </div>
            {/each}
          </div>
          <div class="acts">
            <button class="wxp-pill strong" onclick={() => activate(sel)} disabled={sel.active}><Check size={12} /> {sel.active ? 'Active' : 'Set active'}</button>
            <button class="wxp-pill danger" onclick={() => removeFont(sel)}><Trash2 size={12} /> Remove</button>
            <span class="wxp-grow"></span>
            <button class="wxp-icon sm" onclick={() => (ft.selected = null)} aria-label="Close preview" title="Close"><X size={13} /></button>
          </div>
        </section>
      {/key}
    {:else}
      <p class="wxp-hint">{active ? `${active.name} is active. Select a font to preview it.` : 'No font is active. Select one to preview it.'}</p>
    {/if}
  {/if}
</div>

<style>
  .title {
    padding-left: 6px;
    color: var(--text);
    font-size: 12.5px;
    font-weight: 600;
  }
  .wxp-icon.on {
    background: var(--surface2);
    color: var(--text);
  }
  .import {
    flex: none;
    display: flex;
    flex-direction: column;
    gap: 6px;
    padding: 4px 8px 10px;
    border-bottom: 1px solid var(--line);
  }
  .field,
  textarea {
    width: 100%;
    border: 1px solid var(--line);
    border-radius: 8px;
    background: var(--surface2);
    color: var(--text);
    font: inherit;
    font-size: 12.5px;
    outline: none;
    transition: border-color var(--t-fast) var(--ease);
  }
  .field {
    height: 30px;
    padding: 0 10px;
  }
  .field:focus,
  textarea:focus {
    border-color: var(--accent-ring);
  }
  .drop {
    position: relative;
    border-radius: 9px;
    transition: box-shadow var(--t-fast) var(--ease);
  }
  .drop.over {
    box-shadow: 0 0 0 2px var(--accent);
  }
  textarea {
    display: block;
    padding: 8px 10px 24px;
    resize: vertical;
    min-height: 96px;
    font-family: var(--mono);
    font-size: 11.5px;
    line-height: 1.5;
  }
  .dz {
    position: absolute;
    left: 10px;
    bottom: 6px;
    display: flex;
    align-items: center;
    gap: 5px;
    color: var(--faint);
    font-size: 11px;
    pointer-events: none;
  }
  .drop.over .dz {
    color: var(--accent);
  }
  .state {
    display: flex;
    align-items: center;
    gap: 6px;
    min-height: 26px;
    font-size: 11.5px;
  }
  .state .ok,
  .state .bad {
    display: flex;
    align-items: center;
    gap: 5px;
    min-width: 0;
  }
  .state .ok {
    color: #5fd38d;
  }
  .state .bad {
    color: #ff7b7b;
  }
  .link {
    color: var(--accent);
    font-size: 11.5px;
  }
  .fonts {
    flex: none;
    max-height: 40%;
  }
  .fonts :global(.wxp-row > svg) {
    flex: none;
    color: var(--faint);
  }
  .detail {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    border-top: 1px solid var(--line);
  }
  .metrics {
    display: grid;
    grid-template-columns: repeat(3, 1fr);
    gap: 6px;
    padding: 10px 10px 4px;
  }
  .metrics div {
    display: grid;
    gap: 2px;
    padding: 6px 10px;
    border-radius: 8px;
    background: var(--surface2);
  }
  .metrics span {
    color: var(--faint);
    font-size: 11px;
  }
  .metrics b {
    font-weight: 600;
    font-variant-numeric: tabular-nums;
  }
  .grid {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(36px, 1fr));
    align-content: start;
    gap: 4px;
    padding: 8px 10px;
  }
  .cell {
    display: grid;
    place-items: center;
    height: 44px;
    border-radius: 7px;
    border: 1px solid var(--line);
    background: var(--bg);
    color: var(--text);
  }
  .cell svg {
    height: 24px;
    fill: currentColor;
  }
  .cell.missing {
    border-style: dashed;
    background: none;
    color: var(--faint);
    font-size: 11px;
  }
  .acts {
    display: flex;
    align-items: center;
    gap: 6px;
    padding: 8px 6px 10px 10px;
    border-top: 1px solid var(--line);
    flex: none;
  }
  .danger {
    color: #ff7b7b;
  }
</style>
