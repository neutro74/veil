// Shroud's assistant: chats go to DeepSeek with the key held here, never in the page (the app is public).
// Reached through the HTTPS relay, so it needs the relay key and works wherever the relay does.
import { Readable } from 'node:stream';

const KEY = (process.env.DEEPSEEK_API_KEY || '').trim();
const MODEL = 'deepseek-flash';
const EFFORTS = new Set(['low', 'high']);
// Guards against runaway memory, not a model limit: the provider enforces its real context window.
const MAX_MESSAGES = Math.max(1, Number(process.env.AI_MAX_MESSAGES) || 200);
const MAX_CHARS = Math.max(600_000, Number(process.env.AI_MAX_CHARS) || 4_000_000);
// DeepSeek-V4.1-Flash's own output ceiling (GET /models: max_output_tokens 393216). It counts the model's
// thinking as well as the answer; a lower cap cut long answers (a whole HTML page) off before they started.
const MAX_OUTPUT = 393216;
const MAX_TOKENS = Math.min(MAX_OUTPUT, Math.max(1, Number(process.env.AI_MAX_TOKENS) || MAX_OUTPUT));
const MAX_ACTIVE = 6;
const MAX_CONTINUATIONS = 3;
const CONTINUE = 'Continue exactly where you stopped. Do not repeat any text already written; output only the continuation.';
let active = 0;

export const aiEnabled = () => !!KEY;

const MAX_TOOLS = 32;
const str = (v, max = 200_000) => (typeof v === 'string' ? v.slice(0, max) : '');

// Only the fields DeepSeek needs. Assistant turns that called tools carry their reasoning back, as
// DeepSeek requires in thinking mode; tool turns carry the result for one call.
function clean(messages) {
  if (!Array.isArray(messages) || !messages.length || messages.length > MAX_MESSAGES) throw new Error('bad conversation');
  let total = 0;
  return messages.map((m) => {
    const role = ['system', 'user', 'assistant', 'tool'].includes(m?.role) ? m.role : null;
    if (!role || typeof m.content !== 'string') throw new Error('bad message');
    const out = { role, content: m.content };
    total += m.content.length;
    if (role === 'tool') out.tool_call_id = str(m.tool_call_id, 100);
    if (role === 'assistant' && Array.isArray(m.tool_calls) && m.tool_calls.length) {
      out.tool_calls = m.tool_calls.slice(0, 16).map((c) => ({
        id: str(c?.id, 100),
        type: 'function',
        function: { name: str(c?.function?.name, 64), arguments: str(c?.function?.arguments, 20_000) },
      }));
      out.reasoning_content = str(m.reasoning_content);
      total += out.reasoning_content.length + JSON.stringify(out.tool_calls).length;
    }
    if (total > MAX_CHARS) throw new Error('conversation too long');
    return out;
  });
}

function cleanTools(tools) {
  if (!Array.isArray(tools) || !tools.length) return undefined;
  if (tools.length > MAX_TOOLS || JSON.stringify(tools).length > 40_000) throw new Error('too many tools');
  return tools.map((t) => ({ type: 'function', function: { name: str(t?.function?.name, 64), description: str(t?.function?.description, 2000), parameters: t?.function?.parameters ?? { type: 'object', properties: {} } } }));
}

// DeepSeek's server-sent events, cut down to one small JSON line per delta: {r} reasoning, {c} answer,
// {t} tool call fragments [{i, id, n, a}], {u} usage.
async function* lines(body) {
  const td = new TextDecoder();
  let buf = '';
  for await (const chunk of body) {
    buf += td.decode(chunk, { stream: true });
    let nl;
    while ((nl = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, nl).trim();
      buf = buf.slice(nl + 1);
      if (!line.startsWith('data:')) continue;
      const data = line.slice(5).trim();
      if (data === '[DONE]') return;
      let j;
      try {
        j = JSON.parse(data);
      } catch {
        continue;
      }
      const d = j.choices?.[0]?.delta;
      const finish = j.choices?.[0]?.finish_reason;
      if (finish) yield JSON.stringify({ x: finish }) + '\n';
      if (d?.reasoning_content) yield JSON.stringify({ r: d.reasoning_content }) + '\n';
      if (d?.content) yield JSON.stringify({ c: d.content }) + '\n';
      if (d?.tool_calls?.length) {
        const t = d.tool_calls.map((c) => ({ i: c.index ?? 0, id: c.id, n: c.function?.name, a: c.function?.arguments }));
        yield JSON.stringify({ t }) + '\n';
      }
      if (j.usage) yield JSON.stringify({ u: { in: j.usage.prompt_tokens, out: j.usage.completion_tokens } }) + '\n';
    }
  }
}

