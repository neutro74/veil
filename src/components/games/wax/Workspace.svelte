<script>
  // Veil WaX's Explorer: the live client's DataModel, or the sample place when no game is running.
  // Double-click or Enter opens a script in the editor; right-click for Insert Object, Cut/Copy/Paste,
  // Duplicate, Group, Rename and Delete; drag an instance onto another to move it inside. Ctrl+Z undoes.
  // With a game running it reads and edits the live DataModel through the WX explorer channel; without one it
  // reads the sample place from lib/wax/mock.js.
  import { onMount } from 'svelte';
  import { cubicOut } from 'svelte/easing';
  import { fade, slide } from 'svelte/transition';
  import { workspace as ws, expandTo, loadWorkspace, clearWorkspace } from '../../../lib/wax/panes.svelte.js';
  import { place, pathOf, insert, remove, duplicate, copy, cut, paste, canPaste, move, canMove, group, ungroup, canUngroup, undo, redo, openScript, setProp, ensureChildren, loadProps, live } from '../../../lib/wax/place.svelte.js';
  import { INSERTABLE, iconOf, isLocked, isScript, CLASSES } from '../../../lib/wax/classes.js';
  import { menu, notice } from '../../../lib/wax/ui.svelte.js';
  import { readScriptHex } from '../../../lib/wax/scriptread.js';
  import { decompileHex } from '../../../lib/wax/decompile.js';
  import { create } from '../../../lib/wax/store.svelte.js';
  import { check } from '../../../lib/wax/analyzer.js';
  import { push } from '../../../lib/wax/log.svelte.js';
  import { reduced } from '../../../lib/wax/motion.js';
  import Properties from './Properties.svelte';
  import { Search, X, Minus, Plus, RefreshCw, Ellipsis, ChevronRight, Copy, FolderTree, ChevronsDownUp, ChevronsUpDown, Eraser, Sparkles, Undo2, Redo2, SquarePen, Scissors, ClipboardPaste, CopyPlus, Pencil, Group, Ungroup, Trash2, Link, RotateCcw, FileCode2 } from '@lucide/svelte';

  onMount(() => {
    loadWorkspace();
  });

  const q = $derived(ws.query.trim().toLowerCase());
  const ready = $derived(ws.status === 'ready');
  const count = $derived(Object.keys(place.nodes).length);

  // While filtering: the matches and everything above them.
  const keep = $derived.by(() => {
    if (!q) return null;
    const out = new Set();
    for (const n of Object.values(place.nodes)) {
      if (!(n.name.toLowerCase().includes(q) || n.className.toLowerCase().includes(q))) continue;
      for (let p = n; p && !out.has(p.id); p = place.nodes[p.parent]) out.add(p.id);
    }
    return out;
  });
  const matches = $derived(q ? Object.values(place.nodes).filter((n) => n.name.toLowerCase().includes(q) || n.className.toLowerCase().includes(q)).length : 0);

  const isOpen = (id) => !!(q || ws.expanded[id]);
  const rows = $derived.by(() => {
    const out = [];
    const walk = (ids, depth) => {
      for (const id of ids) {
        const n = place.nodes[id];
        if (!n || (keep && !keep.has(id))) continue;
        out.push({ id, depth, n });
        if ((n.children.length || n.kids) && isOpen(id)) walk(n.children, depth + 1);
      }
    };
    walk(place.roots, 0);
    return out;
  });
  const maxDepth = $derived.by(() => {
    let m = 1;
    const walk = (ids, d) => ids.forEach((id) => ((m = Math.max(m, d + 1)), walk(place.nodes[id].children, d + 1)));
    walk(place.roots, 0);
    return m;
  });

  const sel = $derived(ws.selected && place.nodes[ws.selected] ? ws.selected : null);

  let treeEl = $state();
  function select(id, { focus = true } = {}) {
    ws.selected = id;
    const n = place.nodes[id];
    if (n?.live) {
      ensureChildren(id).catch(() => {});
      loadProps(id).catch(() => {});
    }
    if (focus) treeEl?.focus({ preventScroll: true });
    queueMicrotask(() => treeEl?.querySelector(`[data-id="${id}"]`)?.scrollIntoView({ block: 'nearest' }));
  }
  async function toggle(id) {
    const n = place.nodes[id];
    if (!n || q || (!n.children.length && !n.kids)) return;
    if (!ws.expanded[id] && n.live && !n.loaded) {
      ws.expanded[id] = true;
      try {
        await ensureChildren(id);
      } catch {}
      return;
    }
    ws.expanded[id] = !ws.expanded[id];
  }
  function activate(id) {
    if (isScript(place.nodes[id].className)) openScript(id);
    else toggle(id);
  }

  // Actions: each one says what happened, or why it couldn't.
  const done = (r, ok, no) => (r === false ? no && notice(no, { tone: 'bad' }) : ok && notice(ok));
  function doInsert(parent, className) {
    const id = insert(parent, className);
    if (!id) return;
    ws.expanded[parent] = true;
    ws.query = '';
    select(id);
    if (!isScript(className)) ws.renaming = id;
  }
  function doDelete(id) {
    const { name, parent } = place.nodes[id];
    const next = rows[rows.findIndex((r) => r.id === id) + 1]?.id;
    done(remove(id), `Deleted ${name}`, `${name} can't be deleted`);
    if (!place.nodes[id]) ws.selected = next && place.nodes[next] ? next : parent;
  }
  function doDuplicate(id) {
    const r = duplicate(id);
    done(r, null, `${place.nodes[id].name} can't be duplicated`);
    if (r) select(r);
  }
  function doCopy(id) {
    done(copy(id) || false, `Copied ${place.nodes[id].name}`, `${place.nodes[id].name} can't be copied`);
  }
  function doCut(id) {
    const name = place.nodes[id].name;
    const parent = place.nodes[id].parent;
    done(cut(id), `Cut ${name}`, `${name} can't be cut`);
    if (!place.nodes[id]) ws.selected = parent;
  }
  function doPaste(into) {
    const r = paste(into);
    if (!r) return notice('Nothing to paste');
    ws.expanded[into] = true;
    select(r);
  }
  function doGroup(id) {
    const r = group(id);
    done(r, null, `${place.nodes[id].name} can't be grouped`);
    if (r) (select(r), (ws.expanded[r] = true));
  }
  function doUngroup(id) {
    const kids = [...place.nodes[id].children];
    done(ungroup(id), null, 'Only models and folders can be ungrouped');
    if (!place.nodes[id] && kids[0]) select(kids[0]);
  }
  function doUndo() {
    const l = undo();
    notice(l ? `Undid: ${l}` : 'Nothing to undo');
  }
  function doRedo() {
    const l = redo();
    notice(l ? `Redid: ${l}` : 'Nothing to redo');
  }
  async function copyPath(id) {
    try {
      await navigator.clipboard.writeText(pathOf(id));
      notice('Copied the path');
    } catch {
      notice("Couldn't copy to the clipboard", { tone: 'bad' });
    }
  }

  const insertItems = (parent) => INSERTABLE.map((c) => ({ label: c, icon: iconOf(c), action: () => doInsert(parent, c) }));

  async function decompileScript(id) {
    const n = place.nodes[id];
    if (!n?.live) return notice('Decompilation needs a running game.', { tone: 'bad' });
    notice(`Decompiling ${n.name}…`);
    try {
      const hex = await readScriptHex(pathOf(id));
      const code = await decompileHex(hex);
      create({ name: `${n.name} (decompiled)`, code, folder: '', open: true });
      notice(`Decompiled ${n.name} (${code.split('\n').length} lines)`);
      // Typecheck the decompiled output before it settles in the editor; decompilers often leave
      // untyped/forward-declared locals, so the report goes to the WaX console, not a blocking dialog.
      try {
        const list = await check(code, true);
        if (list.length) {
          push(`— ${n.name} (decompiled): ${list.length} problem${list.length === 1 ? '' : 's'}`, 'warn', 'wax');
          for (const d of list.slice(0, 20)) push(`  ${(d.from?.[0] ?? 0) + 1}:${(d.from?.[1] ?? 0) + 1} ${d.severity || 'error'}: ${d.message}`, d.severity === 'warn' ? 'warn' : 'error', 'wax');
        }
      } catch {}
    } catch (e) {
      notice('Decompile failed: ' + (e?.message || e), { tone: 'bad' });
    }
  }

  function rowMenu(e, id, anchor) {
    select(id, { focus: false });
    const n = place.nodes[id];
    if (n.live) {
      menu(
        e,
        [
          isScript(n.className) && { label: 'Open script', icon: SquarePen, hint: 'Enter', action: () => openScript(id) },
          isScript(n.className) && { label: 'Decompile to source', icon: FileCode2, action: () => decompileScript(id) },
          { label: 'Copy path', icon: Link, action: () => copyPath(id) },
          { sep: true },
          { label: 'Refresh', icon: RefreshCw, action: () => { n.propsLoaded = false; loadProps(id).catch(() => {}); } },
        ],
        anchor ? { anchor, align: 'right' } : {},
      );
      return;
    }
    const locked = isLocked(n.className);
    menu(
      e,
      [
        isScript(n.className) && { label: 'Open script', icon: SquarePen, hint: 'Enter', action: () => openScript(id) },
        { label: 'Insert Object', icon: Plus, items: insertItems(id) },
        { sep: true },
        !locked && { label: 'Cut', icon: Scissors, hint: 'Ctrl+X', action: () => doCut(id) },
        !locked && { label: 'Copy', icon: Copy, hint: 'Ctrl+C', action: () => doCopy(id) },
        canPaste() && { label: 'Paste Into', icon: ClipboardPaste, hint: 'Ctrl+Shift+V', action: () => doPaste(id) },
        !locked && { label: 'Duplicate', icon: CopyPlus, hint: 'Ctrl+D', action: () => doDuplicate(id) },
        { sep: true },
        !locked && { label: 'Rename', icon: Pencil, hint: 'F2', action: () => (ws.renaming = id) },
        !locked && n.parent && { label: 'Group', icon: Group, hint: 'Ctrl+G', action: () => doGroup(id) },
        canUngroup(id) && { label: 'Ungroup', icon: Ungroup, hint: 'Ctrl+U', action: () => doUngroup(id) },
        { label: 'Copy path', icon: Link, action: () => copyPath(id) },
        !locked && { sep: true },
        !locked && { label: 'Delete', icon: Trash2, danger: true, hint: 'Del', action: () => doDelete(id) },
      ],
      anchor ? { anchor, align: 'right' } : {},
    );
  }

  function moreMenu(e) {
    menu(
      e,
      ready
        ? [
            { label: 'Expand all', icon: ChevronsUpDown, action: () => expandTo(maxDepth) },
            { label: 'Collapse all', icon: ChevronsDownUp, action: () => expandTo(1) },
            { sep: true },
            { label: 'Refresh', icon: RefreshCw, action: () => loadWorkspace() },
            { label: 'Reset sample', icon: RotateCcw, hint: 'undoes every edit', action: () => loadWorkspace({ fresh: true, live: false }) },
            { label: 'Clear sample', icon: Eraser, danger: true, action: clearWorkspace },
          ]
        : [
            { label: 'Connect to the game', icon: RefreshCw, action: () => loadWorkspace() },
            { label: 'Open the sample place', icon: Sparkles, action: () => loadWorkspace({ live: false }) },
          ],
      { anchor: e.currentTarget, align: 'right' },
    );
  }

  function onkeydown(e) {
    if (e.target.closest('input, textarea')) return;
    const mod = e.ctrlKey || e.metaKey;
    const k = e.key.toLowerCase();
    if (mod && k === 'z') return e.preventDefault(), e.shiftKey ? doRedo() : doUndo();
    if (mod && k === 'y') return e.preventDefault(), doRedo();
    if (!e.target.closest('.tree') || !rows.length) return;
    const at = rows.findIndex((r) => r.id === sel);
    const id = sel;
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      select(rows[Math.max(0, Math.min(rows.length - 1, at + (e.key === 'ArrowDown' ? 1 : -1)))]?.id ?? rows[0].id);
    } else if (e.key === 'Home' || e.key === 'End') {
      e.preventDefault();
      select((e.key === 'Home' ? rows[0] : rows.at(-1)).id);
    }
    if (!id) return;
    const n = place.nodes[id];
    if (e.key === 'ArrowRight') {
      e.preventDefault();
      if ((n.children.length || n.kids) && !isOpen(id)) toggle(id);
      else if (n.children.length) select(rows[at + 1].id);
    } else if (e.key === 'ArrowLeft') {
      e.preventDefault();
      if ((n.children.length || n.kids) && isOpen(id) && !q) toggle(id);
      else if (n.parent) select(n.parent);
    } else if (e.key === 'Enter') (e.preventDefault(), activate(id));
    else if (e.key === 'F2' && !isLocked(n.className)) (e.preventDefault(), (ws.renaming = id));
    else if (e.key === 'Delete' || e.key === 'Backspace') (e.preventDefault(), doDelete(id));
    else if (mod && k === 'd') (e.preventDefault(), doDuplicate(id));
    else if (mod && k === 'c') (e.preventDefault(), doCopy(id));
    else if (mod && k === 'x') (e.preventDefault(), doCut(id));
    else if (mod && k === 'v') (e.preventDefault(), doPaste(e.shiftKey ? id : (n.parent ?? id)));
    else if (mod && k === 'g') (e.preventDefault(), doGroup(id));
    else if (mod && k === 'u') (e.preventDefault(), doUngroup(id));
  }

  // The rename field takes focus once it's on screen (after a menu that opened it has closed).
  function focusIn(el) {
    requestAnimationFrame(() => (el.focus(), el.select()));
  }
  function commitRename(e, id) {
    if (ws.renaming !== id) return;
    ws.renaming = null;
    setProp(id, 'Name', e.currentTarget.value);
    treeEl?.focus({ preventScroll: true });
  }
  function renameKeys(e, id) {
    e.stopPropagation();
    if (e.key === 'Enter') e.currentTarget.blur();
    if (e.key === 'Escape') ((ws.renaming = null), treeEl?.focus({ preventScroll: true }));
  }

  // Drag an instance onto another to move it inside.
  let dragging = $state(null);
  let dropOn = $state(null);
  function drop(e, to) {
    e.preventDefault();
    const id = dragging;
    dragging = dropOn = null;
    if (id && move(id, to)) {
      ws.expanded[to] = true;
      select(id);
    }
  }

  // Explorer above, Properties below: drag the line between them.
  let body = $state();
  function split(e) {
    if (e.button !== 0) return;
    e.preventDefault();
    const box = body.getBoundingClientRect();
    const mv = (ev) => (ws.split = Math.max(0.2, Math.min(0.8, (ev.clientY - box.top) / box.height)));
    const up = () => (removeEventListener('pointermove', mv), removeEventListener('pointerup', up), document.body.classList.remove('wax-dragging', 'wax-resizing-y'));
    document.body.classList.add('wax-dragging', 'wax-resizing-y');
    addEventListener('pointermove', mv);
    addEventListener('pointerup', up);
  }

  // Rows grow in when a node is expanded (the tree itself fades in as a whole when it first appears).
  function row(node, { delay = 0 } = {}) {
    if (reduced()) return { duration: 140, css: (t) => `opacity:${t}` };
    const h = parseFloat(getComputedStyle(node).height);
    return { delay, duration: 220, easing: cubicOut, css: (t) => `overflow:hidden;opacity:${t};height:${t * h}px;transform:translateY(${(t - 1) * 4}px)` };
  }
