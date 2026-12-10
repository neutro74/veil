
<script>
  // Veil WaX's Files pane: live in-session files (readfile/writefile) and the project library in one
  // folder-grouped list. Double-click/Enter/Edit opens a file; the More menu and right-click run the real
  // decompile/export/check actions.
  import { onMount } from 'svelte';
  import { cubicOut } from 'svelte/easing';
  import { fade } from 'svelte/transition';
  import { files as fs, loadFiles, loadSampleFiles, loadFileContent, clearFiles, openFile } from '../../../lib/wax/panes.svelte.js';
  import { lib, openTab as openLibraryTab, create, addFolder } from '../../../lib/wax/store.svelte.js';
  import { menu, notice, waxUi } from '../../../lib/wax/ui.svelte.js';
  import { reduced, slideIn, grow } from '../../../lib/wax/motion.js';
  import { check } from '../../../lib/wax/analyzer.js';
  import { decompileHex } from '../../../lib/wax/decompile.js';
  import { listScripts, readScriptHex } from '../../../lib/wax/scriptread.js';
  import { executorReady } from '../../../lib/wax/exec.js';
  import { push } from '../../../lib/wax/log.svelte.js';
  import Code from './Code.svelte';
  import { Search, X, RefreshCw, FolderOpen, Ellipsis, FileCode2, FileBraces, FileText, File, Files as FilesIcon, Copy, Eraser, Sparkles, SquarePen, Folder, ChevronRight, Braces, FileDown, ListChecks, TriangleAlert } from '@lucide/svelte';

  const ICONS = { luau: FileCode2, lua: FileCode2, json: FileBraces, txt: FileText };
  const ext = (name) => /\.([^.]+)$/.exec(name)?.[1].toLowerCase() ?? '';
  const bytes = (s) => new TextEncoder().encode(s).length;
  const size = (n) => (n < 1024 ? `${n} B` : `${(n / 1024).toFixed(1)} KB`);
  const base = (name) => String(name).split('/').at(-1);
  const folderOf = (name) => (name.includes('/') ? name.slice(0, name.indexOf('/')) : null);

  onMount(() => { if (fs.status === 'empty') loadFiles(); });

  const q = $derived(fs.query.trim().toLowerCase());
  const projectScripts = $derived((lib.data?.scripts ?? []).map((s) => ({ name: (s.folder ? s.folder + '/' : '') + s.name, content: s.code ?? '', modified: s.folder || 'project', kind: 'script', id: s.id })));
  const liveFiles = $derived((fs.items ?? []).map((f) => ({ ...f, kind: 'file' })));
  const list = $derived([...liveFiles, ...projectScripts].filter((f) => !q || f.name.toLowerCase().includes(q)));
  const sel = $derived(list.find((f) => f.name === fs.selected) ?? null);
  const visible = $derived.by(() => {
    const out = list.filter((f) => !folderOf(f.name)).map((f) => ({ key: f.kind + f.name, file: f, depth: 0 }));
    for (const d of [...new Set(list.map((f) => folderOf(f.name)).filter(Boolean))]) {
      const kids = list.filter((f) => folderOf(f.name) === d);
      out.push({ key: 'dir:' + d, folder: d, count: kids.length, depth: 0 });
      if (!fs.closed[d] || q) for (const f of kids) out.push({ key: f.kind + f.name, file: f, depth: 1 });
    }
    return out;
  });
  const navigable = $derived(visible.filter((v) => v.file).map((v) => v.file));

  const unavailable = () => notice('There is no system folder dialog for the in-session filesystem.');

  let listEl = $state();
  function openItem(f) {
    if (!f) return;
    if (f.kind === 'script') {
      openLibraryTab(f.id);
      waxUi.focusEditor?.();
    } else {
      openFile(f.name).then(() => waxUi.focusEditor?.(), () => {});
    }
  }
  function select(name) {
    fs.selected = name;
    const f = list.find((x) => x.name === name);
    if (f && f.kind === 'file' && f.loaded === false) loadFileContent(name).catch(() => {});
    listEl?.focus({ preventScroll: true });
    queueMicrotask(() => listEl?.querySelector(`[data-name="${CSS.escape(name)}"]`)?.scrollIntoView({ block: 'nearest' }));
  }
  function onkeydown(e) {
    const items = navigable;
    if (!items.length) return;
    const at = items.findIndex((f) => f.name === fs.selected);
    if (e.key === 'ArrowDown' || e.key === 'ArrowUp') {
      e.preventDefault();
      select(items[Math.max(0, Math.min(items.length - 1, at + (e.key === 'ArrowDown' ? 1 : -1)))]?.name ?? items[0].name);
    } else if (e.key === 'Home' || e.key === 'End') {
      e.preventDefault();
      select((e.key === 'Home' ? items[0] : items.at(-1)).name);
    } else if (e.key === 'Enter' && at >= 0) {
      e.preventDefault();
      openItem(items[at]);
    }
  }

  let stagger = $state(true);
  $effect(() => {
    if (fs.status !== 'ready') return void (stagger = true);
    const t = setTimeout(() => (stagger = false), 600);
    return () => clearTimeout(t);
  });
  function row(node, { delay = 0 } = {}) {
    if (reduced()) return { duration: 140, css: (t) => `opacity:${t}` };
    const h = parseFloat(getComputedStyle(node).height);
    return { delay, duration: 220, easing: cubicOut, css: (t) => `opacity:${t};height:${t * h}px;transform:translateY(${(t - 1) * 4}px)` };
  }

  let decompiling = $state(false);
  async function decompileAll() {
    if (decompiling) return;
    if (!executorReady()) return notice('Start a game in Veilblox to decompile its scripts.', { tone: 'bad' });
    decompiling = true;
    push('Decompiling live scripts…', 'info', 'wax');
    let ok = 0;
    let fail = 0;
    try {
      const text = await listScripts('');
      const paths = String(text || '')
        .split('\n')
        .map((l) => /^(.*) \[[^\]]+\]\s*$/.exec(l.trim())?.[1])
        .filter(Boolean);
      if (!paths.length) return notice('No client scripts found');
      addFolder('Decompiled');
      const todo = paths.slice(0, 200);
      if (paths.length > todo.length) push(`  (only the first ${todo.length} of ${paths.length} scripts)`, 'warn', 'wax');
      fs.busy = { label: 'Decompiling', done: 0, total: todo.length };
      for (const path of todo) {
        try {
          const code = await decompileHex(await readScriptHex(path));
          create({ name: `${path} (decompiled)`, code, folder: 'Decompiled', open: false });
          ok++;
          push(`  ${path}`, 'info', 'wax');
        } catch (e) {
          fail++;
          push(`  ${path}: ${e?.message || e}`, 'warn', 'wax');
        }
        fs.busy = { label: 'Decompiling', done: ok + fail, total: todo.length };
      }
      push(`Decompiled ${ok} script${ok === 1 ? '' : 's'}${fail ? `, ${fail} failed` : ''}.`, 'info', 'wax');
      notice(`Decompiled ${ok} script${ok === 1 ? '' : 's'}${fail ? ` (${fail} failed)` : ''}`);
    } catch (e) {
      notice('Decompile failed: ' + (e?.message || e), { tone: 'bad' });
    } finally {
      decompiling = false;
      fs.busy = null;
    }
  }

  function exportProject() {
    const scripts = lib.data.scripts;
    if (!scripts.length) return notice('The project is empty', { tone: 'bad' });
    const body = scripts
      .map((s) => `## ${s.folder ? `${s.folder} / ` : ''}${s.name}\n\n\`\`\`lua\n${s.code}\n\`\`\``)
      .join('\n\n');
    const blob = new Blob([`# Veil WaX project\n\n${body}\n`], { type: 'text/markdown' });
    const a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = 'wax-project.md';
    a.click();
    URL.revokeObjectURL(a.href);
    notice(`Exported ${scripts.length} script${scripts.length === 1 ? '' : 's'} as Markdown`);
  }

  let checking = $state(false);
  async function checkProject() {
    if (checking) return;
    checking = true;
    const scripts = [...lib.data.scripts];
    let problems = 0;
    const details = [];
    push(`Project check: checking ${scripts.length} script${scripts.length === 1 ? '' : 's'}…`, 'info', 'wax');
    try {
      fs.busy = { label: 'Checking', done: 0, total: scripts.length };
      for (const s of scripts) {
        let found = [];
        try {
          found = await check(s.code ?? '', true);
        } catch (e) {
          push(`— ${s.name}: check failed (${e?.message || e})`, 'warn', 'wax');
          fs.busy.done++;
          continue;
        }
        if (found.length) {
          problems += found.length;
          for (const d of found) details.push({ file: s.name, line: (d.from?.[0] ?? 0) + 1, message: d.message || 'problem' });
          push(`— ${s.name}${s.folder ? ` [${s.folder}]` : ''}: ${found.length} problem${found.length === 1 ? '' : 's'}`, 'error', 'wax');
        }
        fs.busy.done++;
      }
      fs.problems = details;
      push(`Project check done: ${scripts.length} script${scripts.length === 1 ? '' : 's'}, ${problems} problem${problems === 1 ? '' : 's'}.`, problems ? 'warn' : 'info', 'wax');
      notice(problems ? `${problems} problem${problems === 1 ? '' : 's'} in ${scripts.length} script${scripts.length === 1 ? '' : 's'}` : `Checked ${scripts.length} script${scripts.length === 1 ? '' : 's'}: clean`, { tone: problems ? 'bad' : undefined });
    } finally {
      checking = false;
      fs.busy = null;
    }
  }

  const projectItems = () => [
    { label: decompiling ? 'Decompiling live scripts…' : 'Decompile live scripts', icon: Braces, action: decompileAll },
    { label: 'Export project as Markdown', icon: FileDown, action: exportProject },
    { label: 'Check project', icon: ListChecks, action: checkProject },
  ];
  function moreMenu(e) {
    menu(e, [
      ...projectItems(),
      { sep: true },
      { label: 'Refresh live files', icon: RefreshCw, action: () => loadFiles() },
      { label: 'Show sample files', icon: Sparkles, action: loadSampleFiles },
      ...(fs.items.length ? [{ label: 'Clear live files', icon: Eraser, danger: true, action: clearFiles }] : []),
    ], { anchor: e.currentTarget, align: 'right' });
  }
  function fileMenu(e, f) {
    select(f.name);
    menu(e, [
      { label: 'Open in editor', icon: SquarePen, hint: 'Enter', action: () => openItem(f) },
      { label: 'Copy contents', icon: Copy, action: () => copy(f) },
      { sep: true },
      ...projectItems(),
    ], { anchor: e.currentTarget, align: 'right' });
  }
  function problemsMenu(e) {
    menu(e, (fs.problems ?? []).map((p) => ({ label: `${base(p.file)}:${p.line}  ${p.message}`, icon: TriangleAlert, action: () => { const sc = lib.data.scripts.find((x) => x.name === p.file); if (sc) openLibraryTab(sc.id); } })), { anchor: e.currentTarget, align: 'left' });
  }
  async function copy(f = sel) {
    if (!f) return;
    try {
      await navigator.clipboard.writeText(f.content ?? '');
      notice(`Copied ${base(f.name)}`);
    } catch {
      notice("Couldn't copy to the clipboard", { tone: 'bad' });
    }
  }