async function fetchChat(messages, req, signal) {
  return fetch('https://api.deepseek.com/chat/completions', {
    method: 'POST',
    headers: { authorization: `Bearer ${KEY}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      model: MODEL,
      reasoning_effort: EFFORTS.has(req.effort) ? req.effort : 'low',
      max_tokens: MAX_TOKENS,
      stream: true,
      stream_options: { include_usage: true },
      messages,
      ...(req.tools ? { tools: req.tools } : {}),
    }),
    signal,
  });
}

// An answer longer than the output ceiling does not fit in one call. If DeepSeek stops for length, carry
// the partial answer back as an assistant turn and ask for the exact continuation, up to a few
// rounds. One continuous stream reaches the page, so callers see one answer.
async function* continued(req, first, signal) {
  let answer = '';
  let body = first;
  for (let round = 0; ; round++) {
    let finish = '';
    let tools = false;
    for await (const line of lines(body)) {
      let m;
      try { m = JSON.parse(line); } catch { continue; }
      if (m.c) {
        answer += m.c;
        yield line;
      } else if (m.r || m.u) {
        yield line;
      } else if (m.t) {
        tools = true;
        yield line;
      } else if (m.x) {
        finish = m.x;
      }
    }
    if (signal.aborted) return;
    if (finish !== 'length' || tools || !answer || round >= MAX_CONTINUATIONS) {
      if (finish === 'length') yield JSON.stringify({ x: 'length' }) + '\n';
      return;
    }
    yield JSON.stringify({ x: 'continue' }) + '\n';
    let next;
    try {
      next = await fetchChat([...req.messages, { role: 'assistant', content: answer }, { role: 'user', content: CONTINUE }], req, signal);
    } catch (e) {
      if (!signal.aborted) yield JSON.stringify({ e: `Could not continue: ${e.message}` }) + '\n';
      return;
    }
    if (!next.ok) {
      const text = await next.text().catch(() => '');
      yield JSON.stringify({ e: `DeepSeek: ${String(text).slice(0, 300) || next.statusText}` }) + '\n';
      return;
    }
    body = next.body;
  }
}

// Resolves to { status, stream } for the relay to send on.
export async function aiChat(raw, signal) {
  if (!KEY) return { status: 503, text: 'The assistant is not set up on this relay.' };
  if (active >= MAX_ACTIVE) return { status: 429, text: 'The assistant is busy, try again in a moment.' };
  let req;
  try {
    req = JSON.parse(Buffer.from(raw).toString('utf8'));
    req.messages = clean(req.messages);
    req.tools = cleanTools(req.tools);
  } catch (e) {
    return { status: 400, text: e.message };
  }
  active++;
  let r;
  try {
    r = await fetchChat(req.messages, req, signal);
  } catch (e) {
    active--;
    return { status: 502, text: `Could not reach DeepSeek: ${e.message}` };
  }
  if (!r.ok) {
    active--;
    const text = await r.text().catch(() => '');
    let msg = text;
    try {
      msg = JSON.parse(text).error?.message || text;
    } catch {}
    return { status: r.status, text: `DeepSeek: ${String(msg).slice(0, 300) || r.statusText}` };
  }
  const stream = Readable.from(continued(req, r.body, signal));
  stream.once('close', () => active--);
  return { status: 200, stream };
}
