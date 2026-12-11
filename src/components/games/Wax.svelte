<script>
  // Veil WaX (Beta): a Luau script editor shown over a Veilblox game when it is turned on in Veilblox's Settings.
  // Script library, tabs, Luau's own type checker and completions, StyLua, and the assistant built into the
  // editor (Ctrl+K, inline suggestions, fixes, the chat), plus the Workspace/Properties inspector and Output.
  // Run compiles the script and sends the envelope to the running player (Veilblox's executor bridge).
  import { onMount } from 'svelte';
  import { fly, fade, slide } from 'svelte/transition';
  import { cubicOut } from 'svelte/easing';
  import { flip } from 'svelte/animate';
  import { lib, prefs, byId, create, openTab, closeTab, moveTab, keyLabel } from '../../lib/wax/store.svelte.js';
  import { waxUi, notice } from '../../lib/wax/ui.svelte.js';
  import { push, tally, compact } from '../../lib/wax/log.svelte.js';
  import { column, flyIn, grow, columnIn } from '../../lib/wax/motion.js';
  import { workspace as ws, reveal } from '../../lib/wax/panes.svelte.js';
  import { iconOf } from '../../lib/wax/classes.js';
  import * as analyzer from '../../lib/wax/analyzer.js';
  import { edit, write } from '../../lib/wax/ai.js';
  import { preload, refreshGameContext } from '../../lib/wax/context.js';
  import { executorReady, runScript, waxRequest } from '../../lib/wax/exec.js';
  import { needsBundle, bundleSource, graph } from '../../lib/wax/bundle.js';
  import { hooks as hk } from '../../lib/wax/tools.svelte.js';
  import Editor from './wax/Editor.svelte';
  import Library from './wax/Library.svelte';
  import Chat from './wax/Chat.svelte';
  import Settings from './wax/Settings.svelte';
  import InlineAsk from './wax/InlineAsk.svelte';
  import Menu from './wax/Menu.svelte';
  import Code from './wax/Code.svelte';
  import Console from './wax/Console.svelte';
  import Workspace from './wax/Workspace.svelte';
  import Files from './wax/Files.svelte';
  import Decompiler from './wax/Decompiler.svelte';
  import Hooks from './wax/Hooks.svelte';
  import Fonts from './wax/Fonts.svelte';
  import Actors from './wax/Actors.svelte';
  import './wax/pane.css';
  import VeilbloxMark from './VeilbloxMark.svelte';
  import { Play, Plus, X, Sparkles, Settings2, PanelLeft, CircleX, TriangleAlert, CircleCheck, Wand2, LoaderCircle, FolderTree, Files as FilesIcon, FileText, ChevronRight, Undo2, Save, LocateFixed, Braces, Link, Type, Cpu, PanelRight, Terminal } from '@lucide/svelte';

  let { onclose } = $props();
  // The width the panel may use (its container less the 16 px margins), so the library can step aside when the
  // assistant and an inspector pane would otherwise squeeze the editor.
  let room = $state(innerWidth);
  onMount(() => {
    preload();
    refreshGameContext();
    const host = panel?.parentElement;
    if (!host) return;
    const ro = new ResizeObserver(() => (room = host.clientWidth));
    ro.observe(host);
    return () => ro.disconnect();
  });

  // Warm the assistant's docs (Roblox API, WaX API) while the panel is open.

  const script = $derived(byId(lib.data.current) ?? null);
  const tabs = $derived(lib.data.tabs.map(byId).filter(Boolean));

  // Sample scripts and files open only for this visit: tabs left from an earlier one are dropped.
  if (lib.data.tabs.some((id) => !byId(id))) {
    lib.data.tabs = lib.data.tabs.filter((id) => byId(id));
    if (!byId(lib.data.current)) lib.data.current = lib.data.tabs.at(-1) ?? null;
  }

  let editor = $state();
  let chat = $state(false);
  let settings = $state(false);
  let problems = $state([]);
  let showProblems = $state(false);
  let cursor = $state({ line: 1, col: 1, selected: 0 });
  let analyzerState = $state('loading'); // 'loading' | 'ready' | 'failed'
  let asking = $state(null); // Ctrl+K: { from, to, top, selection, busy }
  let askCtrl = null;
  let writing = $state(null); // Write with AI: { text, preview, busy }
  let writeCtrl = null;
  let panel = $state();

  $effect(() => {
    waxUi.panel = panel;
    waxUi.focusEditor = focusEditor;
  });
  analyzer.start().then(
    () => (analyzerState = 'ready'),
    () => (analyzerState = 'failed'),
  );

  const errors = $derived(problems.filter((p) => p.severity === 'error').length);
  // The console's totals across WaX and Roblox, on the footer's Console button.
  // Only WaX's own lines: the game's console is full of the game's own warnings, which aren't the user's to fix.
  const logErrors = $derived(tally.wax?.error ?? 0);
  const logWarns = $derived(tally.wax?.warn ?? 0);
  const warnings = $derived(problems.length - errors);

  async function run() {
    if (!script) return;
    try {
      if (prefs.checkBeforeRun) {
        const found = await analyzer.check(script.code, prefs.strict);
        if (found.some((x) => x.severity === 'error')) {
          notice(`Not running: ${found.filter((x) => x.severity === 'error').length} type error(s). Open Problems for details.`);
          return;
        }
      }
      // Compile in the editor's Luau, then hand the envelope to the in-client loader. Every Run goes through the
      // project loader (lib/wax/bundle.js): it brings in any project files the script requires, and errors name
      // the file and line ("Welcome:3: …") instead of the loader's envelope.
      const bundled = needsBundle(script);
      const hex = await analyzer.compile(await bundleSource(script));
      if (!executorReady()) {
        notice('Start a game in Veilblox to run scripts.');
        return;
      }
      await runScript(hex);
      push(bundled ? `Running ${script.name} with ${graph(script).mods.size - 1} required file(s)` : `Running ${script.name}`, 'info');
      notice('Sent to the game.');
    } catch (e) {
      notice(`Could not run: ${e?.message || e}`);
    }
  }

  // Hooks: list/restore through wax.hooks()/wax.unhook(token) (JSON over the executor).
  async function refreshHooks() {
    if (!executorReady()) return;
    try {
      const out = String((await waxRequest('return wax.hooks()', 10000, 'wax')) ?? '');
      const list = JSON.parse(out);
      hk.items = Array.isArray(list) ? list.map((h, i) => ({ ...h, id: h.token ?? String(i), installedAt: new Date().toTimeString().slice(0, 8) })) : [];
    } catch {}
  }
  async function hookRestore({ hook }) {
    if (!executorReady()) return notice('Start a game in Veilblox to restore hooks.');
    try {
      const token = String(hook.token ?? hook.id);
      await waxRequest(`return wax.unhook(${JSON.stringify(token)})`, 10000, 'wax');
    } catch (e) {
      notice('Could not restore hook: ' + (e?.message || e), { tone: 'bad' });
    }
    refreshHooks();
  }

  // Register a Fonts-pane atlas with the client's drawing font engine.
  function waxFontData(font) {
    const lines = ['WAXFONT1', String(font.height)];
    for (const g of font.glyphs) {
      lines.push(`${g.char} ${g.width}`);
      for (const row of g.rows) lines.push([...row].map((c) => (c === '1' ? '#' : '.')).join(''));
    }
    return lines.join('\n');
  }
  async function registerFont({ font }) {
    if (!executorReady()) return notice('Start a game in Veilblox to register drawing fonts.');
    try {
      const code = `local f = DrawFont.Register(${JSON.stringify(waxFontData(font))}, { PixelSize = ${font.height} }); return f ~= nil`;
      const out = await waxRequest(code, 20000, 'wax');
      notice(String(out).includes('true') ? `Registered ${font.name}` : `Could not register ${font.name}`, { tone: String(out).includes('true') ? undefined : 'bad' });
    } catch (e) {
      notice('Could not register font: ' + (e?.message || e), { tone: 'bad' });
    }
  }

  const TOOLS = [
    { id: 'workspace', label: 'Workspace', icon: FolderTree },
    { id: 'files', label: 'Files', icon: FilesIcon },
    { id: 'decompiler', label: 'Decompiler', icon: Braces },
    { id: 'hooks', label: 'Hooks', icon: Link },
    { id: 'fonts', label: 'Fonts', icon: Type },
    { id: 'actors', label: 'Actors', icon: Cpu },
  ];
  const toggleTools = (id) => (prefs.tools = prefs.tools === id ? null : id);
  // The header's one inspector button: opens the pane last used, or closes the inspector.
  const toggleInspector = () => (prefs.tools = prefs.tools ? null : (prefs.lastTool ?? 'workspace'));
  $effect(() => {
    if (prefs.tools) prefs.lastTool = prefs.tools;
  });
  // The pane last shown, so the inspector keeps its contents while it slides shut.
  let lastTool = 'workspace';
  const pane = $derived((lastTool = prefs.tools ?? lastTool));
  // A newly picked pane slides in from the side its tab is on.
  let lastIndex = 0;
  function paneDir(id) {
    const i = TOOLS.findIndex((t) => t.id === id);
    const d = i >= lastIndex ? 1 : -1;
    lastIndex = i;
    return d;
  }

  async function save({ formatOnly = false } = {}) {
    if (!script) return;
    if (formatOnly || prefs.formatOnSave) {
      try {
        const out = await analyzer.format(editor.text(), { indent: prefs.indent });
        editor.replaceAll(out);
      } catch (e) {
        return notice('Not formatted: ' + String(e.message).split('\n')[0], { tone: 'bad' });
      }
      if (formatOnly) return notice('Formatted');
    }
    if (script.save) return notice(script.save() ? `Saved ${script.name}` : 'No changes to save');
    notice(`Saved ${script.name} to your library`);
  }

  function closeDoc(t) {
    if (t.dirty) notice(`${t.name} keeps its unsaved changes until you save or revert them`);
    closeTab(t.id);
    editor?.forget(t.id);
  }

  // Shows the open script's instance in the Explorer.
  function locate() {
    if (!script?.instId) return;
    prefs.tools = 'workspace';
    reveal(script.instId);
    ws.query = '';
    ws.selected = script.instId;
  }

  // The assistant's change, shown in the editor to accept or reject.
  function proposeWhole(code, label) {
    const cur = editor.text();
    if (!editor.propose({ from: 0, to: cur.length, text: code, label })) notice('No changes');
  }

  async function fix(d) {
    if (!script) return;
    notice('Fixing…', { ms: 60000 });
    try {
      const code = await edit({ code: editor.text(), name: script.name, problems: [d], instruction: `Fix this problem on line ${d.line}: ${d.message}. Change as little as possible.` }, () => {});
      waxUi.notice = null;
      proposeWhole(code, `Fix: ${d.message}`);
    } catch (e) {
      notice(e.message, { tone: 'bad' });
    }
  }

  async function askSubmit(instruction) {
    const a = asking;
    if (!a || !script) return;
    a.busy = true;
    askCtrl = new AbortController();
    try {
      const code = editor.text();
      const out = await edit({ code, from: a.from, to: a.to, name: script.name, problems, instruction }, () => {}, askCtrl.signal);
      asking = null;
      if (!editor.propose({ from: a.from, to: a.to, text: out, label: instruction })) notice('No changes');
    } catch (e) {
      if (!askCtrl?.signal.aborted) notice(e.message, { tone: 'bad' });
      asking = null;
    }
    askCtrl = null;
  }
  function askCancel() {
    askCtrl?.abort();
    asking = null;
    editor?.focus();
  }

  async function writeSubmit() {
    const w = writing;
    if (!w?.text.trim() || w.busy) return;
    w.busy = true;
    writeCtrl = new AbortController();
    try {
      const { name, code } = await write(w.text.trim(), (t) => (w.preview = /```[\w+-]*\n([\s\S]*?)(```|$)/.exec(t)?.[1] ?? ''), writeCtrl.signal);
      create({ name, code });
      writing = null;
      notice(`Wrote ${name}`);
    } catch (e) {
      if (!writeCtrl?.signal.aborted) notice(e.message, { tone: 'bad' });
      w.busy = false;
    }
    writeCtrl = null;
  }

  function insertCode(code) {
    const s = editor.selection();
    editor.propose({ from: s.from, to: s.to, text: code, label: 'Insert from the assistant' });
  }

  // Tabs: drag to reorder; middle-click closes.
  let dragTab = $state(null);
  function tabDrop(e, i) {
    e.preventDefault();
    if (dragTab) moveTab(dragTab, i);
    dragTab = null;
  }

  // Where the panel sits: docked to a side (drag its inner edge to make it wider) or floating (drag the title
  // bar to move it, its edges and corner to size it).
  function drag(e, kind) {
    if (e.button !== 0) return;
    if (kind === 'move' && (prefs.dock !== 'float' || e.target.closest('button'))) return;
    e.preventDefault();
    const sx = e.clientX;
    const sy = e.clientY;
    const w0 = prefs.width;
    const f0 = { ...prefs.float };
    const area = panel.parentElement.getBoundingClientRect();
    const clamp = (v, lo, hi) => Math.round(Math.max(lo, Math.min(hi, v)));
    const move = (ev) => {
      const dx = ev.clientX - sx;
      const dy = ev.clientY - sy;
      if (kind === 'edge') prefs.width = clamp(w0 + (prefs.dock === 'right' ? -dx : dx), 460, area.width - 32 - extra);
      else if (kind === 'move') {
        prefs.float.x = clamp(f0.x + dx, 160 - f0.w, area.width - 160);
        prefs.float.y = clamp(f0.y + dy, 0, area.height - 44);
      } else {
        if (kind.includes('e')) prefs.float.w = clamp(f0.w + dx, 460, area.width);
        if (kind.includes('s')) prefs.float.h = clamp(f0.h + dy, 320, area.height);
      }
    };
    const up = () => {
      removeEventListener('pointermove', move);
      removeEventListener('pointerup', up);
      document.body.classList.remove('wax-dragging');
    };
    document.body.classList.add('wax-dragging');
    addEventListener('pointermove', move);
    addEventListener('pointerup', up);
  }

  // The chat and the inspector get their own room: the panel grows by their width rather than squeezing the editor.
  const extra = $derived((chat ? 360 : 0) + (prefs.tools ? 340 : 0));
  // The editor keeps at least 420 px: with less, the library hides until there is room again (or it is asked for).
  const crowded = $derived(prefs.dock !== 'float' && Math.min(prefs.width + extra, room - 32) - extra - 220 < 420);
  let libraryAsked = $state(false);
  const showLibrary = $derived(prefs.library && (!crowded || libraryAsked));
  $effect(() => {
    if (!crowded) libraryAsked = false;
  });
  function toggleLibrary() {
    if (crowded && prefs.library && !libraryAsked) libraryAsked = true;
    else if (showLibrary) prefs.library = libraryAsked = false;
    else prefs.library = true;
  }
  const geometry = $derived(
    prefs.dock === 'float'
      ? `left:${prefs.float.x}px;top:${prefs.float.y}px;width:${prefs.float.w + extra}px;height:${prefs.float.h}px`
      : `${prefs.dock}:16px;top:56px;bottom:16px;width:min(${prefs.width + extra}px, calc(100% - 32px))`,
  );

  function onkeydown(e) {
    if (e.altKey && !e.ctrlKey && e.code === 'KeyN') (e.preventDefault(), create());
  }

  // Called by Veilblox when the panel opens: move keyboard focus off the isolated game frame and into the editor.
  export function focusEditor() {
    editor?.focus?.();
  }
