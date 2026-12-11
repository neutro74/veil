// CodeMirror extensions for Veil WaX: Luau's diagnostics, completions and hover types from the analyser, the
// assistant's proposed changes shown as an inline diff, and inline suggestions (ghost text).
import { EditorView, Decoration, WidgetType, ViewPlugin, hoverTooltip, keymap } from '@codemirror/view';
import { projectAware } from './project.js';
import { projectData } from './bundle.js';
import { StateField, StateEffect, Prec } from '@codemirror/state';
import { linter, forceLinting } from '@codemirror/lint';
import { autocompletion, completionKeymap, startCompletion } from '@codemirror/autocomplete';
import * as analyzer from './analyzer.js';
import { diffLines } from './diff.js';

export const posOf = (doc, [line, col]) => {
  const l = doc.line(Math.min(doc.lines, line + 1));
  return Math.min(l.to, l.from + col);
};
const lineCol = (doc, pos) => {
  const l = doc.lineAt(pos);
  return [l.number - 1, pos - l.from];
};

function docNode({ type, doc, name }) {
  const el = document.createElement('div');
  el.className = 'wax-doc';
  if (type) {
    const sig = el.appendChild(document.createElement('code'));
    sig.className = 'wax-doc-sig';
    sig.textContent = name ? `${name}: ${type}` : type;
  }
  if (doc?.text) el.appendChild(document.createElement('p')).textContent = doc.text;
  if (doc?.params?.length) {
    const ul = el.appendChild(document.createElement('ul'));
    for (const [n, t] of doc.params) {
      const li = ul.appendChild(document.createElement('li'));
      li.appendChild(document.createElement('b')).textContent = n;
      li.append(' ' + t);
    }
  }
  if (doc?.link) {
    const a = el.appendChild(document.createElement('a'));
    a.href = doc.link;
    a.target = '_blank';
    a.rel = 'noreferrer';
    a.textContent = 'Roblox docs';
  }
  return el;
}

// Diagnostics: problems(list) gets every check's results; fix(diagnostic) asks the assistant to fix one.
export function diagnostics({ strict, problems, fix, path = () => '' }) {
  return linter(
    async (view) => {
      const doc = view.state.doc;
      let list;
      try {
        const code = doc.toString();
        // Requires of other project files get those files' types (lib/wax/bundle.js projectData).
        list = await analyzer.check(code, strict(), path() ? projectData(path(), code) : undefined);
        list = projectAware(list.map((d) => ({ ...d, line: d.from[0] + 1 })), code, path());
      } catch {
        return [];
      }
      if (view.state.doc !== doc) return [];
      const out = list.map((d) => {
        let from = posOf(doc, d.from);
        let to = posOf(doc, d.to);
        if (to <= from) to = Math.min(doc.length, from + 1);
        if (from === to && from > 0) from--;
        return {
          from,
          to,
          severity: d.severity,
          source: d.code === 'syntax' ? 'Syntax' : d.code === 'type' ? 'Type' : d.code,
          message: d.message,
          actions: fix ? [{ name: 'Fix with AI', apply: (v, f, t) => fix({ from: f, to: t, message: d.message, line: d.from[0] + 1 }) }] : [],
        };
      });
      problems?.(out.map((d) => ({ ...d, line: doc.lineAt(d.from).number })));
      return out;
    },
    { delay: 350 },
  );
}
export const recheck = (view) => forceLinting(view);

