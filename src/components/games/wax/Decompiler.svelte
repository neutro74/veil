<script>
  // Veil WaX's Decompiler pane: paste a Source/bytecode blob, or pick a live script and read its
  // client bytecode (getscriptbytecode via the executor). Shows the decompiled Luau, the disassembly,
  // and the format info, and can save the result to the project or re-run the type checker.
  import { onMount } from 'svelte';
  import { fade } from 'svelte/transition';
  import { decompileHex, disassembleHex, infoHex } from '../../../lib/wax/decompile.js';
  import { readScriptHex, listScripts } from '../../../lib/wax/scriptread.js';
  import { create } from '../../../lib/wax/store.svelte.js';
  import { check } from '../../../lib/wax/analyzer.js';
  import { menu, notice } from '../../../lib/wax/ui.svelte.js';
  import { push } from '../../../lib/wax/log.svelte.js';
  import { executorReady } from '../../../lib/wax/exec.js';
  import Code from './Code.svelte';
  import {
    Braces, Play, Copy, Save, RefreshCw, ListTree, LoaderCircle, Search, X, TriangleAlert,
    FileCode2, Info, Cpu, CheckCheck, ChevronDown, ListChecks,
  } from '@lucide/svelte';

  let mode = $state('live'); // 'live' | 'blob'
  let hex = $state('');
  let scripts = $state([]);
  let filter = $state('');
  let picked = $state('');
  let busy = $state(false);
  let tab = $state('source');
  let result = $state({ source: '', disasm: '', info: [], name: '' });
  let error = $state('');
  let loadingList = $state(false);

  const hasGame = $derived(executorReady());
  const filtered = $derived(
    scripts.filter((s) => !filter.trim() || s.path.toLowerCase().includes(filter.trim().toLowerCase())),
  );
  const lines = (s) => (s ? s.split('\n').length : 0);
  const label = (p) => (p ? p.split('.').pop() || p : 'blob');
  const filename = (p) => `${label(p)} (decompiled)`;
  const size = (n) => (n < 1024 ? `${n} B` : `${(n / 1024).toFixed(1)} KB`);
  const TABS = [
    { id: 'source', label: 'Decompiled' },
    { id: 'disasm', label: 'Disassembly' },
    { id: 'info', label: 'Info' },
  ];
  function parseInfo(text) {
    return String(text || '')
      .split('\n')
      .filter(Boolean)
      .map((line) => {
        const i = line.indexOf(':');
        return i >= 0 ? { k: line.slice(0, i).trim(), v: line.slice(i + 1).trim() } : { k: line.trim(), v: '' };
      });
  }
  function pickTarget(e) {
    menu(
      e,
      [
        ...scripts.map((sc) => ({ label: `${sc.path} · ${sc.cls}`, icon: FileCode2, action: () => { picked = sc.path; mode = 'live'; readLive(); } })),
        { sep: true },
        { label: 'Paste a bytecode blob', icon: Braces, action: () => (mode = 'blob') },
        { label: 'Refresh live scripts', icon: RefreshCw, action: loadScripts },
      ],
      { anchor: e.currentTarget, align: 'left' },
    );
  }

  onMount(() => {
    if (hasGame) loadScripts();
  });

  async function loadScripts() {
    if (!executorReady()) return notice('Decompiling a live script needs a running game.', { tone: 'bad' });
    loadingList = true;
    try {
      const text = await listScripts('');
      scripts = String(text || '')
        .split('\n')
        .map((l) => /^(.*) \[([^\]]+)\]\s*$/.exec(l.trim()))
        .filter(Boolean)
        .map((m) => ({ path: m[1], cls: m[2] }))
        // The game's own scripts first; Roblox's CoreGui and core packages after them.
        .sort((a, b) => /^(CoreGui|CorePackages)\b/.test(a.path) - /^(CoreGui|CorePackages)\b/.test(b.path));
      if (!scripts.length) notice('No client scripts found');
      else if (!picked || !scripts.some((s) => s.path === picked)) picked = scripts[0].path;
    } catch (e) {
      notice('Could not list scripts: ' + (e?.message || e), { tone: 'bad' });
    } finally {
      loadingList = false;
    }
  }

  async function readLive() {
    if (!picked) return;
    busy = true;
    error = '';
    try {
      hex = await readScriptHex(picked);
      await run(picked);
    } catch (e) {
      error = e?.message || String(e);
    } finally {
      busy = false;
    }
  }

  async function run(name = picked) {
    const h = hex.trim().replace(/^0x/i, '');
    if (!h || /[^0-9a-f]/i.test(h) || h.length % 2) {
      error = 'Paste an even-length hex blob (or pick a live script).';
      return;
    }
    busy = true;
    error = '';
    try {
      const [source, disasm, info] = await Promise.allSettled([
        decompileHex(h),
        disassembleHex(h),
        infoHex(h),
      ]);
      const infoText = info.status === 'fulfilled' ? info.value : `info failed: ${info.reason?.message || info.reason}`;
      result = {
        source: source.status === 'fulfilled' ? source.value : `-- decompile failed: ${source.reason?.message || source.reason}`,
        disasm: disasm.status === 'fulfilled' ? disasm.value : `; disassemble failed: ${disasm.reason?.message || disasm.reason}`,
        info: parseInfo(infoText),
        infoText,
        name: name === 'blob' ? '' : name,
        bytes: Math.floor(h.length / 2),
        status: source.status === 'fulfilled' ? 'ok' : 'failed',
      };
      tab = source.status === 'fulfilled' ? 'source' : 'disasm';
    } catch (e) {
      error = e?.message || String(e);
    } finally {
      busy = false;
    }
  }

  async function copy() {
    const text = tab === 'info' ? result.info.map((i) => `${i.k}: ${i.v}`).join('\n') : result[tab];
    if (!text) return;
    try {
      await navigator.clipboard.writeText(text);
      notice(`Copied ${tab}`);
    } catch {
      notice("Couldn't copy to the clipboard", { tone: 'bad' });
    }
  }

  function save() {
    if (!result.source) return notice('Nothing decompiled yet', { tone: 'bad' });
    create({ name: filename(result.name), code: result.source, folder: '', open: true });
    notice(`Saved ${filename(result.name)} to the project`);
  }

  // Re-run the WaX type checker over the decompiled source; report to the WaX console.
  async function recheck() {
    if (!result.source) return;
    busy = true;
    try {
      const list = await check(result.source, true);
      const name = result.name || 'blob';
      if (!list.length) {
        push(`— ${name}: decompiled source is clean`, 'info', 'wax');
        return notice('Decompiled source is clean');
      }
      push(`— ${name}: ${list.length} problem${list.length === 1 ? '' : 's'}`, 'warn', 'wax');
      for (const d of list.slice(0, 20))
        push(
          `  ${(d.from?.[0] ?? 0) + 1}:${(d.from?.[1] ?? 0) + 1} ${d.severity || 'error'}: ${d.message}`,
          d.severity === 'warn' ? 'warn' : 'error',
          'wax',
        );
      notice(`${list.length} problem${list.length === 1 ? '' : 's'} (see the WaX console)`, { tone: 'bad' });
    } catch (e) {
      notice('Check failed: ' + (e?.message || e), { tone: 'bad' });
    } finally {
      busy = false;
    }
  }