</script>

<svelte:window {onkeydown} />

<div
  class="wax {prefs.dock}"
  bind:this={panel}
  style={geometry}
  style:opacity={prefs.opacity}
  role="dialog"
  aria-label="Veil WaX"
  transition:fly|global={{ x: prefs.dock === 'left' ? -24 : 24, duration: 300, easing: cubicOut }}
>
  <!-- svelte-ignore a11y_no_static_element_interactions -->
  <header onpointerdown={(e) => drag(e, 'move')}>
    <button class="icon" class:on={showLibrary} onclick={toggleLibrary} aria-label="Script library" title={crowded && !showLibrary && prefs.library ? 'Script library (hidden to make room)' : 'Script library'}><PanelLeft size={15} /></button>
    <VeilbloxMark size={18} />
    <b>Veil WaX</b>
    <span class="beta">Beta</span>
    <span class="grow"></span>
    <button class="icon" class:on={!!prefs.tools} onclick={toggleInspector} aria-label="Inspector" aria-pressed={!!prefs.tools} title="Inspector: Workspace, Files, Decompiler, Hooks, Fonts, Actors"><PanelRight size={15} /></button>
    <button class="icon" class:on={chat} onclick={() => (chat = !chat)} aria-label="Agent" title="Agent"><Sparkles size={15} /></button>
    <button class="icon" class:on={settings} onclick={() => (settings = !settings)} aria-label="Settings" title="Settings"><Settings2 size={15} /></button>
    <button class="icon" onclick={() => onclose?.()} aria-label="Close" title="Close ({keyLabel()})"><X size={16} /></button>
  </header>

  <div class="body">
    {#if showLibrary}
      <div class="side" transition:column={{ x: -16 }}><Library onwrite={() => (writing = { text: '', preview: '', busy: false })} /></div>
    {/if}

    <div class="main">
      <nav>
        {#each tabs as t, i (t.id)}
          <div
            class="tab"
            class:active={t.id === lib.data.current}
            draggable="true"
            ondragstart={() => (dragTab = t.id)}
            ondragover={(e) => e.preventDefault()}
            ondrop={(e) => tabDrop(e, i)}
            onauxclick={(e) => e.button === 1 && closeTab(t.id)}
            animate:flip={{ duration: 180 }}
            transition:grow={{ duration: 220 }}
            role="tab"
            tabindex="-1"
            aria-selected={t.id === lib.data.current}
          >
            <button class="name" onclick={() => openTab(t.id)} title={t.path ?? (t.folder ? `${t.folder} / ${t.name}` : t.name)}>
              {#if t.instId}{@const Icon = iconOf(t.className)}<Icon size={13} class="kind" />{:else if t.path}<FileText size={13} class="kind" />{/if}
              <span>{t.name}</span>
            </button>
            <button class="x" class:dirty={t.dirty} onclick={() => closeDoc(t)} aria-label="Close {t.name}" title={t.dirty ? 'Unsaved changes' : undefined}><X size={12} /></button>
          </div>
        {/each}
        <button class="add" onclick={() => create()} aria-label="New script" title="New script (Alt+N)"><Plus size={14} /></button>
      </nav>

      {#if script?.path}
        {@const parts = script.path.split(script.instId ? '.' : ' / ')}
        <div class="crumbs" transition:slide={{ duration: 200 }}>
          {#each parts as part, i}
            {#if i}<ChevronRight size={11} />{/if}<span class:leaf={i === parts.length - 1}>{part}</span>
          {/each}
          <span class="grow"></span>
          {#if script.dirty}
            <span class="unsaved" transition:grow={{ duration: 220 }}>Unsaved</span>
            <button onclick={() => script.revert()} title="Discard changes since the last save" transition:grow={{ duration: 220 }}><Undo2 size={12} /> Revert</button>
            <button class="strong" onclick={() => save()} title="Save (Ctrl+S)" transition:grow={{ duration: 220 }}><Save size={12} /> Save</button>
          {/if}
          {#if script.instId}<button class="icon-sm" onclick={locate} aria-label="Show in Explorer" title="Show in Explorer"><LocateFixed size={12} /></button>{/if}
        </div>
      {/if}

      <div class="editor">
        {#if script}
          <Editor
            bind:this={editor}
            {script}
            onproblems={(p) => (problems = p)}
            onfix={fix}
            onask={(a) => (asking = { ...a, busy: false })}
            onrun={run}
            onsave={save}
            oncursor={(c) => (cursor = c)}
          />
        {:else}
          <div class="none" in:fade={{ duration: 160 }}>
            <p>No script open</p>
            <div class="row">
              <button onclick={() => create()}><Plus size={14} /> New script</button>
              <button onclick={() => (writing = { text: '', preview: '', busy: false })}><Wand2 size={14} /> Write with AI</button>
            </div>
          </div>
        {/if}
        {#if asking}
          <InlineAsk at={asking} busy={asking.busy} onsubmit={askSubmit} oncancel={askCancel} />
        {/if}
        {#if writing}
          <div class="write" transition:fade={{ duration: 200 }}>
            <div class="card" transition:flyIn|global={{ y: -12, duration: 280 }}>
              <b><Wand2 size={15} /> Write a script</b>
              <!-- svelte-ignore a11y_autofocus -->
              <textarea
                autofocus
                rows="3"
                bind:value={writing.text}
                disabled={writing.busy}
                placeholder="Describe what it should do, e.g. a leaderboard that tracks coins and saves them"
                onkeydown={(e) => (e.stopPropagation(), e.key === 'Enter' && !e.shiftKey && (e.preventDefault(), writeSubmit()), e.key === 'Escape' && (writeCtrl?.abort(), (writing = null)))}
              ></textarea>
              {#if writing.preview}<div class="preview"><Code code={writing.preview} /></div>{/if}
              <div class="acts">
                <button onclick={() => (writeCtrl?.abort(), (writing = null))}>Cancel</button>
                <button class="primary" disabled={!writing.text.trim() || writing.busy} onclick={writeSubmit}>{#if writing.busy}<LoaderCircle size={13} class="spin" /> Writing…{:else}Write{/if}</button>
              </div>
            </div>
          </div>
        {/if}
        {#if showProblems && problems.length}
          <div class="problems" transition:slide={{ duration: 180 }}>
            {#each problems as p}
              <button onclick={() => (editor.goto(p.from), (showProblems = false))}>
                {#if p.severity === 'error'}<CircleX size={13} class="err" />{:else}<TriangleAlert size={13} class="warn" />{/if}
                <span class="msg">{p.message}</span>
                <span class="ln">{p.line}</span>
              </button>
            {/each}
          </div>
        {/if}
      </div>

      <Console bind:open={prefs.output} bind:height={prefs.outputHeight} bind:tab={prefs.consoleTab} />

      <footer>
        <button class="status" onclick={() => (showProblems = !showProblems)} disabled={!problems.length} title={analyzerState === 'failed' ? "Luau's checker didn't load" : 'Problems'}>
          {#if analyzerState === 'loading'}<LoaderCircle size={13} class="spin" /> Loading Luau
          {:else if analyzerState === 'failed'}<TriangleAlert size={13} class="warn" /> No checks
          {:else if !problems.length}<CircleCheck size={13} class="ok" /> No problems
          {:else}<CircleX size={13} class="err" /> {errors} <TriangleAlert size={13} class="warn" /> {warnings}{/if}
        </button>
        <span class="muted">Ln {cursor.line}, Col {cursor.col}{cursor.selected ? ` (${cursor.selected} selected)` : ''}</span>
        <span class="muted mode">{prefs.strict ? 'Strict' : 'Nonstrict'}</span>
        <span class="grow"></span>
        <button class="ctoggle" class:on={prefs.output} onclick={() => (prefs.output = !prefs.output)} aria-expanded={prefs.output} title={prefs.output ? 'Hide console' : 'Show console'} aria-label={prefs.output ? 'Hide console' : 'Show console'}>
          <Terminal size={13} />
          <span class="clabel">Console</span>
          {#if logErrors}<span class="err-n"><CircleX size={11} /> {compact(logErrors)}</span>{/if}
          {#if logWarns}<span class="warn-n"><TriangleAlert size={11} /> {compact(logWarns)}</span>{/if}
        </button>
        <button class="ghost" onclick={() => save({ formatOnly: true })} disabled={!script} title="Format (Shift+Alt+F)">Format</button>
        <button class="run" onclick={run} disabled={!script} title="Ctrl+Enter"><Play size={12} fill="currentColor" strokeWidth={0} /> Run</button>
      </footer>
    </div>

    {#if chat}
      <Chat {script} {problems} selection={() => editor?.selection()} onapply={(code) => proposeWhole(code, 'Apply from the assistant')} oninsert={insertCode} onnew={(code) => create({ name: script ? script.name + ' (assistant)' : 'From the assistant', code })} />
    {/if}

    {#if prefs.tools}
      <aside class="tools" aria-label="Inspector" transition:column={{ x: 16 }}>
        <div class="seg" role="tablist">
          {#each TOOLS as t (t.id)}
            <button role="tab" class:on={pane === t.id} aria-selected={pane === t.id} aria-label={t.label} title={t.label} onclick={() => (prefs.tools = t.id)}><t.icon size={13} />{#if pane === t.id}<span class="lbl" transition:grow={{ duration: 240 }}>{t.label}</span>{/if}</button>
          {/each}
          <span class="grow"></span>
          <button class="close" onclick={() => (prefs.tools = null)} aria-label="Close inspector" title="Close"><X size={14} /></button>
        </div>
        {#key pane}
          <div class="pane" in:flyIn={{ x: paneDir(pane) * 20, duration: 280 }}>
            {#if pane === 'workspace'}<Workspace />{:else if pane === 'files'}<Files />{:else if pane === 'decompiler'}<Decompiler />{:else if pane === 'hooks'}<Hooks onrefresh={refreshHooks} onunhook={hookRestore} onrestore={hookRestore} />{:else if pane === 'fonts'}<Fonts onimport={registerFont} />{:else}<Actors />{/if}
          </div>
        {/key}
      </aside>
    {/if}
  </div>

  <!-- The panel's notices float over its bottom edge so they stay readable however narrow the editor column is. -->
  <div class="toasts" role="status" aria-live="polite">
    {#if waxUi.notice}
      {#key waxUi.notice.key}
        <div class="toast" class:bad={waxUi.notice.tone === 'bad'} in:flyIn={{ y: 8, duration: 240 }} out:flyIn={{ y: 8, duration: 220 }}>{waxUi.notice.text}</div>
      {/key}
    {/if}
  </div>

  {#if settings}<Settings onclose={() => (settings = false)} />{/if}
  <Menu />

  {#if prefs.dock === 'float'}
    <div class="grip e" role="separator" aria-orientation="vertical" onpointerdown={(e) => drag(e, 'e')}></div>
    <div class="grip s" role="separator" aria-orientation="vertical" onpointerdown={(e) => drag(e, 's')}></div>
    <div class="grip se" role="separator" aria-orientation="vertical" onpointerdown={(e) => drag(e, 'se')}></div>
  {:else}
    <div class="grip edge {prefs.dock}" role="separator" aria-orientation="vertical" onpointerdown={(e) => drag(e, 'edge')}></div>
  {/if}
</div>

<style>
  .wax {
    position: absolute;
    z-index: 4;
    display: flex;
    flex-direction: column;
    min-width: 0;
    border-radius: var(--radius);
    border: 1px solid var(--line);
    /* Opaque, without a backdrop blur: over a running game a blur is redrawn every game frame. The width snaps when
       a column opens (the column itself fades in), so the editor isn't laid out again on every animation frame. */
    background: var(--bg);
    box-shadow: 0 24px 70px -18px rgba(0, 0, 0, 0.75);
    overflow: hidden;
    transition: opacity var(--t-fast);
  }
  :global(body.wax-dragging) {
    user-select: none;
  }
  :global(body.wax-dragging iframe) {
    pointer-events: none;
  }
  header {
    display: flex;
    align-items: center;
    gap: 8px;
    height: 44px;
    padding: 0 8px;
    flex: none;
    border-bottom: 1px solid var(--line);
  }
  .float header {
    cursor: grab;
  }
  header b {
    font-weight: 600;
    letter-spacing: -0.01em;
  }
  .beta {
    padding: 1px 7px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--muted);
    font-size: 11px;
  }
  .grow {
    flex: 1;
  }
  .icon {
    display: grid;
    place-items: center;
    width: 30px;
    height: 30px;
    border-radius: 8px;
    color: var(--muted);
  }
  .icon:hover,
  .icon.on {
    background: var(--hover);
    color: var(--text);
  }
  .body {
    flex: 1;
    min-height: 0;
    display: flex;
  }
  /* The library keeps its width while it slides, so its rows are clipped rather than squeezed and rewrapped. */
  .side {
    display: flex;
    min-height: 0;
    overflow: hidden;
    flex: none;
  }
  .main {
    flex: 1;
    min-width: 0;
    container-type: inline-size;
    display: flex;
    flex-direction: column;
  }
  nav {
    display: flex;
    align-items: center;
    gap: 2px;
    height: 36px;
    padding: 0 8px;
    flex: none;
    overflow-x: auto;
    scrollbar-width: none;
    border-bottom: 1px solid var(--line);
  }
  .tab {
    display: flex;
    align-items: center;
    height: 28px;
    padding: 0 3px 0 10px;
    border-radius: 8px;
    color: var(--muted);
    font-size: 12.5px;
    flex: none;
  }
  .tab.active {
    background: var(--surface2);
    color: var(--text);
  }
  .tab .name {
    display: flex;
    align-items: center;
    gap: 6px;
    max-width: 170px;
    color: inherit;
  }
  .tab .name span {
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .tab .name :global(.kind) {
    flex: none;
    color: var(--accent);
  }
  .tab .x {
    display: grid;
    place-items: center;
    width: 20px;
    height: 20px;
    margin-left: 4px;
    border-radius: 5px;
    color: var(--faint);
    opacity: 0;
  }
  .tab:hover .x,
  .tab.active .x {
    opacity: 1;
  }
  .tab .x:hover {
    background: var(--hover);
    color: var(--text);
  }
  .tab .x.dirty {
    position: relative;
    opacity: 1;
  }
  .tab .x.dirty::after {
    content: '';
    position: absolute;
    inset: 0;
    margin: auto;
    width: 7px;
    height: 7px;
    border-radius: 50%;
    background: var(--text);
    transition: opacity var(--t-fast) var(--ease);
  }
  .tab .x.dirty :global(svg) {
    opacity: 0;
    transition: opacity var(--t-fast) var(--ease);
  }
  .tab .x.dirty:hover::after {
    opacity: 0;
  }
  .tab .x.dirty:hover :global(svg) {
    opacity: 1;
  }
  .crumbs {
    display: flex;
    align-items: center;
    gap: 4px;
    height: 30px;
    padding: 0 6px 0 12px;
    flex: none;
    overflow: hidden;
    border-bottom: 1px solid var(--line);
    color: var(--faint);
    font-size: 11.5px;
    white-space: nowrap;
  }
  .crumbs .leaf {
    color: var(--muted);
  }
  .crumbs .unsaved {
    color: #ffb86b;
    margin-right: 4px;
  }
  .crumbs button {
    display: flex;
    align-items: center;
    gap: 5px;
    height: 22px;
    padding: 0 8px;
    border-radius: 99px;
    color: var(--muted);
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .crumbs button:hover {
    background: var(--hover);
    color: var(--text);
  }
  .crumbs button.strong {
    background: var(--text);
    color: var(--bg);
  }
  .crumbs .icon-sm {
    width: 22px;
    padding: 0;
    justify-content: center;
    border-radius: 6px;
  }
  .add {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 8px;
    color: var(--faint);
    flex: none;
  }
  .add:hover {
    background: var(--hover);
    color: var(--text);
  }
  .editor {
    flex: 1;
    min-height: 0;
    position: relative;
    background: var(--bg);
  }
  .none {
    position: absolute;
    inset: 0;
    display: grid;
    place-content: center;
    gap: 12px;
    text-align: center;
    color: var(--muted);
  }
  .none p {
    margin: 0;
  }
  .row {
    display: flex;
    gap: 8px;
  }
  .none button,
  .acts button {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 30px;
    padding: 0 13px;
    border-radius: 99px;
    border: 1px solid var(--line);
    color: var(--text);
    font-size: 12.5px;
  }
  .none button:hover,
  .acts button:hover {
    background: var(--hover);
  }
  .acts .primary {
    background: var(--text);
    color: var(--bg);
    border-color: transparent;
  }
  .acts .primary:hover {
    background: var(--text);
  }
  .acts .primary:disabled {
    opacity: 0.5;
  }
  .write {
    position: absolute;
    inset: 0;
    z-index: 7;
    display: grid;
    place-items: start center;
    padding-top: 48px;
    background: color-mix(in srgb, var(--bg) 60%, transparent);
  }
  .card {
    width: min(520px, calc(100% - 32px));
    display: flex;
    flex-direction: column;
    gap: 10px;
    padding: 14px;
    border-radius: 14px;
    border: 1px solid var(--line);
    background: var(--surface);
    box-shadow: 0 20px 50px -16px rgba(0, 0, 0, 0.7);
  }
  .card b {
    display: flex;
    align-items: center;
    gap: 7px;
    font-weight: 600;
    font-size: 13.5px;
  }
  .card textarea {
    resize: none;
    padding: 9px 11px;
    border-radius: 9px;
    border: 1px solid var(--line);
    background: var(--bg);
    color: var(--text);
    font: inherit;
    font-size: 13px;
    outline: none;
  }
  .preview {
    max-height: 220px;
    overflow: auto;
    border-radius: 9px;
    background: var(--bg);
  }
  .acts {
    display: flex;
    justify-content: flex-end;
    gap: 8px;
  }
  .problems {
    position: absolute;
    left: 0;
    right: 0;
    bottom: 0;
    z-index: 4;
    max-height: 45%;
    overflow-y: auto;
    padding: 4px;
    border-top: 1px solid var(--line);
    background: var(--surface);
  }
  .problems button {
    display: flex;
    align-items: center;
    gap: 8px;
    width: 100%;
    min-height: 28px;
    padding: 3px 10px;
    border-radius: 7px;
    text-align: left;
    font-size: 12.5px;
    color: var(--text);
  }
  .problems button:hover {
    background: var(--hover);
  }
  .msg {
    flex: 1;
  }
  .ln {
    color: var(--faint);
    font-family: var(--mono);
    font-size: 11.5px;
  }
  .tools {
    width: 340px;
    flex: none;
    display: flex;
    flex-direction: column;
    min-height: 0;
    border-left: 1px solid var(--line);
  }
  .seg {
    display: flex;
    align-items: center;
    gap: 2px;
    height: 40px;
    padding: 0 6px 0 8px;
    flex: none;
  }
  .seg button[role='tab'] {
    display: flex;
    align-items: center;
    height: 28px;
    padding: 0 9px;
    border-radius: 8px;
    color: var(--muted);
    font-size: 12.5px;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .seg button[role='tab']:hover {
    color: var(--text);
  }
  .seg .lbl {
    padding-left: 6px;
    white-space: nowrap;
  }
  .seg button[role='tab'].on {
    background: var(--surface2);
    color: var(--text);
  }
  .seg .close {
    display: grid;
    place-items: center;
    width: 28px;
    height: 28px;
    border-radius: 8px;
    color: var(--faint);
  }
  .seg .close:hover {
    background: var(--hover);
    color: var(--text);
  }
  .tools .pane {
    flex: 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
  }
  /* Narrow editor: the mode, then the cursor position, then Format and the Console label go, so Run always fits.
     Anything still too wide shrinks with an ellipsis rather than pushing Run off the edge. */
  @container (max-width: 640px) {
    footer .mode {
      display: none;
    }
  }
  @container (max-width: 560px) {
    footer .muted {
      display: none;
    }
  }
  @container (max-width: 420px) {
    footer .ghost,
    footer .clabel {
      display: none;
    }
  }
  footer > .status,
  footer > .muted {
    flex: 0 1 auto;
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  footer .run {
    flex: none;
  }
  .ctoggle {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 26px;
    padding: 0 8px;
    border-radius: 7px;
    color: var(--muted);
    flex: none;
    transition:
      background var(--t-fast) var(--ease),
      color var(--t-fast) var(--ease);
  }
  .ctoggle:hover,
  .ctoggle.on {
    background: var(--hover);
    color: var(--text);
  }
  .ctoggle .err-n,
  .ctoggle .warn-n {
    display: flex;
    align-items: center;
    gap: 3px;
    font-variant-numeric: tabular-nums;
  }
  .ctoggle .err-n {
    color: #ff7b7b;
  }
  .ctoggle .warn-n {
    color: #ffb86b;
  }
  @container (max-width: 440px) {
    .ctoggle .clabel {
      display: none;
    }
  }
  footer {
    overflow: hidden;
    display: flex;
    align-items: center;
    gap: 8px;
    height: 40px;
    padding: 0 8px;
    flex: none;
    border-top: 1px solid var(--line);
    font-size: 12px;
    white-space: nowrap;
  }
  .status {
    display: flex;
    align-items: center;
    gap: 5px;
    height: 26px;
    padding: 0 8px;
    border-radius: 7px;
    color: var(--muted);
  }
  .status:not(:disabled):hover {
    background: var(--hover);
    color: var(--text);
  }
  .muted {
    color: var(--faint);
  }
  footer :global(.err) {
    color: #ff7b7b;
  }
  footer :global(.warn),
  .problems :global(.warn) {
    color: #ffb86b;
  }
  .problems :global(.err) {
    color: #ff7b7b;
  }
  footer :global(.ok) {
    color: #6fd39a;
  }
  :global(.spin) {
    animation: wax-spin 0.9s linear infinite;
  }
  @keyframes -global-wax-spin {
    to {
      transform: rotate(1turn);
    }
  }
  .toasts {
    position: absolute;
    z-index: 9;
    left: 16px;
    right: 16px;
    bottom: 52px;
    display: grid;
    justify-items: center;
    pointer-events: none;
  }
  .toast {
    grid-area: 1 / 1;
    max-width: 100%;
    padding: 7px 14px;
    border-radius: 99px;
    border: 1px solid var(--line);
    background: var(--raised);
    color: var(--text);
    font-size: 12.5px;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
    box-shadow: 0 12px 30px -10px rgba(0, 0, 0, 0.7);
  }
  .toast.bad {
    color: #ff8a8a;
  }
  .ghost {
    height: 28px;
    padding: 0 10px;
    border-radius: 99px;
    color: var(--muted);
  }
  .ghost:hover {
    background: var(--hover);
    color: var(--text);
  }
  .run {
    display: flex;
    align-items: center;
    gap: 6px;
    height: 28px;
    padding: 0 13px;
    border-radius: 99px;
    background: var(--text);
    color: var(--bg);
    font-weight: 500;
  }
  .run:disabled,
  .ghost:disabled {
    opacity: 0.4;
  }
  .grip {
    position: absolute;
    z-index: 8;
  }
  .grip.edge {
    top: 0;
    bottom: 0;
    width: 8px;
    cursor: ew-resize;
  }
  .grip.edge.right {
    left: -2px;
  }
  .grip.edge.left {
    right: -2px;
  }
  .grip.e {
    top: 44px;
    right: -2px;
    bottom: 10px;
    width: 8px;
    cursor: ew-resize;
  }
  .grip.s {
    left: 10px;
    right: 10px;
    bottom: -2px;
    height: 8px;
    cursor: ns-resize;
  }
  .grip.se {
    right: -2px;
    bottom: -2px;
    width: 14px;
    height: 14px;
    cursor: nwse-resize;
  }
</style>
