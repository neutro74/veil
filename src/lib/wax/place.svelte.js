// The sample place the Explorer and Properties edit: instances, their properties and scripts' source, saved
// on this device. Every change can be undone. Scripts open in the editor as tabs ("inst:<id>"); their text is
// a draft until saved back into the instance. None of this is connected to a game.
import { TREE } from './mock.js';
import { CLASSES, defaults, isLocked, isScript, isA } from './classes.js';
import { openTab, closeTab } from './store.svelte.js';
import { request, available } from './explorer.js';

const KEY = 'shroud:wax-place';
const uid = () => crypto.randomUUID().slice(0, 8);

export const place = $state({ nodes: {}, roots: [], undo: [], redo: [] });
export const live = $state({ on: false });

function fromSample() {
  const nodes = {};
  const add = (it, parent) => {
    const id = uid();
    const n = { id, name: it.name, className: it.className, parent, children: [], props: { ...defaults(it.className), ...structuredClone(it.props) } };
    if (isScript(it.className)) n.source = it.source ?? CLASSES[it.className].source ?? '';
    nodes[id] = n;
    n.children = it.children.map((c) => add(c, id));
    return id;
  };
  return { nodes, roots: TREE.map((it) => add(it, null)) };
}

const snapshot = () => JSON.stringify({ nodes: place.nodes, roots: place.roots });
function persist() {
  try {
    localStorage.setItem(KEY, snapshot());
  } catch {}
}
export const hasSaved = () => !!localStorage.getItem(KEY);

export function loadPlace({ fresh = false } = {}) {
  let data = null;
  if (!fresh)
    try {
      data = JSON.parse(localStorage.getItem(KEY) || 'null');
    } catch {}
  data ??= fromSample();
  place.nodes = data.nodes;
  place.roots = data.roots;
  place.undo = [];
  place.redo = [];
  for (const d of Object.values(docs)) d.code = place.nodes[d.instId]?.source ?? d.code;
  persist();
}

export function clearPlace() {
  for (const d of Object.values(docs)) closeTab(d.id);
  docs = {};
  Object.assign(place, { nodes: {}, roots: [], undo: [], redo: [] });
  localStorage.removeItem(KEY);
}

// ---- Live game explorer (the WX:/WAXR protocol) ------------------------------------------------
const liveId = (path) => 'live:' + path.join('.');
const liveNode = (id) => place.nodes[id];

// The services people look for first, in Studio's order; the engine's internal ones follow, by name.
const SERVICE_ORDER = ['Workspace', 'Players', 'Lighting', 'MaterialService', 'ReplicatedFirst', 'ReplicatedStorage', 'ServerScriptService', 'ServerStorage', 'StarterGui', 'StarterPack', 'StarterPlayer', 'Teams', 'SoundService', 'TextChatService', 'Chat', 'CoreGui'];
const serviceRank = (c) => {
  const i = SERVICE_ORDER.indexOf(c.class);
  return i < 0 ? SERVICE_ORDER.length : i;
};

export async function loadLivePlace() {
  const r = await request('children', { path: [] });
  if (!r || !r.ok) throw new Error(r?.error || 'could not read the game');
  const nodes = {};
  const roots = [];
  const top = [...(r.children || [])].sort((a, b) => serviceRank(a) - serviceRank(b) || String(a.name).localeCompare(String(b.name)));
  for (const c of top) {
    const id = liveId([c.i]);
    nodes[id] = { id, name: c.name, className: c.class, parent: null, children: [], props: {}, path: [c.i], live: true, loaded: false, kids: c.kids };
    roots.push(id);
  }
  place.nodes = nodes;
  place.roots = roots;
  place.undo = [];
  place.redo = [];
  live.on = true;
}

export async function ensureChildren(id) {
  const n = liveNode(id);
  if (!n || !n.live || n.loaded) return;
  const r = await request('children', { path: n.path });
  if (!r || !r.ok) return;
  n.children = (r.children || []).map((c) => {
    const cid = liveId([...n.path, c.i]);
    if (!place.nodes[cid]) place.nodes[cid] = { id: cid, name: c.name, className: c.class, parent: id, children: [], props: {}, path: [...n.path, c.i], live: true, loaded: false, kids: c.kids };
    return cid;
  });
  n.loaded = true;
  n.kids = n.children.length;
}

