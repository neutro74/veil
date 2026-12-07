// The assistant's conversations. Answers stream in as parts (thinking, text, browser steps) so the panel can
// show them in order; tool calls loop until the model answers in words. Conversations are saved to the
// account, and the assistant can remember things about the person between them.
import { settings } from './state.svelte.js';
import { api as server } from './account.svelte.js';
import { aiStream } from './engines.js';
import { TOOLS, runTool, describe, context } from './browse.js';
import { EVERYDAY, isEveryday, runEveryday, describeEveryday } from './aitools.js';

export const chat = $state({ id: null, title: '', items: [], busy: false });
export const library = $state({ chats: [], loaded: false, memories: [], memLoaded: false });
let api = [];
let ctrl = null;
const MAX_ROUNDS = 16;

const TONES = {
  default: '',
  concise: 'Keep answers short and to the point.',
  friendly: 'Be warm, casual and friendly.',
  professional: 'Be precise and professional.',
  playful: 'Be playful and witty, with the odd joke.',
  teacher: 'Explain things step by step, like a patient teacher.',
};

const MEMORY_TOOLS = [
  {
    type: 'function',
    function: {
      name: 'remember',
      description: 'Save a lasting fact about the user (preferences, plans, people, projects) to use in future conversations. Only for things worth keeping.',
      parameters: { type: 'object', properties: { fact: { type: 'string' } }, required: ['fact'] },
    },
  },
  {
    type: 'function',
    function: {
      name: 'forget',
      description: 'Remove a saved memory, by its number from the list in your instructions.',
      parameters: { type: 'object', properties: { number: { type: 'integer' } }, required: ['number'] },
    },
  },
];

function personal() {
  const p = settings.ai.persona ?? {};
  const out = [];
  if (p.name) out.push(`Call the user ${p.name}.`);
  if (p.about) out.push(`About the user, in their words: ${p.about}`);
  if (TONES[p.tone]) out.push(TONES[p.tone]);
  if (p.custom) out.push(`The user's instructions for you: ${p.custom}`);
  if (settings.ai.memory !== false) {
    if (library.memories.length) out.push('What you remember about the user (use it when it helps; never recite it unprompted):\n' + library.memories.map((m, i) => `${i + 1}. ${m.text}`).join('\n'));
    out.push('When the user tells you something worth remembering long term, or asks you to remember something, call remember. If they ask you to forget something, call forget.');
  }
  return out.join(' ');
}

function system() {
  const now = new Date();
  return [
    "You are the assistant built into Veil, a private web browser and hangout that runs inside a browser tab.",
    `Today is ${now.toLocaleDateString(undefined, { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' })}, ${now.toLocaleTimeString([], { hour: 'numeric', minute: '2-digit' })}.`,
    context(),
    'Use your tools rather than guessing: calculate for any arithmetic, get_time for the time or date anywhere, convert_units, dates, random, timer, weather, currency, define, and read_url to fetch a page or API without touching the user’s tabs (for quick lookups or a search results page like https://html.duckduckgo.com/html/?q=...).',
    settings.ai.browse
      ? 'You can also use the browser with your tools: open pages, search, read the current page, click, type, scroll, go back and switch tabs. Call read_page before clicking or typing, to get element numbers. When the user asks about "this page", read it first. Work step by step and stop once you have what you need.'
      : 'You cannot control the user’s tabs in this conversation, but read_url still works.',
    'Answer concisely in Markdown. When you used web pages, name them with links. Never use emoji.',
    personal(),
  ].join(' ');
}

/* ---------- saved conversations and memories ---------- */

export async function loadLibrary() {
  try {
    library.chats = (await server('GET', '/ai/chats')).chats;
    library.loaded = true;
  } catch {}
}
export async function loadMemories() {
  try {
    library.memories = (await server('GET', '/ai/memories')).memories;
    library.memLoaded = true;
  } catch {}
}