</script>

<div class="wxp">
  <div class="wxp-top">
    <button class="target" onclick={pickTarget} title="Choose a live script or paste a blob">
      <FileCode2 size={14} />
      <span>{mode === 'blob' ? 'Bytecode blob' : picked || (hasGame ? 'Choose a live script' : 'Start a game first')}</span>
      <ChevronDown size={13} />
    </button>
    <button class="wxp-icon sm" onclick={loadScripts} disabled={loadingList} aria-label="Refresh script list" title="Refresh"><RefreshCw size={13} class={loadingList ? 'spin' : ''} /></button>
    <button class="wxp-icon sm" onclick={copy} disabled={!result[tab]} aria-label="Copy" title="Copy"><Copy size={13} /></button>
    <button class="wxp-icon sm" onclick={save} disabled={!result.source} aria-label="Save" title="Save"><Save size={13} /></button>
    <button class="wxp-icon sm" onclick={recheck} disabled={!result.source || busy} aria-label="Check" title="Check"><ListChecks size={14} /></button>
  </div>

  {#if mode === 'blob'}
    <textarea class="blob" bind:value={hex} spellcheck="false" placeholder="Paste a Roblox Source blob or Luau v14 bytecode as hex (0x optional)"></textarea>
    <div class="wxp-sub">
      <button class="wxp-pill" onclick={() => run('blob')} disabled={!hex.trim() || busy}>{#if busy}<LoaderCircle size={12} class="spin" />{:else}<Braces size={12} />{/if} Decompile</button>
      {#if hex}<button class="wxp-pill" onclick={() => (hex = '')}>Clear</button>{/if}
    </div>
  {/if}

  {#if error}<div class="wxp-sub"><span class="wxp-chip warn"><TriangleAlert size={11} /> {error}</span></div>{/if}

  {#if busy && !result.source}
    <div class="wxp-sub">Decompiling {label(result.name || picked || 'blob')}…</div>
    <div class="wxp-skeleton" aria-busy="true" aria-label="Decompiling">
      {#each [44, 70, 58, 36, 64, 52, 74, 40, 60] as w, i}<span style:width="{w}%" style:animation-delay="{i * 60}ms"></span>{/each}
    </div>
  {:else if !result.source}
    <div class="wxp-empty">
      <span class="wxp-glyph"><Braces size={18} /></span>
      <p>Nothing decompiled yet</p>
      <small>{!hasGame ? 'Start a game to read its scripts, or paste a bytecode blob.' : picked ? `${scripts.length} live scripts. Decompile the one above, pick another, or paste a bytecode blob.` : 'Load the game\'s scripts, or paste a bytecode blob.'}</small>
      <div class="wxp-actions">
        {#if hasGame && picked}<button class="wxp-pill strong" onclick={readLive} title={picked}>Decompile {label(picked)}</button>
        {:else if hasGame}<button class="wxp-pill" onclick={loadScripts} disabled={loadingList}>Load scripts</button>{/if}
        <button class="wxp-pill" onclick={() => (mode = 'blob')}>Paste a blob</button>
      </div>
    </div>
  {:else}
    <header class="head">
      <div class="what">
        <b title={result.name}>{label(result.name || 'blob')}</b>
        <span class="wxp-chip">{size(result.bytes)}</span>
        <span class="wxp-chip" class:ok={result.status === 'ok'} class:bad={result.status === 'failed'}>{result.status}</span>
      </div>
      <button class="wxp-icon sm" onclick={save} aria-label="Save to project" title="Save to project"><Save size={13} /></button>
    </header>
    <div class="wxp-sub tabs">
      <div class="wxp-seg" role="tablist" aria-label="Decompiler view">
        {#each TABS as t (t.id)}<button role="tab" class:on={tab === t.id} aria-selected={tab === t.id} onclick={() => (tab = t.id)}>{t.label}</button>{/each}
      </div>
      <span class="wxp-grow"></span>
      <span class="path" title={result.name}>{result.name || 'blob'}</span>
    </div>
    <div class="view">
      {#key tab + result.name}
        <div class="inner">
          {#if tab === 'source'}
            {#if result.status === 'failed'}
              <div class="wxp-empty"><span class="wxp-glyph bad"><CircleX size={18} /></span><p>Couldn't decompile</p><small>{result.info.find((i) => /error/i.test(i.k))?.v ?? 'The bytecode could not be read.'}</small></div>
            {:else}
              <div class="ro"><Code code={result.source} /></div>
            {/if}
          {:else if tab === 'disasm'}
            <div class="asm" role="listbox" aria-label="Disassembly">
              {#each (result.disasm || '').split('\n') as line, i}
                <div class="ln" role="option" tabindex="-1" aria-selected="false"><span class="no">{i + 1}</span><span class="txt">{line || ' '}</span></div>
              {/each}
            </div>
          {:else}
            <dl class="wxp-kv">
              {#each result.info as item (item.k)}<dt>{item.k}</dt><dd class:wxp-mono={/hash|error/i.test(item.k)}>{item.v}</dd>{/each}
            </dl>
          {/if}
        </div>
      {/key}
    </div>
    <div class="foot">Read only · {result.name || 'blob'}</div>
  {/if}
</div>

<style>
  .dec {
    display: flex;
    flex-direction: column;
    min-height: 0;
    height: 100%;
    padding: 10px;
    gap: 8px;
  }
  .modes,
  .tabs {
    display: flex;
    gap: 2px;
    padding: 2px;
    border-radius: 8px;
    background: var(--hover);
  }
  .modes button,
  .tabs button {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    flex: 1;
    justify-content: center;
    padding: 5px 6px;
    border-radius: 6px;
    color: var(--muted);
    font-size: 11px;
    white-space: nowrap;
    transition: background var(--t-fast) var(--ease), color var(--t-fast) var(--ease);
  }
  .modes button.on,
  .tabs button.on {
    background: var(--panel, rgba(255, 255, 255, 0.08));
    color: var(--text);
  }
  .row {
    display: flex;
    gap: 6px;
    align-items: center;
  }
  .pick {
    flex: 1;
    min-width: 0;
  }
  .pick select {
    width: 100%;
    height: 28px;
    padding: 0 8px;
    border-radius: 7px;
    border: 1px solid var(--line, rgba(255, 255, 255, 0.1));
    background: var(--bg, #111);
    color: var(--text);
    font-size: 11px;
  }
  .search {
    display: flex;
    align-items: center;
    gap: 5px;
    height: 28px;
    padding: 0 8px;
    border-radius: 7px;
    background: var(--hover);
    color: var(--faint);
  }
  .search input {
    flex: 1;
    min-width: 0;
    border: 0;
    outline: 0;
    background: transparent;
    color: var(--text);
    font: inherit;
    font-size: 11px;
  }
  .blob {
    width: 100%;
    min-height: 64px;
    max-height: 140px;
    resize: vertical;
    padding: 8px;
    border-radius: 8px;
    border: 1px solid var(--line, rgba(255, 255, 255, 0.1));
    background: var(--bg, #111);
    color: var(--text);
    font-family: var(--mono);
    font-size: 11px;
    line-height: 1.4;
  }
  .go,
  .icon {
    display: inline-flex;
    align-items: center;
    gap: 5px;
    height: 28px;
    padding: 0 10px;
    border-radius: 7px;
    background: var(--hover);
    color: var(--text);
    font-size: 11px;
  }
  .go.wide {
    flex: 1;
    justify-content: center;
  }
  .icon {
    width: 28px;
    padding: 0;
    justify-content: center;
    color: var(--muted);
  }
  .go:disabled,
  .icon:disabled {
    opacity: 0.5;
    cursor: default;
  }
  .err {
    display: flex;
    align-items: flex-start;
    gap: 6px;
    margin: 0;
    color: var(--bad, #ff8a8a);
    font-size: 11px;
    line-height: 1.35;
  }
  .out {
    flex: 1;
    min-height: 120px;
    overflow: auto;
    border-radius: 8px;
    border: 1px solid var(--line, rgba(255, 255, 255, 0.1));
    background: var(--bg, #0d0d10);
  }
  .out pre {
    margin: 0;
    padding: 10px;
    font-family: var(--mono);
    font-size: 11px;
    line-height: 1.5;
    white-space: pre-wrap;
    word-break: break-word;
    color: var(--text);
  }
  .empty {
    display: flex;
    flex-direction: column;
    align-items: center;
    justify-content: center;
    gap: 8px;
    height: 100%;
    padding: 20px;
    color: var(--faint);
    text-align: center;
    font-size: 11.5px;
  }
  .empty p {
    margin: 0;
    max-width: 220px;
  }
  .acts {
    display: flex;
    align-items: center;
    gap: 6px;
    flex-wrap: wrap;
  }
  .acts .meta {
    flex: 1;
    min-width: 0;
    color: var(--faint);
    font-size: 10.5px;
    white-space: nowrap;
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .acts button {
    display: inline-flex;
    align-items: center;
    gap: 4px;
    height: 26px;
    padding: 0 9px;
    border-radius: 7px;
    background: var(--hover);
    color: var(--text);
    font-size: 11px;
  }
  .acts button:disabled {
    opacity: 0.45;
    cursor: default;
  }
  .spin {
    animation: wax-spin 1s linear infinite;
  }
  @keyframes wax-spin {
    to {
      transform: rotate(360deg);
    }
  }
  /* UI restyle */
  .target {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 7px;
    height: 30px;
    margin-right: 2px;
    padding: 0 10px;
    border-radius: 8px;
    background: var(--surface2);
    color: var(--muted);
    font-size: 12.5px;
    text-align: left;
    transition: color var(--t-fast) var(--ease);
  }
  .target:hover {
    color: var(--text);
  }
  .target span {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
  }
  .head {
    display: flex;
    align-items: center;
    gap: 2px;
    height: 36px;
    padding: 0 6px 0 14px;
    flex: none;
  }
  .what {
    flex: 1;
    min-width: 0;
    display: flex;
    align-items: center;
    gap: 6px;
  }
  .what b {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    font-weight: 600;
  }
  .tabs {
    padding-left: 8px;
    padding-bottom: 6px;
  }
  .path {
    min-width: 0;
    overflow: hidden;
    text-overflow: ellipsis;
    white-space: nowrap;
    direction: rtl;
  }
  .view {
    flex: 1;
    min-height: 0;
    display: grid;
    border-top: 1px solid var(--line);
    background: var(--bg);
  }
  .inner {
    grid-area: 1 / 1;
    min-height: 0;
    display: flex;
    flex-direction: column;
    overflow: auto;
  }
  .ro {
    min-width: 0;
  }
  .asm {
    padding: 6px 0;
    font-family: var(--mono);
    font-size: 12px;
    line-height: 1.6;
  }
  .ln {
    display: flex;
    gap: 12px;
    padding: 0 12px 0 0;
    color: var(--muted);
    white-space: pre;
    cursor: default;
    outline: none;
  }
  .ln:hover {
    background: var(--hover);
  }
  .ln.active {
    background: var(--accent-soft);
    color: var(--text);
  }
  .ln.note .txt {
    color: var(--faint);
  }
  .no {
    flex: none;
    width: 36px;
    text-align: right;
    color: var(--faint);
    user-select: none;
  }
  .foot {
    flex: none;
    padding: 6px 14px;
    border-top: 1px solid var(--line);
    color: var(--faint);
    font-size: 11.5px;
  }
  .caveat {
    display: flex;
    align-items: flex-start;
    gap: 6px;
    margin: 0;
    padding: 6px 12px;
    border-bottom: 1px solid var(--line);
    color: #ffb86b;
    font-size: 11.5px;
    line-height: 1.4;
  }
  .caveat :global(svg) {
    flex: none;
    margin-top: 2px;
  }
</style>
