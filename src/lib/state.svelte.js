// App-wide reactive state. Everything in `settings`, `session` and `library` is saved to localStorage.
const PREFIX = 'shroud:';

export const DEFAULT_SETTINGS = {
  v: 7,
  theme: 'dark',
  accent: 'mono',
  layout: 'sidebar',
  sidebarSide: 'left',
  sidebarWidth: 268,
  sidebarCollapsed: false,
  devtoolsWidth: 560,
  radius: 14,
  motion: 'full',
  font: 'geist',
  background: { kind: 'waves', intensity: 1, customId: null, customType: null, customMedia: null, fit: 'cover', dim: 0.25, blur: 0 },
  engine: 'scramjet',
  transport: 'auto',
  wisp: '',
  wispKey: '',
  wispFallback: '', // extra relays to try, comma or newline separated
  pageCache: true,
  pageScrollbars: 'hidden',
  fullUrl: false,
  weather: { places: [], units: 'auto', current: 0 },
  // Home's widget blocks (lib/home.svelte.js); null until Home first lays itself out.
  board: null,
  // The old Home's widgets, kept so a board can be made from them once.
  widgets: [
    { id: 'w1', type: 'clock', size: 'm' },
    { id: 'w2', type: 'weather', size: 's' },
    { id: 'w3', type: 'chat', size: 's' },
    { id: 'w8', type: 'games', size: 'm' },
    { id: 'w4', type: 'assistant', size: 'm' },
    { id: 'w5', type: 'tabs', size: 'm' },
    { id: 'w9', type: 'friends', size: 's' },
    { id: 'w7', type: 'notes', size: 's' },
  ],
  ai: { effort: 'low', browse: true, showThinking: true, memory: true, persona: { name: '', about: '', tone: 'default', custom: '' } },
  search: { engine: 'duckduckgo', suggestions: true },
  home: { clock: true, seconds: false, h24: false, shortcuts: true, greeting: false },
  tabs: { restore: true, position: 'after', sleepMinutes: 30, closeConfirm: false },
  bookmarksBar: true,
  cloak: {
    enabled: false,
    preset: 'classroom',
    title: '',
    icon: '',
    overlay: false,
    overlayImage: null,
    overlayTrigger: 'leave',
    panicKey: '',
    panicUrl: 'https://classroom.google.com/',
    confirmLeave: false,
  },
  onboarded: false,
};

function isObj(v) {
  return v && typeof v === 'object' && !Array.isArray(v);
}

// Fills in defaults for keys added after the user's data was saved.
function merge(base, saved) {
  if (!isObj(base) || !isObj(saved)) return saved === undefined ? structuredClone(base) : saved;
  const out = structuredClone(base);
  for (const k of Object.keys(saved)) out[k] = k in base ? merge(base[k], saved[k]) : saved[k];
  return out;
}

function load(name, fallback) {
  try {
    const raw = localStorage.getItem(PREFIX + name);
    return raw ? merge(fallback, JSON.parse(raw)) : structuredClone(fallback);
  } catch {
    return structuredClone(fallback);
  }
}

function persist(name, value, delay = 250) {
  let timer;
  $effect(() => {
    const json = JSON.stringify(value);
    clearTimeout(timer);
    timer = setTimeout(() => {
      try {
        localStorage.setItem(PREFIX + name, json);
      } catch (e) {
        console.warn('shroud: could not save', name, e);
      }
    }, delay);
  });
}

