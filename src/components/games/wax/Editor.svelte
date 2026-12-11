<script>
  // Veil WaX's code editor: CodeMirror with Luau's own checks, completions and hover from the analyser, the
  // assistant's changes as inline diffs, inline suggestions, a minimap, and Ctrl+K to ask for a change in place.
  import { onMount, untrack } from 'svelte';
  import { EditorView, basicSetup } from 'codemirror';
  import { EditorState, Compartment, Prec } from '@codemirror/state';
  import { keymap, tooltips } from '@codemirror/view';
  import { indentWithTab } from '@codemirror/commands';
  import { syntaxHighlighting, indentUnit } from '@codemirror/language';
  import { showMinimap } from '@replit/codemirror-minimap';
  import { theme, colors } from '../../../lib/cmtheme.js';
  import { luau } from '../../../lib/luau.js';
  import * as wax from '../../../lib/wax/cm.js';
  import { prefs } from '../../../lib/wax/store.svelte.js';
  import { suggest } from '../../../lib/wax/ai.js';

  let { script, onproblems, onfix, onask, onrun, onsave, oncursor } = $props();

  let host = $state();
  let view = $state(null);
  const options = new Compartment();
  const minimap = new Compartment();

  const optionExtensions = () => [
    EditorView.theme({ '&': { fontSize: prefs.fontSize + 'px' } }),
    prefs.wrap ? EditorView.lineWrapping : [],
    indentUnit.of(prefs.indent === 'spaces' ? '    ' : '\t'),
    EditorState.tabSize.of(4),
  ];
  const minimapExtension = () =>
    prefs.minimap ? showMinimap.compute(['doc'], () => ({ create: () => ({ dom: document.createElement('div') }), displayText: 'blocks', showOverlay: 'mouse-over' })) : [];

  const states = new Map(); // per script: its editor state, so each tab keeps its undo history and cursor

  function makeState(s) {
    return EditorState.create({
      doc: s.code,
      extensions: [
        basicSetup,
        // The panel's blur makes it the frame for fixed elements, so tooltips are placed inside the editor.
        tooltips({ position: 'absolute', tooltipSpace: (v) => (v.dom.closest('.wax') ?? v.dom).getBoundingClientRect() }),
        wax.proposalKeys,
        Prec.highest(
          keymap.of([
            { key: 'Mod-Enter', run: () => (onrun?.(), true) },
            { key: 'Mod-s', preventDefault: true, run: () => (onsave?.(), true) },
            { key: 'Mod-k', preventDefault: true, run: (v) => (askHere(v), true) },
            { key: 'Shift-Alt-f', preventDefault: true, run: () => (onsave?.({ formatOnly: true }), true) },
            { key: 'Mod-i', run: (v) => wax.startCompletion(v) },
          ]),
        ),
        keymap.of([indentWithTab]),
        luau(),
        theme,
        wax.waxTheme,
        syntaxHighlighting(colors),
        options.of(optionExtensions()),
        minimap.of(minimapExtension()),
        wax.proposalField,
        wax.diagnostics({ strict: () => prefs.strict, path: () => (s.folder ? s.folder + '/' : '') + s.name, problems: (p) => s.id === script?.id && onproblems?.(p), fix: (d) => onfix?.(d) }),
        wax.completions(),
        wax.hover,
        wax.suggestions({ enabled: () => prefs.suggestions, ask: suggest }),
        EditorView.updateListener.of((u) => {
          if (u.docChanged) {
            s.code = u.state.doc.toString();
            s.updated = Date.now();
          }
          if (u.selectionSet || u.docChanged) {
            const head = u.state.selection.main.head;
            const line = u.state.doc.lineAt(head);
            oncursor?.({ line: line.number, col: head - line.from + 1, selected: u.state.selection.ranges.reduce((n, r) => n + r.to - r.from, 0) });
          }
        }),
      ],
    });
  }

  function askHere(v) {
    const sel = v.state.selection.main;
    const coords = v.coordsAtPos(sel.from) ?? v.coordsAtPos(v.viewport.from);
    const box = host.getBoundingClientRect();
    onask?.({ from: sel.from, to: sel.to, top: (coords?.top ?? box.top) - box.top, selection: v.state.sliceDoc(sel.from, sel.to) });
  }

  onMount(() => {
    view = new EditorView({ parent: host, state: EditorState.create({ doc: '' }) });
    return () => view.destroy();
  });

  // Switching tabs swaps in that script's state (made fresh the first time, or when the text changed elsewhere).
  let shown = null;
  $effect(() => {
    const id = script?.id;
    if (!view || !id || id === shown) return;
    untrack(() => {
      if (shown) states.set(shown, view.state);
      let st = states.get(id);
      if (!st || st.doc.toString() !== script.code) st = makeState(script);
      view.setState(st);
      shown = id;
      const head = st.selection.main.head;
      const line = st.doc.lineAt(head);
      oncursor?.({ line: line.number, col: head - line.from + 1, selected: 0 });
    });
    requestAnimationFrame(() => view.focus());
  });

  // Text changed from outside (the chat applied a script while another tab showed, a sync from another device).
  $effect(() => {
    const code = script?.code;
    if (!view || shown !== script?.id || code === undefined) return;
    if (code !== view.state.doc.toString() && !view.hasFocus) view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: code } });
  });

  $effect(() => {
    prefs.fontSize, prefs.wrap, prefs.indent;
    view?.dispatch({ effects: options.reconfigure(optionExtensions()) });
  });
  $effect(() => {
    prefs.minimap;
    view?.dispatch({ effects: minimap.reconfigure(minimapExtension()) });
  });
  $effect(() => {
    prefs.strict;
    if (view) wax.recheck(view);
  });

  // For the panel: the assistant's changes, the selection, jumping to a problem, formatting.
  export const propose = (change) => view && wax.propose(view, change);
  export const selection = () => {
    const s = view?.state.selection.main;
    return s ? { from: s.from, to: s.to, text: view.state.sliceDoc(s.from, s.to) } : { from: 0, to: 0, text: '' };
  };
  export const text = () => view?.state.doc.toString() ?? '';
  export function goto(pos) {
    if (!view) return;
    view.dispatch({ selection: { anchor: pos }, effects: EditorView.scrollIntoView(pos, { y: 'center' }) });
    view.focus();
  }
  export function replaceAll(code) {
    if (!view || code === view.state.doc.toString()) return;
    view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: code }, selection: { anchor: Math.min(view.state.selection.main.head, code.length) } });
  }
  export const focus = () => view?.focus();
  export const forget = (id) => states.delete(id);
</script>

<div class="cm" bind:this={host}></div>

<style>
  .cm {
    position: absolute;
    inset: 0;
  }
  .cm :global(.cm-editor) {
    height: 100%;
  }
  /* Solid, so text scrolled sideways doesn't show through the line numbers. */
  .cm :global(.cm-gutters) {
    background: var(--bg) !important;
  }
  .cm :global(.cm-minimap-gutter) {
    border-left: 1px solid var(--line);
  }
  .cm :global(.cm-minimap-overlay) {
    background: color-mix(in srgb, var(--text) 8%, transparent) !important;
  }
</style>
