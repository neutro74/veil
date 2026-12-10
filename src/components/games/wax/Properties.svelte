<script>
  // Properties of the instance selected in the Explorer, in categories, each with an editor for its type:
  // checkboxes, numbers, text, Vector3 (one field, or X/Y/Z), Color3 (picker or r, g, b), enums and references.
  // Every edit is a change to the sample place that Undo can take back.
  import { slide, fade } from 'svelte/transition';
  import { place, setProp, refCandidates, openScript, loadProps } from '../../../lib/wax/place.svelte.js';
  import { workspace as ws, reveal } from '../../../lib/wax/panes.svelte.js';
  import { CATEGORIES, ENUMS, propsOf, iconOf, isLocked, isScript } from '../../../lib/wax/classes.js';
  import { menu, notice } from '../../../lib/wax/ui.svelte.js';
  import { Search, X, ChevronRight, ChevronDown, Check, SquarePen, SlidersHorizontal } from '@lucide/svelte';

  let { id } = $props();

  let query = $state('');
  let vectors = $state({}); // Vector3 properties shown as X/Y/Z

  const n = $derived(place.nodes[id]);
  const q = $derived(query.trim().toLowerCase());

  // A live instance's properties come from the client's ReflectionService, not the sample class table.
  $effect(() => {
    if (id && place.nodes[id]?.live) loadProps(id).catch(() => {});
  });

  function liveProp(p) {
    const t = String(p.type ?? '');
    const tl = t.toLowerCase();
    const base = { name: p.name, cat: 'Data', ro: p.editable === false };
    if (tl === 'boolean') return { ...base, type: 'bool' };
    if (tl === 'number' || tl === 'int') return { ...base, type: 'number' };
    if (tl === 'string') return { ...base, type: 'string' };
    if (tl === 'vector3') return { ...base, type: 'vector3' };
    if (tl === 'color3') return { ...base, type: 'color3' };
    return { ...base, type: 'string', ro: true };
  }

  const groups = $derived.by(() => {
    if (!n) return [];
    const all = [
      { name: 'Name', type: 'string', cat: 'Data', ro: false },
      { name: 'ClassName', type: 'string', cat: 'Data', ro: true },
      { name: 'Parent', type: 'parent', cat: 'Data', ro: true },
      ...(n.live ? (n.liveProps || []).filter((p) => p.ok).map(liveProp) : propsOf(n.className)),
    ].filter((p) => !q || p.name.toLowerCase().includes(q));
    return CATEGORIES.map((cat) => ({ cat, props: all.filter((p) => p.cat === cat).sort((a, b) => (a.cat === 'Data' ? 0 : a.name.localeCompare(b.name))) })).filter((g) => g.props.length);
  });

  function valueOf(p) {
    if (p.name === 'Name') return n.name;
    if (p.name === 'ClassName') return n.className;
    if (p.name === 'Parent') return n.parent;
    return n.props[p.name];
  }

  const num = (v) => (Number.isInteger(v) ? String(v) : String(+Number(v).toFixed(3)));
  const show = (p, v) => (p.type === 'vector3' ? v.map(num).join(', ') : p.type === 'color3' ? v.join(', ') : p.type === 'number' || p.type === 'int' ? num(v) : String(v ?? ''));
  const hex = (c) => '#' + c.map((x) => Math.round(x).toString(16).padStart(2, '0')).join('');
  const clamp = (p, x) => Math.min(p.max ?? Infinity, Math.max(p.min ?? -Infinity, p.type === 'int' ? Math.round(x) : x));

  function parse(p, text) {
    text = text.trim();
    if (p.type === 'string') return text;
    if (p.type === 'number' || p.type === 'int') {
      const x = Number(text);
      return text && Number.isFinite(x) ? clamp(p, x) : undefined;
    }
    if (p.type === 'vector3') {
      const xs = text.split(/[,\s]+/).filter(Boolean).map(Number);
      return xs.length === 3 && xs.every(Number.isFinite) ? xs : undefined;
    }
    if (p.type === 'color3') {
      const h = /^#?([0-9a-f]{6})$/i.exec(text);
      if (h) return [0, 2, 4].map((i) => parseInt(h[1].slice(i, i + 2), 16));
      const xs = text.split(/[,\s]+/).filter(Boolean).map(Number);
      return xs.length === 3 && xs.every((x) => Number.isFinite(x)) ? xs.map((x) => Math.max(0, Math.min(255, Math.round(x)))) : undefined;
    }
  }

  function commit(p, value) {
    if (value === undefined) return notice(`That isn't a valid ${p.type === 'vector3' ? 'Vector3' : p.type === 'color3' ? 'Color3' : p.type === 'string' ? 'name' : 'number'}`, { tone: 'bad' });
    setProp(id, p.name, value);
  }

  // Text fields commit on Enter or leaving the field; Escape puts the value back.
  function field(e, p, get = () => valueOf(p), set = (v) => commit(p, v)) {
    const el = e.currentTarget;
    const v = parse(p, el.value);
    if (v === undefined) commit(p, undefined);
    else set(v);
    el.value = show(p, get());
  }
  function keys(e, p, get = () => valueOf(p)) {
    e.stopPropagation();
    if (e.key === 'Enter') e.currentTarget.blur();
    if (e.key === 'Escape') {
      e.currentTarget.value = show(p, get());
      e.currentTarget.blur();
    }
  }

  const axis = (p, i) => ({ ...p, type: 'number', name: p.name + '.' + 'XYZ'[i] });
  function setAxis(p, i, x) {
    const v = [...valueOf(p)];
    v[i] = x;
    commit(p, v);
  }

  function enumMenu(e, p) {
    const cur = valueOf(p);
    menu(e, ENUMS[p.enum].map((v) => ({ label: v, checked: v === cur, action: () => commit(p, v) })), { anchor: e.currentTarget, align: 'right' });
  }

  function refMenu(e, p) {
    const cur = valueOf(p);
    const list = refCandidates(id, p.refOf);
    menu(
      e,
      [
        { label: 'nil', checked: !cur, action: () => commit(p, null) },
        list.length && { sep: true },
        ...list.map((c) => ({ label: place.nodes[c].name, icon: iconOf(place.nodes[c].className), checked: c === cur, action: () => commit(p, c) })),
        !list.length && { label: `No ${p.refOf} inside ${n.name}`, action: () => {} },
      ],
      { anchor: e.currentTarget, align: 'right' },
    );
  }

  function go(target) {
    if (!place.nodes[target]) return;
    reveal(target);
    ws.selected = target;
  }
