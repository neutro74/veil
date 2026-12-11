<script>
  // Veil WaX's script library: every saved script, in folders, searchable. Click opens a script in a tab;
  // drag one onto a folder to move it; drop .lua/.luau/.txt files here to import them.
  import { slide } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { lib, create, openTab, remove, duplicate, rename, addFolder, renameFolder, removeFolder } from '../../../lib/wax/store.svelte.js';
  import { menu, notice } from '../../../lib/wax/ui.svelte.js';
  import { ChevronRight, Plus, Search, Folder, FolderOpen, FileCode2, Star, MoreHorizontal, FolderPlus, Upload, Download, Sparkles, Pencil, Copy, Trash2, FolderInput, X } from '@lucide/svelte';

  let { onwrite } = $props();

  let query = $state('');
  let open = $state({});
  let renaming = $state(null); // { kind: 'script'|'folder', id }
  let dragging = $state(null);
  let dropOn = $state(null);
  let fileDrop = $state(false);
  let picker = $state();

  const scripts = $derived(lib.data.scripts);
  const q = $derived(query.trim().toLowerCase());
  const matches = (s) => !q || s.name.toLowerCase().includes(q) || s.code.toLowerCase().includes(q);
  const sorted = (list) => [...list].sort((a, b) => a.name.localeCompare(b.name, undefined, { numeric: true }));
  const starred = $derived(sorted(scripts.filter((s) => s.starred && matches(s))));
  const loose = $derived(sorted(scripts.filter((s) => !s.folder && matches(s))));
  // Folders are paths ("Veil Menu/modules/render"); shown as a tree. A folder whose parent isn't in the list
  // (left behind by an older delete) shows at the top level.
  const parentOf = (f) => (f.includes('/') ? f.slice(0, f.lastIndexOf('/')) : '');
  const leaf = (f) => f.slice(f.lastIndexOf('/') + 1);
  const tree = $derived.by(() => {
    const all = [...lib.data.folders].sort((a, b) => leaf(a).localeCompare(leaf(b), undefined, { numeric: true }));
    const nodes = new Map(all.map((f) => [f, { name: f, label: leaf(f), children: [], scripts: sorted(scripts.filter((s) => s.folder === f && matches(s))), hits: 0 }]));
    const roots = [];
    for (const f of all) {
      const parent = nodes.get(parentOf(f));
      (parent ? parent.children : roots).push(nodes.get(f));
    }
    // How many matching scripts each subtree holds (search hides empty branches).
    const count = (n) => (n.hits = n.scripts.length + n.children.reduce((sum, c) => sum + count(c), 0));
    roots.forEach(count);
    return roots;
  });
  const folders = $derived(tree.filter((f) => !q || f.hits));

  function exportOne(s) {
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([s.code], { type: 'text/plain' }));
    a.download = s.name.replace(/[\\/:*?"<>|]/g, '_') + '.luau';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  async function exportAll() {
    const { zipSync, strToU8 } = await import('fflate');
    const files = {};
    for (const s of scripts) {
      let path = (s.folder ? s.folder.replace(/[\\/:*?"<>|]/g, '_') + '/' : '') + s.name.replace(/[\\/:*?"<>|]/g, '_');
      let n = 2;
      while (files[path + '.luau']) path = path.replace(/ \(\d+\)$/, '') + ` (${n++})`;
      files[path + '.luau'] = strToU8(s.code);
    }
    const a = document.createElement('a');
    a.href = URL.createObjectURL(new Blob([zipSync(files)], { type: 'application/zip' }));
    a.download = 'Veil WaX scripts.zip';
    a.click();
    setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  }

  async function importFiles(list, folder = '') {
    let n = 0;
    for (const f of list) {
      if (!/\.(lua|luau|txt)$/i.test(f.name) || f.size > 2_000_000) continue;
      create({ name: f.name.replace(/\.(lua|luau|txt)$/i, ''), code: await f.text(), folder, open: n === 0 });
      n++;
    }
    notice(n ? `Imported ${n} script${n === 1 ? '' : 's'}` : 'Only .lua, .luau and .txt files can be imported');
  }

  function newFolder() {
    let name = 'New folder';
    for (let n = 2; lib.data.folders.includes(name); n++) name = `New folder ${n}`;
    addFolder(name);
    renaming = { kind: 'folder', id: name };
  }

  function scriptMenu(e, s, anchor) {
    menu(
      e,
      [
        { label: 'Open', icon: FileCode2, action: () => openTab(s.id) },
        { label: 'Rename', icon: Pencil, action: () => (renaming = { kind: 'script', id: s.id }) },
        { label: s.starred ? 'Unstar' : 'Star', icon: Star, action: () => (s.starred = !s.starred) },
        { label: 'Duplicate', icon: Copy, action: () => duplicate(s.id) },
        {
          label: 'Move to',
          icon: FolderInput,
          items: [{ label: 'No folder', checked: !s.folder, action: () => (s.folder = '') }, ...lib.data.folders.map((f) => ({ label: f, checked: s.folder === f, action: () => (s.folder = f) }))],
        },
        { label: 'Export', icon: Download, action: () => exportOne(s) },
        { sep: true },
        {
          label: 'Delete',
          icon: Trash2,
          danger: true,
          action: () => {
            const gone = remove(s.id);
            notice(`Deleted ${gone.name}`);
          },
        },
      ],
      anchor ? { anchor, align: 'right' } : {},
    );
  }

  function folderMenu(e, f, anchor) {
    menu(
      e,
      [
        { label: 'New script here', icon: Plus, action: () => ((open[f] = true), create({ folder: f })) },
        { label: 'Rename', icon: Pencil, action: () => (renaming = { kind: 'folder', id: f }) },
        { sep: true },
        { label: 'Delete folder', icon: Trash2, danger: true, hint: 'keeps scripts', action: () => removeFolder(f) },
      ],
      anchor ? { anchor, align: 'right' } : {},
    );
  }

  function addMenu(e) {
    menu(
      e,
      [
        { label: 'New script', icon: Plus, action: () => create() },
        { label: 'Write with AI…', icon: Sparkles, action: () => onwrite?.() },
        { label: 'New folder', icon: FolderPlus, action: newFolder },
        { sep: true },
        { label: 'Import files…', icon: Upload, action: () => picker.click() },
        { label: 'Export all (.zip)', icon: Download, action: exportAll },
      ],
      { anchor: e.currentTarget, align: 'right' },
    );
  }

  function commitRename(e) {
    const v = e.currentTarget.value;
    if (renaming?.kind === 'script') rename(renaming.id, v);
    else if (renaming?.kind === 'folder') {
      // The field edits the folder's own name; its place in the tree stays.
      const was = renaming.id;
      const name = v.trim().replace(/\//g, '-');
      const to = (parentOf(was) ? parentOf(was) + '/' : '') + name;
      if (name && to !== was) {
        renameFolder(was, to);
        for (const key of Object.keys(open)) if (key === was || key.startsWith(was + '/')) open[to + key.slice(was.length)] = open[key];
      }
    }
    renaming = null;
  }
  const renameKeys = (e) => (e.key === 'Enter' || e.key === 'Escape') && (e.stopPropagation(), e.key === 'Escape' && (renaming = null), e.currentTarget.blur());

  function drop(e, folder) {
    e.preventDefault();
    dropOn = null;
    fileDrop = false;
    if (e.dataTransfer.files.length) return importFiles(e.dataTransfer.files, folder ?? '');
    const s = scripts.find((x) => x.id === dragging);
    if (s && folder !== undefined) s.folder = folder;
    dragging = null;
  }
</script>

{#snippet folderNode(f)}
  <div
    class="folder"
    class:drop={dropOn === f.name}
    ondragover={(e) => (e.preventDefault(), e.stopPropagation(), (dropOn = f.name))}
    ondragleave={() => dropOn === f.name && (dropOn = null)}
    ondrop={(e) => (e.stopPropagation(), drop(e, f.name))}
    oncontextmenu={(e) => (e.stopPropagation(), folderMenu(e, f.name))}
    role="group"
  >
    {#if renaming?.kind === 'folder' && renaming.id === f.name}
      <div class="row"><Folder size={14} /><!-- svelte-ignore a11y_autofocus --><input autofocus value={f.label} onblur={commitRename} onkeydown={renameKeys} onfocus={(e) => e.currentTarget.select()} /></div>
    {:else}
      <div class="row">
        <button class="name" onclick={() => (open[f.name] = !open[f.name])} ondblclick={() => (renaming = { kind: 'folder', id: f.name })} title={f.name}>
          <span class="chev" class:down={open[f.name] || q}><ChevronRight size={12} /></span>
          {#if open[f.name] || q}<FolderOpen size={14} />{:else}<Folder size={14} />{/if}
          <span>{f.label}</span>
          <span class="count">{f.hits}</span>
        </button>
        <button class="more" onclick={(e) => folderMenu(e, f.name, e.currentTarget)} aria-label="More"><MoreHorizontal size={14} /></button>
      </div>
    {/if}
    {#if open[f.name] || q}
      <div class="inner" transition:slide={{ duration: 200, easing: cubicOut }}>
        {#each f.children.filter((c) => !q || c.hits) as c (c.name)}{@render folderNode(c)}{/each}
        {#each f.scripts as s (s.id)}{@render row(s)}{/each}
        {#if !f.scripts.length && !f.children.length}<p class="hint">Drag scripts here</p>{/if}
      </div>
    {/if}
  </div>
{/snippet}

{#snippet row(s)}
  <div
    class="row"
    class:active={s.id === lib.data.current}
    class:open={lib.data.tabs.includes(s.id)}
    draggable={renaming?.id !== s.id}
    ondragstart={(e) => ((dragging = s.id), (e.dataTransfer.effectAllowed = 'move'))}
    ondragend={() => ((dragging = null), (dropOn = null))}
    oncontextmenu={(e) => scriptMenu(e, s)}
    role="listitem"
  >
    {#if renaming?.kind === 'script' && renaming.id === s.id}
      <FileCode2 size={14} />
      <!-- svelte-ignore a11y_autofocus -->
      <input autofocus value={s.name} onblur={commitRename} onkeydown={renameKeys} onfocus={(e) => e.currentTarget.select()} />
    {:else}
      <button class="name" onclick={() => openTab(s.id)} ondblclick={() => (renaming = { kind: 'script', id: s.id })} title={s.name}>
        <FileCode2 size={14} />
        <span>{s.name}</span>
      </button>
      <button class="star" class:on={s.starred} onclick={() => (s.starred = !s.starred)} aria-label={s.starred ? 'Unstar' : 'Star'}><Star size={12} fill={s.starred ? 'currentColor' : 'none'} /></button>
      <button class="more" onclick={(e) => scriptMenu(e, s, e.currentTarget)} aria-label="More"><MoreHorizontal size={14} /></button>
    {/if}
  </div>
{/snippet}

<aside
  class="lib"
  class:filedrop={fileDrop}
  ondragover={(e) => {
    e.preventDefault();
    if (e.dataTransfer.types.includes('Files')) fileDrop = true;
  }}
  ondragleave={(e) => !e.currentTarget.contains(e.relatedTarget) && (fileDrop = false)}
  ondrop={(e) => drop(e, dropOn === null ? (dragging ? '' : undefined) : dropOn)}
>
  <div class="top">
    <label class="search">
      <Search size={13} />
      <input bind:value={query} placeholder="Search scripts" spellcheck="false" />
      {#if query}<button onclick={() => (query = '')} aria-label="Clear"><X size={12} /></button>{/if}
    </label>
    <button class="add" onclick={addMenu} aria-label="Add"><Plus size={15} /></button>
  </div>

  <div class="list" role="list">
    {#if starred.length}
      <div class="label">Starred</div>
      {#each starred as s (s.id)}{@render row(s)}{/each}
      <div class="label">All scripts</div>
    {/if}
    {#each folders as f (f.name)}{@render folderNode(f)}{/each}
    <div class="loose" class:drop={dropOn === ''} ondragover={(e) => (e.preventDefault(), (dropOn = ''))} role="group">
      {#each loose as s (s.id)}{@render row(s)}{/each}
    </div>
    {#if q && !starred.length && !loose.length && !folders.length}<p class="hint">No scripts match “{query}”</p>{/if}
  </div>

  <input bind:this={picker} type="file" accept=".lua,.luau,.txt" multiple hidden onchange={(e) => (importFiles(e.currentTarget.files), (e.currentTarget.value = ''))} />
</aside>

<style>
  .lib {
    width: 220px;
    flex: none;
    display: flex;
    flex-direction: column;
    min-height: 0;
    border-right: 1px solid var(--line);
    transition: background var(--t-fast);
  }
  .lib.filedrop {
    background: color-mix(in srgb, var(--accent) 8%, transparent);
  }
  .top {
    display: flex;
    gap: 4px;
    padding: 8px 8px 6px;
    flex: none;
  }
  .search {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 6px;
    height: 30px;
    padding: 0 8px;
    border-radius: 8px;
    background: var(--surface2);
    color: var(--faint);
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
  .add {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 8px;
    color: var(--muted);
    flex: none;
  }
  .add:hover {
    background: var(--hover);
    color: var(--text);
  }
  .list {
    flex: 1;
    min-height: 0;
    overflow-y: auto;
    padding: 0 6px 10px;
  }
  .label {
    padding: 10px 8px 4px;
    color: var(--faint);
    font-size: 11px;
    font-weight: 500;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 2px;
    height: 28px;
    padding: 0 2px 0 0;
    border-radius: 7px;
    color: var(--muted);
    font-size: 12.5px;
  }
  .row > :global(svg) {
    margin: 0 6px 0 8px;
    flex: none;
  }
  .row:hover {
    background: var(--hover);
  }
  .row.active {
    background: var(--surface2);
    color: var(--text);
  }
  .row.open .name span:not(.count) {
    color: var(--text);
  }
  .name {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 7px;
    height: 100%;
    padding-left: 8px;
    color: inherit;
    text-align: left;
  }
  .name span {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .name :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .count {
    margin-left: auto;
    color: var(--faint);
    font-size: 11px;
  }
  .row input {
    flex: 1;
    min-width: 0;
    height: 22px;
    margin-right: 4px;
    padding: 0 5px;
    border-radius: 5px;
    border: 1px solid var(--line);
    background: var(--bg);
    color: var(--text);
    font: inherit;
  }
  .star,
  .more {
    display: grid;
    place-items: center;
    width: 22px;
    height: 22px;
    border-radius: 5px;
    color: var(--faint);
    opacity: 0;
    flex: none;
  }
  .star.on {
    opacity: 1;
    color: #f5c451;
  }
  .row:hover .star,
  .row:hover .more {
    opacity: 1;
  }
  .star:hover,
  .more:hover {
    background: var(--hover);
    color: var(--text);
  }
  .inner {
    padding-left: 10px;
    margin-left: 7px;
    border-left: 1px solid var(--line);
  }
  .chev {
    display: inline-flex;
    flex: none;
    color: var(--faint);
    transition: transform var(--t) var(--ease);
  }
  .chev.down {
    transform: rotate(90deg);
  }
  .folder.drop,
  .loose.drop {
    border-radius: 8px;
    background: color-mix(in srgb, var(--accent) 10%, transparent);
  }
  .loose {
    min-height: 24px;
  }
  .hint {
    margin: 4px 10px;
    color: var(--faint);
    font-size: 12px;
  }
</style>