const newId = () => 'a_' + crypto.randomUUID().replace(/-/g, '').slice(0, 16);

async function save() {
  if (!chat.items.length) return;
  chat.id ??= newId();
  if (!chat.title) chat.title = titleFrom(chat.items.find((i) => i.role === 'user')?.text ?? 'New chat');
  const items = $state.snapshot(chat.items).map((it) => (it.role === 'assistant' ? { ...it, parts: it.parts.map((p) => ({ ...p, live: false })) } : it));
  try {
    const r = await server('PUT', `/ai/chats/${chat.id}`, { title: chat.title, items, api });
    const entry = library.chats.find((c) => c.id === chat.id);
    if (entry) (entry.updated = r.updated), (entry.title = chat.title);
    else library.chats.unshift({ id: chat.id, title: chat.title, pinned: false, created: r.updated, updated: r.updated });
    library.chats.sort((a, b) => b.pinned - a.pinned || b.updated - a.updated);
  } catch {}
}

function titleFrom(text) {
  const t = text.replace(/\s+/g, ' ').trim();
  return t.length > 48 ? t.slice(0, 46).replace(/\s\S*$/, '') + '…' : t;
}

export async function openChat(id) {
  if (chat.busy || id === chat.id) return;
  const r = await server('GET', `/ai/chats/${id}`);
  chat.id = r.chat.id;
  chat.title = r.chat.title;
  chat.items = r.chat.items ?? [];
  api = r.chat.api ?? [];
}

export async function renameChat(id, title) {
  await server('POST', '/ai/chats/update', { id, title });
  const c = library.chats.find((x) => x.id === id);
  if (c) c.title = title;
  if (chat.id === id) chat.title = title;
}
export async function pinChat(id, pinned) {
  await server('POST', '/ai/chats/update', { id, pinned });
  const c = library.chats.find((x) => x.id === id);
  if (c) c.pinned = pinned;
  library.chats.sort((a, b) => b.pinned - a.pinned || b.updated - a.updated);
}
export async function deleteChat(id) {
  await server('POST', '/ai/chats/delete', { id });
  library.chats = library.chats.filter((c) => c.id !== id);
  if (chat.id === id) reset();
}

export async function addMemory(text) {
  const r = await server('POST', '/ai/memories', { text });
  library.memories.push(r.memory);
  return r.memory;
}
export async function removeMemory(id) {
  await server('POST', '/ai/memories/delete', id === 'all' ? { all: true } : { id });
  library.memories = id === 'all' ? [] : library.memories.filter((m) => m.id !== id);
}

async function memoryTool(name, a) {
  try {
    if (name === 'remember') {
      const m = await addMemory(String(a.fact ?? ''));
      return `Remembered: ${m.text}`;
    }
    const m = library.memories[Number(a.number) - 1];
    if (!m) return 'No memory with that number.';
    await removeMemory(m.id);
    return `Forgot: ${m.text}`;
  } catch (e) {
    return `Failed: ${e.message}`;
  }
}

export function stop() {
  ctrl?.abort();
}

export function reset() {
  stop();
  chat.id = null;
  chat.title = '';
  chat.items = [];
  api = [];
}

async function* readLines(stream, signal) {
  const reader = stream.pipeThrough(new TextDecoderStream()).getReader();
  signal.addEventListener('abort', () => reader.cancel().catch(() => {}), { once: true });
  let buf = '';
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    buf += value;
    let nl;
    while ((nl = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, nl);
      buf = buf.slice(nl + 1);
      if (line.trim()) yield JSON.parse(line);
    }
  }
}