</script>

<section class="props">
  <header>
    <SlidersHorizontal size={13} />
    <b>Properties</b>
    {#if n}
      {@const Icon = iconOf(n.className)}
      <span class="sep">·</span>
      <span class="who"><Icon size={13} /> <span>{n.name}</span></span>
      {#if isScript(n.className)}
        <button class="edit" onclick={() => openScript(id)} title="Open in the editor (Enter)"><SquarePen size={12} /> Edit</button>
      {/if}
    {/if}
  </header>

  {#if n}
    <label class="filter">
      <Search size={12} />
      <input bind:value={query} placeholder="Filter properties" spellcheck="false" onkeydown={(e) => (e.stopPropagation(), e.key === 'Escape' && (query = ''))} />
      {#if query}<button onclick={() => (query = '')} aria-label="Clear filter"><X size={11} /></button>{/if}
    </label>
  {/if}

  <div class="list">
    {#if !n}
      <p class="none" in:fade={{ duration: 180 }}>Select an instance to see its properties</p>
    {:else}
      {#key id}
        <div in:fade={{ duration: 160 }}>
          {#each groups as g (g.cat)}
            {@const open = q || ws.cats[g.cat] !== false}
            <button class="cat" onclick={() => (ws.cats[g.cat] = !open)} aria-expanded={!!open}>
              <span class="tw" class:open><ChevronRight size={12} /></span>
              {g.cat}
            </button>
            {#if open}
              <div transition:slide={{ duration: 200 }}>
                {#each g.props as p (p.name)}
                  {@const v = valueOf(p)}
                  <div class="row" class:ro={p.ro}>
                    <span class="name" title={p.name}>
                      {#if p.type === 'vector3'}
                        <button class="vt" class:open={vectors[p.name]} onclick={() => (vectors[p.name] = !vectors[p.name])} aria-label="Show X, Y and Z"><ChevronRight size={11} /></button>
                      {/if}
                      {p.name}
                    </span>
                    <span class="val">
                      {#if p.type === 'parent'}
                        <button class="link" onclick={() => go(v)} disabled={!v}>{v ? place.nodes[v]?.name : 'game'}</button>
                      {:else if p.ro}
                        <span class="text">{show(p, v)}</span>
                      {:else if p.type === 'bool'}
                        <button class="check" class:on={v} onclick={() => commit(p, !v)} role="checkbox" aria-checked={!!v} aria-label={p.name}>{#if v}<Check size={11} strokeWidth={3} />{/if}</button>
                      {:else if p.type === 'enum'}
                        <button class="pick" onclick={(e) => enumMenu(e, p)}><span>{v}</span><ChevronDown size={12} /></button>
                      {:else if p.type === 'ref'}
                        <button class="pick" onclick={(e) => refMenu(e, p)}><span class:nil={!v}>{v ? place.nodes[v]?.name : 'nil'}</span><ChevronDown size={12} /></button>
                      {:else if p.type === 'color3'}
                        <span class="swatch" style:background={hex(v)}>
                          <input type="color" value={hex(v)} onchange={(e) => commit(p, parse(p, e.currentTarget.value))} aria-label="Pick {p.name}" />
                        </span>
                        <input class="text" value={show(p, v)} onchange={(e) => field(e, p)} onkeydown={(e) => keys(e, p)} spellcheck="false" />
                      {:else}
                        <input class="text" class:mono={p.type !== 'string'} value={show(p, v)} onchange={(e) => field(e, p)} onkeydown={(e) => keys(e, p)} spellcheck="false" inputmode={p.type === 'string' ? 'text' : 'decimal'} />
                      {/if}
                    </span>
                  </div>
                  {#if p.type === 'vector3' && vectors[p.name]}
                    <div transition:slide={{ duration: 180 }}>
                      {#each [0, 1, 2] as i}
                        {@const ap = axis(p, i)}
                        <div class="row sub">
                          <span class="name">{'XYZ'[i]}</span>
                          <span class="val">
                            <input
                              class="text mono"
                              value={num(v[i])}
                              onchange={(e) => field(e, ap, () => valueOf(p)[i], (x) => setAxis(p, i, x))}
                              onkeydown={(e) => keys(e, ap, () => valueOf(p)[i])}
                              inputmode="decimal"
                            />
                          </span>
                        </div>
                      {/each}
                    </div>
                  {/if}
                {/each}
              </div>
            {/if}
          {:else}
            <p class="none">No properties match “{query}”</p>
          {/each}
        </div>
      {/key}
    {/if}
  </div>
</section>

<style>
  .props {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    background: var(--surface);
  }
  header {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 34px;
    padding: 0 8px 0 12px;
    flex: none;
    color: var(--faint);
    font-size: 12px;
    white-space: nowrap;
  }
  header b {
    color: var(--text);
    font-weight: 600;
  }
  .sep {
    color: var(--faint);
  }
  .who {
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 5px;
    color: var(--muted);
  }
  .who span {
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .who :global(svg) {
    flex: none;
  }
  .edit {
    display: flex;
    align-items: center;
    gap: 5px;
    height: 24px;
    margin-left: auto;
    padding: 0 10px;
    border-radius: 99px;
    background: var(--text);
    color: var(--bg);
    font-size: 12px;
    font-weight: 500;
    flex: none;
  }
  .filter {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 26px;
    margin: 0 8px 6px;
    padding: 0 8px;
    flex: none;
    border-radius: 7px;
    background: var(--surface2);
    color: var(--faint);
  }
  .filter input {
    flex: 1;
    min-width: 0;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font: inherit;
    font-size: 12px;
  }
  .filter button {
    display: grid;
    color: var(--faint);
  }
  .list {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    border-top: 1px solid var(--line);
    font-size: 12px;
  }
  .none {
    margin: 14px 12px;
    color: var(--faint);
    font-size: 12px;
  }
  .cat {
    display: flex;
    align-items: center;
    gap: 4px;
    width: 100%;
    height: 26px;
    padding: 0 8px;
    border-bottom: 1px solid var(--line);
    background: color-mix(in srgb, var(--text) 3%, transparent);
    color: var(--muted);
    font-weight: 600;
    font-size: 11.5px;
    text-align: left;
  }
  .cat:hover {
    color: var(--text);
  }
  .tw,
  .vt {
    display: grid;
    place-items: center;
    width: 14px;
    height: 14px;
    flex: none;
    color: var(--faint);
  }
  .tw :global(svg),
  .vt :global(svg) {
    transition: transform var(--t) var(--glide);
  }
  .tw.open :global(svg),
  .vt.open :global(svg) {
    transform: rotate(90deg);
  }
  .row {
    display: grid;
    grid-template-columns: 44% 1fr;
    height: 26px;
    border-bottom: 1px solid var(--line);
  }
  .row:hover {
    background: var(--hover);
  }
  .name {
    display: flex;
    align-items: center;
    gap: 2px;
    min-width: 0;
    padding-left: 24px;
    border-right: 1px solid var(--line);
    color: var(--muted);
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .row:has(.vt) .name {
    padding-left: 10px;
  }
  .sub .name {
    padding-left: 40px;
    color: var(--faint);
  }
  .val {
    display: flex;
    align-items: center;
    gap: 6px;
    min-width: 0;
    padding: 0 4px 0 6px;
  }
  .ro .val,
  .ro .name {
    color: var(--faint);
  }
  .text {
    flex: 1;
    min-width: 0;
    height: 22px;
    padding: 0 4px;
    border: 0;
    border-radius: 5px;
    outline: none;
    background: none;
    color: var(--text);
    font: inherit;
    font-size: 12px;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    line-height: 22px;
  }
  span.text {
    color: var(--faint);
  }
  .mono {
    font-family: var(--mono);
    font-size: 11.5px;
  }
  input.text:hover {
    background: var(--hover);
  }
  input.text:focus {
    background: var(--bg);
    box-shadow: inset 0 0 0 1px var(--accent-ring);
  }
  .check {
    display: grid;
    place-items: center;
    width: 15px;
    height: 15px;
    margin-left: 4px;
    border-radius: 4px;
    border: 1px solid color-mix(in srgb, var(--text) 28%, transparent);
    color: var(--bg);
    transition:
      background var(--t-fast) var(--ease),
      border-color var(--t-fast) var(--ease);
  }
  .check.on {
    background: var(--text);
    border-color: var(--text);
  }
  .pick,
  .link {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 4px;
    height: 22px;
    padding: 0 4px;
    border-radius: 5px;
    color: var(--text);
    text-align: left;
  }
  .pick span {
    flex: 1;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .pick :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .pick:hover,
  .link:not(:disabled):hover {
    background: var(--hover);
  }
  .link {
    color: var(--muted);
    text-decoration: underline;
    text-decoration-color: color-mix(in srgb, var(--text) 25%, transparent);
    text-underline-offset: 2px;
  }
  .link:disabled {
    text-decoration: none;
    cursor: default;
  }
  .nil {
    color: var(--faint);
  }
  .swatch {
    position: relative;
    width: 16px;
    height: 16px;
    margin-left: 4px;
    flex: none;
    border-radius: 4px;
    box-shadow: inset 0 0 0 1px rgba(255, 255, 255, 0.18);
    overflow: hidden;
  }
  .swatch input {
    position: absolute;
    inset: -4px;
    width: 24px;
    height: 24px;
    opacity: 0;
    cursor: pointer;
  }
  @media (prefers-reduced-motion: reduce) {
    .tw :global(svg),
    .vt :global(svg) {
      transition: none;
    }
  }
</style>
