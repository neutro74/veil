// Veil's CodeMirror look, shared by the code editors (ui/Editor.svelte, Veil WaX).
import { EditorView } from '@codemirror/view';
import { HighlightStyle } from '@codemirror/language';
import { tags as t } from '@lezer/highlight';

export const theme = EditorView.theme(
  {
    '&': { height: '100%', fontSize: '13px', backgroundColor: 'transparent', color: 'var(--text)' },
    '.cm-scroller': { fontFamily: 'var(--mono)', lineHeight: '1.6' },
    '.cm-content': { caretColor: 'var(--text)', padding: '12px 0' },
    '.cm-gutters': { backgroundColor: 'transparent', color: 'var(--faint)', border: 'none', paddingLeft: '6px' },
    '.cm-activeLineGutter': { backgroundColor: 'transparent', color: 'var(--muted)' },
    '.cm-activeLine': { backgroundColor: 'color-mix(in srgb, var(--text) 4%, transparent)' },
    '.cm-selectionBackground, &.cm-focused .cm-selectionBackground, ::selection': { backgroundColor: 'color-mix(in srgb, var(--accent) 28%, transparent) !important' },
    '.cm-cursor': { borderLeftColor: 'var(--text)', borderLeftWidth: '2px' },
    '&.cm-focused': { outline: 'none' },
    '.cm-matchingBracket': { backgroundColor: 'color-mix(in srgb, var(--accent) 22%, transparent)', outline: 'none' },
    '.cm-tooltip': { backgroundColor: 'var(--surface)', border: '1px solid var(--line)', borderRadius: '10px', overflow: 'hidden' },
    '.cm-tooltip-autocomplete > ul > li[aria-selected]': { backgroundColor: 'var(--hover)', color: 'var(--text)' },
    '.cm-foldPlaceholder': { backgroundColor: 'var(--surface2)', border: 'none', color: 'var(--muted)' },
    '.cm-panels': { backgroundColor: 'var(--surface)', color: 'var(--text)' },
  },
  { dark: true },
);
export const colors = HighlightStyle.define([
  { tag: [t.keyword, t.controlKeyword, t.moduleKeyword, t.operatorKeyword], color: '#c792ea' },
  { tag: [t.string, t.special(t.string)], color: '#a5e075' },
  { tag: [t.number, t.bool, t.null], color: '#f78c6c' },
  { tag: [t.comment, t.lineComment, t.blockComment], color: '#6b6f86', fontStyle: 'italic' },
  { tag: [t.function(t.variableName), t.function(t.propertyName)], color: '#82aaff' },
  { tag: [t.definition(t.variableName)], color: '#e9e9f1' },
  { tag: [t.propertyName], color: '#8fd3ff' },
  { tag: [t.typeName, t.className], color: '#ffcb6b' },
  { tag: [t.standard(t.variableName)], color: '#ff9cac' },
  { tag: [t.atom], color: '#f78c6c' },
  { tag: [t.tagName], color: '#ff7a93' },
  { tag: [t.attributeName], color: '#ffcb6b' },
  { tag: [t.operator, t.punctuation], color: '#89ddff' },
  { tag: [t.meta, t.processingInstruction], color: '#9c9eb0' },
]);