export async function send(text) {
  text = text.trim();
  if (!text || chat.busy) return;
  if (settings.ai.memory !== false && !library.memLoaded) await loadMemories();
  chat.items.push({ role: 'user', text });
  api.push({ role: 'user', content: text });
  chat.items.push({ role: 'assistant', parts: [], error: '', done: false, usage: null, truncated: false });
  const item = chat.items[chat.items.length - 1];
  chat.busy = true;
  ctrl = new AbortController();
  const signal = ctrl.signal;
  try {
    for (let round = 0; round < MAX_ROUNDS; round++) {
      const stream = await aiStream(
        { effort: settings.ai.effort, messages: [{ role: 'system', content: system() }, ...api], tools: [...EVERYDAY, ...(settings.ai.memory !== false ? MEMORY_TOOLS : []), ...(settings.ai.browse ? TOOLS : [])] },
        signal,
      );
      let reasoning = '';
      let answer = '';
      const calls = [];
      let think = null;
      let words = null;
      for await (const m of readLines(stream, signal)) {
        if (m.r) {
          if (!think) {
            item.parts.push({ kind: 'think', text: '', started: Date.now(), ms: 0, live: true });
            think = item.parts[item.parts.length - 1];
          }
          reasoning += m.r;
          think.text += m.r;
        }
        if (m.c) {
          if (think?.live) (think.live = false), (think.ms = Date.now() - think.started);
          if (!words) {
            item.parts.push({ kind: 'text', text: '' });
            words = item.parts[item.parts.length - 1];
          }
          answer += m.c;
          words.text += m.c;
        }
        if (m.t) {
          if (think?.live) (think.live = false), (think.ms = Date.now() - think.started);
          for (const f of m.t) {
            const c = (calls[f.i] ??= { id: '', name: '', args: '' });
            if (f.id) c.id = f.id;
            if (f.n) c.name += f.n;
            if (f.a) c.args += f.a;
          }
        }
        if (m.u) item.usage = { in: (item.usage?.in ?? 0) + m.u.in, out: (item.usage?.out ?? 0) + m.u.out };
        if (m.x === 'length') item.truncated = true;
      }
      if (think?.live) (think.live = false), (think.ms = Date.now() - think.started);
      if (signal.aborted) {
        api.push({ role: 'assistant', content: answer || '(stopped)' });
        break;
      }
      const real = calls.filter(Boolean);
      if (!real.length) {
        api.push({ role: 'assistant', content: answer });
        break;
      }
      api.push({
        role: 'assistant',
        content: answer,
        reasoning_content: reasoning,
        tool_calls: real.map((c) => ({ id: c.id, type: 'function', function: { name: c.name, arguments: c.args || '{}' } })),
      });
      for (const c of real) {
        let args = {};
        try {
          args = JSON.parse(c.args || '{}');
        } catch {}
        const everyday = isEveryday(c.name);
        const memory = c.name === 'remember' || c.name === 'forget';
        const label = memory ? (c.name === 'remember' ? `Remembering “${String(args.fact ?? '').slice(0, 60)}”` : 'Forgetting something') : everyday ? describeEveryday(c.name, args) : describe(c.name, args);
        item.parts.push({ kind: 'step', name: c.name, label, status: 'run' });
        const step = item.parts[item.parts.length - 1];
        const result = signal.aborted ? 'Stopped by the user.' : memory ? await memoryTool(c.name, args) : everyday ? await runEveryday(c.name, args, signal) : settings.ai.browse ? await runTool(c.name, args) : 'Browser control is turned off.';
        step.status = result.startsWith('Failed') ? 'err' : 'ok';
        api.push({ role: 'tool', tool_call_id: c.id, content: result.slice(0, 20000) });
      }
      if (signal.aborted) break;
    }
  } catch (e) {
    if (!signal.aborted) item.error = e.message || String(e);
    // A half-finished tool round would leave calls without results; end the turn cleanly instead.
    const last = api[api.length - 1];
    if (last?.role === 'assistant' && last.tool_calls) api.pop();
    if (api[api.length - 1]?.role === 'user') api.push({ role: 'assistant', content: item.parts.filter((p) => p.kind === 'text').map((p) => p.text).join('\n') || '(stopped)' });
  } finally {
    item.done = true;
    chat.busy = false;
    ctrl = null;
    save();
  }
}
