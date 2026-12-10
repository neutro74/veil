<script>
  // A code editor (CodeMirror 6) in Shroud's colours.
  import { onMount } from 'svelte';
  import { EditorView, basicSetup } from 'codemirror';
  import { EditorState, Compartment, Prec } from '@codemirror/state';
  import { keymap } from '@codemirror/view';
  import { indentWithTab } from '@codemirror/commands';
  import { syntaxHighlighting } from '@codemirror/language';
  import { theme, colors } from '../../lib/cmtheme.js';
  import { javascript } from '@codemirror/lang-javascript';
  import { html } from '@codemirror/lang-html';
  import { css } from '@codemirror/lang-css';
  import { python } from '@codemirror/lang-python';
  import { cpp } from '@codemirror/lang-cpp';
  import { luau } from '../../lib/luau.js';

  let { value = $bindable(''), lang = 'js', onrun = null, wrap = false } = $props();
  let host = $state();
  let view;
  const language = new Compartment();
  const LANGS = { js: () => javascript(), ts: () => javascript({ typescript: true }), html: () => html(), css: () => css(), python: () => python(), cpp: () => cpp(), luau: () => luau() };

  onMount(() => {
    view = new EditorView({
      parent: host,
      state: EditorState.create({
        doc: value,
        extensions: [
          basicSetup,
          Prec.highest(keymap.of([{ key: 'Mod-Enter', run: () => (onrun?.(), true) }, { key: 'Mod-s', preventDefault: true, run: () => (onrun?.(), true) }])),
          keymap.of([indentWithTab]),
          language.of(LANGS[lang]?.() ?? []),
          theme,
          syntaxHighlighting(colors),
          ...(wrap ? [EditorView.lineWrapping] : []),
          EditorView.updateListener.of((u) => {
            if (u.docChanged) value = u.state.doc.toString();
          }),
        ],
      }),
    });
    return () => view.destroy();
  });

  // Outside changes (switching files) replace the text; typing here doesn't loop back.
  $effect(() => {
    const v = value;
    if (view && v !== view.state.doc.toString()) view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: v } });
  });
  $effect(() => {
    const l = lang;
    view?.dispatch({ effects: language.reconfigure(LANGS[l]?.() ?? []) });
  });
</script>

<div class="ed" bind:this={host}></div>

<style>
  .ed {
    height: 100%;
    min-height: 0;
    overflow: hidden;
  }
  .ed :global(.cm-editor) {
    height: 100%;
  }
</style>
