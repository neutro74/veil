// What the Workspace and Files panes show, kept here so switching between them doesn't lose a selection, and
// the editor tabs they open: "inst:<id>" for a script in the live place (or the sample), "file:<name>"
// for a live session file (or the sample). The sample is used when no game is running.
import { FILES } from './mock.js';
import { place, loadPlace, clearPlace, hasSaved, scriptDoc, loadLivePlace, live } from './place.svelte.js';
import { setResolver, openTab, closeTab } from './store.svelte.js';
import { available, request } from './explorer.js';
import { waxRequest, executorReady } from './exec.js';
import { push as pushLog } from './log.svelte.js';

export const workspace = $state({ status: 'empty', expanded: {}, selected: null, depth: 2, query: '', renaming: null, note: '', split: 0.5, cats: {} });
export const files = $state({ status: 'empty', items: [], selected: null, query: '', live: false, closed: {}, problems: null, busy: null });

// Opens every instance shallower than depth, closes the rest.
export function expandTo(depth) {
  workspace.depth = depth;
  const expanded = {};
  const walk = (ids, d) => ids.forEach((id) => ((expanded[id] = d < depth - 1), walk(place.nodes[id].children, d + 1)));
  walk(place.roots, 0);
  workspace.expanded = expanded;
}

// Opens the instance's ancestors so it can be seen.
export function reveal(id) {
  for (let n = place.nodes[place.nodes[id]?.parent]; n; n = place.nodes[n.parent]) workspace.expanded[n.id] = true;
}

if (hasSaved()) {
  loadPlace();
  workspace.status = 'ready';
  expandTo(workspace.depth);
}

let wsTimer;
export async function loadWorkspace({ fresh = false, live: tryLive = true } = {}) {
  clearTimeout(wsTimer);
  workspace.status = 'loading';
  workspace.selected = null;
  // If a game is running, the Explorer shows the live client instead of the sample place.
  if (tryLive && available()) {
    try {
      const pong = await request('ping', {}, 1800);
      if (pong?.ok) {
        await loadLivePlace();
        workspace.status = 'ready';
        workspace.query = '';
        workspace.renaming = null;
        workspace.depth = 2;
        workspace.expanded = {};
        for (const id of place.roots) workspace.expanded[id] = false;
        return;
      }
    } catch {}
    workspace.note = "The game didn't answer, so this is the sample place. Use Connect to the game to try again.";
  } else workspace.note = '';
  live.on = false;
  loadPlace({ fresh });
  expandTo(workspace.depth);
  workspace.status = 'ready';
}
export function clearWorkspace() {
  clearTimeout(wsTimer);
  clearPlace();
  live.on = false;
  Object.assign(workspace, { status: 'empty', expanded: {}, selected: null, query: '', renaming: null });
}

// A sample file open in the editor; save() writes it back to the sample list.
class FileDoc {
  code = $state('');
  updated = $state(0);
  folder = '';
  constructor(file) {
    this.file = file;
    this.id = 'file:' + file.name;
    this.code = file.content;
  }
  get name() {
    return this.file.name;
  }
  get path() {
    return 'Files / ' + this.file.name;
  }
  get dirty() {
    return this.code !== this.file.content;
  }
  save() {
    if (!this.dirty) return false;
    this.file.content = this.code;
    this.file.modified = 'Just now';
    return true;
  }
  revert() {
    this.code = this.file.content;
  }
}