export async function loadProps(id) {
  const n = liveNode(id);
  if (!n || !n.live || n.propsLoaded) return;
  const r = await request('props', { path: n.path });
  if (!r || !r.ok) return;
  const vals = {};
  for (const p of r.props || []) {
    let v = p.value;
    if (p.type === 'Vector3') { const xs = String(v).split(',').map(Number); if (xs.length === 3) v = xs; }
    else if (p.type === 'Color3') { const xs = String(v).split(',').map(Number); if (xs.length === 3) v = xs.map((x) => Math.round(x * 255)); }
    else if (p.type === 'number') v = Number(v);
    else if (p.type === 'boolean') v = !!v;
    vals[p.name] = v;
  }
  n.props = { ...(CLASSES[n.className] ? defaults(n.className) : {}), ...vals };
  n.liveProps = r.props || [];
  n.propsLoaded = true;
  n.liveClass = r.class || n.className;
}

// One undoable change: fn mutates place and returns a result, or false for "nothing changed".
function change(label, fn) {
  const before = snapshot();
  const sources = scriptSources();
  const out = fn();
  if (out === false) return false;
  place.undo.push({ label, snap: before });
  if (place.undo.length > 100) place.undo.shift();
  place.redo = [];
  persist();
  followSources(sources);
  return out ?? true;
}

function step(from, to) {
  const s = from.pop();
  if (!s) return null;
  to.push({ label: s.label, snap: snapshot() });
  const sources = scriptSources();
  const d = JSON.parse(s.snap);
  place.nodes = d.nodes;
  place.roots = d.roots;
  persist();
  followSources(sources);
  return s.label;
}
export const undo = () => step(place.undo, place.redo);
export const redo = () => step(place.redo, place.undo);

// Open scripts without unsaved edits follow their instance's source when an undo or redo changes it.
const scriptSources = () => Object.fromEntries(Object.values(docs).map((d) => [d.instId, place.nodes[d.instId]?.source]));
function followSources(before) {
  for (const d of Object.values(docs)) {
    const now = place.nodes[d.instId]?.source;
    if (now !== undefined && d.code === before[d.instId]) d.code = now;
  }
}