</script>


<div class="pane">
  <div class="top">
    <label class="search" class:off={!list.length}>
      <Search size={13} />
      <input bind:value={fs.query} placeholder="Filter files" spellcheck="false" onkeydown={(e) => e.key === 'Escape' && ((fs.query = ''), e.stopPropagation())} />
      {#if fs.query}<button onclick={() => (fs.query = '')} aria-label="Clear filter" transition:grow={{ duration: 180 }}><X size={12} /></button>{/if}
    </label>
    <button class="icon" onclick={() => loadFiles()} aria-label="Refresh" title="Refresh live files"><RefreshCw size={14} /></button>
    <button class="icon" onclick={unavailable} aria-label="Open folder" title="Open folder"><FolderOpen size={15} /></button>
    <button class="icon" onclick={moreMenu} aria-label="More" title="More"><Ellipsis size={15} /></button>
  </div>

  <div class="sub">
    {#if fs.busy}
      <div class="progress" in:fade={{ duration: 160 }} role="progressbar" aria-label={fs.busy.label} aria-valuemin="0" aria-valuemax={fs.busy.total} aria-valuenow={fs.busy.done}>
        <span>{fs.busy.label}… {fs.busy.done}/{fs.busy.total}</span>
        <span class="bar"><i style:width="{(fs.busy.done / fs.busy.total) * 100}%"></i></span>
      </div>
    {:else}
      <span class="muted" in:fade={{ duration: 160 }}>{projectScripts.length ? `${projectScripts.length} project · ` : ''}{fs.items.length ? `${fs.items.length} ${fs.live ? 'live' : 'sample'}` : 'no live files'}{q ? ` · ${list.length} match` : ''}</span>
      <span class="grow"></span>
      {#if fs.problems}
        <button class="badge" class:clean={!fs.problems.length} onclick={(e) => fs.problems.length && problemsMenu(e)} title={fs.problems.length ? 'Show problems' : 'The last check found nothing'} transition:grow={{ duration: 220 }}>
          <TriangleAlert size={11} />
          {fs.problems.length ? `${fs.problems.length} problem${fs.problems.length === 1 ? '' : 's'}` : 'No problems'}
        </button>
      {/if}
    {/if}
  </div>

  <div class="content">
    {#if fs.status === 'loading'}
      <div class="skeleton" in:fade={{ duration: 180 }} aria-busy="true" aria-label="Loading">
        {#each [58, 46, 64, 52, 40, 60] as w, i}
          <span style:width="{w}%" style:animation-delay="{i * 60}ms"></span>
        {/each}
      </div>
    {:else if !list.length}
      <div class="empty" in:fade={{ duration: 220 }}>
        <span class="glyph"><FilesIcon size={18} /></span>
        <p>No files yet</p>
        <small>Files scripts create in the running game appear here.</small>
        <button onclick={loadSampleFiles}>Show sample files</button>
      </div>
    {:else}
      <!-- svelte-ignore a11y_no_noninteractive_tabindex -->
      <div class="list" bind:this={listEl} role="listbox" aria-label="Files" tabindex="0" {onkeydown} in:fade={{ duration: 180 }}>
        {#each visible as v, pos (v.key)}
          {#if v.folder}
            <!-- svelte-ignore a11y_click_events_have_key_events -->
            <div class="row folder" role="option" tabindex="-1" aria-selected="false" aria-label="{v.folder} folder, {fs.closed[v.folder] && !q ? 'closed' : 'open'}" onclick={() => (fs.closed[v.folder] = !fs.closed[v.folder])} onmousedown={(e) => e.preventDefault()} in:row|global={{ delay: stagger ? Math.min(pos, 16) * 22 : 0 }} out:row>
              <span class="twisty" class:open={!fs.closed[v.folder] || !!q}><ChevronRight size={13} /></span>
              <Folder size={14} />
              <span class="name">{v.folder}</span>
              <span class="meta">{v.count}</span>
            </div>
          {:else}
            {@const f = v.file}
            {@const Icon = ICONS[ext(f.name)] ?? File}
            <!-- svelte-ignore a11y_click_events_have_key_events -->
            <div
              class="row"
              class:active={fs.selected === f.name}
              style:--d={v.depth}
              data-name={f.name}
              role="option"
              tabindex="-1"
              onmousedown={(e) => e.preventDefault()}
              aria-selected={fs.selected === f.name}
              onclick={() => select(f.name)}
              ondblclick={() => openItem(f)}
              oncontextmenu={(e) => fileMenu(e, f)}
              in:row|global={{ delay: stagger ? Math.min(pos, 16) * 22 : 0 }}
              out:row
            >
              <Icon size={14} />
              <span class="name" title={f.name}>{base(f.name)}</span>
              <span class="meta">{size(bytes(f.content))}</span>
              <span class="meta when">{f.modified}</span>
            </div>
          {/if}
        {:else}
          <p class="hint" in:fade={{ duration: 160 }}>No files match “{fs.query}”</p>
        {/each}
      </div>

      {#if sel}
        <section class="preview" transition:slideIn={{ duration: 320 }}>
          <header>
            <div class="what">
              <b title={sel.name}>{base(sel.name)}</b>
              <span class="chip">{size(bytes(sel.content))}</span>
            </div>
            <button class="edit" onclick={() => openItem(sel)} title="Open in the editor (Enter)"><SquarePen size={12} /> Edit</button>
            <button class="icon sm" onclick={() => copy()} aria-label="Copy contents" title="Copy contents"><Copy size={13} /></button>
            <button class="icon sm" onclick={() => (fs.selected = null)} aria-label="Close preview" title="Close"><X size={13} /></button>
          </header>
          {#key sel.name}
            {#if sel.kind === 'file' && sel.loaded === false}
              <div class="code loading" in:fade={{ duration: 180 }}>Loading {sel.name}…</div>
            {:else}
              <div class="code" in:fade={{ duration: 180 }}><Code code={sel.content} /></div>
            {/if}
          {/key}
          <div class="ro">Preview · {sel.content.split('\n').length - 1} lines · modified {sel.modified}</div>
        </section>
      {/if}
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
    gap: 4px;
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
      color var(--t-fast) var(--ease);
  }
  .icon.sm {
    width: 24px;
    height: 24px;
    border-radius: 7px;
    color: var(--faint);
  }
  .icon:hover {
    background: var(--hover);
    color: var(--text);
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
  .grow {
    flex: 1;
  }
  .content {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    border-top: 1px solid var(--line);
  }
  .list {
    flex: 1;
    min-height: 0;
    overflow: auto;
    padding: 6px;
    outline: none;
  }
  .row {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 28px;
    padding: 0 10px;
    border-radius: 7px;
    overflow: hidden;
    color: var(--muted);
    font-size: 12.5px;
    white-space: nowrap;
    cursor: default;
    outline: none;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .row:hover {
    background: var(--hover);
  }
  .row[style*='--d'] {
    padding-left: calc(10px + var(--d) * 18px);
  }
  .folder {
    color: var(--text);
  }
  .twisty {
    display: grid;
    place-items: center;
    width: 14px;
    margin: 0 -4px 0 -4px;
    color: var(--faint);
  }
  .twisty :global(svg) {
    transition: transform var(--t) var(--glide);
  }
  .twisty.open :global(svg) {
    transform: rotate(90deg);
  }
  .progress {
    flex: 1;
    display: flex;
    align-items: center;
    gap: 10px;
    color: var(--muted);
  }
  .progress span:first-child {
    white-space: nowrap;
    font-variant-numeric: tabular-nums;
  }
  .progress .bar {
    flex: 1;
    height: 3px;
    border-radius: 99px;
    background: var(--surface2);
    overflow: hidden;
  }
  .progress .bar i {
    display: block;
    height: 100%;
    border-radius: inherit;
    background: var(--accent);
    transition: width 200ms var(--ease);
  }
  .badge {
    display: flex;
    align-items: center;
    gap: 4px;
    height: 20px;
    padding: 0 7px;
    border-radius: 99px;
    border: 1px solid color-mix(in srgb, #ffb86b 35%, transparent);
    color: #ffb86b;
    font-size: 11px;
    white-space: nowrap;
    transition: background var(--t-fast) var(--ease);
  }
  .badge:hover {
    background: color-mix(in srgb, #ffb86b 10%, transparent);
  }
  .badge.clean {
    border-color: color-mix(in srgb, #5fd38d 35%, transparent);
    color: #5fd38d;
    cursor: default;
  }
  .row.active {
    background: var(--surface2);
    color: var(--text);
  }
  .list:focus-visible .row.active {
    box-shadow: inset 0 0 0 1px var(--accent-ring);
  }
  .row > :global(svg) {
    flex: none;
    color: var(--faint);
  }
  .name {
    flex: 1;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .meta {
    flex: none;
    color: var(--faint);
    font-size: 11px;
    font-variant-numeric: tabular-nums;
  }
  .when {
    min-width: 58px;
    text-align: right;
  }
  .hint {
    margin: 8px 10px;
    color: var(--faint);
    font-size: 12px;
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
    gap: 14px;
    padding: 16px 16px 0;
  }
  .skeleton span {
    height: 10px;
    border-radius: 99px;
    background: var(--surface2);
    animation: wax-pulse 1.1s ease-in-out infinite alternate;
  }
  @keyframes wax-pulse {
    to {
      opacity: 0.4;
    }
  }
  .preview {
    flex: none;
    height: 52%;
    min-height: 140px;
    display: flex;
    flex-direction: column;
    border-top: 1px solid var(--line);
    background: var(--surface);
  }
  .preview header {
    display: flex;
    align-items: center;
    gap: 2px;
    height: 36px;
    padding: 0 6px 0 12px;
    flex: none;
  }
  .what {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 8px;
  }
  .what b {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-weight: 600;
    font-size: 12.5px;
  }
  .edit {
    display: flex;
    align-items: center;
    gap: 5px;
    height: 24px;
    margin-right: 4px;
    padding: 0 10px;
    border-radius: 99px;
    background: var(--text);
    color: var(--bg);
    font-size: 12px;
    font-weight: 500;
    flex: none;
  }
  .chip {
    flex: none;
    padding: 1px 7px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--muted);
    font-size: 11px;
  }
  .code {
    flex: 1;
    min-height: 0;
    overflow: auto;
    border-top: 1px solid var(--line);
    background: var(--bg);
  }
  .ro {
    flex: none;
    padding: 5px 12px;
    border-top: 1px solid var(--line);
    color: var(--faint);
    font-size: 11px;
  }
  @media (prefers-reduced-motion: reduce) {
    .twisty :global(svg),
    .progress .bar i {
      transition: none;
    }
  }
</style>