// A file in the running client's in-session filesystem (the executor's readfile/writefile API).
class LiveFileDoc {
  code = $state('');
  updated = $state(0);
  folder = '';
  constructor(name, content) {
    this.name = name;
    this.id = 'file:' + name;
    this.code = content ?? '';
    this.saved = this.code;
  }
  get path() {
    return 'Files / ' + this.name;
  }
  get dirty() {
    return this.code !== this.saved;
  }
  save() {
    if (!this.dirty) return false;
    const code = this.code;
    waxRequest(`writefile(${JSON.stringify(this.name)}, ${JSON.stringify(code)})`, 6000)
      .then((r) => {
        if (typeof r === 'string' && r.startsWith('Failed:')) pushLog(`writefile ${this.name}: ${r}`, 'warn');
        else {
          this.saved = code;
          this.updated += 1;
          const item = files.items.find((x) => x.name === this.name);
          if (item) (item.content = code), (item.loaded = true);
        }
      })
      .catch((e) => pushLog(`writefile ${this.name}: ${e?.message || e}`, 'warn'));
    return true;
  }
  revert() {
    this.code = this.saved;
  }
}

const fileDocs = {};

// The session files created by scripts in the client (files and folders).
const LIVE_FILES = 'local out = {} for _, p in ipairs(listfiles()) do out[#out + 1] = (isfolder(p) and "D|" or "F|") .. p end return table.concat(out, "\n")';

async function liveFileList() {
  if (!executorReady()) throw new Error('no game is running');
  const text = await waxRequest(LIVE_FILES, 6000);
  if (typeof text !== 'string' || text.startsWith('Failed:') || text === 'nil') throw new Error(text || 'no game');
  return text
    .split('\n')
    .filter((l) => l.length > 2)
    .map((l) => {
      const folder = l.startsWith('D|');
      return { name: l.slice(2).replace(/\r$/, ''), folder, content: '', loaded: false, modified: '', live: true };
    });
}

export async function loadFileContent(name) {
  const f = files.items.find((x) => x.name === name);
  if (!f || !f.live || f.folder || f.loaded) return f?.content ?? '';
  try {
    const text = await waxRequest(`return readfile(${JSON.stringify(name)})`, 6000);
    if (typeof text === 'string' && !text.startsWith('Failed:')) {
      f.content = text;
      f.loaded = true;
    }
  } catch {}
  return f.content;
}

export async function openFile(name) {
  const f = files.items.find((x) => x.name === name);
  if (!f || f.folder) return;
  if (f.live) {
    if (!f.loaded) await loadFileContent(name).catch(() => {});
    fileDocs[name] ??= new LiveFileDoc(name, f.content);
    openTab(fileDocs[name].id);
    return;
  }
  fileDocs[name] ??= new FileDoc(f);
  openTab(fileDocs[name].id);
}

let fileTimer;
export async function loadFiles() {
  clearTimeout(fileTimer);
  files.status = 'loading';
  files.selected = null;
  try {
    const items = await liveFileList();
    for (const k of Object.keys(fileDocs)) (closeTab(fileDocs[k].id), delete fileDocs[k]);
    files.items = items;
    files.live = true;
    files.status = items.length ? 'ready' : 'empty';
    return;
  } catch {}
  files.live = false;
  fileTimer = setTimeout(() => {
    files.items = FILES.map((f) => ({ ...f }));
    for (const k of Object.keys(fileDocs)) (closeTab(fileDocs[k].id), delete fileDocs[k]);
    files.status = 'ready';
  }, 500);
}

export function loadSampleFiles() {
  clearTimeout(fileTimer);
  for (const k of Object.keys(fileDocs)) (closeTab(fileDocs[k].id), delete fileDocs[k]);
  files.live = false;
  files.items = FILES.map((f) => ({ ...f }));
  files.selected = null;
  files.status = 'ready';
}

export function clearFiles() {
  clearTimeout(fileTimer);
  for (const k of Object.keys(fileDocs)) (closeTab(fileDocs[k].id), delete fileDocs[k]);
  Object.assign(files, { status: 'empty', items: [], selected: null, query: '', live: false });
}

setResolver((id) => {
  if (id.startsWith('inst:')) return scriptDoc(id.slice(5));
  if (id.startsWith('file:')) return files.items.some((f) => f.name === id.slice(5)) ? fileDocs[id.slice(5)] : undefined;
});