const ICON = { property: 'property', variable: 'variable', keyword: 'keyword', text: 'text', type: 'type', namespace: 'namespace', function: 'function' };
export function completions() {
  return autocompletion({
    activateOnTyping: true,
    maxRenderedOptions: 80,
    icons: true,
    // Beside the list when there's room in the panel, else under it.
    positionInfo: (view, list, option, info, space) => {
      if (list.right + info.width + 4 <= space.right) return { style: `left: 100%; top: ${option.top - list.top}px; margin-left: 4px` };
      if (list.left - info.width - 4 >= space.left) return { style: `right: 100%; top: ${option.top - list.top}px; margin-right: 4px` };
      return { style: `left: 0; top: 100%; margin-top: 4px; width: ${Math.min(420, space.right - list.left - 8)}px` };
    },
    override: [
      async (ctx) => {
        const word = ctx.matchBefore(/[\w]*$/);
        const inString = ctx.matchBefore(/["'`][\w ]*$/);
        const before = ctx.state.sliceDoc(Math.max(0, ctx.pos - 1), ctx.pos);
        if (!ctx.explicit && !inString && !word?.text && !/[.:]/.test(before)) return null;
        const [line, col] = lineCol(ctx.state.doc, ctx.pos);
        let items;
        try {
          items = await analyzer.complete(ctx.state.doc.toString(), line, col);
        } catch {
          return null;
        }
        if (ctx.aborted) return null;
        const from = inString ? inString.from + 1 : word ? word.from : ctx.pos;
        return {
          from,
          validFor: inString ? /^[\w ]*$/ : /^\w*$/,
          options: items
            .filter((e) => !e.wrongIndex && e.label !== 'function (anonymous autofilled)')
            .map((e) => {
              const fn = /^\(.*\)\s*->/.test(e.type) || e.parens > 0;
              return {
                label: e.label,
                type: e.kind === 'text' ? 'text' : fn ? (e.kind === 'property' ? 'method' : 'function') : ICON[e.kind] || 'property',
                detail: e.type && e.kind !== 'keyword' ? (e.type.length > 60 ? e.type.slice(0, 57) + '…' : e.type) : undefined,
                boost: (e.match ? 20 : 0) - (e.deprecated ? 40 : 0),
                info: e.type || e.doc ? () => docNode({ type: e.type, doc: e.doc, name: e.label }) : undefined,
                apply: inString
                  ? e.label
                  : e.parens
                    ? (view, c, f, t) => {
                        const text = (e.insert ?? e.label) + '()';
                        view.dispatch({ changes: { from: f, to: t, insert: text }, selection: { anchor: f + text.length - (e.parens === 2 ? 1 : 0) } });
                      }
                    : (e.insert ?? e.label),
                section: e.deprecated ? 'Deprecated' : undefined,
              };
            }),
        };
      },
    ],
  });
}
export { completionKeymap, startCompletion };

export const hover = hoverTooltip(
  async (view, pos) => {
    const [line, col] = lineCol(view.state.doc, pos);
    let h;
    try {
      h = await analyzer.hover(view.state.doc.toString(), line, col);
    } catch {
      return null;
    }
    if (!h || (!h.type && !h.doc)) return null;
    return { pos: posOf(view.state.doc, h.from), end: posOf(view.state.doc, h.to), above: true, create: () => ({ dom: docNode(h) }) };
  },
  { hoverTime: 380 },
);

// The assistant's proposed change, shown in place: removed lines struck through, new lines below them.
const setProposal = StateEffect.define();
class Added extends WidgetType {
  constructor(lines) {
    super();
    this.lines = lines;
  }
  eq(o) {
    return o.lines.join('\n') === this.lines.join('\n');
  }
  toDOM() {
    const el = document.createElement('div');
    el.className = 'wax-add';
    for (const l of this.lines) el.appendChild(document.createElement('div')).textContent = l || ' ';
    return el;
  }
}
class Bar extends WidgetType {
  constructor(p) {
    super();
    this.p = p;
  }
  eq(o) {
    return o.p === this.p;
  }
  toDOM(view) {
    const el = document.createElement('div');
    el.className = 'wax-bar';
    const label = el.appendChild(document.createElement('span'));
    label.textContent = this.p.label || 'Suggested change';
    const no = el.appendChild(document.createElement('button'));
    no.textContent = 'Reject';
    no.title = 'Esc';
    no.onmousedown = (e) => (e.preventDefault(), rejectProposal(view));
    const yes = el.appendChild(document.createElement('button'));
    yes.className = 'yes';
    yes.textContent = 'Accept';
    yes.title = 'Tab';
    yes.onmousedown = (e) => (e.preventDefault(), acceptProposal(view));
    return el;
  }
  ignoreEvent() {
    return true;
  }
}

function decorate(doc, p) {
  const ranges = [];
  const startLine = doc.lineAt(p.from).number;
  const old = doc.sliceString(doc.line(startLine).from, doc.lineAt(p.to).to);
  const next = doc.sliceString(doc.line(startLine).from, p.from) + p.text + doc.sliceString(p.to, doc.lineAt(p.to).to);
  let line = startLine;
  let barPlaced = false;
  const bar = (at) => {
    if (barPlaced) return;
    barPlaced = true;
    ranges.push(Decoration.widget({ widget: new Bar(p), block: true, side: -1 }).range(at));
  };
  for (const h of diffLines(old, next)) {
    if (h.op === 'same') line += h.lines.length;
    else if (h.op === 'del') {
      bar(doc.line(line).from);
      for (let i = 0; i < h.lines.length; i++, line++) ranges.push(Decoration.line({ class: 'wax-del' }).range(doc.line(line).from));
    } else {
      const at = line <= doc.lines ? doc.line(line).from : doc.length;
      bar(at);
      ranges.push(Decoration.widget({ widget: new Added(h.lines), block: true, side: line <= doc.lines ? -1 : 1 }).range(at));
    }
  }
  if (!barPlaced) bar(doc.line(startLine).from);
  return Decoration.set(ranges, true);
}

const proposalField = StateField.define({
  create: () => null,
  update(p, tr) {
    for (const e of tr.effects) if (e.is(setProposal)) return e.value ? { ...e.value, deco: decorate(tr.state.doc, e.value) } : null;
    return tr.docChanged ? null : p;
  },
  provide: (f) => EditorView.decorations.from(f, (p) => p?.deco ?? Decoration.none),
});

// Shows text replacing [from, to) as a change to accept or reject. label: what was asked.
export function propose(view, { from, to, text, label }) {
  if (view.state.sliceDoc(from, to) === text) return false;
  view.dispatch({ effects: setProposal.of({ from, to, text, label }) });
  const line = view.state.doc.lineAt(from);
  view.dispatch({ effects: EditorView.scrollIntoView(line.from, { y: 'center' }) });
  return true;
}
export const hasProposal = (view) => !!view.state.field(proposalField, false);
export function acceptProposal(view) {
  const p = view.state.field(proposalField, false);
  if (!p) return false;
  view.dispatch({ changes: { from: p.from, to: p.to, insert: p.text }, effects: setProposal.of(null), selection: { anchor: p.from + p.text.length }, userEvent: 'input.assistant' });
  view.focus();
  return true;
}
export function rejectProposal(view) {
  if (!view.state.field(proposalField, false)) return false;
  view.dispatch({ effects: setProposal.of(null) });
  view.focus();
  return true;
}

// Inline suggestions: grey text at the cursor after a pause in typing; Tab takes it.
const setGhost = StateEffect.define();
class Ghost extends WidgetType {
  constructor(text) {
    super();
    this.text = text;
  }
  eq(o) {
    return o.text === this.text;
  }
  toDOM() {
    const el = document.createElement('span');
    el.className = 'wax-ghost';
    el.textContent = this.text;
    return el;
  }
}
const ghostField = StateField.define({
  create: () => null,
  update(g, tr) {
    for (const e of tr.effects) if (e.is(setGhost)) return e.value;
    return tr.docChanged || tr.selection ? null : g;
  },
  provide: (f) => EditorView.decorations.from(f, (g) => (g ? Decoration.set([Decoration.widget({ widget: new Ghost(g.text), side: 1 }).range(g.pos)]) : Decoration.none)),
});

function acceptGhost(view) {
  const g = view.state.field(ghostField, false);
  if (!g) return false;
  view.dispatch({ changes: { from: g.pos, insert: g.text }, selection: { anchor: g.pos + g.text.length }, effects: setGhost.of(null), userEvent: 'input.assistant' });
  return true;
}

// enabled(): whether to ask; ask({before, after}, signal): the text to suggest.
export function suggestions({ enabled, ask, delay = 700 }) {
  const plugin = ViewPlugin.fromClass(
    class {
      constructor(view) {
        this.view = view;
        this.timer = 0;
        this.ctrl = null;
      }
      update(u) {
        if (!u.docChanged && !u.selectionSet) return;
        clearTimeout(this.timer);
        this.ctrl?.abort();
        if (!u.docChanged || !enabled() || u.transactions.some((t) => t.isUserEvent('input.assistant'))) return;
        this.timer = setTimeout(() => this.run(), delay);
      }
      async run() {
        const { state } = this.view;
        const sel = state.selection.main;
        if (!sel.empty || hasProposal(this.view)) return;
        const line = state.doc.lineAt(sel.head);
        if (state.sliceDoc(sel.head, line.to).trim()) return; // only at the end of a line
        this.ctrl = new AbortController();
        const doc = state.doc;
        try {
          const text = await ask({ before: doc.sliceString(0, sel.head), after: doc.sliceString(sel.head) }, this.ctrl.signal);
          if (text && this.view.state.doc === doc && this.view.state.selection.main.head === sel.head) this.view.dispatch({ effects: setGhost.of({ pos: sel.head, text }) });
        } catch {}
      }
      destroy() {
        clearTimeout(this.timer);
        this.ctrl?.abort();
      }
    },
  );
  return [ghostField, plugin];
}

export const proposalKeys = Prec.highest(
  keymap.of([
    { key: 'Tab', run: (v) => acceptProposal(v) || acceptGhost(v) },
    { key: 'Escape', run: (v) => rejectProposal(v) || (v.state.field(ghostField, false) ? (v.dispatch({ effects: setGhost.of(null) }), true) : false) },
  ]),
);
export { proposalField };

export const waxTheme = EditorView.theme({
  '.wax-del': { backgroundColor: 'color-mix(in srgb, #ff6b6b 14%, transparent)', textDecoration: 'line-through', textDecorationColor: 'color-mix(in srgb, #ff6b6b 60%, transparent)' },
  '.wax-add': { backgroundColor: 'color-mix(in srgb, #5fd38d 13%, transparent)', color: 'var(--text)', padding: '0 0 0 6px', whiteSpace: 'pre', fontFamily: 'var(--mono)' },
  '.wax-bar': { position: 'sticky', left: '0', display: 'flex', alignItems: 'center', gap: '6px', padding: '4px 8px', margin: '2px 0', fontFamily: 'var(--font)', fontSize: '12px', color: 'var(--muted)', borderTop: '1px solid var(--line)' },
  '.wax-bar span': { flex: '1', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' },
  '.wax-bar button': { padding: '2px 10px', borderRadius: '99px', border: '1px solid var(--line)', background: 'var(--surface)', color: 'var(--text)', font: 'inherit', cursor: 'pointer' },
  '.wax-bar button.yes': { background: 'var(--text)', color: 'var(--bg)', borderColor: 'transparent' },
  '.wax-ghost': { color: 'var(--faint)', whiteSpace: 'pre' },
  '.cm-tooltip.cm-tooltip-hover, .cm-tooltip-autocomplete-info': { maxWidth: '420px' },
  '.wax-doc': { padding: '8px 10px', fontSize: '12.5px', lineHeight: '1.5', fontFamily: 'var(--font)' },
  '.wax-doc-sig': { display: 'block', fontFamily: 'var(--mono)', fontSize: '12px', color: 'var(--text)', whiteSpace: 'pre-wrap', wordBreak: 'break-word' },
  '.wax-doc p': { margin: '6px 0 0', color: 'var(--muted)' },
  '.wax-doc ul': { margin: '6px 0 0', padding: '0 0 0 16px', color: 'var(--muted)' },
  '.wax-doc b': { color: 'var(--text)', fontWeight: '500', fontFamily: 'var(--mono)' },
  '.wax-doc a': { display: 'inline-block', marginTop: '6px', color: 'var(--accent)' },
  '.cm-diagnostic': { fontFamily: 'var(--font)', fontSize: '12.5px' },
  '.cm-diagnosticAction': { background: 'var(--text)', color: 'var(--bg)', borderRadius: '99px', padding: '1px 9px', marginLeft: '8px', font: 'inherit', fontSize: '12px' },
  '.cm-completionDetail': { fontStyle: 'normal', color: 'var(--faint)', marginLeft: '10px', fontFamily: 'var(--mono)', fontSize: '11.5px' },
  '.cm-tooltip-autocomplete > ul': { maxWidth: '380px !important', minWidth: '220px' },
  '.cm-tooltip-autocomplete ul li': { fontFamily: 'var(--mono)', fontSize: '12.5px', padding: '2px 8px !important' },
});
