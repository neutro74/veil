import { asset } from '../engines.js';

// Veil Menu: the WaX project every library comes with (its source is src/lib/wax/veilmenu/**/*.luau).
// A new library gets it; an existing one gets it added beside the user's own scripts. When a later Veil ships
// a newer menu, files the user hasn't edited are updated, files they have are left alone, and a project the
// user deleted stays deleted.
export const FOLDER = 'Veil Menu';
export const ENTRY = 'main';

// FNV-1a: enough to tell "unchanged since we shipped it" from "edited".
function hash(text) {
  let h = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return (h >>> 0).toString(16).padStart(8, '0');
}

export const idOf = (rel) => 'vm-' + rel.toLowerCase().replace(/[^a-z0-9]+/g, '-');

// The shipped files (public/wax/veilmenu.json, written by scripts/wax/veilmenu.mjs): { files, version }.
let loading = null;
export function load() {
  loading ??= fetch(asset('wax/veilmenu.json'))
    .then((r) => (r.ok ? r.json() : Promise.reject(new Error('veilmenu.json ' + r.status))))
    .then(({ files }) => {
      const list = Object.entries(files)
        .map(([rel, code]) => {
          const cut = rel.lastIndexOf('/');
          return { rel, folder: cut < 0 ? FOLDER : `${FOLDER}/${rel.slice(0, cut)}`, name: cut < 0 ? rel : rel.slice(cut + 1), code: String(code) };
        })
        .sort((a, b) => (a.rel === ENTRY ? -1 : b.rel === ENTRY ? 1 : a.rel.localeCompare(b.rel)));
      return { files: list, version: hash(list.map((f) => `${f.rel}\0${f.code}`).join('\0')) };
    })
    .catch((e) => {
      loading = null;
      throw e;
    });
  return loading;
}

// Brings `data` (the WaX library) up to this version of the menu. Returns whether it changed anything.
export function seed(data, { files: FILES, version: VERSION }) {
  const record = data.veilMenu;
  if (record?.version === VERSION) return false;
  const shippedBefore = record?.files ?? {};
  const first = !record;
  const has = (id) => data.scripts.some((s) => s.id === id);

  // The user deleted the whole project: keep it that way.
  if (record && (record.removed || !data.scripts.some((s) => typeof s.id === 'string' && s.id.startsWith('vm-')))) {
    data.veilMenu = { version: VERSION, files: shippedBefore, removed: true };
    return true;
  }

  const shipped = {};
  for (const f of FILES) {
    const id = idOf(f.rel);
    const h = hash(f.code);
    shipped[f.rel] = h;
    const script = data.scripts.find((s) => s.id === id);
    if (!script) {
      // New to this library, or new in this version (a file the user deleted on purpose stays gone).
      if (first || !(f.rel in shippedBefore)) data.scripts.push({ id, name: f.name, folder: f.folder, code: f.code, updated: Date.now(), starred: false });
      continue;
    }
    if (script.code !== f.code && shippedBefore[f.rel] && hash(script.code) === shippedBefore[f.rel]) {
      script.code = f.code;
      script.updated = Date.now();
    }
  }
  // Files the menu no longer has: removed if the user never touched them.
  for (const [rel, h] of Object.entries(shippedBefore)) {
    if (rel in shipped) continue;
    const id = idOf(rel);
    const i = data.scripts.findIndex((s) => s.id === id);
    if (i >= 0 && hash(data.scripts[i].code) === h) {
      data.scripts.splice(i, 1);
      data.tabs = data.tabs.filter((t) => t !== id);
      if (data.current === id) data.current = data.tabs[0] ?? null;
    }
  }
  // Every folder on the way down ("Veil Menu", "Veil Menu/modules", "Veil Menu/modules/render", ...).
  data.folders ??= [];
  for (const f of FILES) {
    const parts = f.folder.split('/');
    for (let n = 1; n <= parts.length; n++) {
      const folder = parts.slice(0, n).join('/');
      if (!data.folders.includes(folder)) data.folders.push(folder);
    }
  }
  data.veilMenu = { version: VERSION, files: shipped };
  // A library that only has the starter script opens on the menu's entry file.
  const main = idOf(ENTRY);
  if (first && has(main) && data.scripts.filter((s) => !String(s.id).startsWith('vm-')).length <= 1) {
    if (!data.tabs.includes(main)) data.tabs.push(main);
    data.current = main;
  }
  return true;
}
