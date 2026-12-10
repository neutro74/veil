// Live explorer bridge: sends WaX inspector commands to the in-client bootstrap (the "WX:" TextBox
// protocol) and reassembles its chunked "WAXR" replies from the shared log ring.
let send = null;
let seq = 0;
const pending = new Map();

export const setTransport = (fn) => (send = typeof fn === 'function' ? fn : null);
export const available = () => !!send;

export function onRingLine(line) {
  const m = /WAXR (\d+) (\d+) (\d+) (.*)$/.exec(line);
  if (!m) return false;
  const id = Number(m[1]);
  const idx = Number(m[2]);
  const count = Number(m[3]);
  const p = pending.get(id);
  if (!p) return true;
  p.parts[idx] = m[4];
  p.count = Math.max(p.count, count);
  if (Object.keys(p.parts).length >= p.count) {
    let s = '';
    for (let i = 1; i <= p.count; i++) s += p.parts[i] ?? '';
    pending.delete(id);
    clearTimeout(p.timer);
    try {
      p.resolve(JSON.parse(s));
    } catch (e) {
      p.reject(e);
    }
  }
  return true;
}

// Sends a request and retries the TextBox write a few times (the engine only routes virtual text to the
// focused TextBox; the bootstrap dedupes by id, so repeats are harmless).
export function request(op, args = {}, timeout = 6000) {
  if (!send) return Promise.reject(new Error('no game is running'));
  const id = ++seq;
  const text = 'WX:' + JSON.stringify({ id, op, ...args });
  for (let i = 0; i < 4; i++) setTimeout(() => send(text), i * 250);
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(new Error('explorer request timed out'));
    }, timeout);
    pending.set(id, { parts: {}, count: 0, resolve, reject, timer });
  });
}
