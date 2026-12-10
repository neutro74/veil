// State for the Decompiler, Hooks, Fonts and WaXSpy views, kept here so it survives switching panes. All of it
// starts from, or is filled from, the samples in mock.js; nothing here reads from or affects a game.
import { DECOMPILED_SAMPLE, HOOKS_SAMPLE, FONTS_SAMPLE, SPY_SAMPLE } from './mock.js';

const clone = (x) => structuredClone($state.snapshot(x));

export const decompiler = $state({ status: 'empty', result: null, tab: 'source', line: null, target: null });

let decTimer;
// sample: a DECOMPILED_SAMPLE-shaped object. Fails the way the sample says it does, after a short wait.
export function decompile(sample = DECOMPILED_SAMPLE) {
  clearTimeout(decTimer);
  Object.assign(decompiler, { status: 'loading', target: sample.name, line: null });
  decTimer = setTimeout(() => {
    decompiler.result = clone(sample);
    decompiler.status = sample.status === 'ok' ? 'ready' : 'error';
  }, 650);
}
export function clearDecompiler() {
  clearTimeout(decTimer);
  Object.assign(decompiler, { status: 'empty', result: null, tab: 'source', line: null, target: null });
}

export const hooks = $state({ items: clone(HOOKS_SAMPLE), kind: 'all', selected: null });
export const loadHooks = () => Object.assign(hooks, { items: clone(HOOKS_SAMPLE), selected: null });
export const clearHooks = () => Object.assign(hooks, { items: [], selected: null });

export const fonts = $state({ items: clone(FONTS_SAMPLE), selected: FONTS_SAMPLE.find((f) => f.active)?.name ?? null, importing: false, draft: '', name: '' });
export const loadFonts = () => Object.assign(fonts, { items: clone(FONTS_SAMPLE), selected: FONTS_SAMPLE.find((f) => f.active)?.name ?? null });

// WaXSpy: the sample, then the same calls again every so often while it isn't paused, so Pause has something to stop.
let seq = 0;
const call = (c) => ({ id: ++seq, ...clone(c) });
export const spy = $state({ calls: [], paused: false, dir: 'all', query: '' });
const clock = () => new Date().toTimeString().slice(0, 8);
let replay = 0;
export function tickSpy() {
  // Real calls arrive via pushSpy(); the sample is only loaded by sampleSpy().
}
export const sampleSpy = () => ((spy.calls = SPY_SAMPLE.map(call)), (replay = 0));
export const clearSpy = () => (spy.calls.length = 0);
export function pushSpy(c) {
  spy.calls.push(call(c));
  if (spy.calls.length > 500) spy.calls.splice(0, spy.calls.length - 500);
}

// A call's arguments written the Luau way, and the whole call as one line of text (what clicking a row copies).
const fmt = (v) =>
  v === null || v === undefined
    ? 'nil'
    : typeof v === 'string'
      ? JSON.stringify(v)
      : Array.isArray(v)
        ? `{${v.map(fmt).join(', ')}}`
        : typeof v === 'object'
          ? `{${Object.entries(v)
              .map(([k, x]) => `${k} = ${fmt(x)}`)
              .join(', ')}}`
          : String(v);
export const spyArgs = (c) => c.args.map(fmt).join(', ');
export const spyText = (c) => `[${c.time}] ${c.dir.toUpperCase()} ${c.method} ${c.remote} (${c.class}) ${spyArgs(c) || '()'}`;
