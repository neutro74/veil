// One-off answers from the assistant's model, for apps (Notes, Code, HTML): no tools, no saved conversation.
// onText gets the answer so far as it streams; resolves with the whole answer.
import { aiStream } from './engines.js';

export async function complete({ system, messages, effort = 'low', onTruncated = () => {} }, onText = () => {}, signal = new AbortController().signal) {
  const stream = await aiStream({ effort, messages: [{ role: 'system', content: system }, ...messages], tools: [] }, signal);
  const reader = stream.pipeThrough(new TextDecoderStream()).getReader();
  signal.addEventListener('abort', () => reader.cancel().catch(() => {}), { once: true });
  let buf = '';
  let out = '';
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    buf += value;
    let nl;
    while ((nl = buf.indexOf('\n')) >= 0) {
      const line = buf.slice(0, nl);
      buf = buf.slice(nl + 1);
      if (!line.trim()) continue;
      const m = JSON.parse(line);
      if (m.c) {
        out += m.c;
        onText(out);
      }
      if (m.x === 'length') onTruncated();
      if (m.e) throw new Error(m.e);
    }
  }
  return out;
}

// The contents of the first fenced code block (or the whole text when there is none).
export function codeFrom(text, lang = '') {
  const re = /```([\w+-]*)\n([\s\S]*?)```/g;
  let m;
  const blocks = [];
  while ((m = re.exec(text))) blocks.push({ lang: m[1].toLowerCase(), code: m[2] });
  if (!blocks.length) return text.trim();
  return (blocks.find((b) => b.lang === lang) ?? blocks[0]).code;
}