</script>

<!-- svelte-ignore a11y_no_static_element_interactions -->
<div class="pane" {onkeydown}>
  <div class="top">
    <label class="search" class:off={!ready}>
      <Search size={13} />
      <input bind:value={ws.query} placeholder="Filter workspace" spellcheck="false" disabled={!ready} onkeydown={(e) => (e.stopPropagation(), e.key === 'Escape' && (ws.query = ''))} />
      {#if ws.query}<button onclick={() => (ws.query = '')} aria-label="Clear filter" transition:fade={{ duration: 140 }}><X size={12} /></button>{/if}
    </label>
    <button class="icon" onclick={doUndo} disabled={!place.undo.length} aria-label="Undo" title={place.undo.length ? `Undo ${place.undo.at(-1).label} (Ctrl+Z)` : 'Undo'}><Undo2 size={14} /></button>
    <button class="icon" onclick={doRedo} disabled={!place.redo.length} aria-label="Redo" title={place.redo.length ? `Redo ${place.redo.at(-1).label} (Ctrl+Y)` : 'Redo'}><Redo2 size={14} /></button>
    <button class="icon" onclick={(e) => menu(e, insertItems(sel ?? place.roots[0]), { anchor: e.currentTarget, align: 'right' })} disabled={!ready || live.on} aria-label="Insert object" title={sel ? `Insert into ${place.nodes[sel].name}` : 'Insert into Workspace'}><Plus size={15} /></button>
    <button class="icon" onclick={moreMenu} aria-label="More" title="More"><Ellipsis size={15} /></button>
  </div>

  <div class="sub">
    <span class="muted">{!ready ? (live.on ? 'Live game' : 'Sample place') : q ? `${matches} of ${count} match` : `${count} instances${live.on ? ' · live' : ''}`}</span>
    <span class="grow"></span>
    <div class="depth" class:off={!ready || q} title="Open every level down to this depth">
      <span>Depth</span>
      <button onclick={() => expandTo(Math.max(1, ws.depth - 1))} disabled={!ready || !!q || ws.depth <= 1} aria-label="Less depth"><Minus size={12} /></button>
      <b>{ws.depth}</b>
      <button onclick={() => expandTo(Math.min(maxDepth, ws.depth + 1))} disabled={!ready || !!q || ws.depth >= maxDepth} aria-label="More depth"><Plus size={12} /></button>
    </div>
  </div>

  {#if ws.note && ready && !live.on}
    <div class="note" transition:slide={{ duration: 180 }}>
      <span>{ws.note}</span>
      <button onclick={() => loadWorkspace()}>Connect</button>
      <button onclick={() => (ws.note = '')} aria-label="Dismiss"><X size={12} /></button>
    </div>
  {/if}
  <div class="content" bind:this={body}>
    {#if ws.status === 'empty'}
      <div class="empty" in:fade={{ duration: 220 }}>
        <span class="glyph"><FolderTree size={18} /></span>
        <p>Start a game to inspect its workspace</p>
        <small>Open a game in Veilblox and the live DataModel appears here; the sample place is available if you want to explore the editor.</small>
        <button onclick={() => loadWorkspace()}>Connect to the game</button>
        <button onclick={() => loadWorkspace({ live: false })}>Open the sample place</button>
      </div>
    {:else if ws.status === 'loading'}
      <div class="skeleton" in:fade={{ duration: 180 }} aria-busy="true" aria-label="Loading">
        {#each [[0, 62], [1, 44], [1, 52], [1, 70], [2, 40], [2, 58], [3, 48], [0, 50], [1, 66], [0, 74]] as [d, w], i}
          <span style:--d={d} style:width="{w}%" style:animation-delay="{i * 60}ms"></span>
        {/each}
      </div>
    {:else}
      <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
      <div class="tree" bind:this={treeEl} role="tree" aria-label="Explorer" tabindex="0" style:flex-basis="{ws.split * 100}%" in:fade={{ duration: 180 }}>
        {#each rows as r, pos (r.id)}
          {@const n = r.n}
          {@const Icon = iconOf(n.className)}
          {@const locked = isLocked(n.className)}
          <!-- svelte-ignore a11y_click_events_have_key_events -->
          <div
            class="row"
            class:active={sel === r.id}
            class:script={isScript(n.className)}
            class:service={CLASSES[n.className]?.service}
            class:drop={dropOn === r.id}
            class:dragged={dragging === r.id}
            style:--d={r.depth}
            data-id={r.id}
            role="treeitem"
            tabindex="-1"
            aria-level={r.depth + 1}
            aria-selected={sel === r.id}
            aria-expanded={n.children.length || n.kids ? isOpen(r.id) : undefined}
            draggable={!locked && ws.renaming !== r.id}
            ondragstart={(e) => ((dragging = r.id), (e.dataTransfer.effectAllowed = 'move'), e.dataTransfer.setData('text/plain', n.name))}
            ondragend={() => (dragging = dropOn = null)}
            ondragover={(e) => dragging && canMove(dragging, r.id) && (e.preventDefault(), (dropOn = r.id))}
            ondragleave={() => dropOn === r.id && (dropOn = null)}
            ondrop={(e) => drop(e, r.id)}
            onclick={() => select(r.id)}
            ondblclick={() => activate(r.id)}
            oncontextmenu={(e) => rowMenu(e, r.id)}
            in:row
            out:row
          >
            {#if n.children.length || n.kids}
              <button class="twisty" class:open={isOpen(r.id)} onclick={(e) => (e.stopPropagation(), toggle(r.id))} tabindex="-1" aria-label={isOpen(r.id) ? 'Collapse' : 'Expand'}><ChevronRight size={13} /></button>
            {:else}
              <span class="twisty"></span>
            {/if}
            <Icon size={14} />
            {#if ws.renaming === r.id}
              <input class="rename" use:focusIn value={n.name} onblur={(e) => commitRename(e, r.id)} onkeydown={(e) => renameKeys(e, r.id)} onclick={(e) => e.stopPropagation()} aria-label="Name" />
            {:else}
              <span class="name">{n.name}</span>
            {/if}
            <span class="cls">{n.className}</span>
            <button class="add" onclick={(e) => (e.stopPropagation(), select(r.id, { focus: false }), menu(e, insertItems(r.id), { anchor: e.currentTarget, align: 'right' }))} tabindex="-1" aria-label="Insert into {n.name}" title="Insert object"><Plus size={13} /></button>
          </div>
        {:else}
          <p class="hint" in:fade={{ duration: 160 }}>Nothing matches “{ws.query}”</p>
        {/each}
      </div>

      <div class="splitter" role="separator" aria-orientation="horizontal" aria-label="Resize Explorer and Properties" onpointerdown={split}></div>

      <Properties id={sel} />
    {/if}
  </div>
</div>

<style>
  .pane {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
  }
  .top {
    display: flex;
    gap: 2px;
    padding: 8px 8px 4px;
    flex: none;
  }
  .search {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 6px;
    height: 30px;
    margin-right: 2px;
    padding: 0 8px;
    border-radius: 8px;
    background: var(--surface2);
    color: var(--faint);
    transition: opacity var(--t-fast) var(--ease);
  }
  .search.off {
    opacity: 0.5;
  }
  .search input {
    flex: 1;
    min-width: 0;
    border: 0;
    outline: none;
    background: none;
    color: var(--text);
    font: inherit;
    font-size: 12.5px;
  }
  .search button {
    display: grid;
    color: var(--faint);
  }
  .icon {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 8px;
    color: var(--muted);
    flex: none;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease),
      opacity var(--t-fast) var(--ease);
  }
  .icon:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
  }
  .icon:disabled {
    opacity: 0.35;
    cursor: default;
  }
  .sub {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 28px;
    padding: 0 8px 0 14px;
    flex: none;
    font-size: 11.5px;
  }
  .muted {
    color: var(--faint);
  }
  .note {
    display: flex;
    align-items: center;
    gap: 8px;
    padding: 7px 10px;
    border-bottom: 1px solid var(--line);
    background: color-mix(in srgb, #f5c26b 8%, transparent);
    color: var(--muted);
    font-size: 11.5px;
    line-height: 1.35;
    flex: none;
  }
  .note span {
    flex: 1;
  }
  .note button {
    flex: none;
    height: 22px;
    padding: 0 8px;
    border-radius: 6px;
    color: var(--text);
  }
  .note button:hover {
    background: var(--hover);
  }
  .grow {
    flex: 1;
  }
  .depth {
    display: flex;
    align-items: center;
    gap: 2px;
    color: var(--faint);
    transition: opacity var(--t-fast) var(--ease);
  }
  .depth.off {
    opacity: 0.5;
  }
  .depth span {
    margin-right: 4px;
  }
  .depth b {
    min-width: 16px;
    text-align: center;
    color: var(--text);
    font-weight: 500;
    font-family: var(--mono);
    font-size: 11.5px;
  }
  .depth button {
    display: grid;
    place-items: center;
    width: 20px;
    height: 20px;
    border-radius: 6px;
    color: var(--muted);
  }
  .depth button:hover:not(:disabled) {
    background: var(--hover);
    color: var(--text);
  }
  .depth button:disabled {
    opacity: 0.4;
    cursor: default;
  }
  .content {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    border-top: 1px solid var(--line);
  }
  .tree {
    flex-grow: 0;
    flex-shrink: 0;
    min-height: 0;
    overflow: auto;
    padding: 6px;
    outline: none;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 26px;
    padding: 0 3px 0 calc(var(--d) * 14px + 2px);
    border-radius: 7px;
    overflow: hidden;
    color: var(--muted);
    font-size: 12.5px;
    white-space: nowrap;
    cursor: default;
    outline: none;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease),
      opacity var(--t-fast) var(--ease);
  }
  .row:hover {
    background: var(--hover);
  }
  .row.active {
    background: var(--surface2);
    color: var(--text);
  }
  .row.service .name {
    color: var(--text);
  }
  .row.drop {
    background: color-mix(in srgb, var(--accent) 14%, transparent);
    box-shadow: inset 0 0 0 1px var(--accent-ring);
  }
  .row.dragged {
    opacity: 0.45;
  }
  .tree:focus-visible .row.active,
  .tree:has(.row:focus-visible) .row.active {
    box-shadow: inset 0 0 0 1px var(--accent-ring);
  }
  .row > :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .row.script > :global(svg) {
    color: var(--accent);
  }
  .twisty {
    display: grid;
    place-items: center;
    width: 18px;
    height: 18px;
    flex: none;
    border-radius: 5px;
    color: var(--faint);
  }
  button.twisty:hover {
    background: var(--hover);
    color: var(--text);
  }
  .twisty :global(svg) {
    transition: transform var(--t) var(--glide);
  }
  .twisty.open :global(svg) {
    transform: rotate(90deg);
  }
  .name {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .rename {
    flex: 1;
    min-width: 0;
    height: 20px;
    padding: 0 5px;
    border-radius: 5px;
    border: 1px solid var(--accent-ring);
    background: var(--bg);
    color: var(--text);
    font: inherit;
    outline: none;
  }
  .cls {
    margin-left: auto;
    padding-left: 8px;
    color: var(--faint);
    font-size: 11px;
    opacity: 0;
    transition: opacity var(--t-fast) var(--ease);
  }
  .row.active .cls {
    opacity: 1;
  }
  .add {
    display: grid;
    place-items: center;
    width: 20px;
    height: 20px;
    margin-left: -24px;
    flex: none;
    border-radius: 6px;
    color: var(--muted);
    opacity: 0;
    transition:
      opacity var(--t-fast) var(--ease),
      background var(--t-fast) var(--ease);
  }
  .row:hover .add {
    opacity: 1;
    background: var(--surface2);
  }
  .row:hover .cls {
    opacity: 0;
  }
  .add:hover {
    color: var(--text);
    background: var(--raised) !important;
  }
  .row:not(:has(.cls)) .add,
  .row:has(.rename) .add {
    margin-left: auto;
  }
  .hint {
    margin: 8px 10px;
    color: var(--faint);
    font-size: 12px;
  }
  .splitter {
    position: relative;
    height: 1px;
    flex: none;
    background: var(--line);
    cursor: ns-resize;
  }
  .splitter::before {
    content: '';
    position: absolute;
    left: 0;
    right: 0;
    top: -4px;
    bottom: -4px;
  }
  .splitter::after {
    content: '';
    position: absolute;
    left: 0;
    right: 0;
    top: -1px;
    height: 2px;
    background: var(--accent);
    opacity: 0;
    transition: opacity var(--t-fast) var(--ease);
  }
  .splitter:hover::after,
  :global(body.wax-resizing-y) .splitter::after {
    opacity: 0.5;
  }
  .empty {
    flex: 1;
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 6px;
    padding: 24px;
    text-align: center;
  }
  .glyph {
    display: grid;
    place-items: center;
    width: 40px;
    height: 40px;
    margin-bottom: 4px;
    border-radius: 12px;
    border: 1px solid var(--line);
    background: var(--surface2);
    color: var(--muted);
  }
  .empty p {
    margin: 0;
    color: var(--text);
    font-size: 13px;
  }
  .empty small {
    max-width: 240px;
    color: var(--faint);
    font-size: 12px;
  }
  .empty button {
    margin-top: 8px;
    height: 28px;
    padding: 0 12px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--text);
    font-size: 12.5px;
    transition: background var(--t-fast) var(--ease);
  }
  .empty button:hover {
    background: var(--hover);
  }
  .skeleton {
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 14px 14px 0;
  }
  .skeleton span {
    height: 10px;
    margin-left: calc(var(--d) * 14px);
    max-width: calc(100% - var(--d) * 14px);
    border-radius: 99px;
    background: var(--surface2);
    animation: wax-pulse 1.1s ease-in-out infinite alternate;
  }
  @keyframes wax-pulse {
    to {
      opacity: 0.4;
    }
  }
  @media (prefers-reduced-motion: reduce) {
    .twisty :global(svg) {
      transition: none;
    }
  }
</style>
