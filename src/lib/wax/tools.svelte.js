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

export const hooks = $state({ items: [], kind: 'all', selected: null });
export const loadHooks = () => Object.assign(hooks, { items: clone(HOOKS_SAMPLE), selected: null });
export const clearHooks = () => Object.assign(hooks, { items: [], selected: null });

export const fonts = $state({ items: clone(FONTS_SAMPLE), selected: FONTS_SAMPLE.find((f) => f.active)?.name ?? null, importing: false, draft: '', name: '' });
export const loadFonts = () => Object.assign(fonts, { items: clone(FONTS_SAMPLE), selected: FONTS_SAMPLE.find((f) => f.active)?.name ?? null });

// WaXSpy: remote calls reported by the game's RemoteSpy (WAXREMOTE lines, parsed in Veilblox). `running` mirrors
// remotespy.start()/stop() in the game; outgoing calls come from the engine's remote method-slot trampolines.
// While `paused`, new calls are held and shown on Resume.
let seq = 0;
const call = (c) => ({ id: ++seq, ...clone(c) });
// outgoing: whether this client lets WaXSpy see FireServer/InvokeServer (null until the game says).
// muted: remote paths left out of the log (a remote that fires every frame would push everything else out).
export const spy = $state({ calls: [], paused: false, running: false, dir: 'all', query: '', held: 0, outgoing: null, muted: [] });
let held = [];
export const sampleSpy = () => (spy.calls = SPY_SAMPLE.map(call));
export const clearSpy = () => ((spy.calls.length = 0), (held = []), (spy.held = 0));
function keep(list) {
  spy.calls.push(...list);
  if (spy.calls.length > 500) spy.calls.splice(0, spy.calls.length - 500);
}
export function muteRemote(remote) {
  if (!spy.muted.includes(remote)) spy.muted.push(remote);
  for (let i = spy.calls.length - 1; i >= 0; i--) if (spy.calls[i].remote === remote) spy.calls.splice(i, 1);
  held = held.filter((c) => c.remote !== remote);
  spy.held = held.length;
}
export const unmuteAll = () => (spy.muted.length = 0);
export function pushSpy(c) {
  if (spy.muted.includes(c.remote)) return;
  if (spy.paused) {
    held.push(call(c));
    if (held.length > 500) held.splice(0, held.length - 500);
    spy.held = held.length;
    return;
  }
  keep([call(c)]);
}
export function setSpyPaused(v) {
  spy.paused = v;
  if (!v && held.length) {
    keep(held);
    held = [];
    spy.held = 0;
  }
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
// Calls from the game carry their arguments already written as Luau (`raw`); the sample's are values.
export const spyArgs = (c) => (c.raw ? c.args.join(', ') : c.args.map(fmt).join(', '));
export const spyText = (c) => `[${c.time}] ${c.dir.toUpperCase()} ${c.method} ${c.remote} (${c.class}) ${spyArgs(c) || '()'}`;