export const settings = $state(load('settings', DEFAULT_SETTINGS));
// Brings settings saved by an older Veil up to date: on load, and again when an account's copy arrives.
export function upgradeSettings() {
  if (!['scramjet', 'uv'].includes(settings.engine)) settings.engine = 'scramjet';
  // A relay address that is not a ws(s) URL (a stray paste) falls back to the built-in relay.
  if (settings.wisp && !/^wss?:\/\/[^\s]+\/$/.test(settings.wisp)) settings.wisp = '';
  // A relay key saved from a bad paste (a whole message) is cut back to its first word.
  if (typeof settings.wispKey !== 'string' || settings.wispKey.length > 128 || /\s/.test(settings.wispKey)) {
    settings.wispKey = String(settings.wispKey || '').trim().split(/\s+/)[0]?.slice(0, 128) ?? '';
  }
  // v2: monochrome became the default look.
  if ((settings.v ?? 1) < 2) {
    settings.theme = 'mono';
    settings.accent = null;
    settings.v = 2;
  }
  // v3: the Ocean background became Waves; backgrounds stopped reacting to the pointer.
  if (settings.v < 3) {
    if (settings.background.kind === 'ocean') settings.background.kind = 'waves';
    delete settings.background.interactive;
    delete settings.inset;
    settings.v = 3;
  }
  // v4: the new tab page dropped the greeting by default.
  if (settings.v < 4) {
    settings.home.greeting = false;
    settings.v = 4;
  }
  // v5: named themes became dark, light or system plus an accent; panels moved to the right rail.
  if (settings.v < 5) {
    settings.theme = ['paper', 'frost', 'light'].includes(settings.theme) ? 'light' : settings.theme === 'system' ? 'system' : 'dark';
    settings.accent = 'mono';
    settings.v = 5;
  }
  // v6: Auto transport, which falls back to HTTPS on networks that stall WebSockets.
  if (settings.v < 6) {
    if (settings.transport === 'libcurl') settings.transport = 'auto';
    settings.v = 6;
  }
  // v7: Waves became the default background, so it replaces the old default.
  if (settings.v < 7) {
    if (settings.background.kind === 'constellation') settings.background.kind = 'waves';
    settings.v = 7;
  }
  // The assistant runs on Flash only, with quick or deep thinking.
  delete settings.ai.model;
  if (!['low', 'high'].includes(settings.ai.effort)) settings.ai.effort = settings.ai.effort === 'max' ? 'high' : 'low';
}
upgradeSettings();
export const session = $state(load('session', { tabs: [], activeId: null, groups: [] }));
export const library = $state(load('library', { pins: [], bookmarks: [] }));
export const history = $state(load('history', { items: [] }));

// Per-tab state that is never saved (loading, navigation ability, the live frame).
export const live = $state({});

export const ui = $state({
  // Which Shard is showing ('home', 'browse', 'chat', 'games', 'apps', 'settings'), the open app, and a section within.
  space: 'home',
  app: null,
  section: '',
  focusHome: 0,
  focusAddress: 0,
  // Which panel the right rail has open: 'bookmarks', 'history', 'devtools', 'settings' or null.
  drawer: null,
  settingsJump: null,
  menu: null,
  peek: false,
  toasts: [],
  dragging: null,
  cloakCovered: false,
  engineStatus: 'idle',
  engineError: '',
  // The virtual machine showing in its Shard: 'desktop', 'cli' or null. A desktop has its own taskbar along the
  // bottom, so the Shards menu's edge steps aside for it.
  vm: null,
  // Bumped to open or close the Shards menu from elsewhere (a machine's Veil button, or Alt+` inside one).
  shardsAsk: 0,
});

$effect.root(() => {
  persist('settings', settings);
  persist('session', session);
  persist('library', library);
  persist('history', history, 1000);
});

export function resetSettings() {
  const fresh = structuredClone(DEFAULT_SETTINGS);
  fresh.onboarded = true;
  for (const k of Object.keys(fresh)) settings[k] = fresh[k];
}

export function uid() {
  return Math.random().toString(36).slice(2, 10) + Date.now().toString(36).slice(-4);
}

let toastSeq = 0;
// A toast: text, and optionally a title, a person (their avatar), an onclick and action buttons. It leaves after
// its duration, but waits while the pointer is on it (Toasts.svelte pauses the clock).
export function toast(text, opts = {}) {
  const id = ++toastSeq;
  if (opts.key) ui.toasts = ui.toasts.filter((t) => t.key !== opts.key);
  const actions = opts.actions ?? (opts.action ? [opts.action] : []);
  ui.toasts.push({ id, text, title: opts.title ?? null, icon: opts.icon ?? null, user: opts.user ?? null, onclick: opts.onclick ?? null, actions, key: opts.key ?? null, duration: opts.duration ?? 3600 });
  if (ui.toasts.length > 4) ui.toasts.splice(0, ui.toasts.length - 4);
  return id;
}

export function dismissToast(id) {
  const i = ui.toasts.findIndex((t) => t.id === id);
  if (i !== -1) ui.toasts.splice(i, 1);
}

export function exportData() {
  return JSON.stringify({ shroud: 1, settings, library, session: { groups: session.groups, tabs: session.tabs } }, null, 2);
}

export function importData(json) {
  const data = JSON.parse(json);
  if (!data || data.shroud !== 1) throw new Error('Not a Veil backup');
  if (data.settings) Object.assign(settings, merge(DEFAULT_SETTINGS, data.settings));
  if (data.library) Object.assign(library, merge({ pins: [], bookmarks: [] }, data.library));
  if (data.session) {
    session.groups = data.session.groups ?? [];
    session.tabs = data.session.tabs ?? [];
  }
}