export const node = (id) => place.nodes[id];
const siblings = (n) => (n.parent ? place.nodes[n.parent].children : place.roots);
export function pathOf(id) {
  const names = [];
  for (let n = place.nodes[id]; n; n = place.nodes[n.parent]) names.unshift(n.name);
  return 'game.' + names.join('.');
}
export function isDescendant(id, of) {
  for (let n = place.nodes[id]; n; n = place.nodes[n.parent]) if (n.parent === of) return true;
  return false;
}
export function descendants(id, pred = () => true) {
  const out = [];
  const walk = (ids) => ids.forEach((c) => (pred(place.nodes[c]) && out.push(c), walk(place.nodes[c].children)));
  walk(place.nodes[id]?.children ?? []);
  return out;
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

export function setProp(id, name, value) {
  const n = place.nodes[id];
  if (!n) return false;
  if (n.live) return setLiveProp(n, name, value);
  if (name === 'Name') {
    value = String(value).trim().slice(0, 100);
    if (!value || value === n.name || isLocked(n.className)) return false;
    return change(`Rename ${n.name} to ${value}`, () => void (n.name = value));
  }
  if (same(n.props[name], value)) return false;
  return change(`Change ${name} of ${n.name}`, () => void (n.props[name] = value));
}

// A live edit: the client's ReflectionService applies it. Values are sent in the shape
// the bootstrap's `set` op expects (numbers/bools/strings, "x,y,z", Color3 as 0..1).
function liveVType(n, name, value) {
  const p = (n.liveProps || []).find((x) => x.name === name);
  const t = String(p?.type ?? '').toLowerCase();
  if (t === 'vector3') return 'Vector3';
  if (t === 'color3') return 'Color3';
  if (t === 'boolean') return 'boolean';
  if (t === 'number' || t === 'int') return 'number';
  if (t) return 'string';
  if (Array.isArray(value)) return name.toLowerCase().includes('color') ? 'Color3' : 'Vector3';
  if (typeof value === 'boolean') return 'boolean';
  if (typeof value === 'number') return 'number';
  return 'string';
}

const LIVE_VT = (value, vtype) => {
  if (vtype === 'Vector3' && Array.isArray(value)) return value.map(Number).join(',');
  if (vtype === 'Color3' && Array.isArray(value)) return value.map((x) => (Number(x) / 255).toFixed(6)).join(',');
  if (vtype === 'number') return Number(value);
  if (vtype === 'boolean') return !!value;
  return String(value ?? '');
};

// Returns a promise (the UI does not await it; the value updates when the client answers).
export function setLiveProp(n, name, value) {
  if (!n?.live || !n.path) return Promise.resolve(false);
  if (name === 'ClassName' || name === 'Parent') return Promise.resolve(false);
  const vtype = name === 'Name' ? 'string' : liveVType(n, name, value);
  const out = name === 'Name' ? String(value).trim() : LIVE_VT(value, vtype);
  if (name === 'Name' && (!out || out === n.name)) return Promise.resolve(false);
  return request('set', { path: n.path, prop: name, value: out, vtype })
    .then((r) => {
      if (!r?.ok) return false;
      if (name === 'Name') n.name = out;
      else n.props[name] = value;
      return true;
    })
    .catch(() => false);
}

export function insert(parentId, className) {
  const parent = place.nodes[parentId];
  if (parent?.live) return false;
  if (!parent || !CLASSES[className]) return false;
  return change(`Insert ${className}`, () => {
    const id = uid();
    place.nodes[id] = { id, name: className, className, parent: parentId, children: [], props: defaults(className) };
    if (isScript(className)) place.nodes[id].source = CLASSES[className].source ?? '';
    parent.children.push(id);
    return id;
  });
}

// Copies of a subtree (from a snapshot of nodes) with new ids, added under parent at index.
function graft(nodes, rootId, parent, index) {
  const ids = {};
  const copy = (oldId, newParent) => {
    const o = nodes[oldId];
    const id = uid();
    ids[oldId] = id;
    place.nodes[id] = { ...structuredClone(o), id, parent: newParent, children: [] };
    place.nodes[id].children = o.children.map((c) => copy(c, id));
    return id;
  };
  const id = copy(rootId, parent);
  // References inside the copy point at the copies.
  for (const nid of Object.values(ids)) for (const [k, v] of Object.entries(place.nodes[nid].props)) if (ids[v]) place.nodes[nid].props[k] = ids[v];
  const list = parent ? place.nodes[parent].children : place.roots;
  list.splice(index ?? list.length, 0, id);
  return id;
}

export function duplicate(id) {
  const n = place.nodes[id];
  if (n?.live) return false;
  if (!n || isLocked(n.className)) return false;
  return change(`Duplicate ${n.name}`, () => graft($state.snapshot(place.nodes), id, n.parent, siblings(n).indexOf(id) + 1));
}

let clipboard = null;
export const canPaste = () => !!clipboard;
export function copy(id) {
  const n = place.nodes[id];
  if (!n || isLocked(n.className)) return false;
  const nodes = {};
  for (const k of [id, ...descendants(id)]) nodes[k] = $state.snapshot(place.nodes[k]);
  clipboard = { root: id, nodes };
  return true;
}
export function cut(id) {
  return copy(id) && remove(id, 'Cut');
}
export function paste(parentId) {
  if (!clipboard || !place.nodes[parentId] || place.nodes[parentId].live) return false;
  return change(`Paste ${clipboard.nodes[clipboard.root].name}`, () => graft(clipboard.nodes, clipboard.root, parentId));
}

export function remove(id, verb = 'Delete') {
  if (place.nodes[id]?.live) return false;
  const n = place.nodes[id];
  if (!n || isLocked(n.className)) return false;
  const gone = [id, ...descendants(id)];
  for (const g of gone) if (docs[g]) closeTab(docs[g].id);
  return change(`${verb} ${n.name}`, () => {
    siblings(n).splice(siblings(n).indexOf(id), 1);
    for (const g of gone) delete place.nodes[g];
    for (const o of Object.values(place.nodes)) for (const [k, v] of Object.entries(o.props)) if (gone.includes(v)) o.props[k] = null;
  });
}

export const canMove = (id, to) => {
  const n = place.nodes[id];
  return !!n && !!place.nodes[to] && id !== to && n.parent !== to && !isLocked(n.className) && !isDescendant(to, id);
};
export function move(id, to) {
  if (place.nodes[id]?.live || place.nodes[to]?.live) return false;
  if (!canMove(id, to)) return false;
  const n = place.nodes[id];
  return change(`Move ${n.name} into ${place.nodes[to].name}`, () => {
    siblings(n).splice(siblings(n).indexOf(id), 1);
    n.parent = to;
    place.nodes[to].children.push(id);
  });
}

export function group(id) {
  if (place.nodes[id]?.live) return false;
  const n = place.nodes[id];
  if (!n || isLocked(n.className) || !n.parent) return false;
  return change(`Group ${n.name}`, () => {
    const list = siblings(n);
    const mid = uid();
    place.nodes[mid] = { id: mid, name: 'Model', className: 'Model', parent: n.parent, children: [id], props: defaults('Model') };
    list.splice(list.indexOf(id), 1, mid);
    n.parent = mid;
    return mid;
  });
}

export const canUngroup = (id) => !!place.nodes[id] && ['Model', 'Folder'].includes(place.nodes[id].className) && !!place.nodes[id].parent;
export function ungroup(id) {
  if (place.nodes[id]?.live) return false;
  if (!canUngroup(id)) return false;
  const n = place.nodes[id];
  return change(`Ungroup ${n.name}`, () => {
    const list = siblings(n);
    for (const c of n.children) place.nodes[c].parent = n.parent;
    list.splice(list.indexOf(id), 1, ...n.children);
    delete place.nodes[id];
  });
}

// Parts under a model, for its PrimaryPart.
export const refCandidates = (id, base) => descendants(id, (o) => isA(o.className, base));

// An open script: its text in the editor, saved back into the instance with save().
class ScriptDoc {
  code = $state('');
  updated = $state(0);
  folder = '';
  constructor(instId) {
    this.instId = instId;
    this.id = 'inst:' + instId;
    this.code = place.nodes[instId]?.source ?? '';
  }
  get node() {
    return place.nodes[this.instId];
  }
  get name() {
    return this.node?.name ?? 'Script';
  }
  get className() {
    return this.node?.className;
  }
  get path() {
    return pathOf(this.instId);
  }
  get dirty() {
    return !!this.node && this.code !== this.node.source;
  }
  save() {
    const n = this.node;
    if (!n || !this.dirty) return false;
    const code = this.code;
    return change(`Save ${n.name}`, () => void (n.source = code));
  }
  revert() {
    if (this.node) this.code = this.node.source;
  }
}

let docs = {};
export async function openScript(id) {
  const n = place.nodes[id];
  if (!n || !isScript(n.className)) return;
  if (n.live) {
    if (!docs[id]) {
      let source = '';
      try {
        const r = await request('script', { path: n.path });
        if (r?.ok) source = r.source ?? '';
      } catch {}
      n.source = source;
      docs[id] = new LiveScriptDoc(id);
    }
    openTab(docs[id].id);
    return;
  }
  docs[id] ??= new ScriptDoc(id);
  openTab(docs[id].id);
}

// A script from the running client. The client ships compiled bytecode, so `Source` is usually empty;
// when it is present, edits go back through the bootstrap's `setscript` op.
class LiveScriptDoc extends ScriptDoc {
  save() {
    const n = this.node;
    if (!n || !this.dirty) return false;
    const code = this.code;
    const done = () => void (n.source = code);
    request('setscript', { path: n.path, source: code })
      .then((r) => {
        if (r?.ok) done();
      })
      .catch(() => {});
    return true;
  }
}
export const scriptDoc = (instId) => (place.nodes[instId] ? docs[instId] : undefined);
export const isOpen = (instId) => !!docs[instId];
